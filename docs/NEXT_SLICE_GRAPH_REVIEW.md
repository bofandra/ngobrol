# Next vertical slice — human review and graph publication

Implemented and verified locally for the invite-only pilot. The [handover](HANDOVER.md#human-review-and-graph-publication) records the implemented scope and test evidence. This brief covers FR11–FR13, FR18, and the FR09/FR17 security gates. Final governance is open.

## Outcome
An invited player can inspect a pending AI draft and its original source posts; an authorized reviewer can accept or reject an explicit set of changes; an accepted proposal publishes one auditable graph version. Other members can refresh and see that version. No AI or vote publishes a graph by itself.

## Design
- Reuse the existing pilot topics, memberships, posts and AI drafts; inspect actual role constraints. Introduce steward authorization via explicit server-controlled membership role only if needed; do not trust editable JWT metadata. Operator grants reviewer authority for this slice.
- Drafts remain immutable with original source IDs, model and prompt version. Record review separately with reviewer, timestamp, rationale, decision, base version and idempotency key. Support whole-draft accept/reject first; partial acceptance and revision proposals may follow if required by the actual draft shape.
- Canonical graph versions are immutable snapshots or normalized revision sets (choose after inspecting expected size and migration impact). Store topic, version number, parent, source draft/review, and factors/links with stable IDs, definitions, polarity, context and provenance. Use a deterministic mapping from draft-local IDs to canonical IDs; never merge by label silently. Expose current version only after transaction succeeds.
- First publish uses an explicit empty base (version 0). Later publish requires expected current version; stale review returns conflict and a visible refresh/review action. Never silently overwrite competing work. Lock topic state during publish; enforce one version per accepted review and unique request key. Duplicate identical retries return original result; conflicting retries fail.
- Validate all proposed sources and endpoints in the same topic; reject malformed sign, dangling edge, duplicate or ambiguous factor, unsupported self-link and empty publish. Do not infer causation from popularity. A map without a directed feedback cycle is described as a causal map rather than a complete CLD.
- Reject records a reason and leaves current version untouched. A later revision or reversal creates a new version; no history deletion as part of normal publishing.
- RLS for every exposed table; explicit grants; no direct client insert/update of reviews or versions unless narrowly justified by a tested invoker contract. Server operation verifies caller identity and authorized topic role; if privileged code is unavoidable, restrict execute grants and search_path, document the boundary and test it.

## Flutter experience
In pilot topic room, add Review and Living Map areas. Review shows pending draft, source cards, proposed factors and signed links, uncertainty and current graph diff. Non-stewards can inspect but cannot publish. Authorized steward sees accept/reject with required rationale, expected version, confirmation, loading and retry feedback. Stale version displays a conflict, preserves the draft and offers refresh. Map displays current version, provenance and relationship list; use consistent game colors and accessible controls. Keep the offline GameSession unchanged. Never display a pending draft as an accepted canonical relationship.

## Acceptance tests
| ID | Scenario | Expected |
|---|---|---|
| GR01 | Member opens draft and sources | Same-topic authorized access, original source IDs visible |
| GR02 | Nonmember or non-steward attempts publish | Denied by server, not just hidden UI |
| GR03 | Authorized first accept | Version 1, complete valid graph, linked review and provenance |
| GR04 | Reject draft | Reason retained; no graph version created |
| GR05 | Concurrent accept against same base | At most one publish; stale operation fails without partial writes |
| GR06 | Retry same review request | Same saved result; different payload with same key fails |
| GR07 | Cross-topic source/link or invalid endpoint/sign | Rejected atomically; no state change |
| GR08 | Direct client mutation of graph/review | Denied |
| GR09 | Second player refreshes | Sees committed version only, never partial graph |
| GR10 | Offline regression | Existing ten tests and no-CDN builds still pass; add focused review widgets |
| GR11 | Version history | Prior versions remain readable by authorized members; review and provenance inspectable |
| GR12 | AI disabled or failed | Existing drafts still reviewable; no fabricated map or automatic publish |

## Work sequence
1. Read the live migration and local tests, confirm roles and schema names; document proposed review policy.
2. Add a forward migration locally and rollback/isolation/concurrency tests. Never edit already-deployed migration history.
3. Implement repository methods and widget flow; test two identities, failed requests and stale state.
4. Run locked Flutter resolution, analyze, test and offline/pilot web builds; record exact results and screenshot evidence when possible.
5. Update HANDOVER and DECISIONS; keep deployment separate. Do not implement XP, public signup, Realtime, or large feature refactors in this slice unless required for correctness.

## Later slices
Factor/link voting with revision-bound identity and evidence; server-owned XP ledger with unique award keys and reversals; moderation, reporting, retention and privacy; authorized Realtime; broader pilot after safety and cost checks. Public web preview can be an offline demo only with owner approval.
