# Codex continuation — start here

Snapshot: 2026-11-29; source checkpoint `183fe8d697652fae1378afaad18a9a686236ee82` on `feat/flutter-demo`, draft [PR #1](https://github.com/bofandra/ngobrol/pull/1). Check the actual branch head and latest handover before editing. This brief supplements, not replaces, the living documentation.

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
- Latest recorded checks: Flutter 3.35.2/Dart 3.9.0, locked dependency resolution, analyze, ten tests, offline and pilot no-CDN web builds passed. No tests were rerun for this documentation-only checkpoint.
- GitHub Actions was blocked by account billing; check current state rather than assuming it is resolved.
- No public hosted preview or unrestricted multiplayer launch is established. Preserve separate offline and invite-only modes.

## Next implementation task
Implement human review and atomic graph version publication (FR13), as detailed in [NEXT_SLICE_GRAPH_REVIEW.md](NEXT_SLICE_GRAPH_REVIEW.md). First inspect current migration, policy tests, AI draft shape, Flutter pilot screens and backend. Reconcile proposed names with actual schema rather than creating duplicate concepts. Work locally with synthetic fixtures; no hosted changes without explicit owner approval.

## Copy-paste task for Codex
> Read AGENTS.md, docs/CODEX_START.md and docs/HANDOVER.md. Inspect the latest feat/flutter-demo branch and draft PR #1. Continue the next unfinished vertical slice; at this snapshot that is human review of pending AI drafts and atomic graph-version publishing. Use docs/NEXT_SLICE_GRAPH_REVIEW.md and the PRD as acceptance guidance. Preserve offline playtest behavior, invite isolation, and source provenance. Run relevant local backend and Flutter tests, report exact results, update the handover and decision log, and leave the branch unmerged. Do not deploy or expose secrets. If the branch has advanced, use the actual latest state instead of repeating completed work.

## Session completion convention
Record commit/PR, changed files, user-visible behavior, tests and evidence, known limitations, schema changes, deployment status, and the single next task in HANDOVER.md. Keep implementation decisions in DECISIONS.md and distinguish owner-confirmed decisions from reversible agent proposals. Do not record credentials, private discussion content or personal identifiers.
