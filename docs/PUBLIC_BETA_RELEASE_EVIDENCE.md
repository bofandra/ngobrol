# Public beta release evidence

Checkpoint dated 2026-12-02. Criteria and sign-off roles are in the [readiness plan](PUBLIC_BETA_READINESS_PLAN.md). The release decision remains **NO-GO** for public multiplayer.

## Environment controls proposed for approval

| Environment | Data and access | Verification |
| --- | --- | --- |
| Local and CI | Disposable Supabase and synthetic fixtures. Offline mode needs no configuration. CI uses generated local Auth credentials and deterministic inference. | Locked Flutter checks, RLS and Auth integration tests, migration upgrade from an existing AI graph |
| Staging | Separate project, access restricted to invited testers, stage-scoped secrets and artifact. Synthetic data until the applicable safety and privacy gates pass. | Rehearse upgrade, rollback, recovery, and Web/Android flows on the exact candidate |
| Production | Separate credentials, data and deployment access. Signup, posting, topic creation, invites and AI can be suspended independently as the controls are implemented. | Owner sign-off on release evidence and rollout scope before public access |

Proposed GitHub controls require reviewed PRs and successful **Flutter Web playtest** and **Supabase pilot backend** jobs before merge. A release record binds each artifact to the Git SHA, manifest and migration inventory. Production deployment uses a separate approval after staging verification. The repository supplies the checks. GitHub branch protection and deployment permissions require owner review.

## Threats and acceptance evidence

| Asset and trust boundary | Failure to exercise | Evidence and accountable role |
| --- | --- | --- |
| Private topics, posts and provenance across Flutter, Auth and Data API | An unrelated or revoked account reads a post through a search result, source lookup, graph history or future realtime channel | RV02, RV06, RV12, E2E-02, E2E-09. Backend/security reviews read surfaces and access revocation. |
| Canonical graph across player, steward and RPC | A player skips review or retries, or competing AI and human decisions both publish against the same version | RV06–RV09, RV12, E2E-05. Backend/QA verifies permissions, exact replay and atomic publication. |
| Discussion text across Edge Function and inference provider | Retried job duplicates inference, sources leave the permitted topic, or model output becomes authoritative without review | E2E-04, E2E-10. AI/privacy reviews source scope, budget, provider terms and human review before real data. |
| Player identity, abuse reports and retention across user and operator roles | Reporter visibility leaks, a sanction is bypassed, or deletion exposes data through graph history and backups | E2E-08–09, E2E-11. Safety/privacy defines moderator scope, retention and the account deletion workflow. |
| Deployment and restore across CI, staging and production | Artifact or migration mismatch, incorrect grants after restore, or production capability activates ahead of approval | G6–G9, E2E-11–12. Release/operations rehearses recovery and records the rollback trigger, owner and outcome. |

## Release record template

| Field | Record |
| --- | --- |
| Candidate | Git SHA, PR, build mode, Web artifact SHA-256, Android package/version/SHA-256, migration versions |
| Environment | Local, staging or production. Record Auth posture, enabled capabilities and whether data are synthetic. |
| Gate evidence | Gate ID, cases, expected and actual results, environment/device, evidence link and verifier |
| Open risk | Affected gate, impact, accountable role and disposition |
| Recovery | Last-known-good artifact, migration compatibility, stop triggers, capability switches and restore exercise result |
| Decision | GO or NO-GO, scope, named approvers and date |

## Carry forward

For S2, continue with topic creation and initial membership under the existing invite-only model. The shared shell, session verification, recovery and Profile are verified locally. Scope signup, discoverability and membership transitions before enabling them. Decide authenticated discovery and join behavior with the owner before marking G1 complete.

For S5, map what account and post deletion must preserve across proposals, reviews, source references and graph versions. Define tombstone and source-redaction behavior alongside moderator permissions and confidential reporting. Retention periods, audience eligibility and moderator coverage still need approval.
