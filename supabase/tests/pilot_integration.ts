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
    const { access_token, refresh_token } = await json(
      await guest("/auth/v1/token?grant_type=password", {
        method: "POST",
        body: JSON.stringify({ email, password }),
      }),
      200,
      "Password sign-in",
    );
    return {
      id,
      email,
      password,
      refreshToken: refresh_token,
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

    await expectStatus(
      await createPilotDraftHandler(null)(draftRequest(a.token)),
      503,
      "AI generation can be disabled while review remains available",
    );
    const topicInput = {
      p_request_id: crypto.randomUUID(),
      p_title: "How can neighbors share useful seeds?",
      p_context: "Synthetic notes about seed sharing.",
      p_visibility: "private",
    };
    await expectStatus(
      await submitTopic(guest, topicInput),
      401,
      "Guest cannot create topics",
    );
    await expectStatus(
      await submitTopic(a.request, topicInput),
      403,
      "Topic creation requires the current pilot notice",
    );
    await verifyPilotProfiles(a, b, guest);
    await verifyTopicCreation(a, b, admin, topicInput);
    await verifyGraphReview({
      a: a.request,
      b: b.request,
      guest,
      admin,
      stewardId: a.id,
      memberId: b.id,
      shared,
      otherTopic: topicA,
      otherDraft: draft.id,
      foreignSource: aPrivate.id,
      sharedSource: (await json(
        await a.request(`/rest/v1/pilot_posts?topic_id=eq.${shared}&select=id`),
        200,
        "Read shared source ID",
      ))[0].id,
    });
    const active = (player: ReturnType<typeof client>) =>
      player("/rest/v1/rpc/pilot_session_active", {
        method: "POST",
        body: "{}",
      });
    assert.equal(
      await json(await active(b.request), 200, "Password session"),
      true,
    );

    const signUp = await guest("/auth/v1/signup", {
      method: "POST",
      body: JSON.stringify({
        email: `closed-${crypto.randomUUID()}@example.com`,
        password: b.password,
      }),
    });
    assert.ok(!signUp.ok, "Public signup stays disabled");
    const signUpError = await signUp.json();
    assert.equal(signUpError.error_code ?? signUpError.code, "signup_disabled");

    const { email_otp } = await json(
      await admin("/auth/v1/admin/generate_link", {
        method: "POST",
        body: JSON.stringify({ type: "recovery", email: b.email }),
      }),
      200,
      "Generate a code without sending email",
    );
    assert.ok(
      typeof email_otp === "string" && /^\d{6}$/.test(email_otp),
      "Expected a six-digit recovery code",
    );
    const verifyBody = JSON.stringify({
      type: "recovery",
      email: b.email,
      token: email_otp,
    });
    const recovered = await json(
      await guest("/auth/v1/verify", {
        method: "POST",
        body: verifyBody,
      }),
      200,
      "Verify recovery code",
    );
    const recovery = client(publishable, recovered.access_token);
    assert.equal(
      await json(
        await active(recovery),
        200,
        "Recovery is not a pilot session",
      ),
      false,
    );
    assert.deepEqual(
      await json(
        await recovery("/rest/v1/pilot_topics?select=id"),
        200,
        "Recovery token sees no invitations",
      ),
      [],
    );
    assert.deepEqual(
      await json(
        await recovery("/rest/v1/pilot_profiles?select=display_name"),
        200,
        "Recovery token sees no profile",
      ),
      [],
    );
    const reuse = await guest("/auth/v1/verify", {
      method: "POST",
      body: verifyBody,
    });
    assert.ok(!reuse.ok, "Recovery code can only be verified once");
    await reuse.body?.cancel();

    const newPassword = `Aa!${crypto.randomUUID()}`;
    await expectStatus(
      await recovery("/auth/v1/user", {
        method: "PUT",
        body: JSON.stringify({ password: newPassword }),
      }),
      200,
      "Change the invited account password",
    );
    assert.equal(
      await json(
        await active(b.request),
        200,
        "Password change revokes the old session",
      ),
      false,
    );
    const login = (password: string) =>
      guest("/auth/v1/token?grant_type=password", {
        method: "POST",
        body: JSON.stringify({ email: b.email, password }),
      });
    await expectStatus(await login(b.password), 400, "Old password fails");
    const signedIn = await json(
      await login(newPassword),
      200,
      "New password works",
    );
    const newSession = client(publishable, signedIn.access_token);
    assert.equal(
      await json(await active(newSession), 200, "New session is active"),
      true,
    );
    await expectStatus(
      await newSession("/auth/v1/logout?scope=local", {
        method: "POST",
      }),
      204,
      "Revoke current session",
    );
    assert.equal(
      await json(await active(newSession), 200, "Revoked JWT denied"),
      false,
    );
    assert.deepEqual(
      await json(
        await newSession("/rest/v1/pilot_posts?select=id"),
        200,
        "Revoked JWT reads no rows",
      ),
      [],
    );
    await expectStatus(
      await newSession(
        "/rest/v1/rpc/create_pilot_post",
        post(topicB, "Revoked client cannot write"),
      ),
      403,
      "Revoked JWT cannot post",
    );
    assert.deepEqual(
      await json(
        await newSession("/rest/v1/pilot_profiles?select=display_name"),
        200,
        "Revoked session sees no profile",
      ),
      [],
    );
    await expectStatus(
      await submitTopic(newSession, topicInput),
      403,
      "Revoked JWT cannot create a topic",
    );
    for (const token of [b.refreshToken, signedIn.refresh_token]) {
      const refresh = await guest("/auth/v1/token?grant_type=refresh_token", {
        method: "POST",
        body: JSON.stringify({ refresh_token: token }),
      });
      assert.ok(!refresh.ok, "Revoked session cannot refresh");
      await refresh.body?.cancel();
    }
    assert.equal(
      await json(await active(a.request), 200, "Other account remains active"),
      true,
    );
  } finally {
    const cleanup = [
      await admin(`/rest/v1/pilot_topics?id=in.(${topicIds})`, {
        method: "DELETE",
      }),
    ];
    if (users.length) {
      cleanup.push(
        await admin(
          `/rest/v1/pilot_topics?created_by=in.(${users.join(",")})`,
          { method: "DELETE" },
        ),
      );
    }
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

function submitTopic(
  player: ReturnType<typeof client>,
  input: Record<string, unknown>,
) {
  return player("/rest/v1/rpc/create_pilot_topic", {
    method: "POST",
    body: JSON.stringify(input),
  });
}

async function verifyTopicCreation(
  a: { id: string; request: ReturnType<typeof client> },
  b: { id: string; request: ReturnType<typeof client> },
  admin: ReturnType<typeof client>,
  input: {
    p_request_id: string;
    p_title: string;
    p_context: string;
    p_visibility: string;
  },
) {
  const table = "/rest/v1/pilot_topics";
  const requestFilter = `creation_request_id=eq.${input.p_request_id}`;
  for (
    const override of [
      { p_title: "Too short" },
      { p_title: "x".repeat(121) },
      { p_title: "   \t\n" },
      { p_context: "x".repeat(2001) },
      { p_visibility: "public" },
      { p_request_id: null },
    ]
  ) {
    await expectStatus(
      await submitTopic(a.request, { ...input, ...override }),
      422,
      "Invalid or public topic creation denied",
    );
  }
  assert.deepEqual(
    await json(
      await a.request(`${table}?${requestFilter}`),
      200,
      "Invalid submissions left no topic",
    ),
    [],
  );

  const [saved, same] = await Promise.all([
    submitTopic(a.request, input).then((res) =>
      json(res, 200, "Create private topic")
    ),
    submitTopic(a.request, input).then((res) =>
      json(res, 200, "Retry create request")
    ),
  ]);
  assert.deepEqual(same, saved);
  assert.equal(saved.owner_id, a.id);
  assert.equal(saved.created_by, a.id);
  assert.equal(saved.visibility, "private");
  assert.equal(saved.context, input.p_context);
  assert.deepEqual(
    await json(
      await a.request(`${table}?${requestFilter}`),
      200,
      "Exactly one topic per request",
    ),
    [saved],
  );
  await expectStatus(
    await submitTopic(a.request, {
      ...input,
      p_context: "A different context.",
    }),
    409,
    "Same actor and key with changed data conflicts",
  );
  const memberFilter = `topic_id=eq.${saved.id}&user_id=eq.${a.id}`;
  const members = "/rest/v1/pilot_topic_members";
  assert.deepEqual(
    await json(
      await a.request(`${members}?${memberFilter}&select=user_id,role`),
      200,
      "Creator immediately has one steward membership",
    ),
    [{ user_id: a.id, role: "steward" }],
  );
  await expectStatus(
    await admin(`${members}?${memberFilter}`, { method: "DELETE" }),
    409,
    "An owned topic must keep its owner membership",
  );
  await expectStatus(
    await a.request(table, {
      method: "POST",
      body: JSON.stringify({ title: "Bypass the creation procedure" }),
    }),
    403,
    "Client cannot insert a topic directly",
  );

  assert.deepEqual(
    await json(
      await b.request(`${table}?id=eq.${saved.id}`),
      200,
      "Second account cannot see private topic metadata",
    ),
    [],
  );
  await expectStatus(
    await b.request("/rest/v1/rpc/create_pilot_post", {
      method: "POST",
      body: JSON.stringify({
        p_topic_id: saved.id,
        p_request_id: crypto.randomUUID(),
        p_kind: "Question",
        p_body: "Cannot post to an uninvited topic.",
      }),
    }),
    403,
    "Second account cannot post to the private topic",
  );
  const own = await json(
    await submitTopic(b.request, {
      ...input,
      p_context: null,
    }),
    200,
    "A different actor can use the same request ID",
  );
  assert.notEqual(own.id, saved.id);
  assert.equal(own.owner_id, b.id);
  assert.equal(own.context, "");
}

async function verifyPilotProfiles(
  a: { id: string; request: ReturnType<typeof client> },
  b: { id: string; request: ReturnType<typeof client> },
  guest: ReturnType<typeof client>,
) {
  const table = "/rest/v1/pilot_profiles";
  const params = {
    p_display_name: "Dara-Leaf",
    p_avatar: "leaf",
    p_language: "id",
    p_notice_version: "pilot-synthetic-v1",
  };
  const save = (
    player: typeof guest,
    overrides: Record<string, unknown> = {},
  ) =>
    player("/rest/v1/rpc/save_pilot_profile", {
      method: "POST",
      body: JSON.stringify({ ...params, ...overrides }),
    });

  await expectStatus(await guest(table), 401, "Guest cannot read profiles");
  await expectStatus(await save(guest), 401, "Guest cannot save a profile");
  assert.deepEqual(
    await json(await a.request(table), 200, "First visit has no profile"),
    [],
  );
  const [first, retry] = await Promise.all([
    save(a.request).then((res) => json(res, 200, "Save first profile")),
    save(a.request).then((res) => json(res, 200, "Retry the same profile")),
  ]);
  assert.deepEqual(retry, first);
  assert.equal(first.user_id, a.id);
  assert.equal(first.display_name, "Dara-Leaf");
  assert.ok(!("email" in first));

  for (
    const fields of [
      { p_display_name: "sample@example.com" },
      { p_display_name: "23456789" },
      { p_display_name: "K" },
      { p_display_name: "Dara<script>" },
      { p_avatar: "uploaded-image" },
      { p_language: "xx" },
    ]
  ) {
    await expectStatus(
      await save(a.request, fields),
      422,
      "Invalid profile fields denied",
    );
  }
  await expectStatus(
    await save(a.request, { p_notice_version: "old-draft" }),
    409,
    "Reject an obsolete notice version",
  );
  const updated = await json(
    await save(a.request, { p_display_name: "Hana Train", p_language: "en" }),
    200,
    "Update nickname and language",
  );
  assert.equal(updated.acknowledged_at, first.acknowledged_at);
  assert.equal(updated.display_name, "Hana Train");
  assert.equal(updated.language, "en");

  const bProfile = await json(
    await save(b.request, { p_display_name: "Jati Wave", p_avatar: "wave" }),
    200,
    "Second player saves their own profile",
  );
  assert.equal(bProfile.user_id, b.id);
  assert.deepEqual(
    await json(
      await b.request(`${table}?user_id=eq.${a.id}`),
      200,
      "Filter by another ID",
    ),
    [],
  );
  const own = await json(
    await b.request(table),
    200,
    "Account reads only its own profile",
  );
  assert.deepEqual(own, [bProfile]);
  await expectStatus(
    await a.request(`${table}?user_id=eq.${a.id}`, {
      method: "PATCH",
      body: JSON.stringify({ acknowledged_at: "2020-01-01T00:00:00Z" }),
    }),
    403,
    "The app cannot write acknowledgement timestamps",
  );
}

async function verifyGraphReview({
  a,
  b,
  guest,
  admin,
  stewardId,
  memberId,
  shared,
  otherTopic,
  otherDraft,
  foreignSource,
  sharedSource,
}: {
  a: ReturnType<typeof client>;
  b: ReturnType<typeof client>;
  guest: ReturnType<typeof client>;
  admin: ReturnType<typeof client>;
  stewardId: string;
  memberId: string;
  shared: string;
  otherTopic: string;
  otherDraft: string;
  foreignSource: string;
  sharedSource: string;
}) {
  const rpc = (body: object): RequestInit => ({
    method: "POST",
    body: JSON.stringify(body),
  });
  const setRole = async (userId: string, role: string) =>
    await expectStatus(
      await admin(
        `/rest/v1/pilot_topic_members?topic_id=eq.${shared}&user_id=eq.${userId}`,
        {
          ...rpc({ role }),
          method: "PATCH",
        },
      ),
      204,
      "Operator sets review authority",
    );
  await setRole(stewardId, "steward");

  function result(prefix: string) {
    const first = `${prefix} volume`;
    const second = `${prefix} wait`;
    return {
      ...modelFixture,
      draft: {
        factors: [
          {
            label: first,
            definition: "Vehicles per hour",
            source_post_ids: [sharedSource],
          },
          {
            label: second,
            definition: "Time spent in line",
            source_post_ids: [sharedSource],
          },
        ],
        links: [{
          source: first,
          target: second,
          polarity: "-",
          rationale: "Testable causal hypothesis",
          uncertainty: "Only observed at pickup time",
          source_post_ids: [sharedSource],
        }],
        questions: [],
      },
    };
  }
  const seed = async (
    draftResult: ReturnType<typeof result>,
    sourceIds = [sharedSource],
  ) => {
    const id = crypto.randomUUID();
    await expectStatus(
      await admin(
        "/rest/v1/pilot_ai_drafts",
        rpc({
          id,
          topic_id: shared,
          requested_by: stewardId,
          request_id: crypto.randomUUID(),
          status: "pending_review",
          source_post_ids: sourceIds,
          result: draftResult,
        }),
      ),
      201,
      "Seed a ready draft with no active inference",
    );
    return id;
  };
  const review = (
    player: ReturnType<typeof client>,
    draftId: string,
    base: number,
    decision = "accept",
    rationale = "Review based on the cited posts",
    requestId = crypto.randomUUID(),
    topic = shared,
  ) =>
    player(
      "/rest/v1/rpc/review_pilot_draft",
      rpc({
        p_topic_id: topic,
        p_draft_id: draftId,
        p_base_version: base,
        p_decision: decision,
        p_rationale: rationale,
        p_request_id: requestId,
      }),
    );
  const state = (
    player: ReturnType<typeof client>,
    topic: string,
    drafts: string[],
  ) =>
    player(
      "/rest/v1/rpc/read_pilot_graph_review",
      rpc({
        p_topic_id: topic,
        p_draft_ids: drafts,
      }),
    );

  const firstDraft = await seed(result("Traffic"));
  assert.equal(
    (await json(
      await b(`/rest/v1/pilot_ai_drafts?id=eq.${firstDraft}`),
      200,
      "Member reads original draft",
    )).at(0).source_post_ids[0],
    sharedSource,
  );
  await expectStatus(
    await review(b, firstDraft, 0),
    403,
    "Member cannot publish",
  );
  await expectStatus(
    await review(guest, firstDraft, 0),
    401,
    "Guest cannot publish",
  );
  await expectStatus(
    await review(
      b,
      otherDraft,
      0,
      "accept",
      "Private review",
      crypto.randomUUID(),
      otherTopic,
    ),
    403,
    "Nonmember cannot publish",
  );
  await expectStatus(
    await review(a, otherDraft, 0),
    422,
    "Draft ID must belong to topic",
  );
  await expectStatus(
    await review(a, firstDraft, 0, "accept", " \t\n "),
    422,
    "Rationale required",
  );
  const initial = await json(
    await state(b, shared, [firstDraft]),
    200,
    "Member sees empty map",
  );
  assert.equal(initial.role, "member");
  assert.equal(initial.graph, null);
  assert.deepEqual(initial.reviews, []);

  const requestId = crypto.randomUUID();
  const replicas = await Promise.all([
    review(a, firstDraft, 0, "accept", "First review", requestId),
    review(a, firstDraft, 0, "accept", "First review", requestId),
  ]);
  const [accepted, replayed] = await Promise.all(
    replicas.map((response) =>
      json(response, 200, "Idempotent first publication")
    ),
  );
  assert.equal(accepted.id, replayed.id);
  assert.equal(accepted.reviewer_id, stewardId);
  assert.equal(accepted.base_version, 0);
  await expectStatus(
    await review(a, firstDraft, 0, "reject", "First review", requestId),
    409,
    "Conflicting retry fails",
  );
  await expectStatus(
    await review(a, firstDraft, 1, "reject"),
    409,
    "One review per draft",
  );
  const published = await json(
    await state(b, shared, [firstDraft]),
    200,
    "B refreshes",
  );
  const v1 = published.graph;
  assert.equal(v1.version, 1);
  assert.equal(v1.parent_version, null);
  assert.equal(v1.review.id, accepted.id);
  assert.equal(v1.review.draft_id, firstDraft);
  assert.deepEqual(v1.links[0].source_post_ids, [sharedSource]);
  assert.equal(v1.links[0].polarity, "-");
  assert.equal(v1.links[0].source_id, v1.factors[0].id);
  assert.equal(v1.links[0].target_id, v1.factors[1].id);
  assert.equal(v1.factors[0].draft_id, firstDraft);
  assert.equal(v1.links[0].draft_id, firstDraft);

  const rejected = await seed(result("Unreliable"));
  const revise = await seed(result("Alternative"));
  await json(
    await review(a, rejected, 1, "reject", "Source too vague"),
    200,
    "Reject draft",
  );
  await json(
    await review(a, revise, 1, "request_revision", "Clarify scope"),
    200,
    "Request revision",
  );
  const decisions = await json(
    await state(b, shared, [rejected, revise]),
    200,
    "Read decisions",
  );
  assert.deepEqual(decisions.graph, v1);
  assert.ok(
    decisions.reviews.some((r: { rationale: string }) =>
      r.rationale === "Source too vague"
    ),
  );
  assert.ok(
    decisions.reviews.some((r: { decision: string }) =>
      r.decision === "request_revision"
    ),
  );

  const badSign = result("Sign");
  badSign.draft.links[0].polarity = "positive";
  const badEndpoint = result("Endpoint");
  badEndpoint.draft.links[0].target = v1.factors[1].id;
  const badSource = result("Source");
  badSource.draft.links[0].source_post_ids = [foreignSource];
  const selfLink = result("Self");
  selfLink.draft.links[0].target = selfLink.draft.links[0].source;
  const duplicate = result("Duplicate");
  duplicate.draft.factors[1].label = "Duplicate  volume";
  const empty = result("Empty");
  empty.draft.factors = [];
  empty.draft.links = [];
  const invalid = await Promise.all([
    seed(badSign),
    seed(badEndpoint),
    seed(badSource),
    seed(selfLink),
    seed(duplicate),
    seed(empty),
    seed(result("Traffic")),
    seed(result("Foreign"), [foreignSource]),
  ]);
  for (const id of invalid) {
    await expectStatus(
      await review(a, id, 1),
      422,
      "Invalid proposal rolls back",
    );
  }
  const afterInvalid = await json(
    await state(b, shared, invalid),
    200,
    "Read after invalid attempts",
  );
  assert.deepEqual(afterInvalid.reviews, []);
  assert.deepEqual(afterInvalid.graph, v1);

  await setRole(memberId, "steward");
  const [left, right] = await Promise.all([
    seed(result("Weather")),
    seed(result("Schedule")),
  ]);
  const race = await Promise.all([review(a, left, 1), review(b, right, 1)]);
  assert.deepEqual(race.map((response) => response.status).sort(), [200, 409]);
  const conflict = await race.find((response) => response.status === 409)!
    .json();
  assert.equal(conflict.message, "stale_graph_version");
  await race.find((response) => response.status === 200)!.body?.cancel();
  await setRole(memberId, "member");
  await expectStatus(
    await review(b, race[0].ok ? right : left, 2),
    403,
    "Revoked steward cannot publish",
  );
  const latest = await json(
    await state(b, shared, [left, right]),
    200,
    "Read committed second version",
  );
  assert.equal(latest.reviews.length, 1);
  assert.equal(latest.graph.version, 2);
  assert.equal(latest.graph.parent_version, 1);
  assert.deepEqual(latest.graph.factors.slice(0, 2), v1.factors);
  assert.deepEqual(latest.graph.links.slice(0, 1), v1.links);
  assert.equal(latest.graph.factors.length, 4);
  const [history] = await json(
    await b(
      `/rest/v1/pilot_graph_versions?select=version,factors,links,review:pilot_draft_reviews!inner(*)&topic_id=eq.${shared}&version=eq.1`,
    ),
    200,
    "Read original version with review metadata",
  );
  assert.deepEqual(history.review, v1.review);
  assert.deepEqual(history.factors, v1.factors);
  assert.deepEqual(history.links, v1.links);
  assert.equal(
    (await json(
      await review(a, firstDraft, 0, "accept", "First review", requestId),
      200,
      "Replay remains valid after the map advances",
    )).id,
    accepted.id,
  );

  await verifyHumanRevisions({
    a,
    b,
    guest,
    shared,
    otherTopic,
    sharedSource,
    foreignSource,
    setRole: (role) => setRole(memberId, role),
    seedRaceDraft: () => seed(result("Bus frequency")),
    reviewRaceDraft: (id, base) => review(a, id, base),
  });

  const readOnlyTables = [
    "pilot_draft_reviews",
    "pilot_graph_versions",
    "pilot_graph_revisions",
    "pilot_revision_reviews",
  ];
  for (const table of readOnlyTables) {
    const url = `/rest/v1/${table}`;
    await expectStatus(
      await guest(url),
      401,
      "Guest cannot read review or graph",
    );
    assert.deepEqual(
      await json(
        await b(`${url}?topic_id=eq.${otherTopic}`),
        200,
        "Nonmember reads no rows",
      ),
      [],
    );
    await expectStatus(
      await a(url, rpc({ topic_id: shared })),
      403,
      "Even a steward cannot insert directly",
    );
    await expectStatus(
      await a(`${url}?topic_id=eq.${shared}`, {
        ...rpc({ topic_id: shared }),
        method: "PATCH",
      }),
      403,
      "Even a steward cannot update directly",
    );
    await expectStatus(
      await a(`${url}?topic_id=eq.${shared}`, {
        method: "DELETE",
      }),
      403,
      "Even a steward cannot delete directly",
    );
  }
  await expectStatus(
    await b(`/rest/v1/pilot_topic_members?topic_id=eq.${shared}`, {
      ...rpc({ role: "steward" }),
      method: "PATCH",
    }),
    403,
    "Member cannot grant themselves steward access",
  );
  await expectStatus(
    await admin(`/rest/v1/pilot_ai_drafts?id=eq.${firstDraft}`, {
      ...rpc({ result: result("Edited") }),
      method: "PATCH",
    }),
    400,
    "Finalized AI draft remains immutable",
  );
  await expectStatus(
    await admin(
      `/rest/v1/pilot_topic_members?topic_id=eq.${shared}&user_id=eq.${memberId}`,
      {
        method: "DELETE",
      },
    ),
    204,
    "Operator withdraws B's topic access without changing history",
  );
  assert.equal(
    await json(
      await state(b, shared, [firstDraft]),
      200,
      "Revoked member reads no state",
    ),
    null,
  );
  for (const table of readOnlyTables) {
    assert.deepEqual(
      await json(
        await b(`/rest/v1/${table}?topic_id=eq.${shared}`),
        200,
        "Revoked member cannot read existing shared reviews or versions",
      ),
      [],
    );
  }
}

async function verifyHumanRevisions({
  a,
  b,
  guest,
  shared,
  otherTopic,
  sharedSource,
  foreignSource,
  setRole,
  seedRaceDraft,
  reviewRaceDraft,
}: {
  a: ReturnType<typeof client>;
  b: ReturnType<typeof client>;
  guest: ReturnType<typeof client>;
  shared: string;
  otherTopic: string;
  sharedSource: string;
  foreignSource: string;
  setRole: (role: "steward" | "member") => Promise<void>;
  seedRaceDraft: () => Promise<string>;
  reviewRaceDraft: (id: string, base: number) => Promise<Response>;
}) {
  const call = (
    player: typeof a,
    name: string,
    args: Record<string, unknown>,
  ) =>
    player(`/rest/v1/rpc/${name}`, {
      method: "POST",
      body: JSON.stringify({ p_topic_id: shared, ...args }),
    });
  const version = (number: number, player = b, topic = shared) =>
    call(player, "read_pilot_graph_version", {
      p_version: number,
      p_topic_id: topic,
    });
  const v1 = await json(await version(1), 200, "Read legacy AI origin (RV13)");
  assert.equal(v1.origin, "ai");
  const v2 = await json(await version(2), 200, "Read base for human edit");
  const edit = [
    { op: "update_factor", id: v2.factors[0].id, label: "Motorized traffic" },
    { op: "update_link", id: v2.links[0].id, polarity: "+" },
  ];
  const submit = (
    operations: unknown,
    overrides: Record<string, unknown> = {},
    player = b,
  ) =>
    call(player, "create_pilot_revision", {
      p_request_id: crypto.randomUUID(),
      p_base_version: 2,
      p_kind: "edit",
      p_operations: operations,
      p_target_version: null,
      p_rationale: "Separate school traffic from through traffic",
      p_source_post_ids: [sharedSource],
      ...overrides,
    });
  const review = (
    proposal: { id: string; base_version: number },
    overrides: Record<string, unknown> = {},
    player = a,
  ) =>
    call(player, "review_pilot_revision", {
      p_request_id: crypto.randomUUID(),
      p_proposal_id: proposal.id,
      p_base_version: proposal.base_version,
      p_decision: "accept",
      p_rationale: "Review supported by sources",
      ...overrides,
    });

  for (
    const [ops, reason] of [
      [
        [{ op: "remove_factor", id: v2.factors[0].id }],
        "incident_links_require_removal",
      ],
      [
        [{ op: "remove_link", id: crypto.randomUUID() }],
        "unknown_revision_target",
      ],
      [
        [{ ...edit[0], label: v2.factors[1].label.toUpperCase() }],
        "factor_label_conflict",
      ],
      [[{ ...edit[0], label: v2.factors[0].label }], "empty_revision"],
      [[{ ...edit[0], evidence: true }], "invalid_revision_operation"],
      [[{ op: "replace_graph", id: edit[0].id }], "invalid_revision_operation"],
      [[{ ...edit[0], label: null }], "invalid_revision_field"],
      [
        [{ op: "update_link", id: edit[1].id, polarity: "-" }, edit[1]],
        "invalid_revision_operation",
      ],
      [[], "invalid_revision_size"],
    ] as const
  ) {
    assert.equal(
      (await json(await submit(ops), 422, "Reject invalid edit (RV02–RV05)"))
        .message,
      reason,
    );
  }
  for (const sources of [[foreignSource], [sharedSource, sharedSource], []]) {
    await expectStatus(
      await submit(edit, { p_source_post_ids: sources }),
      422,
      "Invalid selected sources (RV02)",
    );
  }
  await expectStatus(
    await submit(edit, { p_topic_id: otherTopic }),
    403,
    "Foreign topic submission (RV02)",
  );
  assert.deepEqual(
    await json(
      await call(b, "read_pilot_revisions", {}),
      200,
      "Failed submissions left no proposals",
    ),
    [],
  );

  const requestId = crypto.randomUUID();
  const saved = await json(
    await submit(edit, { p_request_id: requestId }),
    200,
    "Save a pending proposal (RV01)",
  );
  assert.equal(
    await json(await version(3), 200, "Pending proposal does not publish"),
    null,
  );
  assert.equal(
    (await json(
      await submit(edit, { p_request_id: requestId }),
      200,
      "Replay submission (RV08)",
    )).id,
    saved.id,
  );
  await expectStatus(
    await submit(edit, {
      p_request_id: requestId,
      p_rationale: "Different payload",
    }),
    409,
    "Conflicting submission replay (RV08)",
  );
  await expectStatus(
    await review(saved, {}, b),
    403,
    "Ordinary member cannot review (RV06)",
  );
  await expectStatus(
    await review(saved, {}, guest),
    401,
    "Anonymous request cannot review (RV06)",
  );

  for (const decision of ["reject", "request_revision"]) {
    const proposal = await json(
      await submit(edit),
      200,
      "Save another proposal",
    );
    const reviewed = await json(
      await review(proposal, { p_decision: decision }),
      200,
      "Non-publishing decision (RV09)",
    );
    assert.equal(reviewed.decision, decision);
    assert.equal(reviewed.published_version, null);
    assert.equal(reviewed.rationale, "Review supported by sources");
  }
  const removal = await json(
    await submit([
      { op: "remove_factor", id: edit[0].id },
      { op: "remove_link", id: edit[1].id },
    ]),
    200,
    "Explicit incident-link removal is valid (RV03)",
  );
  assert.ok(removal.id);

  await setRole("steward");
  const competingDraft = await seedRaceDraft();
  const raceReviewId = crypto.randomUUID();
  const [aiRace, humanRace] = await Promise.all([
    reviewRaceDraft(competingDraft, 2),
    review(saved, { p_request_id: raceReviewId }, b),
  ]);
  assert.deepEqual([aiRace.status, humanRace.status].sort(), [200, 409]);
  const raceFailure = aiRace.ok ? humanRace : aiRace;
  assert.equal(
    (await json(raceFailure, 409, "Only one next version (RV07)")).message,
    "stale_graph_version",
  );
  const reviewId = aiRace.ok ? crypto.randomUUID() : raceReviewId;
  let humanProposal = saved;
  let humanReview;
  if (aiRace.ok) {
    await aiRace.body?.cancel();
    humanProposal = await json(
      await submit(edit, { p_base_version: 3 }),
      200,
      "Submit again against refreshed base",
    );
    humanReview = await json(
      await review(humanProposal, { p_request_id: reviewId }, b),
      200,
      "Publish edited map",
    );
  } else {
    humanReview = await json(humanRace, 200, "Publish edited map");
  }
  const published = await json(
    await version(humanReview.published_version),
    200,
    "Read human origin and lineage (RV04, RV13)",
  );
  assert.equal(published.origin, "human");
  assert.equal(published.revision.id, humanProposal.id);
  assert.equal(published.revision.author_id, humanProposal.author_id);
  assert.deepEqual(published.revision.source_post_ids, [sharedSource]);
  assert.equal(published.factors[0].id, edit[0].id);
  assert.equal(published.factors[0].label, edit[0].label);
  assert.deepEqual(
    published.factors[0].source_post_ids,
    v2.factors[0].source_post_ids,
  );
  assert.equal(published.links[0].id, edit[1].id);
  assert.equal(published.links[0].polarity, edit[1].polarity);
  const original = await json(
    await version(2),
    200,
    "Prior version remains unchanged (RV04)",
  );
  assert.deepEqual(original, v2);
  assert.equal(
    (await json(
      await review(humanProposal, { p_request_id: reviewId }, b),
      200,
      "Review exact replay (RV08)",
    )).id,
    humanReview.id,
  );
  await expectStatus(
    await review(humanProposal, {
      p_request_id: reviewId,
      p_rationale: "Changed",
    }, b),
    409,
    "Review payload conflict",
  );
  await setRole("member");
  await expectStatus(
    await review(humanProposal, { p_request_id: reviewId }, b),
    403,
    "Revoked steward cannot replay (RV06)",
  );
  assert.equal(
    await json(
      await version(published.version, b, otherTopic),
      200,
      "No foreign topic history (RV12)",
    ),
    null,
  );

  const reverse = (base: number, target: number) =>
    submit(null, {
      p_base_version: base,
      p_kind: "reverse",
      p_target_version: target,
    });
  await expectStatus(
    await reverse(published.version, published.version),
    422,
    "Unknown or future target (RV11)",
  );
  const restore = await json(
    await reverse(published.version, 1),
    200,
    "Propose restoring first snapshot",
  );
  const restoredReview = await json(
    await review(restore),
    200,
    "Review and restore (RV10)",
  );
  const restored = await json(
    await version(restoredReview.published_version),
    200,
    "Read restored version and origin",
  );
  assert.equal(restored.version, published.version + 1);
  assert.equal(restored.parent_version, published.version);
  assert.equal(restored.revision.target_version, 1);
  assert.deepEqual(restored.factors, v1.factors);
  assert.deepEqual(restored.links, v1.links);
  await expectStatus(
    await reverse(restored.version, 1),
    422,
    "Identical reversal rejected (RV11)",
  );
  assert.deepEqual(
    (await json(
      await call(b, "read_pilot_graph_review", { p_draft_ids: [] }),
      200,
      "Current map includes human publications",
    )).graph,
    restored,
  );
  const proposals = await json(
    await call(b, "read_pilot_revisions", {}),
    200,
    "Read review history",
  );
  assert.equal(proposals[0].id, restore.id);
  assert.deepEqual(
    await json(
      await call(b, "read_pilot_revisions", { p_before: restore.id }),
      200,
      "Page after a stable cursor",
    ),
    proposals.slice(1),
  );
}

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
