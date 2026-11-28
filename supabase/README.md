# Invite-only pilot backend

Start a disposable local Supabase stack. The pilot migration creates its own tables for topics, memberships, posts and AI drafts. It leaves the offline demo and the legacy `demo_schema.sql` sandbox independent.

```sh
npx --yes supabase@3.4.0 start
```

Local Auth disables public sign-ups and anonymous sessions. An operator provisions Auth users, creates topics, and inserts topic memberships. A signed-in account can only read its memberships and the topics, posts and drafts that those memberships allow. Use Auth admin tools and an operator session for provisioning.

## Post and request a draft

Send the project publishable key in `apikey` and the player's Auth access token in `Authorization: Bearer …`.

| Endpoint | JSON inputs | Result |
| --- | --- | --- |
| `POST /rest/v1/rpc/create_pilot_post` | `p_topic_id`, `p_request_id`, `p_kind`, `p_body` | Returns the saved post. Reuse the same UUID for a retry. Reusing it with different content returns HTTP 409. |
| `POST /functions/v1/pilot-ai-draft` | `topic_id`, `request_id`, `source_post_ids` (1–6 distinct UUIDs) | Returns a draft ID and status. A repeated request returns the existing draft, and a new request during the same membership's 60-second cooldown returns HTTP 429. |
| `GET /rest/v1/pilot_ai_drafts?id=eq.<draft-id>` | Draft ID in the filter | Returns the status, original source IDs, and validated model and prompt metadata when ready. |

The Edge Function validates the bearer token with Supabase Auth and reads the selected sources with the caller's RLS permissions. A service-only RPC reserves one generation per request. The function checks and restores the source IDs before saving a `pending_review` draft. The development endpoint has a short inference deadline. After a failed request, wait for the cooldown and use a new request UUID. An interrupted `generating` reservation becomes `failed` when replayed after two minutes. The pilot has no review-publish or XP endpoint yet.

AI defaults to disabled. For synthetic development tests, set `NGOBROL_ENABLE_PILOT_AI=true` and `NGOBROL_HF_READ_TOKEN` in the function's secret environment. Use a token scoped to read the private [Ngobrol AI Space](https://huggingface.co/spaces/Bofandra/ngobrol-ai). The function uses Supabase's injected secret key for the reservation and draft writes. Configure hosted Auth settings and obtain deployment approval before enabling the pilot remotely. Use synthetic data until the privacy and moderation gates are met.

## Verify locally

The integration test signs in with two distinct disposable Auth accounts. It creates and removes its own synthetic fixtures in the loopback stack. With `NGOBROL_HF_READ_TOKEN` present, it calls the live Space with those synthetic posts. Otherwise it uses a deterministic model response.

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
