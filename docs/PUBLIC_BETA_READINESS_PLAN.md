# Ngobrol — Public Beta Readiness Plan

| Field | Value |
| --- | --- |
| Document ID | NGB-PLAN-PBR-001 |
| Version | 1.4 (local NGB-022 checkpoint, release gates proposed) |
| Baseline | 2026-12-02, main at `65d5f46c3713f40e1084128a1efa247ce62b2074` |
| Current stage | Playable offline demo + invite-only multiplayer alpha |
| Target | Safe, self-service, durable public beta on Web and Android |
| Status | Proposed for owner review; no deployment approval implied |

## 1. Executive summary

Ngobrol is a cooperative multiplayer game that teaches Systems Thinking through conversation. The current code proves a substantial vertical slice, but the offline game and online pilot are separate experiences. The public product must join the strengths of both: approachable Discover/Talk/Map gameplay, real player collaboration, persistent contributions and progression, AI-assisted causal hypotheses, and human governance.

**Release decision: NO-GO for unrestricted public multiplayer at the baseline.** Continue synthetic-data testing and approved restricted pilots. The offline distribution candidate is not the public multiplayer product. Do not enable public registration or collect real public discussion data before the applicable safety, access, retention and operational gates have passed.

This plan operationalizes [PRD](PRD.md), [ROADMAP](ROADMAP.md), [ARCHITECTURE](ARCHITECTURE.md), [GAME_DESIGN](GAME_DESIGN.md) and [AGENTS](../AGENTS.md). It does not change their approved decisions. Priorities here are **B0** (public beta blocker), **B1** (important beta improvement), and **B2** (post-beta); these are intentionally distinct from the original PRD P0/P1/P2 milestones.

### 1.1 Definition of public beta

A new eligible player can independently register, understand the rules, discover or create a topic, invite or join other people, discuss, inspect and improve an AI-assisted Living Map, earn durable XP for meaningful work, report abuse, manage privacy and return later on a supported device. An operator can safely moderate, observe, recover and suspend the service. No core path depends on manual database provisioning.

General availability (GA) is a later decision after beta evidence. Public beta does not mean all topics are public, all AI output is correct, or the service is ready for all ages or unlimited scale.

### 1.2 Implementation checkpoint (2026-12-02)

Work started from merged plan commit `7c35534` on `codex/public-beta-readiness`. The [handover](HANDOVER.md#public-beta-s0-and-s1) records test results and the [release evidence sheet](PUBLIC_BETA_RELEASE_EVIDENCE.md) records environment controls, threats and sign-off evidence.

| Work | Status | Evidence or open condition |
| --- | --- | --- |
| NGB-001–002 | Baseline verified locally | Exact SHA, modes, migrations, available Android artifact and hosted API probes recorded in the handover. Hosted migration registry access remains unverified. |
| NGB-003 | Workflow added | Local policy, authenticated integration and upgrade checks pass. A GitHub-hosted run and branch protection remain open. |
| NGB-004–005 | Release controls and threat model proposed | Review environment and release permissions with the owner. Use the evidence record for each candidate. |
| NGB-010–014 | Implemented for the local invite-only pilot | Player proposals, steward review, restoration, and history. Tests cover authorization, stale versions and a concurrent AI/human publication. Hosted rollout needs a separate decision. |
| NGB-020 | Implemented locally | Shared Discover and Profile navigation, Talk and Living Map tabs, mode labels, and a topic and contribution contract. Pilot Profile manages sign-out. See the [S2 handover](HANDOVER.md#public-beta-s2-shared-app-shell). |
| NGB-021 | Implemented for the local invite-only pilot | Verified email and live session checks, revoked access denial, and email-code recovery. Recovery stays gated until the server configuration and template are applied. See the [session handover](HANDOVER.md#public-beta-s2-session-and-recovery). |
| NGB-022 | Implemented for the local invite-only pilot | Private nickname and preset avatar, English and Indonesian onboarding, and versioned acknowledgement of the draft pilot notice. Hosted activation and final terms still require owner approval. See the [onboarding handover](HANDOVER.md#public-beta-s2-profile-and-onboarding). |
| G1–G9 | Open | S1 supplies local graph evidence for G3. Identity, durable multiplayer, rewards, safety/privacy, operations and distribution gates still require evidence. |

The next S2 work package is NGB-023, topic creation and initial membership. Follow the safety and retention design in S5 before opening registration or collecting real player discussions.

## 2. Evidence and baseline gaps

This section records the original plan baseline. Its historical test and deployment statements come from [HANDOVER](HANDOVER.md). The implementation checkpoint above records subsequent verification.

| Area | Implemented evidence | Gap / implication |
| --- | --- | --- |
| Offline experience | [game.dart](../lib/game.dart), [main.dart](../lib/main.dart), [living_map.dart](../lib/living_map.dart): Discover, create, posts, mock facilitator, vote, pending proposal, provisional XP | In-memory only; not authoritative or recoverable |
| Multiplayer | [pilot_app.dart](../lib/pilot_app.dart), [pilot_backend.dart](../lib/pilot_backend.dart): invited login, member topics, durable posts, drafts, review and history | Operator creates users/topics/memberships; separate UI; manual refresh; recent 100 posts / 20 drafts, no normal history pagination |
| Data and authorization | [migrations](../supabase/migrations): topic membership RLS, post idempotency, role checks, immutable review/version, atomic publication | Public self-service, abuse/retention/deletion and complete authorization matrix missing; post insert grant must be reconciled with future mandatory server controls |
| AI | [handler](../supabase/functions/pilot-ai-draft/handler.ts), [validator](../supabase/functions/pilot-ai-draft/space.ts): bearer validation, source IDs, output bounds, model metadata, per-membership 60 s cooldown | Selected discussion text sent to external inference; synchronous request, no durable worker/global quota; semantic quality and safety not proven; post and AI input limits differ |
| Graph revision | [pilot_revision.dart](../lib/pilot_revision.dart), [revision contract](NEXT_SLICE_GRAPH_REVISION.md) | Preview only; human proposal transaction, UI integration and reversal publication missing |
| CI | [flutter-web.yml](../.github/workflows/flutter-web.yml): pinned Flutter, analyze/test/web build/artifact on PR or manual dispatch | Backend/Android release verification not part of this workflow; no mandatory protected release gate |
| Distribution | Handover reports signed Android offline 0.1.0+3, emulator checks, privacy asset, 20 Flutter tests, hosted initial pilot/AI with synthetic data | Graph review hosted migration not verified; Play track install/public Web app not verified; no iOS host in baseline |
| Privacy & safety | [offline policy](../assets/privacy/ngobrol-offline.txt), [config](../supabase/config.jsonc) disables signup/anonymous login | Offline policy does not cover online data, external AI, reports or retention; moderation not built |

The last successful [PR workflow](https://github.com/bofandra/ngobrol/actions/runs/46765308747) ran on feature head `2506ea0`, before PR #1 was merged into main. This is not proof that the exact merge commit or a production configuration has been tested.

## 3. Scope and guardrails

### 3.1 Required for public beta (B0)

- Unified experience with self-service identity, profiles, topic discovery, creation, membership, invitation and privacy controls.
- Durable, paginated discussion, reply, evidence and accessible graph/list; human-reviewed AI and human graph revisions; safe realtime resync.
- Server-owned voting, XP and contribution history; review-based rewards, idempotency and reversal.
- Report, block, mute, moderator queue, enforcement and appeal; account/data deletion and retention; safe AI processing.
- Environment isolation, secure CI/CD, monitoring, quotas, recovery, accessibility, supported Web/Android distribution, support and release approval.

### 3.2 Important but deferrable (B1/B2)

B1: richer search/follow, in-app notifications beyond essential moderation and invitation notices, shareable progress card, deep links, better map navigation, richer onboarding, insights and learning metrics. A privacy-safe topic invitation is B0; promotional cards are not a launch blocker.

B2: iOS, public rankings, monetization, cross-topic map forks, quantitative simulation, extended worlds and missions, advanced facilitation. Do not promise these in the beta listing.

### 3.3 Non-negotiable constraints

- Keep Flutter + Supabase; preserve a credential-free offline tutorial/playtest and the existing visual direction.
- Conversation first; maps are evolving hypotheses, votes are agreement signals, AI never silently edits canonical maps or assigns truth.
- Keep synthetic data until relevant gates are satisfied. No hosted migrations, public deployment, signup activation or paid resources without separate owner approval.
- Never expose service-role keys, provider secrets, user email, private topic content or raw discussion text in logs, public URLs or share cards.
- Every public table has RLS; every privileged write checks actor and scope server-side. Client UI restrictions are not authorization.
- Prefer additive migrations, compatibility windows and small vertical slices; never erase existing immutable graph history to simplify refactoring.

## 4. Proposed target architecture

```mermaid
flowchart TD
    U[Flutter Web / Android] --> A[Auth and onboarding]
    U --> R[Unified domain repositories]
    R --> L[Offline tutorial adapter]
    R --> S[Supabase Data API and RPC]
    R --> T[Authorized Realtime + resync]
    S --> P[(PostgreSQL: RLS + canonical transactions)]
    S --> J[(AI jobs and quotas)]
    J --> W[Bounded AI worker]
    W --> H[Approved inference provider]
    W --> P
    M[Moderator / operator console] --> S
    P --> O[Audit, metrics, backup]
    W --> O
```

Reuse the existing pilot tables and migrations as the starting point. Names below describe logical responsibilities, not approved physical renames. Choose compatible additions before any consolidation; do not create a second canonical graph or XP source.

| Domain | Target records / invariants |
| --- | --- |
| Identity | Auth UID, public-safe profile, accepted policy version, status, preferences; email remains private |
| Topic | Owner, title/context, visibility, status; membership and roles, expiring/revocable invite |
| Discussion | Author, topic, parent post, request ID, timestamps, content state; cursor pagination; edits/deletion retain appropriate tombstones |
| Knowledge | Canonical factor/link IDs, polarity, evidence, uncertainty, provenance, graph version, origin and parent version |
| Governance | AI drafts, human proposals, immutable reviews, moderation actions, append-only audit; transactional publication |
| Engagement | Per-player vote, contribution event, XP ledger with unique award key and compensating entries |
| Safety | Report, mute/block, sanctions, appeal, deletion request, retention job and audit reference |
| AI | Job/request ID, source IDs, model/prompt version, state/attempt/lease, budget and outcome; no client write to accepted result |

### 4.1 Authorization contract (proposed)

| Actor | Topic access | Mutation |
| --- | --- | --- |
| Anonymous visitor | Offline tutorial and deliberately published landing metadata only | No online contribution |
| Verified player | Discover public-safe topic metadata; member-only content for private topics | Create/join eligible topics, contribute, report, vote |
| Topic member | Read permitted posts, sources, map and history | Submit post/evidence/revision; request AI within quota |
| Steward | Same topic scope | Review and publish eligible proposals; cannot override platform sanctions |
| Moderator | Explicit assigned moderation scope with audit | Hide/restrict content, suspend, handle reports and appeals |
| Service worker | Minimal job-scoped privileged access | Reserve/complete AI and retention jobs; no unrestricted client access |

For public topics, decide whether discussion is readable before joining; proposed beta default is authenticated read with explicit join for contribution. Private topics are excluded from public search, counts, URLs, notifications and realtime channels. Block/mute semantics must be tested on search, threads, mentions, source views, exports and notifications, not just the timeline. Moderation is separate from epistemic stewardship.

## 5. Delivery sequence and dependencies

No committed calendar date, staffing level, cost or traffic forecast exists. The following are ordered slices, not a promise of elapsed time. Each slice may span multiple PRs and includes tests and handover updates.

| Slice | Outcome | Depends on | Priority |
| --- | --- | --- | --- |
| S0 | Reproducible baseline and release controls | — | B0 |
| S1 | Human graph revision and reversal | S0 | B0 |
| S2 | Unified shell, identity and topic lifecycle | S0; integrate S1 | B0 |
| S3 | Durable collaborative gameplay and evidence | S1, S2 | B0 |
| S4 | Authoritative rewards and insights | S3 | B0 |
| S5 | Safety, privacy and moderation | Start S0; integrate S2–S4 | B0 |
| S6 | Reliable AI and production engineering | Start S0; integrate S1–S5 | B0 |
| S7 | Closed beta and release validation | S1–S6 gates | B0 |
| S8 | Controlled public beta | S7 and owner approval | B0 |
| S9 | Growth experiments and GA readiness | S8 evidence | B1/B2 |

```mermaid
flowchart LR
    S0 --> S1 --> S3 --> S4 --> S7 --> S8 --> S9
    S0 --> S2 --> S3
    S0 --> S5 --> S7
    S0 --> S6 --> S7
    S2 --> S5
    S3 --> S6
```

S5 and S6 must start early. Do not build open registration first and add moderation later. Public functionality can exist behind server-enforced feature flags during development; opening it is a separate release decision.

## 6. Implementation backlog

Each stable backlog ID maps to PRD requirements and can become a GitHub issue. Acceptance criteria are minimum demonstrable outcomes. State is OPEN unless stated otherwise. Design-review items are still proposals.

### S0 — Baseline and delivery controls

**Deliverable:** repeatable, auditable development and test environment.

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-001 | Inventory main, schema versions, runtime modes, hosted drift and supported devices | Record exact SHA, migration list, existing artifacts, actual versus documented deployments; no secrets in evidence |
| NGB-002 | Reproduce locked Flutter baseline | Dependency resolution, analyze, all current tests, offline/pilot web builds pass; run offline walkthrough; record actual counts and diagnostics |
| NGB-003 | Create backend integration CI job | Disposable local Supabase, migrations from empty DB and existing fixture, policy SQL, distinct authenticated users, Deno tests; failing test prevents release |
| NGB-004 | Define environments and release controls | Local/staging/production separate credentials and data; protected main, reviewed PRs, required checks and immutable artifact metadata proposed for owner approval |
| NGB-005 | Establish release evidence template and baseline threat model | Document assets, trust boundaries, misuse cases, test IDs, risk owners and rollback; no live changes needed |

Gate: reproducible local baseline and CI design verified; current failing checks are investigated, not waived.

### S1 — Explicit graph revision and reversal (FR09, FR12, FR13, FR17, FR18)

**Deliverable:** complete the existing next slice before expanding graph features. Follow [NEXT_SLICE_GRAPH_REVISION](NEXT_SLICE_GRAPH_REVISION.md), including RV01–RV14.

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-010 | Forward migration for human proposals and origin-aware history | AI and human origins distinguished; old AI history remains readable; RLS and immutable records |
| NGB-011 | Submit/review RPCs and shared canonical transaction | Same topic lock for AI and human writes; actor rechecked under lock; exact replay returns saved result; stale/conflict rejected |
| NGB-012 | Human revision operations | Edit factor/link, explicit removal and restore prior snapshot as a new version; stable IDs, rationale, source provenance and no silent rebase |
| NGB-013 | Flutter diff, review, retry and history integration | Member submits; steward sees before/after and source; rejection leaves map unchanged; stale base prompts refresh and new proposal |
| NGB-014 | Concurrency and security proof | All RV01–RV14 pass, including concurrent AI/human publish, non-steward review denial and cross-topic source rejection |

Gate: two authenticated local identities complete revision and reversal on real Data API; offline regressions pass. Hosted migration requires approval and separate verification.

### S2 — Unified app, identity and communities (FR01–FR03, FR08–FR10, FR19)

**Deliverable:** one coherent mobile-first experience, with the offline tutorial retained as an explicitly local adapter.

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-020 | Shared navigation, theme and domain contracts | Discover, Talk, Living Map, Profile reachable in consistent shell; visible offline/online state; no simulated results presented as multiplayer |
| NGB-021 | Session lifecycle and identity | Verified signup behind disabled server gate; login, recovery, verification, sign-out, expired session and revoked account handled; secure storage reviewed per platform |
| NGB-022 | Profile and onboarding | Safe display name, avatar rules, language, privacy/terms version, tutorial; no email disclosure; Indonesian and English text reviewed |
| NGB-023 | Topic creation and membership | Authenticated eligible user creates public/private topic, becomes owner/steward atomically; invalid metadata rejected; unique membership |
| NGB-024 | Discover and invite | Public-safe search, empty/loading/error states, join/leave; invite expiry, revocation, rate limit and duplicate use rules; no private metadata leakage |
| NGB-025 | Permission and lifecycle management | Topic owner/steward transfer and revocation, archiving/restriction; no orphaned active topic; no bypass by direct API |

Gate: staged user can complete onboarding, create and join a topic without operator SQL; negative cross-topic tests pass. Public signup remains disabled.

### S3 — Collaborative gameplay (FR03–FR06, FR10–FR15, FR18)

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-030 | Durable discussion repository | Posts persist across restart/device; author attribution, reply, pagination by stable cursor; exact retry and server input validation |
| NGB-031 | Realtime and reconnect | Two members see authorized changes without manual refresh; disconnect/reconnect resyncs from cursor; duplicates suppressed; revoked member cannot subscribe/read |
| NGB-032 | Pending/offline/error UX | Distinguish pending, sent, failed, removed and unavailable; never mark an unconfirmed write as durable; retries preserve request ID |
| NGB-033 | Server-owned votes | One actor/target/revision vote, replace/withdraw; counts correct under concurrency; votes not proof; no direct aggregate mutation |
| NGB-034 | Evidence and dissent | Link evidence with source, relevance, limitations and safe URL handling; dissent and uncertainty retained; unsafe links reportable; no blind server URL fetch |
| NGB-035 | Complete proposal actions | Add factors/links and explicitly change endpoints under canonical IDs; validate full graph and source IDs; versioned human review |
| NGB-036 | Map accessibility and insights | Readable signed diagram and list; definitions, provenance, loop detection, known/unknown, history comparison; no claim of CLD without directed cycle |
| NGB-037 | Essential notifications | In-app invitation, review and safety notices; read state; mute and access changes respected; no sensitive lock-screen payload by default |

Gate: two real staged users create a topic, discuss, add evidence, request a draft, review, vote and revise; a second device sees durable state. Private content never leaks to a third unauthorized account.

### S4 — Authoritative XP and progression (FR07, FR16, FR18)

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-040 | Reward policy and event taxonomy | Owner approves quality-based awards and caps; no rewards merely for comment volume, popularity, rejected drafts or self-dealing |
| NGB-041 | Append-only XP ledger | Unique actor/event/rule award key, server-only writes; event and award atomic or reliably reconciled; retries and concurrent requests cannot double award |
| NGB-042 | Compensation and anti-farming | Moderation/reversal creates auditable compensating events; caps, duplicate and suspicious behavior handling; no manual balance overwrite |
| NGB-043 | Profile and contribution history | Durable level/XP, earned versus pending, reasons, history and privacy controls; same result across devices |
| NGB-044 | Reconciliation tests | Ledger balance matches derived balance; replay, reversal, concurrency, revoked actor and migration tests pass |

Gate: a meaningful accepted action awards exactly once; reversing a qualifying event follows the approved compensation policy; offline XP cannot migrate as authoritative points.

### S5 — Trust, safety and privacy (FR09, FR17, FR19)

**Deliverable:** an operational safety system, not merely report buttons.

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-050 | Community rules and eligibility | Owner approves audience/age model, content policy, terms, escalation and appeal; default proposed adult-only beta until age-appropriate design is reviewed |
| NGB-051 | Report, mute and block | Report post/user/topic/evidence/AI content with reason; acknowledgement, idempotency, confidentiality, rate limit; blocking/muting honored across surfaces |
| NGB-052 | Moderator console and sanctions | Authorized queue, priority, inspect minimum necessary content, hide/restore/restrict/suspend, rationale and audit; unauthorized staff denied |
| NGB-053 | Abuse prevention | Server-side post/topic/invite/report quotas, spam/flood controls, CAPTCHA or equivalent on abuse-prone entry points; enforcement cannot be bypassed through direct table insert |
| NGB-054 | Appeal and support | Player receives understandable action notice and appeal/support route; operator resolves and audits; avoid exposing reporter identity |
| NGB-055 | Data inventory and online privacy | Document each personal field, purpose, access, processor, retention, region and deletion; notice explicitly covers selected text sent to external AI; owner reviews applicable laws/store rules |
| NGB-056 | Account deletion and retention | In-app and accessible external request path where required, re-authentication, session revocation, tracked deletion/anonymization, backup expiry and failure retry; test reviewed graph and reviewer references |
| NGB-057 | Safety test matrix | Cross-topic reads, privilege escalation, blocked content, deleted authors, reports, malicious links, spam, prompt injection and abuse scenarios pass |
| NGB-058 | Operational coverage | Named moderation/support owners, response windows, escalation runbook, incident drills, capacity and emergency disable switches |

Design note: current foreign keys and immutable reviewed snapshots can conflict with account/post deletion. Agree on lawful retention, anonymized actor identifiers, tombstones, source redaction and retention of graph structure before schema changes. Preserve necessary provenance without unnecessarily preserving personal content. Do not simply cascade away accepted graph history or promise erasure that backups cannot meet.

Gate: real user data is not collected until the relevant privacy, moderation, account access and retention policies and controls are approved and tested.

### S6 — AI resilience, security and production engineering (FR11, FR13, FR17)

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-060 | AI job contract and worker | Submit returns durable job ID; queued/running/pending_review/failed/canceled transitions; bounded leases, attempts, retry/backoff and stale-job recovery |
| NGB-061 | AI quotas and provider isolation | Per-user/topic/global budgets, concurrency, timeout, emergency disable and spend alerts; no provider secret in Flutter or logs; least-scope token |
| NGB-062 | AI source and safety controls | Reauthorize at enqueue, execution and save; source limits match UI; minimize/redact inappropriate personal input; validate schema and citations; canceled/revoked jobs do not publish |
| NGB-063 | AI quality evaluation | Curated synthetic Indonesian/English cases: polarity, unsupported claims, conflicting evidence, injection, unsafe content; human rubric and failure categories; manual contribution fallback |
| NGB-064 | Security hardening | RLS and grants audit, privileged RPC review, auth/recovery abuse, safe CORS policy for approved Web origins, secret/dependency scanning, request body limits before excessive allocation; no unresolved critical/high findings |
| NGB-065 | Observability | Structured redacted logs, correlation IDs, error/latency/job/DB metrics, crash reports and alerts; named responders; telemetry minimization |
| NGB-066 | Backup, recovery and migration | Test restore in isolated staging, document actual RPO/RTO, rehearse compatible migration and rollback/forward fix; never restore stale access privileges unnoticed |
| NGB-067 | Load and resilience | Test representative posts, reads, realtime and AI at agreed workload; reconnect, provider outage, burst limits, degraded mode and emergency feature switches |
| NGB-068 | Release pipeline and artifact provenance | Exact SHA, dependency lock, backend tests, Web/Android artifacts, signed bundle checks, staging smoke, approval and rollback instructions; no secret-bearing artifacts |

Gate: security review, recovery drill, load test and AI outage exercise pass under the agreed beta envelope. All critical/high issues closed or formally resolved by an approved equivalent control, not merely accepted as known vulnerabilities.

### S7 — Closed beta and validation

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-070 | Staging deployment rehearsal | Approved deployment only; verify hosted migrations, auth, RLS and functions against exact SHA; synthetic fixtures removed |
| NGB-071 | User testing | Initially 8–12 invited players as proposed in ROADMAP, with consent after applicable S5 gates; test first contribution, +/- comprehension, map review and return use |
| NGB-072 | Cross-platform QA | Browser/mobile matrix, network and session expiry, keyboard/accessibility, text scale, touch targets, Indonesian/English, real Android track install |
| NGB-073 | Resolve defects and measure outcomes | No open release-blocking bugs; collect opted-in aggregate usability/quality indicators; fix and retest failures |
| NGB-074 | Distribution and policy checklist | Public Web HTTPS and routing, Android package/version/signing, store listing, multiplayer privacy URL, Data safety, age/UGC/account-deletion requirements reviewed at submission |
| NGB-075 | Go/no-go review | Owner, engineering, QA, safety/privacy and operator roles sign gate evidence; rollback and support rehearsed; public signup still off until explicit go |

### S8 — Controlled public beta

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-080 | Limited rollout | Owner-approved cap, allowlisted staged cohorts or controlled signup; feature flags, monitoring, moderator coverage and budget live |
| NGB-081 | Observe and respond | Daily review initially proposed: uptime, errors, AI cost, abuse backlog, activation, user feedback; pause signup/AI/public posting when thresholds breached |
| NGB-082 | Expand or rollback | Expand only with capacity and gate evidence; reversible flags and last-known-good artifact; preserve user data and communicate incidents |

### S9 — Growth and GA (B1/B2)

| ID | Work package | Acceptance / evidence |
| --- | --- | --- |
| NGB-090 | Shareable progress card | Opt-in preview of safe aggregate public-topic progress, redaction of names/private topics/posts, revocation-safe link; no sensitive metadata in image or unfurl |
| NGB-091 | Engagement experiments | Follow, richer notifications, missions, insights and discovery; no manipulative streaks or popularity-driven truth ranking |
| NGB-092 | GA readiness review | Sustained reliability and moderation capacity, stable retention/quality, support and operating budget approved; separate GA decision |

## 7. Cross-cutting engineering contracts

### 7.1 API and error handling

Maintain existing RPC conventions and stable identifiers. Proposed new logical operations: create/join/leave topic, issue/revoke invite, paginated posts, submit/review revision, vote, append evidence, read ledger, report/block/mute, request deletion, enqueue/read/cancel AI job. Physical RPC names and JSON schemas must be reviewed per slice.

- Authenticate and authorize before returning an idempotent replay; never reveal another user's request or object existence.
- Use request UUIDs for create and mutation retries. Same key + equivalent payload returns the original result; conflicting payload returns 409. Stale map base returns 409; invalid domain input returns 422; throttling returns 429 with retry guidance.
- Limit body size, text length, page size and graph mutation size server-side. Match front-end validation to backend constraints; reject unexpected fields.
- Use deterministic cursor ordering (timestamp + stable ID); verify next-page behavior under concurrent writes. Realtime is a delivery mechanism, not the source of truth.
- Keep sensitive information out of errors and log payloads; return safe machine codes and actionable localized messages.

### 7.2 UI/UX and accessibility

Preserve mobile-first navy/teal/gold design, illustrated Discover cards and readable causal polarity. Each critical screen requires loading, empty, error, retry and success states. Ensure keyboard access, semantic labels, reduced motion, text scaling, meaningful contrast, 44px target guideline and non-color-only information. Aim at WCAG 2.2 AA, then verify against agreed scope; do not claim compliance from widget tests alone. Support narrow 320px layouts and mobile keyboard without hidden Send or review actions.

### 7.3 Data migration and compatibility

Use forward migrations, test from empty and existing pilot schemas, and make backup/restore part of migration review. Preserve IDs and immutable snapshots, backfill only where necessary, and test old/new client compatibility or explicitly gate coordinated upgrades. Never write demo XP or fabricated AI history into production. Rollback may require a forward repair migration; avoid destructive down migrations.

## 8. Nonfunctional targets (proposed, not measured)

| Metric | Initial beta target | Measurement / response |
| --- | --- | --- |
| Common authorized reads | p95 < 500 ms excluding AI | Staging representative dataset and workload; record region, device and percentile |
| AI draft | Aim p95 < 15 s for short batches under agreed load, as PRD target | Measure enqueue-to-ready incl. provider queue; show pending state and allow safe fallback; re-evaluate provider if unmet |
| Realtime | Proposed p95 < 3 s while connected | Two-user staged measurements; reconnect resync correctness is mandatory |
| Service availability | Proposed 99.5% monthly beta objective | Synthetic uptime + incident log; finalize after hosting decision |
| Recovery | Proposed RPO <= 24 h, RTO <= 4 h | Restore drill proves actual capability; improve or revise before launch |
| Critical journeys | 100% mandatory acceptance scenarios pass | Exact release candidate and evidence links |
| Security | Zero unresolved critical/high exploitable findings | Threat model, negative auth tests, dependency scans and security review |
| Onboarding | First meaningful contribution within 2 min for majority of pilot users | Timed usability sessions; record sample and success count |
| AI quality | Proposed >= 90% correct polarity/source-supported links in reviewed evaluation set; zero critical safety failures | Human-scored fixture set; disclose sample size and disagreements; no autonomous truth claim |
| Capacity | Owner-approved concurrent-user and cost envelope before rollout | Proposed initial test scenario: 50 concurrent users, 5 concurrent AI jobs; tune using pilot evidence, not a forecast |
| Moderation | Proposed urgent safety triage within 24 h and routine within 72 h | Staff coverage, queue age alerts and incident escalation; adjust hours to actual capacity |

These are planning hypotheses, not current capabilities or contractual SLAs. Owner must approve final workload, cost ceiling, staffing, RPO/RTO, safety coverage and beta cap. Failure of a provisional target requires documented correction or a narrower release envelope, not an unsupported readiness claim.

## 9. Verification matrix and release gates

| Gate | Required evidence | Sign-off role |
| --- | --- | --- |
| G0 Baseline | Exact SHA, locked builds, current test results, migration inventory | Engineering/QA |
| G1 Identity & scope | Self-service flow; private/public membership, revoked/anonymous/direct API denials | Engineering/security |
| G2 Core multiplayer | Two users + unauthorized third; persistent posts, realtime/resync, evidence, votes, UI | Product/QA |
| G3 Graph & AI | RV01–RV14; versioned provenance, conflicting publish, AI quality/outage, no silent canonical edit | Engineering/QA |
| G4 Rewards | Server-only XP, concurrent replay, compensation, cross-device history | Product/QA |
| G5 Safety & privacy | Reports, block/mute, moderation and appeal, deletion/retention, policy and provider review | Safety/privacy/owner |
| G6 Operations | Security assessment, load, alert, restore, cost limits and incident drill | Engineering/operations |
| G7 Distribution | Staging Web + Android track install, exact release artifact, store/privacy checks | QA/release owner |
| G8 Closed beta | Usability evidence, defect closure, support capacity, rollback rehearsal | Product/owner |
| G9 Public release | All preceding gates evidenced and explicit written approval | Owner |

### Mandatory end-to-end release cases

| ID | Scenario | Expected |
| --- | --- | --- |
| E2E-01 | New eligible account registers and verifies, recovers password, logs in again | No operator; safe state transitions |
| E2E-02 | A creates private topic; B joins via valid invite; C attempts discovery/read | A/B succeed; C sees no private data |
| E2E-03 | A and B discuss concurrently, disconnect/reconnect, restart | Persistent ordered posts, no duplicates, eventual convergence |
| E2E-04 | AI request with valid same-topic sources, duplicate retry and invalid foreign source | One valid job/result, invalid source denied, reviewed result only |
| E2E-05 | Steward accepts draft, another reviewer races with human revision | Exactly one next version; conflict clearly surfaced |
| E2E-06 | Reverse graph, compare history, inspect sources | New version; historical snapshots and correct origin preserved |
| E2E-07 | Vote/withdraw, earn XP, replay and compensating event | Consistent counts and ledger; no client balance manipulation |
| E2E-08 | Report abusive content, block/mute, moderator restricts, appeal | Correct visibility, confidential reporter, auditable resolution |
| E2E-09 | Revoke membership and delete account with reviewed content | Access revoked; approved retention/redaction and graph continuity verified |
| E2E-10 | AI provider down, quota exceeded, API request times out | Safe degraded mode; no duplicate charge/job; human path available |
| E2E-11 | Restore backup in isolated environment and rehearse rollback | Verified recovery within approved envelope |
| E2E-12 | Android/Web onboarding, Talk, Map, moderation and recovery on supported devices | No blocking UX/accessibility defect; exact artifacts recorded |

### Definition of done for every slice

- Issue/PR names backlog ID(s), PRD trace and scope; approved acceptance tests linked.
- Code reviewed; migrations/grants and data flows reviewed where applicable; no secrets or real user fixtures.
- Run `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub`, `flutter test --no-pub`, and `flutter build web --no-web-resources-cdn --no-pub` on pinned Flutter 3.35.2/Dart 3.9.0 until an upgrade is approved.
- For backend work run policy SQL, integration tests with real distinct local Auth identities, replay/concurrency and migration checks; for Android changes verify signed candidate and appropriate emulator/track smoke.
- Record what was actually run, SHA, environment, limitations, risks and next action in HANDOVER; material decisions in DECISIONS. Unrun checks stay explicitly unverified.
- Do not deploy or enable public access as a side effect of completing an issue.

## 10. Risk register

| Risk | Initial severity | Mitigation / trigger | Proposed accountable role |
| --- | --- | --- | --- |
| Private discussion leak through search/realtime/source history | Critical | RLS and explicit cross-surface negative tests; disable affected surface on incident | Security/backend |
| Harmful UGC or harassment at scale | Critical | Report/block/moderation and staffing before signup; pause posting/signup if queue unsafe | Safety/operations |
| AI hallucination or prompt injection | High | Source-bound drafts, output validation, evaluation, human review, manual fallback | AI/product |
| External inference privacy exposure | High | Data minimization, processor review, notice, approved provider, scoped secret | Privacy/AI |
| Account deletion breaks canonical history | High | Tombstone/redaction design and deletion integration tests | Backend/privacy |
| Cost spike or provider quota exhaustion | High | Global budget, queue, throttling, alert and kill switch | Operations/AI |
| XP manipulation / popularity mistaken for truth | High | Ledger, quality events, caps, reversal and explicit dissent | Product/backend |
| Divergent demo and production behavior | High | Shared UI/domain contracts with explicit adapters and mode-specific tests | Flutter |
| Migration or deployment failure | High | Staging rehearsal, restore drill, versioned contracts and rollback | Release/operations |
| Weak adoption or confusing map semantics | Medium | 8–12 user pilot, comprehension and first contribution metrics | Product/UX |

Roles are responsibilities to assign, not claims that staff are already available.

## 11. Operating model and rollout decisions

Track stable backlog IDs in GitHub issues with labels for slice, priority and domain; use small PRs, not a single long-lived implementation branch. Suggested checkpoints: design approved, implemented locally, tested locally, staged, release verified. A weekly review can report completed evidence, blocked dependencies, risk changes and next slice. No automatic job or schedule is created by this plan.

Before S8, approve production hosting and cost limits, audience/eligibility, topic visibility defaults, retention periods and data deletion semantics, moderation staffing and escalation, AI processing terms, reward rules, measurable beta capacity and rollout cap. Record decisions in DECISIONS. Verify current jurisdictional and store requirements at submission; this engineering plan is not legal advice or a certification.

### Emergency controls

Provide separate server-enforced switches for signup, topic creation, posting, AI and invitations; allow read-only safe operation where appropriate. Establish incident severity, responder contact, privacy/security escalation, user communication and recovery steps. On credible unauthorized disclosure, serious abuse, data corruption or uncontrolled AI spend, suspend the relevant capability, preserve minimal audit evidence and follow the approved incident process before reopening.

## 12. Immediate next actions

1. Continue **NGB-023** with invite-only membership and the [environment and privacy design](PUBLIC_BETA_RELEASE_EVIDENCE.md#carry-forward).
2. Verify the backend workflow on the candidate PR and review environment controls, branch protection and release approvals with the owner.
3. Detail S5 moderation and retention alongside S2 authorization. Keep public signup disabled through implementation and staging verification.

## 13. Source references and change control

- [AGENTS](../AGENTS.md), [CODEX_START](CODEX_START.md), [HANDOVER](HANDOVER.md)
- [PRD](PRD.md), [ROADMAP](ROADMAP.md), [ARCHITECTURE](ARCHITECTURE.md), [DECISIONS](DECISIONS.md)
- [NEXT_SLICE_GRAPH_REVIEW](NEXT_SLICE_GRAPH_REVIEW.md), [NEXT_SLICE_GRAPH_REVISION](NEXT_SLICE_GRAPH_REVISION.md)
- [Pilot backend guide](../supabase/README.md), [README](../README.md)
- [Baseline commit](https://github.com/bofandra/ngobrol/commit/65d5f46c3713f40e1084128a1efa247ce62b2074)

Backlog items beyond the implementation checkpoint, numerical targets, age defaults, roles and delivery ordering remain proposals for owner review. Record candidate-specific results in the handover and the release evidence sheet.
