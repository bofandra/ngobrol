# Decision log

Owner-confirmed versus proposed decisions are deliberately separate.

| ID | Status | Decision | Rationale |
|---|---|---|---|
| D01 | Owner confirmed | Name Ngobrol, informal Indonesian discussion | approachable |
| D02 | Owner confirmed | Multiplayer game for open topics; questions, answers, suggestions | learn systems thinking through play |
| D03 | Owner confirmed | AI maps discussion into causal diagrams; votes on factors/links; direct change proposals | visible, collaborative understanding |
| D04 | Owner confirmed | XP according to meaningful contribution, discussions never end based on participation | cumulative knowledge |
| D05 | Owner confirmed | Flutter + Supabase | final stack; supersedes earlier web/Node architecture in original DOCX |
| D06 | Implemented proposal | Separate feature branch and unmerged draft PR #1 | protect main, review first |
| D07 | Design proposal | Midnight navy, teal, gold, cozy game aesthetic; mobile-first | approachable and consistent with concept art |
| D08 | Design proposal | Human-gated canonical graph, votes not proof, evidence separately tracked | epistemic quality |
| D09 | Design proposal | Steward-based MVP review, versioned reversible changes | practical governance; validate |
| D10 | Design proposal | XP rules, caps, badges and thresholds | experiment; avoid farming |
| D11 | Implemented proposal | Offline playtest, seeded data, deterministic AI prompt, optional sandbox posts | runnable without external configuration |
| D12 | Open | Auth policy, public/private defaults, age/retention, stewards and appeal | pilot safety |
| D13 | Open | AI provider, model, prompt evaluation, cost and latency | requires testing and budget |
| D14 | Open | Hosting, app stores, team capacity, branding/trademark, localization | not yet committed |
| D15 | Implemented for P0, 2026-11-28 | Bundle the web renderer and game art and distribute the release files through draft PR CI | lets reviewers run the demo from a local server |
| D16 | Implemented for P0, 2026-11-28 | Pending proposals and relationship votes have separate controls | keeps causal agreement and changes to the diagram distinct |
| D17 | Owner confirmed, 2026-11-28 | Android application ID `com.bofandra.ngobrol` with a signed bundle for Internal testing | first Android release of the offline playtest |
| D18 | Owner confirmed provider, 2026-11-28 | Use Hugging Face Spaces for development AI. The private development Space uses Gradio ZeroGPU and a pinned Qwen model | provides a server-side endpoint for testing proposal generation with synthetic data. Pilot capacity is still open |
| D19 | Implemented locally, 2026-11-28 | Pilot topic memberships are provisioned by an operator. AI draft requests use selected posts and a per-request reservation | isolates topics and prevents concurrent retries from generating duplicate drafts. Self-service invites and human review UI are later slices |
| D20 | Implemented, 2026-11-29 | Enable the Flutter pilot with an explicit build mode and project-specific Auth storage | preserves the credential-free playtest and keeps pilot sessions isolated from demo sessions |
| D21 | Implemented locally, 2026-11-29 | Operator-granted stewards review whole AI drafts. Accept appends an immutable graph snapshot. Reject and request revision record a reason. A label collision requires revision. | Current drafts use label-based endpoints. Draft IDs and item positions give stable graph IDs, preserve provenance, and let reviewers make merge decisions explicitly when editing is available. The topic lock and expected version protect concurrent reviews. Pilot governance remains open. |
| D22 | Owner confirmed, 2026-11-29 | Hold the first public Google Play release for public multiplayer. Publish the standalone offline playtest privacy policy. | The signed offline candidate remains available for future local testing. The public multiplayer release needs its own verified data and safety disclosures. |
| D23 | Implemented locally, 2026-12-02 | Human graph revisions have a separate proposal and review origin. Reversal publishes a historical snapshot as a new version and preserves prior versions. | Preserve canonical IDs, source lineage, expected-base checks, and shared topic serialization. The Flutter client handles the prior AI-only protocol. Hosted rollout requires a client update before the first human publication. |
| D24 | Release controls proposed, 2026-12-02 | Review changes through PRs with Flutter and disposable Supabase checks. Track candidate evidence by environment and exact Git SHA, and require owner approval for production. | The local tests cover existing AI graph migration and Auth behavior. GitHub branch protection, staging and production permissions still require owner review. See the [release evidence sheet](PUBLIC_BETA_RELEASE_EVIDENCE.md). |
| D25 | Implemented locally, 2026-12-02 | Offline and invite-only pilot share navigation, theme and discussion contracts. Show the active mode in the shell. Pilot Profile provides sign-out, and its navigator is scoped to the signed-in account. | Keep the offline session and invited multiplayer behavior explicit. Disposing the account's navigator closes open topic and review dialogs when the session ends. |
| D26 | Implemented locally, 2026-12-02 | Pilot sessions stay in app memory on Web and Android. Require a password session from a confirmed invited account for the pilot API. Use a separate six-digit email code for recovery with the client feature disabled by default. | Reloading Web or cold-starting Android requires a new sign-in. Look up the server-side session to enforce revocation. Recovery credentials are isolated from the signed-in client. Hosted template, mail delivery and migration require approval. |
| D27 | Implemented locally, 2026-12-02 | Store the invited player's nickname, preset avatar, language and pilot notice acknowledgement in an owner-only profile. Record the notice version and acknowledgement time on the server. | Presets avoid image uploads. The English and Indonesian onboarding and Profile flows use the same draft notice version for synthetic testing. Published terms and any use of real data still require approval. |

Do not treat proposed design numbers or illustrative artwork as final. Append new decisions with date, alternatives, rationale and owner approval where material.
