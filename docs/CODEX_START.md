# Codex continuation — start here

Snapshot for 2026-12-02. `feat/flutter-demo` combines the graph revision preview and Android offline release candidate in [draft PR #1](https://github.com/bofandra/ngobrol/pull/1). Check the actual branch head and latest handover before editing.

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
- Local graph review adds steward decisions, immutable map versions, source provenance, and history in Living Map. The hosted pilot is still on its earlier migration.
- The merged branch passed locked dependency resolution, analysis, 20 tests, and the no-CDN web build on Flutter 3.35.2 and Dart 3.9.0. This includes the graph revision preview for canonical edits and reversals. Two local Supabase Auth accounts passed the earlier graph review integration tests.
- No public hosted preview or unrestricted multiplayer launch is established. Preserve separate offline and invite-only modes.
- The owner is holding the first public Google Play release for public multiplayer. See the [Android candidate and release status](HANDOVER.md#google-play-offline-release-candidate).

## Next implementation task
Implement the local migration for graph revision proposals that refer to canonical factor and link IDs. A steward can review an edit or reversal and publish a new immutable version with the same expected-base and provenance guarantees. Follow FR13 and the [revision and reversal contract](NEXT_SLICE_GRAPH_REVISION.md). Use synthetic fixtures locally. Hosted changes need owner approval.

## Copy-paste task for Codex
> Read AGENTS.md, docs/CODEX_START.md and docs/HANDOVER.md. Inspect the latest feat/flutter-demo branch and draft PR #1. Continue the next unfinished vertical slice, which is explicit map revision and reversal at this checkpoint. Use the PRD and handover as acceptance guidance. Preserve offline playtest behavior, invite isolation, and source provenance. Run the local backend and Flutter checks, report exact results, update the handover and decision log, and leave the branch unmerged. Do not deploy or expose secrets. Reconcile the next step with any newer commits.

## Session completion convention
Record commit/PR, changed files, user-visible behavior, tests and evidence, known limitations, schema changes, deployment status, and the single next task in HANDOVER.md. Keep implementation decisions in DECISIONS.md and distinguish owner-confirmed decisions from reversible agent proposals. Do not record credentials, private discussion content or personal identifiers.
