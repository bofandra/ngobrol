# Ngobrol project handover

Updated 2026-12-02. [PR #1](https://github.com/bofandra/ngobrol/pull/1) merged the Flutter demo and [PR #2](https://github.com/bofandra/ngobrol/pull/2) merged the public beta plan. The local S0/S1 and NGB-020–022 checkpoints are on `codex/public-beta-readiness`.

## Start here

Read [AGENTS.md](../AGENTS.md) and the [web playtest guide](WEB_PLAYTEST.md). The guide includes the four core screens, the product mockups, and a release walkthrough. Use the [README](../README.md) to build or serve the artifact locally.

Product context lives in the [vision](PRODUCT_VISION.md), [game design](GAME_DESIGN.md), [PRD](PRD.md), and [UI design](UI_UX_DESIGN.md). Engineering context lives in the [architecture](ARCHITECTURE.md), [decisions](DECISIONS.md), [demo scope](demo-scope.md), and [roadmap](ROADMAP.md).

## Current playtest

The credential-free release supports illustrated Discover, local topic creation, Talk, a signed causal diagram, per-relationship votes, pending proposals, Insights, and Profile. The session retains created topics, contributions, votes, proposals, and provisional XP until the app restarts. The facilitator provides a deterministic prompt. The shell diagram illustrates hypotheses with no feedback loop.

The optional Supabase code shares posts across the three seeded topics. It displays acknowledged rows immediately, reconciles refreshes by post ID, and keeps failed submissions locally. Local PostgreSQL verified the sandbox SQL with two identities. The Ngobrol Supabase project is verified, and the shared-post schema is still local.

## Milestones

### Baseline verification

- Reviewed the draft PR, original Drive design document, and repository mockups. Flutter 3.35.2 with Dart 3.9.0 resolved the pinned Supabase Flutter dependency.
- The original source failed analysis, test compilation, and the web build at a missing parenthesis in the proposal dialog. The syntax fix and dependency lock are in commit `0fa282a`. After that fix, Chrome rendered the baseline at 360 × 800 and 1280 × 900 before restyling.
- The baseline relied on network fonts. Repeating the initial browser check with external requests blocked rendered many labels blank.

### Gameplay and UI

- Added original topic illustrations, a full-screen form, a compact composer, signed edges, and a keyboard-accessible relationship list. The session model keeps proposals pending and associates shared requests with their originating topic.
- Added eight regression tests covering search, validation, voting and withdrawal, topic revisit, proposal handling, session XP, simulated keyboard insets, and shared-response ordering and fallback.
- Bundled the app fonts, causal arrow glyphs, and Flutter's startup font to support the release without external requests.

### Release verification

- `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub`, `flutter test --no-pub`, and `flutter build web --no-web-resources-cdn --no-pub` succeeded on Flutter 3.35.2 and Dart 3.9.0. All eight tests passed. The build reports Flutter's existing Cupertino icon tree-shaking warning.
- Chrome completed the full offline walkthrough at 360 × 800 and 1280 × 900 with external requests blocked. Search, creation, narrow composition, topic revisit, keyboard vote activation and withdrawal, pending proposals, and XP passed. The final screens and comparison are in the [playtest guide](WEB_PLAYTEST.md).
- Isolated PostgreSQL 14 verified an authenticated insert with a returned ID, a read and write by a second identity, and rejection of unauthenticated reads and mismatched author IDs. The Auth claim was stubbed. The separate fake-backend tests verify one local award on repeated submission and deduplication of acknowledged rows by ID.
- The draft PR workflow is configured to package the static release. GitHub blocked the first job before execution because the account is locked for billing. The local build and archive are verified. [GitHub Actions run](https://github.com/bofandra/ngobrol/actions/runs/46093342723)
- Hosted web preview, durable multiplayer and in-app AI are later roadmap milestones. Android and development AI progress are recorded below.

Review the draft PR and the release screenshots before deciding where to host a preview. Update this handover after each milestone with the change, verification evidence, and the next open item.

## Milestone Android Internal testing

The Android host for `com.bofandra.ngobrol` is part of `feat/flutter-demo` and draft PR #1. Its launcher label and icon follow the web playtest. The Android release targets API 36 and uses a dedicated `ngobrol-upload` signing configuration. The PKCS12 file and its Keychain password were provisioned locally. This is version `0.1.0`, version code `1`, for the owner to upload to Play Console Internal testing.

- Locked dependency resolution, `flutter analyze --no-pub`, all eight Flutter tests, and the no-CDN Web build passed. The Android release build used Flutter 3.35.2 and JDK 17. A release bundle build with its signing environment removed failed at `checkReleaseSigning`.
- Bundletool 1.18.3 validated the signed AAB and its package, version, min SDK 24, target SDK 36, and 16 KB bundle alignment. Native ELF load segments for ARM64 and x86-64 and ZIP alignment for the universal APK passed. The APK and AAB both use the dedicated upload certificate.
- Release SHA-256 is `b14c5df8cc6d7128fb539e3b84e15ee827ab5ac1966e7b2f81b700389fa7434b`. Upload certificate SHA-256 is `C0:B1:B5:2F:95:D0:35:1F:98:A0:5C:5B:95:87:2E:C9:4D:1F:20:82:B2:8C:42:40:B9:E7:88:4C:1A:56:A7:12`.
- The AAB-generated APK passed the offline playtest on Android 15 (API 35, 4 KB pages). The walkthrough created a topic, posted with the Android keyboard open, voted and withdrew, submitted a pending proposal, and confirmed 25 XP in Profile. Discover, Talk, and Map rendered inside the system bars.
- The same APK passed the offline walkthrough on Android 16 (API 36, 16 KB pages). The app created a topic, posted with the Android keyboard visible, voted and withdrew, kept the proposal pending, and showed 25 XP in Profile. The status and navigation bars stayed visible without covering the app controls.
- The build is ready for the owner to upload as `app-release.aab` to Internal testing. Use the [Android build instructions](../README.md#build-android-for-internal-testing) to reproduce it with the local upload key.

## Branch consolidation

- Fast-forwarded `feat/flutter-demo` to include Android commits `76af2dc` and `b217b8e`. Use draft PR #1 to review the web and Android demo before merging to `main`.
- Rechecked the combined branch on Flutter 3.35.2 and Dart 3.9.0. Locked dependency resolution, analysis, all eight tests, and the no-CDN web build passed. The web build still reports the Cupertino icon tree-shaking warning. Android bundle and emulator results are recorded above.

## Private AI development and release readiness

- Created the [private Ngobrol AI Space](https://huggingface.co/spaces/Bofandra/ngobrol-ai) on Gradio ZeroGPU. Its [`/draft` source](../ai/space/README.md) pins Qwen2.5 1.5B Instruct and validates structured factors, signed links and questions against supplied post IDs. The Space is for synthetic discussions. Flutter still uses the offline simulator.
- Verified the live Space returned two factors, one signed link and one question for an Indonesian school-traffic fixture. The API returned 404 without a token and rejected an empty discussion. Local validation also rejected unknown source IDs, dangling links and duplicate factor names. This smoke test covers the endpoint and schema. Model quality and load testing remain open.
- The release remains an offline playtest. Re-ran the four Flutter checks on 3.35.2 and Dart 3.9.0. All eight tests and the no-CDN build passed with the existing Cupertino icon warning. The signed Android bundle still matches its recorded SHA-256. Upload and installation through Play Console Internal testing have not been verified. [GitHub Actions](https://github.com/bofandra/ngobrol/actions/runs/46149084324) still reports a billing lock before the build step starts.
- The following milestones cover initial Supabase and AI integration. Canonical graph versioning, idempotent server-side XP, moderation, retention and abuse controls remain open.

## Supabase project verified

- The [Ngobrol dashboard](https://supabase.com/dashboard/project/fygkrwioduyqnwrewmpd) reported Healthy. The publishable key returned HTTP 200 from Auth health and settings. Email sign-up was enabled and anonymous sign-in was disabled. The public schema contained no tables or views, `demo_posts` returned `PGRST205`, and no Edge Functions were deployed.
- The local, Git-ignored `.env.ngobrol.local.json` contains the hosted project URL and publishable key for Flutter `--dart-define-from-file`. The offline playtest needs no config file. The hosted check was read-only.

## Invite-only backend slice

- Added local [pilot migrations and verification guide](../supabase/README.md) for operator-managed topic memberships, durable posts and AI drafts. PostgreSQL enforces topic isolation. Repeated post requests return the same saved ID. A repeated AI request reuses the existing draft and cannot start a second model call.
- The draft handler verifies the caller with Supabase Auth, reads selected sources under RLS, validates the private Space output and stores its model, prompt and original source IDs with `pending_review` status. AI defaults to disabled and the current Flutter app still uses its offline facilitator.
- Passed policy and idempotency tests on isolated PostgreSQL 16 and on local Supabase PostgreSQL 17. Two real GoTrue Auth sessions exercised the Data API and Deno handler with a deterministic model and then the live Space using only synthetic text. Both passes verified cross-topic denials, concurrent retries, retained provenance and service-only draft writes. The full Supabase CLI stack stalled while pulling an additional Docker image. Local verification used the cached PostgreSQL, Auth and PostgREST containers with a loopback gateway, outside the managed Edge Runtime.
- Flutter 3.35.2 and Dart 3.9.0 locked dependency resolution, analysis, all eight tests and the no-CDN web build passed. The build still reports the Cupertino icon warning.
- Flutter pilot UI, human review and version publishing, moderation and retention remain open.

## Hosted pilot deployment

- With owner approval, deployed migration `20261128141141` and `pilot-ai-draft` from `9229b5d` to the dedicated Ngobrol project. The Dashboard SQL Editor applied the migration transactionally and recorded it in the [migration history](https://supabase.com/dashboard/project/fygkrwioduyqnwrewmpd/database/migrations). The Dashboard Edge editor deployed a type-checked single-file version of the three source modules. The function validates user tokens in its own handler.
- Hosted Auth reports public sign-up and anonymous sign-in disabled. The hosted Data API rejects publishable-key-only reads of all four tables. Hosted SQL tests passed cross-topic isolation, replay, and service-only draft writes using two synthetic Auth identities in a rolled-back transaction. Two real Auth sign-ins and AI generation were tested locally in the preceding milestone.
- On initial deployment, the [managed Edge Function](https://supabase.com/dashboard/project/fygkrwioduyqnwrewmpd/functions/pilot-ai-draft/details) returned HTTP 204 for preflight, 405 for GET, and 503 with `pilot_ai_disabled` for POST. Activation is recorded below.
- Re-ran locked dependency resolution, Flutter analysis, all eight tests and the no-CDN web build on Flutter 3.35.2 and Dart 3.9.0. All passed. The build still reports the Cupertino icon warning.

## Hosted AI activated and tested

- Reused an existing Hugging Face token at the owner's request. It can read the private Ngobrol Space and has no repository write permission. Its read scope includes other account resources. Stored the token in the project's encrypted `NGOBROL_HF_READ_TOKEN` secret and enabled `NGOBROL_ENABLE_PILOT_AI`.
- Two genuine hosted Auth logins passed. Both accounts could see the shared post, access across the private topic boundary was denied, and concurrent post retries returned a single ID. The hosted function denied a request without a session and rejected a cross-topic source.
- The managed function called the real Space with synthetic Indonesian posts and stored a `pending_review` draft with two factors, one signed link, one question, and the original post IDs. Concurrent inference requests returned the same draft ID. A conflicting replay, cooldown bypass, private draft read, and direct client update were denied. The two synthetic accounts and two test topics were removed after verification.
- Keep the hosted workflow limited to synthetic data until the privacy, moderation and retention gates are satisfied. Human draft review, map publishing and XP remain open.

## Flutter invite-only pilot

- The [pilot build mode](../README.md#run-the-invite-only-pilot) supports invited email/password sign-in, topic lists under RLS, persistent posts, selected-source AI requests, draft status and original source posts. It uses separate Auth session storage from the optional anonymous sandbox. The operator still provisions access, and participants refresh to see other users' changes.
- Flutter 3.35.2 and Dart 3.9.0 locked resolution, analysis, 10 tests, and the offline and pilot no-CDN web builds passed. Both builds retain the existing Cupertino font warning. The local Web preview rendered the invited sign-in form and validated an empty submission.
- The Flutter repository passed a two-account integration smoke test with local Supabase Auth and PostgREST, the Deno edge handler and a deterministic AI fixture. It verified private-topic isolation, post retry deduplication, durable shared posts, draft replay, source visibility and sign-out. Hosted inference against the real Space was verified separately in the preceding milestone.
- Built `build/pilot-android/ngobrol-pilot-0.1.0-2.aab` for Android target API 36. Bundletool verified package `com.bofandra.ngobrol`, version code `2`, and the release Internet permission. The AAB signature uses the existing upload certificate. The AAB-generated APK installed on an API 36 emulator with 16 KB pages and rendered the invited sign-in screen. Play Console upload and track installation remain unverified. The pilot bundle SHA-256 is `883906997e061df760406983f66eeee36de1fd643e012478ff03c7ae166072ae`.

## Human review and graph publication

Implemented locally in `5ace8c5` on `feat/flutter-demo`. Draft [PR #1](https://github.com/bofandra/ngobrol/pull/1) remains open. The last remote workflow passed for the prior checkpoint `01cd38e`. The graph review migration has only been applied to the disposable local stack. [Remote workflow](https://github.com/bofandra/ngobrol/actions/runs/46203231488)

- In the pilot room, **Review** shows draft factors, signed relationships, uncertainties, changes against the current base, and expandable original posts. A steward confirms an accept, reject or revision request with a rationale. The room offers a same-request retry after an ambiguous response and a refresh action after a stale version. **Living Map** shows published hypotheses, source posts, decision history, and previous versions. A map without a directed cycle is labeled accordingly.
- Migration `20261128235454` adds an operator-granted steward role, immutable reviewed draft records and graph snapshots. A topic lock serializes reviews. Publish validates sources and draft-local endpoints, then saves the decision and version atomically. Existing memberships default to member. Accepted drafts add whole sets of factors and relationships, with stable IDs derived from the draft and item ordinal. Label collisions require a revision. See the [API boundary and provisioning guide](../supabase/README.md#review-a-draft-and-publish-a-map).
- Verified on Flutter 3.35.2 and Dart 3.9.0. `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub`, `flutter test --no-pub` with all 14 tests, and both offline and pilot `flutter build web --no-web-resources-cdn --no-pub` builds passed. Both builds retained the existing Cupertino font tree-shaking diagnostic.
- On disposable Supabase PostgreSQL 17.12, the policy SQL passed and the CLI advisors reported no warning-level findings. Both Deno tests passed using two genuine local GoTrue sessions, PostgREST, a loopback gateway and deterministic AI. The suite covers membership and role revocation, client write denials, review with inference disabled, validation rollback, exact replay, competing publications, and history. See [GR01–GR12](NEXT_SLICE_GRAPH_REVIEW.md#acceptance-tests).
- Chrome verified the release builds over loopback with external requests blocked. At 390 × 844 and 360 × 800, a steward published from Review, a member inspected the original post, and refresh exposed the committed map. A second publish through the authenticated RPC let the member open version 1 and return to version 2 at 1280 × 900. The credential-free build opened Talk and Map at 360 × 800. [Mobile Review](playtest/graph-review-mobile.webp) · [Mobile Living Map history](playtest/living-map-mobile.webp)
- Open gates include explicit graph edits and reversals, server-owned XP, and a retention workflow for draft and reviewer references. Pilot maps use an accessible relationship list, and other players refresh manually. Android release packaging and hosted migration verification are pending for this slice.

## Google Play offline release candidate

On November 29, 2026, the owner chose to hold the first public Play release for public multiplayer. Play Console confirmed that `com.bofandra.ngobrol` is available. The app creation form was prepared in the browser. App registration and bundle submission remain pending.

- The local candidate uses explicit offline mode, puts the privacy policy in **Profile**, and explains that session progress resets. The Android release manifest strips internet permission. Its store draft describes the local game and its simulated facilitator.
- Signed bundle `build/public-playtest/ngobrol-google-play-0.1.0-3.aab` is version `0.1.0`, build `3`. Bundletool 1.18.3 checked the package, target API 36, min SDK 24 and 16 KB alignment. The signed artifact uses the existing upload certificate, contains the policy, and has no internet permission. The ARM64 and x86-64 native libraries passed 16 KB ELF checks. SHA-256 is `fd1cb83ff49f85c8fd9836251b1b1acd20d76f99f95b15010399c87c20b47f8e`.
- Locked Flutter resolution, analysis, all 15 tests, and the no-CDN web build passed with Flutter 3.35.2 and Dart 3.9.0. See the branch reconciliation below for the December 2 Android installation check.
- Store listing copy, an icon, a feature graphic, and three captured phone views of the offline Flutter experience are staged locally in `build/public-playtest/store/`.
- The owner approved a standalone public policy for the offline playtest. Sites reports a successful public deployment. An unauthenticated HTTPS request returned 200 and all five policy paragraphs matched the bundled copy. [Offline privacy policy](https://ngobrol-offline-privacy.loosestoat3.chatgpt.site)
- Public multiplayer needs moderation, account and topic access controls, and retention and deletion behavior before collecting public data. The Play submission needs a multiplayer-specific privacy policy and Data safety answers based on the actual release. [Google Play User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311)

## Explicit graph revisions — preview foundation (2026-11-29)

- Added `lib/pilot_revision.dart` and five synthetic unit tests in `test/pilot_revision_test.dart` (commits `e11e53b`, `f751876`). The preview edits or removes existing canonical factors and links and restores historical snapshots in memory. It preserves the current graph, existing source references, and IDs. UI and server integration remain open.
- The proposed RPCs, AI and human publication origins, shared topic lock, exact replay, and RV01–RV14 acceptance gates are in the [revision and reversal contract](NEXT_SLICE_GRAPH_REVISION.md).

## Branch reconciliation (2026-12-02)

- Merged GitHub checkpoint `45031c0` into the local feature branch at `9fac185`, preserving the graph revision preview and the Android offline candidate, privacy policy, and Play release decision. Resolved overlapping handover additions and assigned a distinct decision ID to the graph revision proposal.
- Flutter 3.35.2 and Dart 3.9.0 passed locked dependency resolution, analysis, all 20 tests, and the no-CDN web build. The tests include five graph revision previews and the offline privacy widget test. The web build retains the existing Cupertino font diagnostic.
- The December 2 Android check installed and launched a locally test-signed APK generated from the exact `0.1.0+3` upload bundle on Android 16 (API 36, 16 KB pages) with Wi-Fi and mobile data disabled. Discover, Talk, Living Map, and the bundled privacy policy in Profile opened. Play Console installation remains unverified.

## Public beta S0 and S1

Code and test checkpoint `efd3849` on `codex/public-beta-readiness`, based on `7c35534b66ec31ad9c87e5d1bae5b037a72ebf26`. See the [readiness plan](PUBLIC_BETA_READINESS_PLAN.md) and [release evidence sheet](PUBLIC_BETA_RELEASE_EVIDENCE.md).

- **Baseline and modes (NGB-001–002).** The exact merged plan commit passed locked Flutter resolution, analysis, 20 tests, and no-CDN offline and loopback pilot Web builds on Flutter 3.35.2 and Dart 3.9.0. The credential-free demo, optional sandbox, and invite-only pilot are separate runtime modes. Baseline migrations were `20261128141141` and `20261128235454`. The existing offline AAB `0.1.0+3` matched its recorded SHA-256.
- **Hosted API probe.** Auth health and settings returned 200. Public signup and anonymous sessions are disabled. The pilot posts endpoint denied publishable-key-only reads. The graph versions and revision endpoints returned `PGRST205`. The pilot AI endpoint returned 405 to GET. Hosted migration history was unavailable with the connected account permissions. These probes exercised the public interface without creating users, reading discussions, or invoking inference.
- **Player and steward flow (NGB-010–014).** Members can propose edits and explicit removals against the current version or propose restoring a historical version. The form shows before/after and source posts. Stewards record a decision and rationale. Accept publishes an immutable version with AI or member review provenance. Ambiguous responses can be retried with the original request ID. A stale proposal stays visible and players can make a new proposal against the refreshed base.
- **Migration and RLS.** Forward migration `20261201232520` adds proposal and decision tables, same-topic foreign keys, read-only client grants, and a distinct human origin. Existing AI and human writers take the same topic lock. PostgreSQL 17.12 passed the migration sequence from an empty pilot schema and the upgrade from a populated AI map. Policy SQL and both Deno tests passed on the local Supabase Auth and PostgREST stack with two distinct accounts and deterministic inference. Tests covered invalid targets and sources, exact replay, role revocation, concurrent AI/human publication, and restoration. Supabase CLI advisors and schema lint passed at warning level.
- **CI and release controls (NGB-003–005).** The backend workflow covers fresh migrations, policy SQL, Auth integration and upgrade. Actionlint passed. The GitHub-hosted workflow run and required checks remain unverified. The fresh Supabase CLI bootstrap stalled pulling its Realtime initialization image locally. Fresh schema and policy checks used disposable Supabase PostgreSQL with the platform Auth helpers. Auth integration ran on the loopback stack using cached Auth and PostgREST containers. Staging and production controls in the release evidence sheet are proposals.
- **Flutter candidate.** Locked resolution, analysis, all 21 tests, and offline and pilot no-CDN Web builds passed with Flutter 3.35.2 and Dart 3.9.0. Both Web builds retained the existing Cupertino icon tree-shaking diagnostic. The mobile widget test covered edit preview, review, exact retry, history and preparing a restoration.
- **Offline browser.** Chrome at 360 × 800 and 1280 × 900 passed topic search and creation, the hermit crab conversation, vote and withdrawal, a pending proposal, and Profile XP with external requests blocked.
- **Pilot browser.** Chrome at 360 × 844 and 390 × 844 used two local Auth accounts with external requests blocked. A member examined the diff and submitted an edit, a steward reviewed the cited post and published version 2, and the member proposed restoring version 1. A separate steward review published the restoration as version 3.
- **Android candidate.** The loopback pilot build `build/beta-android/ngobrol-pilot-loopback-0.1.0-4.aab` was signed locally on JDK 17. Bundletool 1.18.3 verified package `com.bofandra.ngobrol`, min SDK 24, target SDK 36, page alignment of 16 KB and the Internet permission. Its SHA-256 is `f7f1a83fa295474d6539126ad564f748637c5c4ca5a482303f07b8bf813ce4e0`. The generated APK installed on the API 36, 16 KB emulator, signed in with a synthetic account and opened the invited room with Living Map navigation. Play Console installation remains unverified.

## Public beta S2 shared app shell

NGB-020 code checkpoint `bdc4072` uses [shared navigation](../lib/app_shell.dart) and [discussion types](../lib/discussion.dart). Discover and Profile use the same shell. Topic rooms place Talk and Living Map first, with Insights for the playtest and Review for the pilot. The header shows the active mode. The sandbox label scopes synced posts, and the offline playtest discloses session-only progress.

- Pilot Profile provides sign-out and describes where to find invitations. It displays neither email nor session XP. The authenticated navigator belongs to the current account, so session loss or account changes close topic views and review dialogs.
- The shared topic type carries ID and title. Both composers use the same post kinds and length validation. The pilot repository still fetches invited topics and uses its existing authorization and persistence.
- Flutter 3.35.2 and Dart 3.9.0 passed locked resolution, analysis, all 22 widget and unit tests, and both no-CDN Web builds. Tests include dismissal of an open steward review on sign-out and the existing compact offline composer check. Web builds retained the Cupertino icon diagnostic.
- Chrome verified offline search, topic creation, contribution, votes, proposals, and Profile at 360 × 800 and 1280 × 900. The invite-only build passed Discover and Profile navigation, graph edit and restore, and Profile sign-out with two Auth accounts at 360 × 844 and 390 × 844. Both runs blocked external requests.
- Local PostgreSQL policy SQL and both Deno checks passed with two distinct Auth sessions. This slice adds no migrations. Android was last verified in S1, and this checkpoint was verified on Web and in Flutter tests.

## Public beta S2 session and recovery

NGB-021 code checkpoint `a3de20f` on `codex/public-beta-readiness`.

- The pilot checks the session before opening private screens, on foreground resume, and every 30 seconds in the foreground. Failed verification clears the navigator with private routes. The client refreshes expiring credentials through Supabase and offers reconnect or sign-in when necessary.
- Migration `20261202002133` checks the Auth session, verified email and password sign-in before granting pilot data access. It protects membership-dependent reads and writes and both graph review paths. Recovery sessions can update their password in Auth. They cannot read invited topics.
- Pilot sessions stay in memory on Web and Android. The client clears its old pilot-specific persisted session on startup. Reloading a browser or restarting the app requires sign-in. The offline release remains credential-free.
- The optional **Forgot password?** flow uses a six-digit code with a ten-minute expiry in the local email template. After reset, the account signs in with the new password. The recovery flag defaults off. Hosted recovery requires the session migration, verified email and delivery configuration, and approval. Public signup remains disabled.
- On Flutter 3.35.2 and Dart 3.9.0, locked resolution, analysis and all 24 tests passed. Tests cover a revoked session with a steward dialog open and invalid-code handling. Both no-CDN Web builds passed with the existing Cupertino font diagnostic. No Android package was built for this slice.
- PostgreSQL 17.12 policy SQL, CLI lint and advisors, and both Deno tests passed. The two-account API suite verified direct read/write denial after logout, unavailable revoked refresh tokens, one-time code redemption, and invalidation of the old password and session. Existing topic isolation and graph idempotency checks also passed.
- A separate GoTrue fixture rejected login before the invited email was confirmed. With a 45-second test token, Auth rejected the expired token and a refresh restored active pilot access.
- Chrome at 390 × 844 used GoTrue and a disposable SMTP capture with the checked-in template. It recovered an invited synthetic account, signed in with the new password, found no persisted pilot session token, and closed an open room after server-side revocation. Chrome also passed the offline walkthrough at 360 × 800 and 1280 × 900 with external requests blocked. Hosted SMTP and the GitHub-hosted workflow remain unverified. See the [local setup](../supabase/README.md#verify-session-and-recover-an-account).

## Public beta S2 profile and onboarding

NGB-022 code checkpoint `16ff101` on `codex/public-beta-readiness`.

- Invited players choose a nickname, one of three preset avatars, and English or Indonesian. The first-use form explains Talk and Living Map and asks players to acknowledge the current draft privacy notice and rules before entering Discover. Profile provides editing and lets players reopen the notice and guide. The language preference localizes onboarding, Profile, and primary navigation. Older review and recovery views still contain English strings.
- Migration `20261202004030` adds `pilot_profiles`. SQL validates nicknames, supported languages, avatar IDs, and the current notice version. RLS exposes only the caller's profile. The RPC records acknowledgement timestamps on the server and preserves them on retries and preference edits. Auth email stays out of the profile table and display.
- The `NGOBROL_ENABLE_PILOT_ONBOARDING` build flag defaults off. The UI acknowledgement is for synthetic local testing, and public terms, retention and data collection gates remain in S5. The migration and option have not been rolled out to the hosted pilot.
- Flutter 3.35.2 and Dart 3.9.0 passed locked resolution, analysis, all 26 tests, and the no-CDN offline and onboarding-enabled pilot Web builds. Tests cover missing acknowledgement, invalid aliases, language restoration after sign-in, and an obsolete notice version. Both builds retained the Cupertino icon diagnostic. No Android package was built.
- PostgreSQL 17.12 policy SQL, CLI lint and advisors, and both Deno tests passed. Two real local Auth accounts verified concurrent replay, validation, profile isolation, restricted timestamps, and denial under recovery and revoked sessions.
- Chrome at 390 × 844 used a real local invited account. It switched from English to Indonesian during setup, required acknowledgement, opened Discover, edited the profile, and restored the saved language and nickname after sign-out and sign-in. The offline walkthrough also passed at 360 × 800 and 1280 × 900. Browser tests blocked external requests.

### Next task

Begin NGB-023, topic creation and initial membership for eligible invited accounts. Keep signup disabled and use synthetic data. Public beta remains **NO-GO** while access, moderation, retention, operations and distribution gates remain open.
