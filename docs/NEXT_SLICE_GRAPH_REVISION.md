# Next slice — explicit graph revisions and reversal

Status 2026-11-29: **client-side preview foundation committed; server contract proposed, not deployed or tested in this checkpoint**. Continues FR09, FR12, FR13, FR17 and FR18. No change to the offline demo.

## What exists now

`lib/pilot_revision.dart` previews edits to existing factor labels/definitions and link polarity/rationale/uncertainty, explicit removals, and restoration of a historical snapshot. It preserves original item IDs and original source references, returns immutable copies, and rejects stale bases, duplicate/unknown targets, label collisions, invalid links and empty edits. This is not a publication or an authorization boundary. The preview currently does not support new factors/links, changing endpoints, adding new source IDs, or author attribution. The tests in `test/pilot_revision_test.dart` are committed but must be executed with the pinned Flutter toolchain.

## Player experience

1. From the latest Living Map, a member opens Suggest change and chooses the canonical factor or link.
2. Show before/after, required rationale and selected same-topic discussion sources. Explicit removal of a factor requires removal of each incident link in the same batch.
3. Submit a pending proposal bound to the displayed base version. No canonical change or XP award.
4. Steward sees the exact diff, original source texts, author, base version and rationale. Accept/reject/request revision with a reason. Stale proposals remain inspectable; create a new proposal against the refreshed base, never silently rebase.
5. Accept creates exactly one immutable next version. Reversal is a separate proposal to restore a previously published snapshot in the same topic. Display all changes between current and target, including removed/restored items. Accepting reversal adds a new version, never rewrites old versions.

Example: current v5, target v3. Acceptance produces v6 with v3's graph contents, parent v5 and explicit reversal target v3. Later changes made in v4–v5 are not silently retained. Show a warning about those differences before submission and approval.

## Proposed backend contract

Use a forward-only migration created with the pinned Supabase CLI. Existing versions have mandatory `review_id` and the client expects a draft-specific `review`. Do not fake a human proposal as an AI draft. Introduce a separate immutable proposal/review origin and permit exactly one origin for each graph version. Retain old AI review IDs; update the read RPC and history parsing in the same compatible slice (add a versioned response or explicitly coordinate client rollout). Preserve original item provenance, append revision provenance including proposal/author/selected source IDs, and allow new item IDs in the human proposal namespace.

| Proposed RPC | Request | Result |
|---|---|---|
| create_pilot_revision | topic_id, request_id, base_version, kind, operations OR target_version, rationale, source_post_ids | immutable pending proposal, exact replay returns same ID |
| review_pilot_revision | topic_id, proposal_id, request_id, base_version, decision, rationale | saved review and resulting version (accept only) |
| read_pilot_revisions | topic_id, cursor | same-topic pending/decided proposals and provenance |
| read graph/history | existing topic/version plus discriminated origin | snapshot and either AI review or human review metadata |

RPC parameters should use the existing p_ convention. Proposed operation payloads reference canonical IDs, not labels. An edit batch initially supports update_factor, remove_factor, update_link, remove_link, with only allowed keys; add_factor/add_link and endpoint changes are subsequent operations. New IDs derive from proposal ID and operation ordinal on the server; never trust client-generated canonical IDs. Reversal target is an integer greater than zero and less than base_version; server loads the snapshot under topic scope. Do not accept a client-provided replacement snapshot. No-op revisions should be rejected on server, including a reversal with identical contents.

## Server invariants

- Authenticate nonanonymous users; recheck topic membership on submission and steward role on review. Lock the topic then membership in the same order as review_pilot_draft. Recheck under lock so revoked roles cannot publish.
- Use existing topic lock to serialize both AI draft and human proposal publishes. Verify expected current version. Validate whole batch, IDs, allowed fields, normalized labels, polarity, endpoints, lengths, source ownership and explicit incident-link removals; no partial writes. Retain historical sources or flag missing retained text with the agreed retention workflow; new sources must exist in same topic.
- Store immutable request payload and decision, scoped exact replay by actor/topic/request UUID; conflicting replay or stale base returns PT409; malformed changes PT422; authorization failure 42501. Check authorization before returning a replay. Replay before current-base comparison after authorization.
- Use RLS on new exposed tables, grant SELECT only as appropriate, no client direct mutation. Privileged write function stays in pilot_private with empty search_path, explicit auth checks and least privilege; public invoker wrapper follows existing pattern. No service keys in Flutter.
- Insert decision and new version in one transaction with existing unique topic/version key; reject/request_revision do not publish. History and prior source provenance are immutable. No XP award in this slice.
- Explicitly evaluate data retention and reviewer references before real personal data. Keep synthetic invite-only testing; no hosted migration without separate approval.

## Acceptance gates

| ID | Scenario | Expected |
|---|---|---|
| RV01 | Member submits precise canonical edit | Pending proposal, current version unchanged |
| RV02 | Invalid or cross-topic ID/source | Denied atomically |
| RV03 | Delete factor with remaining incident links | Rejected; explicit removals required |
| RV04 | Edit factor label or link sign | Stable item IDs, updated values, old snapshot unchanged |
| RV05 | Duplicate label, unknown op/field, no-op or malformed input | PT422, no proposal/publish |
| RV06 | Non-steward, revoked member or anonymous review | Denied, including replay |
| RV07 | Two concurrent AI/human publishes against same base | Only one creates next version; other conflicts |
| RV08 | Exact retry after lost response | Same saved ID/version; changed payload conflicts |
| RV09 | Reject/request revision | Rationale retained, no new version |
| RV10 | Reversal v5 to v3 | Creates v6 with v3 contents, v5 parent, target v3 and new review |
| RV11 | Future, unknown, cross-topic or identical reversal target | Rejected |
| RV12 | Direct client write / unauthorized history | Denied by grants/RLS |
| RV13 | Old AI history and new revision history | Both parse and render with correct origin; sources inspectable |
| RV14 | Offline regressions and mobile diff/retry | Existing checks plus new preview, repository, widget and integration tests |

## Implementation order

1. Execute preview unit tests with Flutter 3.35.2 / Dart 3.9.0 and fix any analyzer/format/test failures.
2. Generate forward migration locally; implement proposal tables, review transaction, shared validation and discriminated graph origin. Test with two real local Auth identities, same-topic and cross-topic, AI/human race and reversal. Run local advisors.
3. Extend pilot repository/read models and mobile Suggest change, Review and Living Map history, including provenance and stale/ambiguous response actions.
4. Run full Flutter checks, offline/pilot web builds, Android build/smoke and browser walkthrough. Update handover with actual evidence. Separate deployment approval.
