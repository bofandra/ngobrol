import assert from "node:assert/strict";
import { createPilotDraftHandler } from "../functions/pilot-ai-draft/handler.ts";
import { validateDraft } from "../functions/pilot-ai-draft/space.ts";

const origin = Deno.env.get("API_URL") ?? "";
const publishable = Deno.env.get("PUBLISHABLE_KEY") ||
  Deno.env.get("ANON_KEY") || "";
const secret = Deno.env.get("SECRET_KEY") || Deno.env.get("SERVICE_ROLE_KEY") ||
  "";
const hfReadToken = Deno.env.get("NGOBROL_HF_READ_TOKEN");
const modelFixture = {
  model: "Qwen/Qwen2.5-1.5B-Instruct",
  model_revision: "989aa7980e4cf806f80c7fef2b1adb7bc71aa306",
  prompt_version: "1",
  draft: {
    factors: [],
    links: [],
    questions: [{
      question: "Apa yang memicu antrean?",
      source_post_ids: ["p1"],
    }],
  },
};

Deno.test("Space validation rejects an unknown source and a dangling link", () => {
  assert.throws(() => validateDraft(modelFixture, new Map()), /Unknown source/);
  const invalid = structuredClone(modelFixture);
  Object.assign(invalid.draft, {
    links: [{
      source: "cars",
      target: "traffic",
      polarity: "+",
      source_post_ids: ["p1"],
    }],
  });
  assert.throws(
    () => validateDraft(invalid, new Map([["p1", "post-id"]])),
    /Invalid link endpoints/,
  );
});

Deno.test("Supabase pilot with two real Auth sessions and persistent drafts", async () => {
  assert.match(origin, /^http:\/\/(?:127\.0\.0\.1|localhost):\d+$/);
  assert.ok(publishable && secret, "Expected local Supabase API keys");
  const admin = client(
    secret,
    secret.startsWith("sb_secret_") ? undefined : secret,
  );
  const guest = client(publishable);
  const users: string[] = [];
  const topicA = crypto.randomUUID();
  const topicB = crypto.randomUUID();
  const shared = crypto.randomUUID();
  const topicIds = [topicA, topicB, shared].join(",");

  async function createPlayer() {
    const email = `ngobrol-${crypto.randomUUID()}@example.com`;
    const password = `${crypto.randomUUID()}Aa!`;
    const { id } = await json(
      await admin("/auth/v1/admin/users", {
        method: "POST",
        body: JSON.stringify({ email, password, email_confirm: true }),
      }),
      200,
      "Create local Auth user",
    );
    users.push(id);
    const { access_token } = await json(
      await guest("/auth/v1/token?grant_type=password", {
        method: "POST",
        body: JSON.stringify({ email, password }),
      }),
      200,
      "Password sign-in",
    );
    return {
      id,
      token: access_token,
      request: client(publishable, access_token),
    };
  }

  try {
    const [a, b] = await Promise.all([createPlayer(), createPlayer()]);
    assert.notEqual(a.id, b.id);
    await expectStatus(
      await guest("/rest/v1/pilot_topics?select=id"),
      401,
      "Guest cannot read topics",
    );
    await expectStatus(
      await admin("/rest/v1/pilot_topics", {
        method: "POST",
        body: JSON.stringify([
          { id: topicA, title: "Kemacetan dekat sekolah" },
          { id: topicB, title: "Topic only for B" },
          { id: shared, title: "Topic shared by A and B" },
        ]),
      }),
      201,
      "Create three synthetic topics",
    );
    await expectStatus(
      await admin("/rest/v1/pilot_topic_members", {
        method: "POST",
        body: JSON.stringify([
          { topic_id: topicA, user_id: a.id },
          { topic_id: topicB, user_id: b.id },
          { topic_id: shared, user_id: a.id },
          { topic_id: shared, user_id: b.id },
        ]),
      }),
      201,
      "Operator grants access",
    );
    const visible = await json(
      await b.request("/rest/v1/pilot_topics?select=id"),
      200,
      "B lists topics",
    );
    assert.deepEqual(
      new Set(visible.map((row: { id: string }) => row.id)),
      new Set([topicB, shared]),
    );

    const reqId = crypto.randomUUID();
    const post = (
      topicId: string,
      body: string,
      requestId = crypto.randomUUID(),
    ) => ({
      method: "POST",
      body: JSON.stringify({
        p_topic_id: topicId,
        p_request_id: requestId,
        p_kind: "Answer",
        p_body: body,
      }),
    });
    const statement =
      "Saat lebih banyak mobil berhenti di depan sekolah, antrean makin panjang.";
    const aPrivate = await json(
      await a.request(
        "/rest/v1/rpc/create_pilot_post",
        post(topicA, statement),
      ),
      200,
      "A posts",
    );
    const followUp =
      "Orang tua mungkin kesulitan mencari tempat menurunkan anak.";
    const followUpPost = await json(
      await a.request("/rest/v1/rpc/create_pilot_post", post(topicA, followUp)),
      200,
      "A adds a second synthetic source",
    );
    const bPrivate = await json(
      await b.request(
        "/rest/v1/rpc/create_pilot_post",
        post(topicB, "B synthetic post"),
      ),
      200,
      "B posts",
    );
    const [first, replay] = await Promise.all([
      a.request(
        "/rest/v1/rpc/create_pilot_post",
        post(shared, "Shared post", reqId),
      ),
      a.request(
        "/rest/v1/rpc/create_pilot_post",
        post(shared, "Shared post", reqId),
      ),
    ]);
    assert.equal(
      (await json(first, 200, "First submission")).id,
      (await json(replay, 200, "Retry")).id,
    );
    await expectStatus(
      await a.request(
        "/rest/v1/rpc/create_pilot_post",
        post(shared, "Different body", reqId),
      ),
      409,
      "Reject conflicting retry",
    );
    assert.equal(
      (await json(
        await b.request(`/rest/v1/pilot_posts?topic_id=eq.${shared}`),
        200,
        "B reads shared post",
      )).length,
      1,
    );
    assert.deepEqual(
      await json(
        await b.request(`/rest/v1/pilot_posts?topic_id=eq.${topicA}`),
        200,
        "B cannot read A's posts",
      ),
      [],
    );
    await expectStatus(
      await b.request(
        "/rest/v1/rpc/create_pilot_post",
        post(topicA, "Cross-topic post"),
      ),
      403,
      "B cannot write in A's topic",
    );
    await expectStatus(
      await b.request("/rest/v1/pilot_posts", {
        method: "POST",
        body: JSON.stringify({
          topic_id: shared,
          author_id: a.id,
          request_id: crypto.randomUUID(),
          kind: "Answer",
          body: "Forged author",
        }),
      }),
      403,
      "Client cannot spoof author",
    );

    const settings = {
      projectUrl: origin,
      publishableKey: publishable,
      secretKey: secret,
      hfReadToken: hfReadToken ?? "local-stub",
    };
    let calls = 0;
    const handler = hfReadToken
      ? createPilotDraftHandler(settings)
      : createPilotDraftHandler(settings, (_token, title, posts) => {
        calls++;
        assert.equal(title, "Kemacetan dekat sekolah");
        assert.deepEqual(posts, [
          { id: aPrivate.id, body: statement },
          { id: followUpPost.id, body: followUp },
        ]);
        return Promise.resolve(
          validateDraft(modelFixture, new Map([["p1", aPrivate.id]])),
        );
      });
    const aiRequestId = crypto.randomUUID();
    const draftRequest = (
      token?: string,
      sources: string[] = [aPrivate.id, followUpPost.id],
      id = aiRequestId,
    ) =>
      new Request(`${origin}/functions/v1/pilot-ai-draft`, {
        method: "POST",
        headers: token ? { Authorization: `Bearer ${token}` } : {},
        body: JSON.stringify({
          topic_id: topicA,
          request_id: id,
          source_post_ids: sources,
        }),
      });
    await expectStatus(
      await handler(draftRequest()),
      401,
      "Draft requires a session",
    );
    await expectStatus(
      await handler(draftRequest(b.token)),
      404,
      "B cannot draft for A's topic",
    );
    await expectStatus(
      await handler(draftRequest(a.token, [bPrivate.id])),
      422,
      "A cannot include B's private post",
    );
    await expectStatus(
      await a.request("/rest/v1/rpc/reserve_pilot_ai_draft", {
        method: "POST",
        body: JSON.stringify({
          p_topic_id: topicA,
          p_user_id: a.id,
          p_request_id: aiRequestId,
          p_source_ids: [aPrivate.id],
        }),
      }),
      403,
      "Reservation is service-only",
    );

    const results = await Promise.all([
      handler(draftRequest(a.token)),
      handler(draftRequest(a.token)),
    ]);
    const statuses = results.map(({ status }) => status);
    assert.equal(
      statuses.filter((status) => status === 201).length,
      1,
      `Expected one new draft, got ${statuses}`,
    );
    assert.ok(
      statuses.includes(200) || statuses.includes(202),
      `Expected an idempotent replay, got ${statuses}`,
    );
    const responses = await Promise.all(
      results.map((response) => response.json()),
    );
    assert.equal(responses[0].id, responses[1].id);
    if (!hfReadToken) assert.equal(calls, 1);
    await expectStatus(
      await handler(draftRequest(a.token, [aPrivate.id])),
      409,
      "A request ID cannot be reused for different sources",
    );
    await expectStatus(
      await handler(draftRequest(a.token, [aPrivate.id], crypto.randomUUID())),
      429,
      "New inference has a cooldown",
    );
    const [draft] = await json(
      await a.request(`/rest/v1/pilot_ai_drafts?id=eq.${responses[0].id}`),
      200,
      "A reads pending draft",
    );
    assert.equal(draft.status, "pending_review");
    assert.deepEqual(
      draft.source_post_ids,
      [aPrivate.id, followUpPost.id].sort(),
    );
    assert.ok(
      JSON.stringify(draft.result.draft).includes(aPrivate.id),
      "Provenance includes the original post ID",
    );
    assert.deepEqual(
      await json(
        await b.request(`/rest/v1/pilot_ai_drafts?id=eq.${draft.id}`),
        200,
        "B cannot read A's draft",
      ),
      [],
    );
    await expectStatus(
      await a.request(`/rest/v1/pilot_ai_drafts?id=eq.${draft.id}`, {
        method: "PATCH",
        body: JSON.stringify({ status: "failed" }),
      }),
      403,
      "Client cannot write AI draft status",
    );
  } finally {
    const cleanup = [
      await admin(`/rest/v1/pilot_topics?id=in.(${topicIds})`, {
        method: "DELETE",
      }),
    ];
    for (const id of users) {
      cleanup.push(
        await admin(`/auth/v1/admin/users/${id}`, { method: "DELETE" }),
      );
    }
    for (const result of cleanup) {
      if (!result.ok) {
        console.error(`Local fixture cleanup returned HTTP ${result.status}`);
      }
    }
  }
});

function client(key: string, token?: string) {
  return (path: string, init: RequestInit = {}) =>
    fetch(origin + path, {
      ...init,
      headers: {
        apikey: key,
        "Content-Type": "application/json",
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      signal: AbortSignal.timeout(10_000),
    });
}

async function expectStatus(
  response: Response,
  expected: number,
  step: string,
) {
  const actual = response.status;
  await response.body?.cancel();
  assert.equal(actual, expected, step);
}

async function json(response: Response, expected: number, step: string) {
  if (response.status !== expected) {
    await expectStatus(response, expected, step);
  }
  return response.json();
}
