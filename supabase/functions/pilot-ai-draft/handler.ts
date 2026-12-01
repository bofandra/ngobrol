import { generateDraft, object, type SourcePost } from "./space.ts";

type Settings = {
  projectUrl: string;
  publishableKey: string;
  secretKey: string;
  hfReadToken: string;
};

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const headers = {
  "Content-Type": "application/json",
  "Cache-Control": "no-store",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>) {
  return Response.json(body, { status, headers });
}

function supabase(project: string, key: string, authorization?: string) {
  return (path: string, init: RequestInit = {}) =>
    fetch(new URL(path, project), {
      ...init,
      headers: {
        apikey: key,
        ...(authorization ? { Authorization: authorization } : {}),
        ...init.headers,
      },
      redirect: "error",
      signal: AbortSignal.timeout(10_000),
    });
}

function readId(value: unknown): string {
  if (typeof value !== "string" || !uuid.test(value)) {
    throw new Error("Expected UUID");
  }
  return value.toLowerCase();
}

async function readInput(request: Request) {
  const raw = await request.text();
  if (raw.length > 2048) throw new Error("Request too large");
  const input = object(JSON.parse(raw));
  const sourceIds = input.source_post_ids;
  if (
    !Array.isArray(sourceIds) || sourceIds.length < 1 || sourceIds.length > 6
  ) {
    throw new Error("Expected 1–6 post IDs");
  }
  const postIds = sourceIds.map(readId).sort();
  if (new Set(postIds).size !== postIds.length) {
    throw new Error("Duplicate post IDs");
  }
  return {
    topicId: readId(input.topic_id),
    requestId: readId(input.request_id),
    postIds,
  };
}

function rpcError(code: string) {
  switch (code) {
    case "42501":
      return reply(404, { error: "topic_not_found" });
    case "23505":
      return reply(409, { error: "request_id_conflict" });
    case "23514":
      return reply(422, { error: "invalid_sources" });
    case "PT429":
      return reply(429, { error: "draft_cooldown" });
    default:
      return reply(500, { error: "draft_reservation_failed" });
  }
}

export function createPilotDraftHandler(
  settings: Settings | null,
  generate = generateDraft,
) {
  return async (request: Request): Promise<Response> => {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers });
    }
    if (request.method !== "POST") {
      return reply(405, { error: "method_not_allowed" });
    }
    if (!settings) return reply(503, { error: "pilot_ai_disabled" });

    const authorization = request.headers.get("Authorization");
    if (!authorization || !/^Bearer [\w.-]+$/.test(authorization)) {
      return reply(401, { error: "session_required" });
    }

    let input;
    try {
      input = await readInput(request);
    } catch {
      return reply(400, { error: "invalid_request" });
    }

    const { topicId, requestId, postIds } = input;
    const player = supabase(
      settings.projectUrl,
      settings.publishableKey,
      authorization,
    );
    const secretBearer = settings.secretKey.startsWith("sb_secret_")
      ? undefined
      : `Bearer ${settings.secretKey}`;
    const admin = supabase(
      settings.projectUrl,
      settings.secretKey,
      secretBearer,
    );

    try {
      const session = await player("/auth/v1/user");
      if (session.status === 401 || session.status === 403) {
        return reply(401, { error: "invalid_session" });
      }
      if (!session.ok) return reply(503, { error: "auth_unavailable" });
      const user = await session.json();
      if (
        user.is_anonymous || typeof user.id !== "string" || !uuid.test(user.id)
      ) {
        return reply(403, { error: "invitation_required" });
      }

      const topic = await player(
        `/rest/v1/pilot_topics?select=title&id=eq.${topicId}`,
      );
      if (!topic.ok) return reply(500, { error: "topic_lookup_failed" });
      const [selectedTopic] = await topic.json();
      if (!selectedTopic) return reply(404, { error: "topic_not_found" });

      const context = await player(
        `/rest/v1/pilot_posts?select=id,body&topic_id=eq.${topicId}&id=in.(${
          postIds.join(",")
        })&order=created_at.asc,id.asc`,
      );
      if (!context.ok) return reply(500, { error: "source_lookup_failed" });
      const posts: SourcePost[] = await context.json();
      if (posts.length !== postIds.length) {
        return reply(422, { error: "invalid_sources" });
      }
      const lengths = posts.map(({ body }) => [...body.trim()].length);
      if (
        lengths.some((length) => length === 0 || length > 1000) ||
        lengths.reduce((total, length) => total + length, 0) > 3200
      ) {
        return reply(422, { error: "invalid_source_length" });
      }

      const reservation = await admin("/rest/v1/rpc/reserve_pilot_ai_draft", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          p_topic_id: topicId,
          p_user_id: user.id,
          p_request_id: requestId,
          p_source_ids: postIds,
        }),
      });
      if (!reservation.ok) return rpcError((await reservation.json()).code);
      const draft = await reservation.json();
      if (!draft.claimed) {
        const status = draft.status === "generating"
          ? 202
          : draft.status === "failed"
          ? 502
          : 200;
        return reply(status, { id: draft.id, status: draft.status });
      }

      let result;
      try {
        result = await generate(
          settings.hfReadToken,
          selectedTopic.title,
          posts,
        );
      } catch {
        await saveDraft(admin, draft.id, "failed");
        return reply(502, {
          id: draft.id,
          status: "failed",
          error: "generation_failed",
        });
      }
      await saveDraft(admin, draft.id, "pending_review", result);
      return reply(201, { id: draft.id, status: "pending_review" });
    } catch {
      return reply(503, { error: "pilot_ai_unavailable" });
    }
  };
}

async function saveDraft(
  admin: ReturnType<typeof supabase>,
  id: string,
  status: string,
  result?: unknown,
) {
  const response = await admin(
    `/rest/v1/pilot_ai_drafts?id=eq.${id}&status=eq.generating&select=id`,
    {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        Prefer: "return=representation",
      },
      body: JSON.stringify({ status, result }),
    },
  );
  if (!response.ok || (await response.json()).length !== 1) {
    throw new Error("Draft save failed");
  }
}
