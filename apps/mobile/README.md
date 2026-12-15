# `apps/mobile` — the sample app

The app that composes **every sample module** — on Android and iOS (committed runners with native
flavors `dev`, `staging`, `prod`) and on the web and Linux (generated runners). It is the reference
composition. [`apps/admin`](../admin/README.md) composes the same shell with only `auth` and
`settings`.

## How to read this app

1. [`lib/app/app_profile.dart`](lib/app/app_profile.dart) — `const AppProfile`: id, name, flavors,
   the platforms it runs on (and what differs per platform), the env keys, the SSL-pinning decision per
   flavor, and optional tuning sections.
2. [`lib/app/app_hooks.dart`](lib/app/app_hooks.dart) — `const ShellHooks`: code the app runs at fixed
   points of the boot.
3. [`lib/di/injection.dart`](lib/di/injection.dart) — the packages this app composes, in DI order.
   To add a module, add its path dependency to `pubspec.yaml`, import its `di/module.module.dart` and add
   one `ExternalModule` line.
4. [`test/di_smoke_test.dart`](test/di_smoke_test.dart) — boots the DI graph for every declared platform
   (except the web) and flavor. Run it after any DI change.
5. [`integration_test/boot_test.dart`](integration_test/boot_test.dart) — `main()` on a device until the
   first screen is drawn (RULE-83).

`lib/firebase/` holds this app's `FirebaseOptions`; the `firebase_options_*.dart` files are git-ignored
(`dart tools/firebase/firebase_config.dart --app mobile`, or `dart tools/workspace_setup/configure.dart --stub-firebase`).

## Run, test, boot

```bash
cd apps/mobile
flutter run --flavor dev --dart-define-from-file=env.dev                                      # Android / iOS
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # the web: APP_FLAVOR, not --flavor
flutter test test/di_smoke_test.dart                                                          # the DI graph
flutter build apk --flavor dev --debug --dart-define-from-file=env.dev                        # RULE-77
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # Linux boot
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart -d web-server --headless --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # web boot; needs a chromedriver on :4444
```

## Platforms

`android/` and `ios/` are committed. `web/` and `linux/` are generated and git-ignored: their lines in
this app's `.gitignore` are what `dart tools/composer/composer.dart runners --app mobile` reads. A
platform missing from `appProfile.platforms` stops the boot, so declare a platform there before you
run it. Add, eject or remove one: [`13_app_composition.md`](../../docs/en/guides/13_app_composition.md).

## Environment

`env.dev` and `env.stg` are committed; create `env.prod` yourself and never commit it. `BASE_URL` is
empty in `env.dev`, so the sample sign-in ends in a network error until you point it at a server.
`WEB_DOMAIN` and `APP_LINK_MODE` are read only by the native builds (Gradle / Xcode).
