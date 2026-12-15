# 01 · Setup & First Run

**This page answers:** what do I need installed, and what exact commands take me from `git clone` to a running app?

**After reading you can:** boot the app on a device in the `dev` flavor, and know why the two most common first-run failures happen.

---

## 1. Prerequisites

| Requirement | Version | Where the version comes from |
| :--- | :--- | :--- |
| Flutter SDK | **3.50.3** or newer | `pubspec.yaml` → `environment.flutter: ">=3.50.3"`; `.fvmrc` pins 3.50.3 |
| Dart SDK | **3.14.3** or newer | `pubspec.yaml` → `environment.sdk: ">=3.14.3 <4.0.0"` |
| JDK | **17 or newer** | `apps/mobile/android/app/build.gradle.kts` |
| Android SDK | compileSdk **37**, NDK `28.2.13676358` | `apps/mobile/android/app/build.gradle.kts` |
| Xcode + CocoaPods | iOS deployment target **15.0** | `apps/mobile/ios/Podfile` |
| Chrome | only to run or boot an app on the **web** | the boot test drives it through a chromedriver of the same build |
| Linux desktop toolchain | only for **Linux**: `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libsecret-1-dev`, and a Secret Service (gnome-keyring, KWallet) | the packages CI installs (`.github/workflows/pr_quality_check.yml`, job `platforms`); without a Secret Service secure values stay in memory for the run |
| Visual Studio 2022 | only for **Windows**: "Desktop development with C++" with the ATL component | `flutter_secure_storage`'s Windows build needs ATL |
| Ruby 3.2 or newer | only for Fastlane | [`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md) |
| Node.js + npm, a Google account, a Firebase project | only for **real** Firebase config (§3) | skip all three if you use the §3 stubs |

FVM is optional. `.fvmrc` pins the Flutter version; with FVM run `fvm install` once. Every command in this documentation is written without the `fvm` prefix (RULE-73); if you use FVM, prefix them yourself.

---

## 2. Clone and set up the workspace

This is a Pub Workspace. All 15 members (two apps, seven modules, five platform packages and `tools`) share one dependency resolution. One script prepares all of them:

```bash
git clone <repo-url>
cd flutter-monorepo-codebase

dart tools/workspace_setup/configure.dart
```

`configure.dart` runs, in order, stopping at the first failure:

1. `dart pub global activate flutterfire_cli` (used only by the real-Firebase path, §3).
2. `flutter clean` at the root.
3. `flutter pub get`: resolves the whole workspace and writes the one root `pubspec.lock` (git-ignored).
4. `flutter gen-l10n` in every package that has an `l10n.yaml` (`platform/ui` and the auth, home, onboarding and settings modules).
5. `dart run build_runner build --workspace`: injectable, freezed, json_serializable, retrofit, go_router_builder, drift, flutter_gen.
6. The barrel generator for every `platform/` package (a module's `lib/<id>.dart` is hand-written, RULE-75).
7. `dart tools/composer/composer.dart runners`: the runner of every platform an app's `.gitignore` lists (`/web/`, `/linux/`, …). It needs the network once, for `sqlite3.wasm`. git ignores the result (RULE-83).

Options: `--stub-firebase` writes compile-only Firebase stand-ins first (§3.2, what CI does); `--no-runners` skips step 7 (an Android-only build, an offline machine). To run the codegen steps by hand: `flutter pub get`, then `flutter gen-l10n` in each package with an `l10n.yaml`, then `dart run build_runner build --workspace`.

On a clean run build_runner prints several `Missing dependencies` warnings from `injectable_config_builder`. They are expected: each package's DI module is generated on its own, and the app's `injection.config.dart` puts them together. If per-package `pubspec.lock` files appear, something ran `pub get` from the wrong directory; delete them.

---

## 3. Generate the Firebase options (required — the repo does not compile without it)

> [!CAUTION]
> A fresh clone will not compile. This is the most common first-run failure.

`apps/mobile/lib/firebase/firebase_module.dart` imports `firebase_options_dev.dart`, `firebase_options_staging.dart` and `firebase_options_prod.dart`. They are generated per project and git-ignored, because they carry your Firebase identifiers. Until they exist, `flutter analyze` reports `Target of URI doesn't exist: 'firebase_options_dev.dart'`. All three must exist even if you only run `dev`. Two ways out follow.

### 3.1 With a Firebase project

You need Node.js and the Firebase CLI (`npm install -g firebase-tools`), a Firebase project you can access, and an interactive `firebase login`. Then, from the repository root:

```bash
dart tools/firebase/firebase_config.dart --app mobile
```

It asks for a Firebase project ID, a base bundle ID (`com.example.codebase`) and the flavors, then runs `flutterfire configure` in `apps/mobile/` for each. It writes `lib/firebase/firebase_options_<flavor>.dart`, `ios/flavors/<flavor>/GoogleService-Info.plist` and `android/app/src/<flavor>/google-services.json`. It needs a terminal (stdin and stdout) and puts all flavors in the one project you type; for separate projects per flavor run `flutterfire configure` by hand, once per flavor, from `apps/mobile/`. Building an Android app also needs the `google-services.json` of the flavor: the Google Services Gradle plugin fails without it.

### 3.2 No Firebase project yet? Use stubs

```bash
dart tools/workspace_setup/configure.dart --stub-firebase
```

It writes the three Dart options files and a `google-services.json` per Android flavor (package name read from `build.gradle.kts`), only where they do not exist yet, and lists what it wrote. The app then compiles and builds, but nothing Firebase-backed (push, FCM token) works. Replace the stubs with real config before relying on it. All of these files are git-ignored.

The Dart stub it writes:

```dart
// CI-only stub. Not a real Firebase configuration: analysis and unit
// tests never initialise Firebase, they only need this to compile.
// Generate the real file with `flutterfire configure`.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
    apiKey: 'ci-stub',
    appId: 'ci-stub',
    messagingSenderId: 'ci-stub',
    projectId: 'ci-stub',
  );
}
```

And the Android one:

```json
{
  "project_info": {
    "project_number": "000000000000",
    "project_id": "local-stub"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:000000000000:android:0000000000000000",
        "android_client_info": {
          "package_name": "com.example.codebase.dev"
        }
      },
      "api_key": [
        { "current_key": "local-stub" }
      ]
    }
  ],
  "configuration_version": "1"
}
```

---

## 4. Code generation after setup

`configure.dart` ran the whole chain once. From then on, re-run only what your change touched:

```bash
dart run build_runner build --workspace   # after changing an annotation
```

`--workspace` runs the builders across every package in one pass; do not run build_runner inside a single package. Do not pass `-d` / `--delete-conflicting-outputs` (RULE-76): it was removed. Added, renamed or deleted a file under a `platform/` package's `lib/`? Re-run its barrel generator after codegen ([`03_daily_workflow.md`](03_daily_workflow.md)). Never hand-edit `*.g.dart`, `*.freezed.dart`, `*.module.dart` or `injection.config.dart`; change the source annotation instead.

---

## 5. Environment files and flavors

Three flavors ship with the template. Values reach Dart through `--dart-define-from-file` and reach Android through Gradle's decoding of `dart-defines` in `apps/mobile/android/app/build.gradle.kts`.

| Flavor | Env file | Application ID suffix | Status |
| :--- | :--- | :--- | :--- |
| `dev` | `apps/mobile/env.dev` | `.dev` | present |
| `staging` | `apps/mobile/env.stg` | `.stg` | present |
| `prod` | `apps/mobile/env.prod` | none | you must create it |

`env.prod` is not in the repo; copy the key names of `apps/mobile/env.dev` (`BASE_URL`, `WEB_DOMAIN`, `APP_LINK_MODE`, `APP_NAME`) and fill in your values. `env.dev` and `env.stg` are committed on purpose, so a fresh clone builds: keep them free of secrets. `env.prod` is git-ignored by name; `git check-ignore -v apps/mobile/env.prod` confirms it.

Dart reads `BASE_URL` and `APP_NAME` through `EnvConstants` (`platform/core/lib/src/kernel/utils/env_constants.dart`). `WEB_DOMAIN` and `APP_LINK_MODE` are read by Gradle and Xcode only ([`../guides/04_routing.md`](../guides/04_routing.md)). Which keys an app requires is declared in its profile as `EnvRule`s: `BASE_URL` is required in `prod`, and a prod build with it empty stops at a boot-error screen (`P03`) instead of running with no network ([`../guides/13_app_composition.md`](../guides/13_app_composition.md)). To add a key your product needs, add it to the env files, to `AppProfile.env` and, if Dart reads it, to `EnvConstants`.

---

## 6. Run the app

Both `flutter run` and `flutter build` must run from `apps/mobile/`: the workspace root has no `android/` or `ios/` project. Running from the root fails with a message such as `Target file "lib/main.dart" not found`. Never run `flutter create` at the workspace root.

```bash
cd apps/mobile
flutter run --flavor dev --dart-define-from-file=env.dev
```

`apps/mobile` runs on Android, iOS, the web and Linux. Its `android/` and `ios/` runners are committed, with native flavors. Its `web/` and `linux/` runners are generated by `configure.dart` and ignored by git, like every runner of `apps/admin`. A generated runner has no native flavors, so name the flavor with `--dart-define=APP_FLAVOR=<flavor>` instead of `--flavor`, and keep the web port fixed (`localStorage` belongs to the origin):

```bash
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # admin: 5310
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

To add or remove a platform, and to boot it as CI does: [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

### What you will see on the first run

With the committed `env.dev` as it is, the sample app runs but cannot sign in: `BASE_URL` is empty and the repository ships no backend. That is expected, not a failed setup.

| Step | Screen | Why |
| :--- | :--- | :--- |
| 1 | A splash (the Dart splash on Android; on iOS the native splash stays up for the whole boot) | `PlatformFacts.splash` in `apps/mobile/lib/app/app_profile.dart`. Meanwhile `auth` tries to restore a session; with no stored token it answers "signed out" locally |
| 2 | Onboarding: "Welcome to Codebase" and a **Get Started** button | `onboarding` contributes the first-launch entry location. It is shown once |
| 3 | Sign-in: an email field and a password field | The form checks only that both are filled in |
| 4 | A spinner, then a toast "A network error occurred. Please try again." | `POST /user/login` against an empty `BASE_URL`: a path with no host, rejected before any connection |

To get past step 4, point it at a backend (set `BASE_URL` in `apps/mobile/env.dev`; the endpoint and response fields are in [`../guides/08_networking.md`](../guides/08_networking.md)), or write your own data source behind `IAuthRepository` ([`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md)). The module's tests (`cd modules/auth && flutter test`) run against fakes, so they pass with no server.

### Building an APK

```bash
cd apps/mobile
flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

The artifact lands at `apps/mobile/build/app/outputs/flutter-apk/app-dev-debug.apk`. Note the env path is relative to `apps/mobile/`.

Two Android settings to leave alone. `apps/mobile/android/gradle.properties` sets `android.builtInKotlin=true`: plugins that have migrated to Flutter's built-in Kotlin support need it, and without it the build dies on a missing symbol inside a plugin. A `KGP` warning about plugins that still apply the Kotlin Gradle Plugin is a deadline, not noise. And `AndroidManifest.xml` disables app backup (`allowBackup="false"` and `data_extraction_rules`), because the secure-storage key lives in the Android Keystore and is never backed up: a restore would bring back values the app cannot decrypt. On iOS, `Runner/AppDelegate.swift`, `SceneDelegate.swift` and `Info.plist` use the UIScene lifecycle; keep the three together.

### From VS Code

`.vscode/launch.json` defines **App (Dev)**, **App (Staging)**, **App (Prod)**, **Mobile (Web, Dev)** and **Mobile (Linux, Dev)** for `apps/mobile`, and **Admin (Web, Dev)** and **Admin (Desktop, Dev)** for `apps/admin`. The web and desktop ones need the generated runners `configure.dart` writes.

---

## 7. Verify your setup

```bash
flutter analyze                     # expect: No issues found!
(cd platform/infra && flutter test)
```

If `flutter analyze` is not clean:

| You see | Cause | Fix |
| :--- | :--- | :--- |
| `Target of URI doesn't exist: 'firebase_options_dev.dart'` (and `_prod`, `_staging`) | The git-ignored Firebase options are missing | [§3](#3-generate-the-firebase-options-required--the-repo-does-not-compile-without-it), real or stubbed |
| `Target of URI doesn't exist` under `gen/language`, `Undefined name 'Assets'` | gen-l10n or flutter_gen has not run | `dart tools/workspace_setup/configure.dart` |
| `Undefined class '_$…'`, a `.g.dart` / `.freezed.dart` / `.module.dart` not found | build_runner has not run, or is stale | `dart run build_runner build --workspace` |
| `configure.dart` stops at `composer runners` | No network, or a Flutter SDK without that platform enabled | Fix the cause and run `dart tools/composer/composer.dart runners` again, or use `configure.dart --no-runners` for an Android-only build |

---

## 8. Make it yours

The template ships under placeholder names, and a few identifiers in it belong to its author. No gate checks them: a rename that misses one place still analyzes and builds, then fails later at a store upload, a push or a deep link. Go through the lists once, then run `flutter analyze`, `cd apps/mobile && flutter test test/di_smoke_test.dart` and a debug APK build (RULE-77).

### 8.1 The mobile app's name and identity

| What | Where to change it |
| :--- | :--- |
| Display name | `APP_NAME` in `apps/mobile/env.dev`, `env.stg`, `env.prod`; the fallback is `name` in `apps/mobile/lib/app/app_profile.dart`. On iOS the label is `APP_DISPLAY_NAME` in `ios/Runner.xcodeproj/project.pbxproj` |
| Android application ID | `namespace` and `applicationId` in `apps/mobile/android/app/build.gradle.kts` (`com.example.codebase`; `.dev` and `.stg` come from `applicationIdSuffix`); move `src/main/kotlin/com/example/codebase/` and the `package` line of `MainActivity.kt` |
| iOS bundle ID and team | every `PRODUCT_BUNDLE_IDENTIFIER` and `DEVELOPMENT_TEAM` in `project.pbxproj` (the team is the author's Apple team ID) |
| Deep-link scheme and domain | `DEEP_LINK_SCHEME` per flavor in both `build.gradle.kts` and `project.pbxproj`; `WEB_DOMAIN` in the env files ([`../guides/04_routing.md`](../guides/04_routing.md)) |
| Firebase | run `dart tools/firebase/firebase_config.dart --app mobile` with the new bundle ID (§3.1) |
| Fastlane | `app_bundle_ids` in `apps/mobile/fastlane/Config.yaml` ([`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md)); the suffixes must stay in step with Gradle and Xcode |
| Icon and splash | the images under `assets/branding/`, then `dart tools/theme_generator/theme_setting.dart --app mobile` |
| Sample text | `welcomeToOnboarding` and friends in `modules/onboarding/assets/language/*.arb`; keep the same keys in both files (`arch_check` R21) |

A generated runner takes its application or bundle ID from the organisation domain: pass `--org <domain>` to `dart tools/composer/composer.dart runners --app <id> --force`.

### 8.2 Names to leave alone

The Dart package names (`codebase`, `mobile_app`, `admin_app`, `platform_*`, and each module's id) and the app ids `mobile` and `admin` are internal: none reaches a store or a user. `arch_check` classifies a package by its path, and the composer derives `<id>_app` from the app id. There is no rename tool, so keep them.

### 8.3 Flavors and languages

A fourth flavor is not a profile edit: `Flavor` in `platform_core` has three values, and Gradle, Xcode and `Config.yaml` each declare the same three. Point `staging` at your QA backend through `env.stg`. A new language touches every package that ships strings and the iOS `Info.plist`: [`../guides/09_localization_theming.md`](../guides/09_localization_theming.md).

### 8.4 Repository placeholders

| File | Replace |
| :--- | :--- |
| `SECURITY.md`, `CODE_OF_CONDUCT.md` | the `…@your-domain.example` addresses, with monitored ones |
| `.github/CODEOWNERS` | every `@your-org/<team>`: GitHub silently ignores a team that does not exist |
| `.github/ISSUE_TEMPLATE/config.yml` | the three `github.com/CaoGiaHieu-dev/flutter-monorepo-codebase` links |
| `LICENSE`, `README.md` / `README.vi.md`, `CLAUDE.md` | the author's name and the project title |
| `tools/code_review/` | the project name in `review_prompt.md` (the optional AI review) |
| `.github/ISSUE_TEMPLATE/bug_report.yml`, `feature_request.yml` | the labels `bug`, `enhancement`, `triage` must exist in your repository |

You may also start a fresh history (`rm -rf .git && git init`) instead of inheriting the template's. Signing keys and CI secrets are not in the repository; you create them: [`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md), [`../operations/01_cicd.md`](../operations/01_cicd.md).

---

## Where to go next

| You want to… | Read |
| :--- | :--- |
| Understand what each package does | [02_project_tour.md](02_project_tour.md) |
| Know which command to run when | [03_daily_workflow.md](03_daily_workflow.md) |
| Understand the architecture | [../architecture/01_overview.md](../architecture/01_overview.md) |
| **Next step:** build, test and remove your first feature, end to end | [04_first_feature_tutorial.md](04_first_feature_tutorial.md) |
| Build a real feature | [../guides/01_new_feature.md](../guides/01_new_feature.md) |
