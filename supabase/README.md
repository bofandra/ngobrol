# Invite-only pilot backend

Start a disposable local Supabase stack. The pilot migration creates its own tables for topics, memberships, posts and AI drafts. It leaves the offline demo and the legacy `demo_schema.sql` sandbox independent.

```sh
npx --yes supabase@3.4.0 start
```

Local Auth disables public sign-ups and anonymous sessions. An operator provisions Auth users, creates topics, and inserts topic memberships. A signed-in account can only read its memberships and the topics, posts and drafts that those memberships allow. Use Auth admin tools and an operator session for provisioning.

## Verify session and recover an account

Migration `20261202002133` adds `POST /rest/v1/rpc/pilot_session_active` with an empty JSON body. The account must have a verified email and a valid password session in Auth. The same check protects invited topic access and review writes. A revoked session or a recovery token receives no pilot rows. Operators still provision accounts and memberships.

Use the normal local Supabase start, including Mailpit, and an invited synthetic email account. The local Auth config enables email confirmation with a six-digit recovery code and a ten-minute expiry. It uses the [recovery template](templates/pilot-recovery.html). Build or run Flutter with `--dart-define=NGOBROL_ENABLE_PASSWORD_RECOVERY=true` to show **Forgot password?**. Open the local Mailpit dashboard and enter the emailed code in Flutter, then sign in with the new password.

Keep the recovery flag off for the older hosted pilot. Before enabling hosted recovery, obtain approval, apply the session migration, configure and verify the email template and delivery, and keep public signup disabled. A recovery-enabled app requires the session RPC. With recovery disabled, the client can verify against the earlier hosted Auth API until the migration is approved.

## Profile and onboarding

Migration `20261202004030` adds `GET /rest/v1/pilot_profiles` for the caller's own profile and `POST /rest/v1/rpc/save_pilot_profile`. Send `p_display_name`, `p_avatar` (`wave`, `leaf`, or `train`), `p_language` (`en` or `id`), and the current `p_notice_version` (`pilot-synthetic-v1`). Use a nickname of 2–32 letters, numbers, spaces, apostrophes, or hyphens, with at least one letter. Begin and end the nickname with a letter or number. Email addresses are rejected.

The RPC derives ownership from the live Auth session. It records the acknowledgement time at first save or after a version change. Editing or retrying with the same version preserves that time. HTTP 409 indicates an obsolete notice version and HTTP 422 indicates invalid profile fields. The database exposes profile reads only to the owner and accepts profile changes only through the RPC.

Build with `--dart-define=NGOBROL_ENABLE_PILOT_ONBOARDING=true` for local synthetic tests. The app prompts for the current pilot notice on first use and after a version change. The build flag defaults off for the older hosted pilot. The current notice and rules are a draft for synthetic testing. Owner-approved terms, retention practices, and server-enforced release gates for real user data belong to S5.

## Post and request a draft

Send the project publishable key in `apikey` and the player's Auth access token in `Authorization: Bearer …`.

| Endpoint | JSON inputs | Result |
| --- | --- | --- |
| `POST /rest/v1/rpc/create_pilot_post` | `p_topic_id`, `p_request_id`, `p_kind`, `p_body` | Returns the saved post. Reuse the same UUID for a retry. Reusing it with different content returns HTTP 409. |
| `POST /functions/v1/pilot-ai-draft` | `topic_id`, `request_id`, `source_post_ids` (1–6 distinct UUIDs) | Returns a draft ID and status. A repeated request returns the existing draft, and a new request during the same membership's 60-second cooldown returns HTTP 429. |
| `GET /rest/v1/pilot_ai_drafts?id=eq.<draft-id>` | Draft ID in the filter | Returns the status, original source IDs, and validated model and prompt metadata when ready. |

The Edge Function validates the bearer token with Supabase Auth and reads the selected sources with the caller's RLS permissions. A service-only RPC reserves one generation per request. The function checks and restores the source IDs before saving a `pending_review` draft. The development endpoint has a short inference deadline. After a failed request, wait for the cooldown and use a new request UUID. An interrupted `generating` reservation becomes `failed` when replayed after two minutes.

AI defaults to disabled. For synthetic development tests, set `NGOBROL_ENABLE_PILOT_AI=true` and `NGOBROL_HF_READ_TOKEN` in the function's secret environment. Use a token scoped to read the private [Ngobrol AI Space](https://huggingface.co/spaces/Bofandra/ngobrol-ai). The function uses Supabase's injected secret key for the reservation and draft writes. Configure hosted Auth settings and obtain deployment approval before enabling the pilot remotely. Use synthetic data until the privacy and moderation gates are met.

## Review a draft and publish a map

Apply the pilot migrations on the disposable development stack. Existing invitations default to `member`. An operator can set `pilot_topic_members.role` to `steward` for a specific topic and user. Members can inspect drafts, review decisions and map history. Stewards can record one decision per completed draft.

| Endpoint | JSON inputs or filters | Result |
| --- | --- | --- |
| `POST /rest/v1/rpc/read_pilot_graph_review` | `p_topic_id`, `p_draft_ids` | Caller role, requested draft decisions and current committed map. An empty map has base version 0. |
| `POST /rest/v1/rpc/review_pilot_draft` | `p_topic_id`, `p_draft_id`, `p_base_version`, `p_request_id`, `p_decision`, `p_rationale` | Saved decision. `accept` publishes the next version. `reject` and `request_revision` save the rationale. |
| `POST /rest/v1/rpc/read_pilot_graph_version` | `p_topic_id`, `p_version` | Immutable snapshot with its AI or member review and source references. |

Reuse the request UUID and payload for a retry. HTTP 409 covers stale versions, mismatched replays, and drafts already reviewed under a different request. HTTP 422 covers invalid changes or missing sources. Refresh before confirming a review against a new base. Publishing adds factors and relationships from the draft, with questions retained in the source draft.

The private transaction is `SECURITY DEFINER` with an empty search path. Only the authenticated invoker RPC is exposed through PostgREST. The private function checks the authenticated identity and locks the topic and steward membership before writing. Read policies reuse the topic membership restriction. Review records and versions have no client mutation grants. The proof of provenance uses immutable completed drafts and same-topic source IDs. Source text follows post access and availability. Reviewed drafts and reviewer accounts have audit references that require a retention workflow before deletion outside a full topic cleanup.

## Propose a map revision or restoration

| Endpoint | JSON inputs | Result |
| --- | --- | --- |
| `POST /rest/v1/rpc/create_pilot_revision` | `p_topic_id`, `p_request_id`, `p_base_version`, `p_kind`, `p_operations`, `p_target_version`, `p_rationale`, `p_source_post_ids` | Saves a pending proposal for the current version. An exact replay by its author returns the original proposal. |
| `POST /rest/v1/rpc/read_pilot_revisions` | `p_topic_id`, optional `p_before` proposal ID | Up to 20 newest proposals with their decisions. Use the last returned ID to retrieve older rows. |
| `POST /rest/v1/rpc/review_pilot_revision` | `p_topic_id`, `p_proposal_id`, `p_request_id`, `p_base_version`, `p_decision`, `p_rationale` | Saves a steward decision. `accept` atomically publishes the next version. |

An `edit` has 1–20 operations and a null target version. Use `update_factor`, `remove_factor`, `update_link` or `remove_link` with the canonical `id`. A `reverse` has null operations and an earlier version in the same topic as its target. For either kind, select 1–6 same-topic source posts. Revisions preserve original item IDs and source references. Publication history also identifies the proposal, author, cited posts, review and any restoration target.

The Flutter pilot checks `supports_revisions` from `read_pilot_graph_review`. It continues to handle the older invite-only API. Coordinate any approved deployment with the client update before the first member revision is published. Older clients expect the current snapshot to have an AI review. See the [revision contract](../docs/NEXT_SLICE_GRAPH_REVISION.md).

## Verify locally

The integration test signs in with two disposable Auth accounts. It creates and removes its own synthetic fixtures in the loopback stack and verifies topic isolation, stable review retries, competing publishes, malformed drafts, map history, password recovery, revoked sessions, and profile isolation and acknowledgement retries. With `NGOBROL_HF_READ_TOKEN` present, it calls the live Space with synthetic posts. Otherwise it uses a deterministic model response. The review tests use persisted drafts and run independently of inference.

```sh
python3 - <<'PY'
import json, os, subprocess

status = json.loads(subprocess.check_output(
    ['npx', '--yes', 'supabase@3.4.0', 'status', '-o', 'json'], text=True,
))
keys = ('API_URL', 'PUBLISHABLE_KEY', 'SECRET_KEY', 'ANON_KEY', 'SERVICE_ROLE_KEY')
env = {**os.environ, **{key: status[key] for key in keys if status.get(key)}}
subprocess.run([
    'npx', '--yes', 'deno@2.9.6', 'test', '--allow-env',
    '--allow-net=127.0.0.1:54321,bofandra-ngobrol-ai.hf.space:443',
    'supabase/tests/pilot_integration.ts',
], env=env, check=True)
PY
```

`supabase/tests/pilot_policies.sql` also checks grants, RLS and idempotency directly in a rolled-back transaction. Run it as `postgres` against the disposable local database after migrating.

The [Supabase pilot backend workflow](../.github/workflows/pilot-backend.yml) runs both suites with deterministic inference. Its upgrade check starts at `20261128235454`, publishes a synthetic AI graph, applies the forward migration in a rolled-back transaction, and verifies that the prior version and review are still readable. Run `supabase/tests/pilot_revision_upgrade.sql` against the disposable stack at that prior migration to repeat the upgrade case.
