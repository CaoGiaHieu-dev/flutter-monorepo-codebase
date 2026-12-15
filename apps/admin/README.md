# `apps/admin` — the second app

A back-office app built from the **same modules** as `apps/mobile`, composing a smaller set: `auth`
and `settings`, and none of `dashboard`, `splash`, `onboarding`, `home` or `cache`. It keeps the
composition honest: every optional lookup in `platform_shell` (`getItOrNull`, `getAllOrEmpty`) has a
missing contribution here, so the fallbacks are exercised for real. It runs on the web, Windows,
macOS and Linux; every runner is generated and git-ignored.

## How to read this app

1. [`lib/app/app_profile.dart`](lib/app/app_profile.dart) — `const AppProfile`: id, name, flavors, the
   four platforms (generated runners: no push, no URL scheme, native splash), the env keys and the
   SSL-pinning decision per flavor.
2. [`lib/app/app_hooks.dart`](lib/app/app_hooks.dart) — `const ShellHooks`.
3. [`lib/di/injection.dart`](lib/di/injection.dart) — the packages this app composes, in DI order.
4. [`test/di_smoke_test.dart`](test/di_smoke_test.dart) — boots the DI graph for every declared
   platform (except the web) and flavor.
5. [`integration_test/boot_test.dart`](integration_test/boot_test.dart) — `main()` on a device until the
   first screen is drawn (RULE-83).

## Run, test, boot

```bash
dart tools/composer/composer.dart runners --app admin    # once: generates web/, windows/, macos/, linux/ (configure.dart does it too)
cd apps/admin
flutter run -d chrome --web-port 5321 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # generated runners: APP_FLAVOR, not --flavor
flutter test test/di_smoke_test.dart
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # Linux boot
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart -d web-server --headless --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # web boot; needs a chromedriver on :4444
```

Add, eject or remove a platform: [`13_app_composition.md`](../../docs/en/guides/13_app_composition.md).
Only `env.dev` is committed; create `env.stg` and `env.prod` yourself.
