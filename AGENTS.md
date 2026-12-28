# Pepeunit client

The repository root is a Flutter app for web, Linux, macOS, Windows, Android and iOS. Reply to the user in Russian. Keep identifiers, code and these rules in English. Use the current code as the source of truth. Implement planned roadmap items only when the task names them.

## Architecture

- Follow an existing feature from its widget to its model, API adapter and tests. Group related behavior by feature. Keep domain rules, parsing, validation and transformations independent of widgets and transport. Examples include `lib/units/`, `lib/dashboards/`, `lib/federation/` and `lib/registry/`.
- `lib/main.dart` starts the app, wires platform services and declares `go_router` routes. `AppScope` exposes the shared `AppModel`. Keep account, instance and session state and cross-screen operations in the model. Keep transient input, focus and presentation state in the owning widget.
- Use the existing ports for storage, files and external I/O. `PlatformVaultStore` handles account storage. `KeyFilePort` handles key files. Use the injected `PepeunitApi` factory and shared HTTP client. Keep REST paths, request encoding and response decoding in `lib/api/`.
- Guard async results against disposed widgets, stale requests and changes of instance or account. Reuse the model's request counters and session checks. Cancel subscriptions and dispose controllers when their owner goes away.

## Navigation and UI

- Use `WorkspaceShell` in `lib/features/workspace/app_shell.dart`, `menuSections` in `lib/navigation/sections.dart` and the existing page and dialog components in `lib/features/workspace/`. Reuse `WorkspacePage`, `DetailLayout`, `DetailSection` and shared fields, switches, tables and selectors.
- Keep the dark theme, shared colors and text styles, OpenGost Type B for the UI and monospace for code. Use `CodeModal` and the viewers and editor in `lib/features/code/` for code, logs and notices. Keep text formatting logic in Dart helpers such as `lib/units/code_format.dart`.
- Adapt to the available width. Keep primary actions visible and allow labels and forms to wrap or scroll on narrow screens. Check both languages on a phone and a wide screen. Support keyboard, mouse and touch. Disable unavailable or busy actions and show actionable errors.
- Use `popOrHome` for Back and `openPick` / `givePick` for selections that return to an opener. Integrate dialogs with the existing Escape handling. Keep deep links and browser history working.
- Use project SVGs from `assets/icons/`. Put new icons in an existing category and list new asset directories in `pubspec.yaml`. Background artwork belongs under `assets/background/<theme>/`. Keep the shared background and respect reduced motion. Widget tests can use `PepeunitApp(background: false)`.
- Every SVG must be original project artwork, including generated work, or third-party artwork with a verified MIT license. This applies to commercial use and resale. Record the source, author, license and modifications for third-party work and retain required notices. Never copy, trace or derive an SVG from artwork with an unknown or non-MIT license.

## Access and API

- Use `guestPaths` and `menuSectionEnabled` in `lib/instances/network_view.dart` together with the route guard and shell. Guests see navigation and the instance selector. Only account sign-in and registration, documentation and About are available before a key is loaded.
- Generate or load the private key locally. Save a newly added instance address locally. Choosing a favorite or loading a key for a configured instance starts the session for that origin. Without a selection, contact only instances with an existing session for this account.
- Send the instance's own user JWT in `x-auth-token`. In 1.7, read `/instance`, `/error-codes` and icons after authentication. Use `version` from `/instance` and `backendCompatible` in `lib/api/backend_version.dart`. Respect the current account role, ownership and instance feature flags.
- Use `image_bin` for an embedded PNG and `IconStore` for reusable images. For 1.7, request up to 50 icons at a time with repeated `uuids` on `GET /icons`. Handle missing entries. `GET /icons/{uuid}` returns a single PNG.
- Use REST under `/api/v1` for user actions. Peer lookups use `POST /federation/{uuid}/search-users`, `search-units` and `list-unit-io`. The servers handle gRPC. In 1.7, read other users' Units and topics as summaries. Keep grant management via `/permissions` and visibility settings limited to compatible 1.6 sessions.
- Keep private keys, tokens and credentials out of logs, URLs and error details. Reuse `SecretVisibility` for secret fields.

## Languages, help and checks

- Provide Russian and English for every user-facing string. Use the locale helpers in `lib/locale/`. Use `LocalFailure(ru, en)` or `ApiException.local` for client errors and `describeFailure` to display failures. `ErrorCatalog` maps numeric server codes to names. Add both translations for new codes to `lib/locale/error_texts.dart`.
- Give actions short tips for newcomers. `HintHost` and `HintTarget` use `Library.tipKey` in `lib/library/library.dart`. Pair `tooltip/ru/<screen>.<action>.md` with the same file under `tooltip/en/`. Use `common.<action>.md` for shared actions. Link only to bundled articles.
- Keep the two `docs/<lang>/` trees and their `sidebar.json` entries aligned. Register new documentation directories in `pubspec.yaml`. Preserve article links, heading anchors and the `DocReader` history in `lib/features/library/`. Search and indexing helpers live in `lib/library/`.
- Format changed Dart files. Test domain rules with pure Dart inputs, model behavior with injected services and UI behavior with Flutter widget tests. Use `make test T=test/library_test.dart` for bundled documentation, `make test` for the suite and `make analyze` for static analysis.
