# Composing and Configuring an App

## Goal

You read an app, change what it is or how the shell behaves for it in the one file that owns that, add or remove a platform and prove it boots, and create a third app with one command.

## Prerequisites

- A full checkout that builds — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- How the shell boots and what it resolves from an app: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).
- The rules this guide serves: RULE-80 (everything per-app lives in `apps/<id>/`), RULE-82 (platform differences are read from `PlatformFacts`), RULE-83 (every declared platform is reproducible and boots) — [`../reference/01_rules.md`](../reference/01_rules.md).

---

## 1. Read an app in five minutes

An app is four plain Dart files and a pubspec. Nothing is generated.

| File | Holds |
|:--|:--|
| `apps/<id>/lib/app/app_profile.dart` | `const AppProfile appProfile`: what the app is and how the shell behaves for it |
| `apps/<id>/lib/app/app_hooks.dart` | `const ShellHooks appHooks`: code run at fixed points of the boot |
| `apps/<id>/lib/di/injection.dart` | which packages the app composes, in DI order |
| `apps/<id>/lib/main.dart` | `runShellApp(profile: appProfile, hooks: appHooks, configureDependencies: configureDependencies)` |

Start with `apps/mobile/lib/app/app_profile.dart`: it is short and commented. The app's `.gitignore` says which runners are generated (section 5); `test/di_smoke_test.dart` and `integration_test/boot_test.dart` prove the app boots.

## 2. The profile

`AppProfile` (`platform/core/lib/src/kernel/profile/app_profile.dart`) has five required fields and five optional sections.

| Field | Meaning |
|:--|:--|
| `id`, `name` | the folder name, and the title shown to the user |
| `flavors` | the subset of `Flavor.dev`, `Flavor.staging`, `Flavor.prod` the app builds |
| `platforms` | `Map<AppPlatform, PlatformFacts>`: where the app runs and what each platform enables |
| `sslPinning` | `SslPinningPolicy`: one decision per flavor |
| `env` | `EnvRule(key:, value: String.fromEnvironment('KEY'), requiredIn: {Flavor.prod})`; the boot stops (`P03`) if a required key is empty |
| `display`, `router`, `locale`, `theme`, `network` | optional tuning; each has defaults |

`PlatformFacts` sets only what differs from the defaults:

| Field | Default | Other values |
|:--|:--|:--|
| `splash` | `SplashMode.dart` | `SplashMode.native`: the native splash stays until the boot ends |
| `orientation` | `OrientationPolicy.phonesPortrait` | `free`, `portrait`, `landscape` |
| `deepLinks`, `push` | `true` | `false`: the shell logs one line and initialises nothing |
| `window` | none | `WindowFacts(initial: SizeSpec(1440, 900), min: ...)`; needs the `configureWindow` hook (`P05`) |
| `secureStorage` | `SecureStoragePolicy.required` | `memoryFallback`: keep secure values in memory when the OS has no keyring (a Linux session) |

A platform missing from `platforms` stops the boot (`P01`). A flavor missing from `flavors` stops it (`P02`).

The optional sections, each a const class you can type and let the IDE list:

- `DisplayProfile`: `designSize`, `textScaleMax` (2.0 to 4.0, RULE-38), `scale` per window class — [`11_design_system.md`](11_design_system.md).
- `RouterProfile`: `entry` (`EntryPolicy.firstLaunch`, `always`, `never`) and `fallbackPath`.
- `LocaleProfile`: `supported`, `fallback`, `initial` — [`09_localization_theming.md`](09_localization_theming.md).
- `ThemeProfile`: `mode` and a palette override per `PaletteToken` for `light` and `dark`.
- `NetworkProfile`: the three timeouts, extra `headers`, `followRedirects`, `authorizedHosts` — [`08_networking.md`](08_networking.md).

A platform difference in your own code is read from the profile's `PlatformFacts`, never forked with `Platform.is*` or `kIsWeb` (RULE-82).

## 3. Hooks

`ShellHooks` is a const list of optional callbacks: `onError`, `onNonFatalError`, `beforeDependencies`, `afterBoot`, `navigatorObservers`, `redirect`, `configureWindow`. Type `const ShellHooks(` and the IDE lists each with when it runs. Crash reporting goes through `onError` or an `IErrorReporter` registered in the app (RULE-67). A value that fits the profile belongs in the profile, not in a hook.

## 4. Composition: `injection.dart`

`apps/<id>/lib/di/injection.dart` imports each package's `di/module.module.dart` and lists them in two const lists, `_modulesBefore` (`PlatformCorePackageModule`, `PlatformInfraPackageModule`) and `_modulesAfter` (notifications, shell, ui, then each module's `<Pascal>PackageModule`). The app's own `lib/` registrations run between the two lists. The order is load-bearing (RULE-13) and `test/di_smoke_test.dart` proves it.

Add a module by hand:

1. Add a path dependency to `apps/<id>/pubspec.yaml`.
2. Import its `di/module.module.dart` in `injection.dart`.
3. Add one `ExternalModule(<Pascal>PackageModule)` line to `_modulesAfter`.
4. `flutter pub get`, `dart run build_runner build --workspace`, then `cd apps/<id> && flutter test`.

The module generator does these steps for you (RULE-16). To drop a module, undo them and delete its folder, or run `dart tools/sample_cleanup/remove_sample.dart <module> --apply` for a shipped sample. Only this file imports a module (RULE-05).

## 5. Platforms and runners

`mobile` commits `android/` and `ios/`. Every other platform is a generated runner: its `/<platform>/` line is in the app's `.gitignore`, and `composer runners` creates the folder (`flutter create` in a temp directory, then a fixed patch set; on Linux it links `gcc_s` before `flutter`, a Flutter 3.50.3 engine workaround). Never commit a generated runner. `dart tools/workspace_setup/configure.dart` runs `composer runners` as its last step on every fresh clone.

### Add a platform

1. Add `AppPlatform.<p>: PlatformFacts(...)` to `platforms` in `app_profile.dart`.
2. Add a `/<p>/` line to the app's `.gitignore`.
3. `dart tools/composer/composer.dart runners --app <id> --platform <p>`.
4. Prove it: the smoke test and the boot test below (RULE-83).

A generated runner has no native flavors, so name the flavor with `--dart-define=APP_FLAVOR=<flavor>` (`--flavor` wins where both are given). A build with no flavor at all reaches `prod` and may stop with `P02`.

### Run and boot a platform

From the app's directory:

```bash
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # mobile 5320, admin 5310
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev                    # or macos, windows
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart \
  -d web-server --browser-name=chrome --headless --chrome-binary=<chrome> \
  --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

- The boot test runs `main()` and waits up to 60 s for `debugBootStage()` to report `BootStage.shown`. A blank page or a boot-error screen fails it.
- The web boot needs a chromedriver of the same build as the Chrome it drives, on port 4444 (`chromedriver --port=4444 &`).
- The Linux boot needs a display and a Secret Service; without one, `memoryFallback` keeps secure values in memory. CI runs both cases — [`../operations/01_cicd.md`](../operations/01_cicd.md).
- Keep the web port stable: IndexedDB and `localStorage` belong to an origin, and the port is part of it.
- After a Flutter upgrade, regenerate with `composer runners --app <id> --force`.

### Eject a runner

To own native files (flavors, Firebase files, a URL scheme, signing), remove the platform's `/<p>/` line from `.gitignore`, then `git add apps/<id>/<p>` and commit. `composer runners` no longer touches it. `apps/mobile` is the reference for a committed Android and iOS runner: its Gradle flavors (`dev`, `staging`, `prod`), Xcode schemes and `Podfile` configurations are copied from there, and the env files are `env.dev`, `env.stg`, `env.prod` (`env.prod` is git-ignored). A committed runner that registers no URL scheme or push setup should declare `deepLinks: false` and `push: false` until the native setup exists.

### Remove a platform

1. Delete its line from `platforms` in `app_profile.dart`.
2. Delete its `/<p>/` line from `.gitignore` and the folder `apps/<id>/<p>`.

A leftover runner folder is still built by Flutter and then stops with `P01`, so delete it.

## 6. Recipes

### Pin certificates

Pinning works on Android, iOS and desktop; on the web the browser owns TLS. Every flavor needs one decision (`P04` otherwise):

```dart
sslPinning: SslPinningPolicy({
  Flavor.dev: SslPinning.disabled('development: self-signed local server'),
  Flavor.prod: SslPinning.pinned('<leaf spki sha256 base64>', '<backup spki sha256 base64>'),
}),
```

At least two pins (RULE-48); how to compute them: [`08_networking.md` § 10](08_networking.md#10-turn-on-ssl-pinning). Pins apply to every host the app reaches through `dart:io`, not only your API, so check image and font hosts first.

### Offer other languages, change the palette or the limits

Set `locale`, `theme` or `network` in `appProfile`. A new language is also an ARB in `platform_ui` and in each module ([`09_localization_theming.md`](09_localization_theming.md)).

### Web hosting

A web build is static files. Serve under a sub-path with `--base-href /admin/`. The router uses hash URLs; for path URLs call `usePathUrlStrategy()` in `ShellHooks.beforeDependencies` and rewrite every path to `index.html` on the server. Serve `.wasm` as `application/wasm`. The page needs a secure context (`https` or `localhost`).

## 7. A third app by command

```bash
dart tools/composer/composer.dart new reports --name "Codebase Reports" --platforms web,windows --modules auth,settings
```

It writes `apps/<id>/` from `tools/composer/app_template/` (pubspec, `main.dart`, profile, hooks, `injection.dart`, smoke test, boot test, `env.dev`, `.gitignore`) and adds it to the root workspace. It generates no runner. Then, from the repository root:

```bash
flutter pub get
dart run build_runner build --workspace
cd apps/reports && flutter test
dart tools/composer/composer.dart runners --app reports
```

Then run the boot test of each platform. From here you edit only `app_profile.dart` and `injection.dart`; nothing under `platform/`, `modules/` or another app changes.

## 8. What stays locked

Breakpoints, component themes, page transitions, the default `Dio` interceptors and retry policy, the 404 page, push channel and icon, and logger limits belong to the shared packages and change for every app. `getIt` keeps the first registration of a type, so an app cannot replace a shell-owned type by registering it later.

---

## Verify

```bash
dart tools/arch_check/check.dart                       # R10 (only injection.dart imports a module), R17, R22
cd apps/<id> && flutter test                           # smoke test (every declared platform but the web x flavor)
dart tools/composer/composer.dart runners --app <id>   # a second run says "up to date"
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| Boot stops: `P01`, the platform is not declared | `platforms` lacks it; often a runner folder left after a removal | Declare it, or delete the folder, or run on a declared platform |
| Boot stops: `P02` | The build names no flavor, or one the profile lacks | Pass `--flavor <f>` (committed runner) or `--dart-define=APP_FLAVOR=<f>` |
| Boot stops: `P03` | A required env key is empty | Pass `--dart-define-from-file=env.<flavor>` |
| Boot stops: `P04` | A flavor has no `sslPinning` decision | `SslPinning.pinned(...)` or `SslPinning.disabled('<reason>')` |
| Boot stops: `P05` | A `window` is declared and no `configureWindow` hook is set | Add the hook, or drop `window` |
| Boot ends on a screen with **Retry** (`B01`) | The boot itself threw: DI, an initializer or a hook | Read the error, fix its cause, tap Retry |
| `composer runners` warns `web database assets missing` | `sqlite3.wasm` could not be downloaded | Run it again online ([`07_database.md`](07_database.md)) |
| A Linux run hangs before the first frame | The keyring is locked and waits for a prompt | Answer it; in CI unlock a keyring or point the session bus nowhere |
| `flutter drive` on the web: session not created | The chromedriver is not the build of the Chrome it drives | Use a matched pair and pass `--chrome-binary` |
| Smoke test: a type is not registered | `injection.dart` order or a missing module | Fix `_modulesBefore` / `_modulesAfter` (RULE-13) |

## Related

- Rules: RULE-80, RULE-82, RULE-83, RULE-16, RULE-48, RULE-63, RULE-67 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md) — the boot and the hooks, and why
- [`05_di.md`](05_di.md) — registering a type and composing a package
- [`../reference/03_tooling.md`](../reference/03_tooling.md) — `composer` and the other tools
- [`../operations/01_cicd.md`](../operations/01_cicd.md) — the `platforms` job and `platforms_full.yml`
- Skill: `.claude/skills/configure_app`
