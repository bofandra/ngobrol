# Architecture

## Stack decision
Flutter mobile/web with Supabase Auth, PostgreSQL, Realtime and Edge Functions. The invite-only schema and draft function are deployed to the Ngobrol Supabase project. The function calls a private Hugging Face Space and passed a hosted smoke test using synthetic data. Flutter pilot access is available as an opt-in build mode. Production AI capacity is still open.

## Current web playtest

`GameSession` owns the in-memory topics, contribution history, relationship votes, and pending proposals. Discover, the topic room, the forms, and the map read from that session. The map painter renders the seeded graph, and standard Flutter buttons provide a keyboard-accessible relationship list.

`DiscussionBackend` is the optional shared-post interface. `DemoBackend` signs in anonymously and reads or inserts posts on the three seeded topics. Acknowledged rows appear immediately and refreshes reconcile by row ID. The newest refresh for a topic wins. Failed writes stay local for the session, with no automatic write retry. The schema has no client-supplied idempotency key, so a lost response after a server commit can surface both the shared post and the local copy. See [demo scope](demo-scope.md) for the sandbox boundary.

The web release bundles its app assets and Flutter CanvasKit resources. Branch CI verifies dependency resolution, analysis, tests, and a release build, then uploads the static files for review.

## Target boundaries
Flutter feature modules (discover, topic, talk, map, proposals/review, evidence, rewards, profile/moderation) → repository interfaces (local demo / Supabase) → Supabase Auth + PostgreSQL/RLS. Realtime authorized event stream; Edge Functions for orchestration, rate limits, AI provider calls and queue. Database transactions/RPC for authoritative version and XP operations. Treat model output and player posts as untrusted. Avoid exposing privileged functions or keys.

The first [pilot slice](../supabase/README.md) uses operator-managed memberships. It exposes topic-scoped reads, idempotent post creation and service-only draft reservation. The Flutter pilot uses the caller's Auth session, fetches invited topics under RLS, and loads draft citations from their topic. Web and Android use the same repository. The offline playtest uses its in-memory session and optional demo repository.

The local graph review migration adds a steward role to topic memberships, a separate review record, and immutable JSON snapshots. A snapshot carries its parent version and review. Each factor and signed link carries a stable ID, its originating draft ID, and the source post IDs. The draft retains the original model metadata and selected posts. The latest committed version is the current graph. The room reads the version and review decisions in one SQL statement under RLS.

The authenticated review RPC calls a transaction in the private schema. It checks steward membership, serializes reviews on the topic row, and verifies the expected base version. Matching request replays return the original review. A publish validates the stored draft and its same-topic sources before writing the review and snapshot in one transaction. Flutter renders the draft and accepted map in separate room areas and can load historical versions. See the [pilot API and grants](../supabase/README.md#review-a-draft-and-publish-a-map).

## Proposed persistent model
| Entity | Key fields / constraints |
|---|---|
| profiles | auth user id, display name, preferences; privacy |
| topics | id, owner, question, boundary, visibility, status, current graph version |
| memberships | topic/user unique; steward/contributor/viewer; authorized changes |
| posts | topic, author, type, parent, body, status, timestamps |
| evidence | citation, URL, note, relevance, limits, source and access |
| factors | stable IDs; immutable revision with label/definition/context/unit/status |
| links | stable IDs; revisions with from/to, sign, delay, rationale/context/status |
| proposals | topic/base version, operations, source IDs, uncertainty, origin, status |
| reviews | proposal/reviewer, decision and reason |
| votes | unique actor/target/revision, up/down/withdraw; agreement only |
| graph_versions | topic/version unique, parent, applied proposal, checksum |
| ai_jobs | idempotency input hash, state, model/prompt version, output/errors |
| xp_events | unique award key, delta, rule version, review, compensating reversal |
| follows/notifications/reports | actor, topic/target, read status, decision/audit |

All references must enforce same topic and visibility; private topics membership checks for reads, writes, search and Realtime. Use RLS and explicit grants for exposed tables; ownership predicates and WITH CHECK on updates. Do not trust user-editable JWT metadata for authorization. Use security invoker by default; privileged functions tightly scoped. Clients never write XP or canonical map versions directly. Keep service credentials server-side. Minimize personal data and configure Auth abuse protection before public access.

## AI pipeline
New post → authorized context selection and job queue → model structured JSON proposal → deterministic schema/domain validation → draft overlay + sources → human review → atomic version publish → events/notifications/XP.

The [development Space](../ai/space/README.md) implements generation and source-ID validation. The Edge Function authorizes context under the caller's RLS, revalidates the result, and persists a draft for review. This first implementation runs the inference in the request and gates duplicate generation and retries in PostgreSQL. Free ZeroGPU has shared capacity and daily quotas. Verify latency, quality, fallback and capacity before using it with players.

Draft operation fields: operation, target ID or new factor definition, endpoints, polarity (+/-), optional delay, rationale, context, source post IDs, uncertainty, duplicate candidates. Reject dangling edges, cross-topic IDs, invented source IDs, malformed operations and self-links by default; identify cycles algorithmically. Do not infer causation from correlation alone. Model cannot execute tools or mutate DB based on post text. Token budget, retries and idempotency; manual proposal when unavailable. Separate quoted sources, observations, interpretations, assumptions and causal hypotheses. Show dissent and evidence quality.

## Concurrency/API contracts
Create topic, list/search, create/list posts, propose, vote/withdraw, review, apply against base version, list revisions/evidence/XP, report. Use cursor pagination, idempotency keys for writes, auth check every resource, 409 stale version, 422 invalid change, 403 unauthorized, 429 rate limit. Nonconflicting rebase may be offered, never silent overwrite. RLS verified for two independent users. No production implementation of these target contracts yet.

## Testing
Unit: polarity, cycles, duplicate detection, voting, XP rules, version conflict. Widget: topic create, composer, map/list, votes, pending proposal, profile. Integration: two-user Auth, RLS, Realtime, AI proposal provenance, stale publish, rollback, XP retries, moderation. CI Flutter analyze/test/build; secrets only in environment. Deployment approval separate.
