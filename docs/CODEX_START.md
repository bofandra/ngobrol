# Codex continuation — start here

Snapshot for 2026-12-02. The Flutter demo and [public beta plan](PUBLIC_BETA_READINESS_PLAN.md) have merged into `main`. The local S0/S1 and NGB-020–022 changes are on `codex/public-beta-readiness`. Check the actual branch head and latest handover before editing.

## Read in order
1. [AGENTS.md](../AGENTS.md) — operating rules and non-negotiable product principles.
2. [HANDOVER.md](HANDOVER.md) — verified milestones, current implementation and blockers.
3. [PRODUCT_VISION.md](PRODUCT_VISION.md), [GAME_DESIGN.md](GAME_DESIGN.md), [PRD.md](PRD.md) — why, mechanics and acceptance.
4. [UI_UX_DESIGN.md](UI_UX_DESIGN.md), [mockups](mockups/README.md), [WEB_PLAYTEST.md](WEB_PLAYTEST.md) — reference art and actual release screenshots.
5. [ARCHITECTURE.md](ARCHITECTURE.md), [DECISIONS.md](DECISIONS.md), [ROADMAP.md](ROADMAP.md), [Supabase pilot guide](../supabase/README.md) — boundaries and engineering.

No original chat or Drive access is needed. The eight original PNGs are committed. The original DOCX is historical; its earlier architecture is superseded by the owner's Flutter + Supabase decision.

## What the owner wants
Ngobrol is an informal discussion game, not an enterprise chat app or a debate competition. A player starts any topic. Others ask questions, answer, challenge and suggest. AI turns relevant contributions into inspectable causal hypotheses. Players can vote on individual factors and connections or suggest changes. Meaningful contributions earn significance-based points. Discussions do not have a final winner and may resume years later. Safety restrictions and moderation are compatible with this vision.

Keep the experience approachable: a question about a hermit crab's home or choosing transport should feel as welcome as a difficult social problem. Do not make understanding CLD notation a prerequisite for playing. Preserve disagreement, provenance, uncertainty, context, signs and delays; agreement does not prove causation.

## Where we are (per existing repository handover)
- Offline Flutter playtest verified on web and Android; signed AAB prepared, Play Console installation not verified.
- Hosted invite-only Supabase pilot and private Hugging Face AI Space have been smoke-tested using synthetic data. The deployed function produces pending drafts with source post IDs, not canonical maps.
- Flutter pilot can sign in, read invited topics, send durable posts, select sources and request/view AI drafts. Refresh is manual.
- Local graph review and member revisions add steward decisions, immutable map versions, source provenance, and history in Living Map. The hosted API does not expose these graph tables.
- See the [S0/S1 verification checkpoint](HANDOVER.md#public-beta-s0-and-s1) for local results and the hosted access probe.
- Offline and invite-only play share the Discover, Profile, Talk and Living Map navigation. Pilot sign-out lives in Profile. See the [NGB-020 checkpoint](HANDOVER.md#public-beta-s2-shared-app-shell).
- The local pilot checks verified email and current session status. Enable email-code recovery only with the matching server migration and template. See the [NGB-021 checkpoint](HANDOVER.md#public-beta-s2-session-and-recovery).
- Local profile onboarding can be enabled for synthetic invite-only tests. It stores a private nickname, preset avatar, language, and draft notice acknowledgement. See the [NGB-022 checkpoint](HANDOVER.md#public-beta-s2-profile-and-onboarding).
- No public hosted preview or unrestricted multiplayer launch is established. Preserve separate offline and invite-only modes.
- The owner is holding the first public Google Play release for public multiplayer. See the [Android candidate and release status](HANDOVER.md#google-play-offline-release-candidate).

## Next implementation task
Begin NGB-023, topic creation and initial membership. Use synthetic invite-only accounts to verify that creation grants the correct owner and steward membership atomically. Public registration stays gated. Follow S2 in the [public beta readiness plan](PUBLIC_BETA_READINESS_PLAN.md#s2--unified-app-identity-and-communities-fr01fr03-fr08fr10-fr19) and the [environment and privacy design](PUBLIC_BETA_RELEASE_EVIDENCE.md#carry-forward). Hosted changes need owner approval.

## Copy-paste task for Codex
> Read AGENTS.md, docs/CODEX_START.md and docs/HANDOVER.md. Inspect the current branch and continue the next unfinished public beta slice, NGB-023. Use the PRD and handover as acceptance guidance. Preserve offline playtest behavior, invite isolation and source provenance. Run the relevant local checks, record exact results, update the handover and decision log, and leave the branch unmerged. Keep hosted environments and public registration gated. Reconcile the next step with any newer commits.

## Session completion convention
Record commit/PR, changed files, user-visible behavior, tests and evidence, known limitations, schema changes, deployment status, and the single next task in HANDOVER.md. Keep implementation decisions in DECISIONS.md and distinguish owner-confirmed decisions from reversible agent proposals. Do not record credentials, private discussion content or personal identifiers.
