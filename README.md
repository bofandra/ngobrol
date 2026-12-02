# ngobrol. — The game that never ends

Ngobrol is a cooperative game for learning Systems Thinking through conversation. Start with the hermit crab discussion or bring a question of your own. The web playtest runs without credentials and keeps your topics, contributions, and provisional XP for the current session.

## Run the web playtest

Use Flutter **3.35.2** with Dart **3.9.0**, the versions used by CI.

```sh
flutter pub get --enforce-lockfile
flutter run -d chrome
```

For a release preview, serve the built files over HTTP.

```sh
flutter build web --no-web-resources-cdn
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/web
```

Open [the local preview](http://127.0.0.1:8080). After a successful draft PR workflow run, its **ngobrol-flutter-web** artifact will contain the same web files. Extract it and point the server at the extracted directory. See the [web playtest guide](docs/WEB_PLAYTEST.md) for the walkthrough, screenshots, and verification.

## Build Android for Internal testing

The offline Android playtest uses `com.bofandra.ngobrol` and targets API 36. Use Flutter 3.35.2, JDK 17, Android SDK 36, and NDK 28.2.13676358. The Android project pins AGP 8.13.2, Gradle 8.13, and Kotlin 2.3.0.

On the release Mac, the PKCS12 keystore lives at `~/.android/ngobrol/upload.p12` with alias `ngobrol-upload`. The login Keychain stores its password under `com.bofandra.ngobrol.android-upload`. Keep the keystore and its password available for future updates.

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
export NGOBROL_ANDROID_KEYSTORE="$HOME/.android/ngobrol/upload.p12"
export NGOBROL_ANDROID_STORE_PASSWORD="$(
  security find-generic-password -a "$USER" -s com.bofandra.ngobrol.android-upload -w
)"
flutter pub get --enforce-lockfile
flutter build appbundle --release --no-pub
unset NGOBROL_ANDROID_STORE_PASSWORD
```

The upload bundle is `build/app/outputs/bundle/release/app-release.aab`. See the [handover](docs/HANDOVER.md) for the release verification. Upload the signed bundle to the **Internal testing** track in Play Console.

For an invite-only pilot bundle, add `--build-number=2 --dart-define=NGOBROL_MODE=pilot --dart-define-from-file=.env.ngobrol.local.json` to the bundle command. Save the pilot artifact under a distinct name before rebuilding either mode.

## Build the offline Google Play candidate

Use the same Android upload signing settings and set both offline switches. The Dart app starts without account or backend initialization. The Android release manifest removes internet permission.

```sh
NGOBROL_ANDROID_OFFLINE=true flutter build appbundle --release --no-pub \
  --dart-define=NGOBROL_MODE=offline --build-name=0.1.0 --build-number=3
```

The **Profile** screen reads the bundled [offline privacy policy](assets/privacy/ngobrol-offline.txt). Google Play also requires the same policy at a publicly accessible URL and an accurate store listing. See the [release handover](docs/HANDOVER.md#google-play-offline-release-candidate) for verification and Play Console status.

## Optional Supabase sandbox

Use a dedicated development project with anonymous sign-ins enabled. Apply `supabase/demo_schema.sql` to that project. Shared sandbox posts are visible to authenticated sandbox players.

```sh
flutter run -d chrome \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Supply a publishable client key. The three built-in topics can share posts, and **Refresh shared posts** retrieves recent posts from other players. If sharing fails, the contribution is marked as kept on this device for the session. Topics you create, map votes, proposals, and XP are session data. See the [demo scope](docs/demo-scope.md) and [handover](docs/HANDOVER.md) for the current status of live sandbox verification.

## Run the invite-only pilot

Create a local, Git-ignored `.env.ngobrol.local.json` with `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Ask the operator for an invited email and password and membership in a test topic. Use synthetic discussion text during this pilot stage.

```sh
flutter run -d chrome \
  --dart-define=NGOBROL_MODE=pilot \
  --dart-define-from-file=.env.ngobrol.local.json
```

Pilot sessions use memory on Web and Android. Reloading the browser or restarting the app requires another sign-in. For local recovery with synthetic accounts, follow the [email-code setup](supabase/README.md#verify-session-and-recover-an-account). Public signup stays disabled.

For local Profile and onboarding tests, apply the [pilot profile migration](supabase/README.md#profile-and-onboarding) and add `--dart-define=NGOBROL_ENABLE_PILOT_ONBOARDING=true`. Use synthetic accounts. The pilot notice and tutorial can be reopened from **Profile**.

Find invited topics in **Discover** and use **Profile** to sign out. Open a topic, send a contribution, and select up to six posts for **Request AI draft**. Under **Review**, expand a source to read the original post. The graph review migration enables steward decisions with a rationale and lets members browse committed versions in **Living Map**. Use **Refresh topic** to see other members' latest posts, drafts, and published changes. When a request times out, use the same contribution, sources, or **Retry same review** while the topic stays open.

For a local release preview, build with the same defines and serve the result on loopback.

```sh
flutter build web --no-web-resources-cdn --no-pub \
  --dart-define=NGOBROL_MODE=pilot \
  --dart-define-from-file=.env.ngobrol.local.json --output=build/pilot-web
python3 -m http.server 8080 --bind 127.0.0.1 --directory build/pilot-web
```

See the [Supabase pilot guide](supabase/README.md) for operator provisioning and backend verification.

## Verify

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub
flutter build web --no-web-resources-cdn --no-pub
```

Project context starts in [AGENTS.md](AGENTS.md) and the [handover](docs/HANDOVER.md).
