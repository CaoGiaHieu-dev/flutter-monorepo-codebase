---
name: configure_app
description: Use when changing what an app is or how the shell behaves for it — "add a platform", "eject a runner", "remove a platform", "boot it on Linux / the web", "turn push or deep links off on web", "secure storage on Linux", "pin certificates", "offer other languages", "change the palette, text-scale cap, design size or HTTP timeouts for one app", "add a hook", or "create a third app". Edits apps/<id>/lib/app/app_profile.dart, app_hooks.dart or lib/di/injection.dart, runs composer runners / new, and proves it with the smoke and boot tests.
---

# Skill: Configure an app

Everything per-app lives in `apps/<id>/` as plain Dart, edited by hand. Nothing per-app is ever a
constant in `platform/` (RULE-80).

**Guide:** [`13_app_composition.md`](../../../docs/en/guides/13_app_composition.md) ·
[`06_app_shell.md`](../../../docs/en/architecture/06_app_shell.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-80, RULE-82, RULE-83, RULE-16,
RULE-38, RULE-48, RULE-63, RULE-67. Cite them; do not restate them.

## Pick the file

| If the change is… | Edit |
|:--|:--|
| identity, flavors, platforms and what each enables, env keys, SSL pinning, tuning (display, router, locale, theme, network) | `appProfile` in `apps/<id>/lib/app/app_profile.dart` (a `const AppProfile`) |
| code that runs at a fixed point of the boot | `appHooks` in `apps/<id>/lib/app/app_hooks.dart` (`ShellHooks`: `onError`, `onNonFatalError`, `beforeDependencies`, `afterBoot`, `navigatorObservers`, `redirect`, `configureWindow`) |
| which packages the app composes, and their DI order | `apps/<id>/pubspec.yaml` + `apps/<id>/lib/di/injection.dart` ([`implement_dependency_injection`](../implement_dependency_injection/SKILL.md), [`create_feature_module`](../create_feature_module/SKILL.md)) |
| something the shell resolves from the app (crash reporter, analytics) | a class under `apps/<id>/lib/app/` registering the `platform_core` interface (RULE-67) |

Type `const AppProfile(` or `const ShellHooks(` and the IDE lists every field with its doc. An optional shell
contract the app does not register is simply absent; the shell falls back (RULE-12).

## Recipes

- **Add a platform.** Add `AppPlatform.<p>: PlatformFacts(...)` to `platforms:`. Set only what differs from
  the defaults (push and deep links on, Dart splash, phones locked to portrait, secure storage required). A
  generated runner has no `google-services.json` or URL scheme: use `push: false, deepLinks: false`. Add a
  `/<p>/` line to the app's `.gitignore` (the runner is generated, never committed), then
  `dart tools/composer/composer.dart runners --app <id>`. Prove it boots (below). A platform missing from
  `platforms:` stops the boot (P01).
- **Eject a runner** (native flavors, Firebase, a URL scheme, signing): delete its `/<p>/` line from `.gitignore`,
  `git add apps/<id>/<p>`, do the native setup. `composer runners` then skips it. Mobile's `android/` and `ios/`
  are committed this way.
- **Remove a platform.** Delete its entry in `platforms:`, its `.gitignore` line and the folder.
- **Switch a platform feature.** `PlatformFacts`: `push`, `deepLinks`, `secureStorage`
  (`SecureStoragePolicy.required | memoryFallback`; Linux may have no Secret Service), `orientation`, `splash`
  (`SplashMode.dart | native`), `window` (desktop only; needs the `configureWindow` hook or boot stops with P05).
  Read a platform difference from `PlatformFacts`, never `Platform.is*` / `kIsWeb` (RULE-82).
- **Pin certificates.** `sslPinning: SslPinningPolicy({Flavor.prod: SslPinning.pinned(['<leaf>', '<backup>'])})`
  (at least 2 SPKI sha256 base64 pins) or `SslPinning.disabled('<reason>')`: one decision per flavor, checked at
  boot (P04, RULE-48). Pins apply to every host the process connects to; check CDN and SDK hosts first
  ([`08_networking.md`](../../../docs/en/guides/08_networking.md)).
- **Env key.** Add `EnvRule(key:, value: String.fromEnvironment('KEY'), requiredIn: {...})` to `env:` and the
  key to the app's `env.<flavor>` files. An empty required key stops the boot (P03).
- **Language, palette, limits.** `locale: LocaleProfile(...)`, `theme: ThemeProfile(...)`,
  `network: NetworkProfile(connectTimeout: ..., authorizedHosts: {...})` (the bearer token goes only to the
  `BASE_URL` host and `authorizedHosts`; no auth, cookie or content-type headers, RULE-66),
  `display: DisplayProfile(textScaleMax: 2.5)` (never below 2.0, RULE-38: a compile error).
  A new language also touches every module's ARB: [`localize_feature`](../localize_feature/SKILL.md).
- **Add a flavor.** Add it to `flavors:` and give it an `sslPinning` entry and an `env.<flavor>` file.

## Boot it (RULE-83)

From `apps/<id>`, after `composer runners`:

```bash
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart -d web-server --headless --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # a chromedriver on :4444
```

Linux needs a display and an unlocked Secret Service (or
`DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent/bus` for the memory fallback). Generated runners take
`--dart-define=APP_FLAVOR=<f>`, not `--flavor`. After a Flutter upgrade:
`dart tools/composer/composer.dart runners --app <id> --force`.

## A new app

```bash
dart tools/composer/composer.dart new reports --name "Codebase Reports" --platforms web,windows --modules auth,settings
flutter pub get && dart run build_runner build --workspace
cd apps/reports && flutter test
dart tools/composer/composer.dart runners --app reports --org com.acme
```

`new` writes `pubspec.yaml`, `.gitignore` (with the generated-runner lines), profile, hooks, `main.dart`,
`lib/di/injection.dart`, `env.dev`, the smoke test and the boot test, and adds `apps/<id>` to the root
`workspace:`. It composes the platform packages except `platform_notifications` (copy `apps/mobile`'s
`lib/firebase/` and the smoke test's doubles when push is wanted, and eject the runner). It refuses an existing
id, an unknown platform or module, and generates **no runner**. Afterwards edit only `app_profile.dart` and
`injection.dart`.

## Verify

```bash
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R10 only injection.dart imports a module, R17 platform forks, R22
cd apps/<id> && flutter test                             # di_smoke_test: every declared platform but the web x every flavor
dart tools/composer/composer.dart runners --app <id>     # after a platform change; a second run says "up to date"
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # each platform you touched
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # a DI or dependency change (RULE-77)
```
