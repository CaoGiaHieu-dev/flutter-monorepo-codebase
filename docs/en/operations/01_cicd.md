# CI/CD

This page answers: **what pipelines exist, what each one does, which secrets they need, and what is still missing.** After reading it you can configure the repository secrets, trigger a build, and reproduce every CI step locally before you push.

> [!IMPORTANT]
> The release pipelines depend on repository secrets for every git-ignored input: Firebase options, `google-services.json`, `env.prod`, the release keystore, fastlane's `Config.yaml` ([§7](#7-secrets)). Without them they stop at their first step, naming the missing secret. Do not assume a green checkmark exists until you have configured them and run the pipeline once.

---

## 1. Pipeline inventory

Six pipelines ship with the template: five on GitHub Actions, one on Azure DevOps.

| Pipeline | File | Trigger | Output |
|:---|:---|:---|:---|
| **PR Quality Check** | `.github/workflows/pr_quality_check.yml` | **PR to `main`/`develop`/`master`** + manual | Pass/fail: the merge gate, then a debug dev APK, the web and Linux boot of every app that declares them, and two module-generator smoke tests |
| Platforms (full matrix) | `.github/workflows/platforms_full.yml` | Push to `main` (path-filtered), the merge queue, weekly, a PR labelled `ci:platforms`, manual | Boot tests on macOS, Windows, the iOS simulator and the Android emulator; web release and Wasm builds |
| Build and Distribute | `.github/workflows/flutter_build.yml` | Manual | Signed release APK to Firebase App Distribution, plus its obfuscation symbols as an artifact |
| Fastlane build and distribute | `.github/workflows/fastlane.yml` | Manual | Delegates to the Fastlane lanes |
| AI Code Review | `.github/workflows/code_review.yml` | PR + manual | Markdown report artifact + PR comments (advisory) |
| Azure Build + Distribute | `azure-ci-cd.yml` | Manual only | Prod APK + symbols artifacts to Firebase |

The GitHub workflows that build or check the repository declare a read-only `permissions: contents: read`. `platforms_full.yml`'s `report` job alone adds `issues: write`, to open the issue for a failed scheduled run. `pr_quality_check.yml` is the only pipeline that gates a merge. The index of every workflow is `.github/workflows/README.md`.

---

## 2. `flutter_build.yml` — Build and Distribute

The Android release pipeline, manual only: **Actions → Build and Distribute → Run workflow**.

### Inputs

| Input | Required | Default | Notes |
|:---|:---|:---|:---|
| `flavor` | yes | `prod` | `dev` / `staging` / `prod` |
| `version` | yes | `1.0.0` | Becomes `--build-name`; the build number is `github.run_number` |
| `notes` | no | none | Appended to the Firebase release notes |
| `groups` | no | `test` | Firebase tester group aliases, comma-separated; each must exist in the console; empty uploads without inviting anyone |

### Steps, in order

1. Checkout, **Java 17**, Flutter from `.fvmrc` (the same single source every workflow reads).
2. **Restore git-ignored build inputs from secrets**, for the chosen flavor only ([§7](#7-secrets)): the flavor's `firebase_options_<flavor>.dart` (the other two get a compile-only stub), `google-services.json`, and for prod `env.prod` plus `keystore.jks` and `key.properties`. A missing secret fails here by name, before any build time is spent. Gradle refuses a prod release without `key.properties` ([`02_fastlane_release.md` §4](02_fastlane_release.md#4-signing)). Staging has no keystore secrets yet, so the step exports `ORG_GRADLE_PROJECT_allowDevKeystoreForStaging=true` and prints a warning: the staging build is signed with the public dev keystore.
3. `flutter pub get`, then `dart tools/workspace_setup/configure.dart --no-runners` (pub get, l10n, `build_runner`, barrels; the generated runners are skipped because an Android build reads the committed `android/`).
4. **Build APK**: `cd apps/mobile`, then `flutter build apk --flavor="$FLAVOR" --build-name="$VERSION" --build-number="$GITHUB_RUN_NUMBER" --dart-define-from-file=<env file> --obfuscate --split-debug-info=<dir> --no-tree-shake-icons`.
5. **Upload obfuscation symbols** as an artifact (90 days) before distributing, so a failed upload cannot lose them. Read a crash with `flutter symbolize -i <stack-trace-file> -d <artifact>/app.android-arm64.symbols`.
6. **Distribute** with the Firebase CLI, authenticated by `FIREBASE_SERVICE_ACCOUNT_KEY` written to a temp file.

The `cd apps/mobile` is not optional: the Flutter project lives there, not at the workspace root. The Firebase App ID is not per flavor: every flavor uploads to `secrets.FIREBASE_ANDROID_APP_ID`, so set it to the app of the flavor you dispatch. The job runs on `ubuntu-latest` because a macOS runner is billed at a much higher rate.

---

## 3. `code_review.yml` — AI Code Review

Runs the repo's own Gemini-powered reviewer (`tools/code_review/code_review.dart`) on pull requests that touch Dart under `apps/*/lib`, `modules/` or `platform/`, plus a manual dispatch with a scope and a report language. It uploads the Markdown report and posts inline review comments on lines inside the PR diff.

Without a `GEMINI_API_KEY` secret (a fresh adopter, or a PR from a fork) the reviewer is skipped with a notice and the job stays green. The last step counts HIGH-priority findings and warns, but `exit 1` is commented out: **the review is advisory and never blocks a merge.** Uncomment it only after you trust the reviewer's false-positive rate.

---

## 4. `fastlane.yml` — Fastlane build and distribute

A manual dispatch that hands the build to Fastlane, run from the repository root (the root `fastlane/Fastfile` imports the lanes from `apps/mobile/fastlane/`; [`02_fastlane_release.md` §1](02_fastlane_release.md#1-why-you-can-run-it-from-anywhere)).

### Inputs

| Input | Default | Notes |
|:---|:---|:---|
| `build-on` | `self-hosted` | `self-hosted` or `macos-latest`; anything that builds iOS needs a Mac with signing set up |
| `platform` | `both` | `both`, `android` or `ios` |
| `flutter_version` | empty | Empty means the version `.fvmrc` pins; a value wins |
| `version`, `build_number` | `1.0.0`, empty | `--build-name`; empty build number means the latest on the store or Firebase plus one |
| `flavor`, `build_type` | `prod`, `apk` | `dev` / `staging` / `prod`; Android only for the build type |
| `change_log` | `Initial release` | Release notes; always wins over any stale file |
| `distribute_store`, `track` | `false`, `internal` | Play Store and/or TestFlight; `track` is the Play track |
| `distribute_firebase` | `true` | Firebase App Distribution |

### Steps

1. Checkout, Java 17, Ruby 3.3 with `bundle install` at the root (the root `Gemfile` loads the plugins from `apps/mobile/fastlane/Pluginfile`), Flutter at the resolved version.
2. **Restore git-ignored build inputs from secrets**: `Config.yaml`, the flavor's Firebase files, `env.prod`, the release keystore (prod), and the credential files `Config.yaml` points at; only those the chosen distribution needs.
3. `bundle exec fastlane <lane> …`. Inputs reach the script through `env:`, never interpolated, so a change log with quotes is passed verbatim. The lane runs its own toolchain setup (`pub get`, `gen-l10n`, `build_runner`, the platform barrels).
4. **Upload obfuscation symbols** as an artifact (90 days), even when distribution failed.

iOS code signing is not set up by any workflow: `platform: both` or `ios` needs a runner whose keychain already has the certificates, in practice a self-hosted Mac.

---

## 5. `azure-ci-cd.yml` — Azure DevOps

Two stages on a self-hosted pool named `codebase`, `trigger: none`. **Build**: download `env.prod`, `firebase_options_prod.dart` and `google-services.prod.json` as secure files, install Flutter, `flutter pub get`, `dart tools/workspace_setup/configure.dart`, download the keystore files, build the prod APK, and publish the APK and the obfuscation symbols as artifacts. **Distribute**: download the artifact and the Firebase service account and run `firebase appdistribution:distribute`. It builds prod only. Define the pipeline variables `flutter-version`, `flutterPath`, `version`, `numberBuild`, `note` and `FIREBASE-ANDROID-ID` in the Azure Variables tab; a secure file missing from the library fails its task before anything is built. The iOS tasks are present but commented out.

---

## 6. The quality gate

`pr_quality_check.yml` runs on every pull request to `main`, `develop` or `master`. It is the only pipeline that can block a merge. Job `quality`, in order: checkout, Flutter from `.fvmrc`, `flutter pub get`, then:

| # | Gate | Command | Blocking |
|:--|:---|:---|:---|
| 1 | Architecture rules | `dart tools/arch_check/check.dart` | yes |
| 1 | The gate tools' own tests | `cd tools && dart test` | yes |
| | Setup: codegen, the compile-only Firebase stubs, the generated runners | `dart tools/workspace_setup/configure.dart --stub-firebase` | yes |
| | Barrels match the generator (RULE-75) | fails if any tracked `*.dart` file changed or an untracked one appeared | yes |
| 2 | Static analysis, 0 issues including infos | `flutter analyze` | yes |
| 3 | Tests, per package | `flutter test --coverage` in every package that has a `test/`, except `tools/` | yes |
| | Coverage report | `dart tools/coverage_report/report.dart` | no, advisory |
| 4 | Catalog drift | `dart tools/dependency_sync.dart --check` | yes |
| 5 | Documentation accuracy and en/vi parity | `dart tools/docs_check/check.dart` | yes |
| | Unused dependency audit (RULE-06) | `dart tools/unused_checker/check_unused_packages.dart` | yes |
| | Platforms to boot, from the app profiles | `dart tools/composer/composer.dart matrix pr`, output used by the `platforms` job | yes |

Gate 1 runs first on purpose: it reads imports and pubspecs only and needs no codegen, so a layering mistake fails right after dependency resolution. No lock file is committed, so Gate 4 is what holds a PR to the declared versions. Gate 3 loops per package because tests live in each package's own `test/` and a single `flutter test` at the root does not find them; it fails when it finds none. Each app's `test/di_smoke_test.dart` is part of it (RULE-63). Every gate is a script under `tools/`, and the gates have tests of their own in `tools/test/` (RULE-64).

A clean `flutter analyze` does not prove the app builds: `analysis_options.yaml` excludes generated files, so a type moved between packages can leave a `.freezed.dart` referencing a symbol it cannot see. Only a real build catches that (RULE-77). That is the job of the other four jobs, each `needs: quality`:

- **`build`**: Java 17, `configure.dart --stub-firebase --no-runners`, then `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`. Debug needs no keystore and `env.dev` is committed, so it needs no secrets.
- **`generator-smoke`**: nothing else exercises the module generator's Mustache templates, so this job generates a BLoC module with a tab (`dart tools/module_generator/generate.dart smoke --sm bloc --route tab`) and holds it to `flutter analyze`, its own tests, `arch_check` and the unused-dependency check.
- **`generator-smoke-compose`**: generates a Provider module with a stack route (`smoke_p`), one with no state management and no route (`smoke_n`), one with no UI (`smoke_d --no-ui`), and a whole app (`composer new smoke_app --platforms android,ios,web,linux --modules smoke_p,smoke_d`). It then runs `pub get`, codegen, `composer runners --app smoke_app --platform web`, `flutter analyze`, `arch_check`, `dependency_sync --check`, the new packages' and the new app's tests, the smoke tests of `apps/mobile` and `apps/admin`, and boots the new app on the web.
- **`platforms`**: the boot of every app that declares the web or Linux (below).

Make all five jobs required status checks in the branch protection rule; `platforms` runs once per app, so each of its runs is a check of its own.

### The platform boots (RULE-83)

A build is not a boot: a web build compiled, analysed clean and passed every unit test while it showed a blank page. Each app keeps `integration_test/boot_test.dart`, which runs `main()` on a device and fails unless `debugBootStage()` reaches `BootStage.shown`. No workflow lists apps or platforms: the rows come from each app's `lib/app/app_profile.dart` through `dart tools/composer/composer.dart matrix pr|full`, so a new app or platform needs no workflow edit. Every boot is the `dev` flavor with `env.dev`.

**Per PR: the `platforms` job.** One job per app that declares the web or Linux, on ubuntu, with a 40-minute timeout (a Linux keyring prompt never ends on its own). After `configure.dart --stub-firebase` (which generates the runners) it boots:

- **the web**: `browser-actions/setup-chrome` installs Chrome and the matching chromedriver on port 4444, and `flutter drive … -d web-server --headless` runs the boot test;
- **Linux, twice**, under Xvfb: once with an unlocked `gnome-keyring` on a private session bus (the step then checks the Secret Service holds an item), once with `DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent/bus`, where `SecureStoragePolicy.memoryFallback` keeps secure values in memory and the app must still boot.

**The full matrix: `platforms_full.yml`.** The platforms a PR does not boot. Its `plan` job prints `matrix full` (one row per app and declared Android, iOS, Windows or macOS) and the web apps; then `boot` runs per row on the row's OS (macOS and Windows boot tests; iOS builds for the simulator and boots it; Android builds the debug APK and boots an API 34 emulator), `web-release` builds every web app with `flutter build web --release` and `--wasm` (compile only), and `report` opens or updates the issue "Platforms (full matrix) failing" on a scheduled failure only. A row whose app has `lib/firebase/` boots only when the `FIREBASE_CONFIG_ARCHIVE` secret is set; otherwise the leg builds and posts a notice.

It runs on a push to `main` that touches `platform/**`, `modules/**`, `tools/composer/**`, `tools/workspace_setup/**`, `tools/shared/**`, `tools/barrel_generator/**`, `apps/**`, `pubspec_dependencies.yaml`, `.fvmrc` or the workflow file; on `merge_group`; weekly on Monday 03:17 UTC (no lockfile, so this catches dependency float and runner-image drift); on a PR while it carries the label `ci:platforms`; and by hand. GitHub has no `ci:platforms` label by default: create it once, and run the workflow by hand once before you rely on it, since macOS, Windows, iOS and the emulator are not run anywhere else.

**Caches.** No lockfile is committed, so every `subosito/flutter-action` keys its pub cache on `pubspec_dependencies.yaml` and every `pubspec.yaml`. The `sqlite3.wasm` cache is restored before `configure.dart` (its last step reads it) and the native build-hook cache after it (its `flutter clean` deletes `.dart_tool/`). Codegen output is never cached.

**Still missing:** the release pipelines are all manual and run no gates of their own, so a dispatch from a branch that never opened a PR builds, signs and distributes unverified code. Add the gates to `flutter_build.yml` between "Install Dependencies" and "Build APK", or cut releases only from a merged branch.

---

## 7. Secrets

### GitHub Actions

Every file below is git-ignored, so a clean runner has none of them; the release workflows decode them from secrets. `<FLAVOR>` is `DEV`, `STAGING` or `PROD`; only the flavor being built is needed. Unless marked raw, a secret holds the base64 of the file (`base64 -w0 <file>`; without `-w0` Linux inserts line breaks and `base64 -d` fails).

| Secret | Written to | Needed by | How to produce it |
|:---|:---|:---|:---|
| `FIREBASE_OPTIONS_<FLAVOR>_DART_B64` | `apps/mobile/lib/firebase/firebase_options_<flavor>.dart` | `flutter_build.yml`, `fastlane.yml` | `dart tools/firebase/firebase_config.dart --app mobile`, then base64 the file |
| `GOOGLE_SERVICES_<FLAVOR>_JSON_B64` | `apps/mobile/android/app/src/<flavor>/google-services.json` | both, Android | base64 the file |
| `GOOGLE_SERVICE_INFO_<FLAVOR>_PLIST_B64` | `ios/flavors/<flavor>/GoogleService-Info.plist` under `apps/mobile/` | `fastlane.yml`, iOS; optional | base64 the file |
| `ENV_PROD_B64` | `apps/mobile/env.prod` | both, prod builds | base64 the file |
| `KEYSTORE_BASE64` | `apps/mobile/android/keystore.jks` | both, prod Android | base64 `upload-keystore.jks` |
| `KEYSTORE_PASSWORD` / `KEY_PASSWORD` / `KEY_ALIAS` | `apps/mobile/android/key.properties` (raw) | both, prod Android | Keystore password, key password, key alias |
| `FASTLANE_CONFIG_YAML_B64` | `apps/mobile/fastlane/Config.yaml` | `fastlane.yml`, always | base64 the file |
| `FIREBASE_SERVICE_ACCOUNT_KEY` | raw JSON; a temp file for the Firebase CLI, or `firebase.credentials_map.<flavor>` in `Config.yaml` | both, Firebase distribution | A service account with the Firebase App Distribution Admin role |
| `GOOGLE_PLAY_JSON_KEY_B64` | `paths.google_play_key_prod` from `Config.yaml` | `fastlane.yml`, Play Store | base64 the Play service-account JSON |
| `APP_STORE_CONNECT_API_KEY_P8_B64` | `paths.app_store_connect_key_filepath`, which must end in `AuthKey_<api_key_id>.p8` | `fastlane.yml`, TestFlight | base64 `AuthKey_XXXX.p8` |
| `FIREBASE_ANDROID_APP_ID` | none | `flutter_build.yml` | The Firebase App ID, e.g. `1:1234567890:android:abcdef` |
| `GEMINI_API_KEY` | none | `code_review.yml` | Create at <https://aistudio.google.com/app/apikey> |
| `FIREBASE_CONFIG_ARCHIVE` | extracted into `apps/<id>/` before `configure.dart` | `platforms_full.yml`, optional | `cd apps/mobile && tar -czf - lib/firebase/firebase_options_*.dart android/app/src/*/google-services.json ios/flavors/*/GoogleService-Info.plist \| base64 -w0` |

`GITHUB_TOKEN` is provided by GitHub. Add the others under **Settings → Secrets and variables → Actions**. The prod keystore secrets are required for prod; for staging, see the warning in §2.

### Azure DevOps

Azure uses the **Secure files** library instead (**Pipelines → Library → Secure files**), with exactly these names: `env.prod`, `firebase_options_prod.dart`, `google-services.prod.json`, `key.properties` (with `storeFile=../keystore.jks`), `keystore.jks`, and `firebase-service-account.json` (the same JSON as GitHub's `FIREBASE_SERVICE_ACCOUNT_KEY`, used by the Distribute stage). `FIREBASE-ANDROID-ID` is a pipeline variable.

---

## 8. Reproducing CI locally

Run these before pushing; they are the commands the pipelines use.

```bash
# 1. A plain pub get, then Gate 1: the start of pr_quality_check.yml, no codegen needed
flutter pub get
dart tools/arch_check/check.dart
(cd tools && dart test)

# 2. Full workspace setup (the CI setup step), then the remaining gates in order.
#    CI's barrel-drift check is the working tree after this step:
#    `git status -- '*.dart'` must show nothing you did not change yourself
dart tools/workspace_setup/configure.dart --stub-firebase
flutter analyze
dart tools/dependency_sync.dart --check
dart tools/docs_check/check.dart
dart tools/unused_checker/check_unused_packages.dart

# 3. Tests, per package (Gate 3), then the coverage table
for pubspec in $(find apps modules platform -name pubspec.yaml -not -path '*/build/*' -not -path '*/.dart_tool/*' | sort); do
  dir=$(dirname "$pubspec")
  [ -d "$dir/test" ] || continue
  (cd "$dir" && flutter test --coverage) || { echo "FAILED: $dir"; break; }
done
dart tools/coverage_report/report.dart

# 4. The platforms job: the boot test of each app on the web and Linux
#    (a chromedriver on :4444 for the web; a display and a Secret Service for Linux)
dart tools/composer/composer.dart matrix pr
(cd apps/admin && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev)

# 5. The build job, and the generator-smoke jobs in a scratch clone, never your working tree:
(cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev)
dart tools/module_generator/generate.dart smoke --sm bloc --route tab
flutter analyze && (cd modules/smoke && flutter test) && dart tools/arch_check/check.dart
```

Locally the dart-define path is `env.dev`, relative to `apps/mobile/`; CI addresses the same files absolutely. A first build on a clean machine needs the Firebase options and `google-services.json` that `configure.dart --stub-firebase` stubs (enough for analysis, tests and a debug build, not for a working Firebase).

---

## 9. Fix checklist

Open items, in rough priority order:

- [ ] `flutter_build.yml`: run the `pr_quality_check.yml` gates before building, so a manual dispatch cannot ship unverified code
- [ ] `flutter_build.yml` and `fastlane.yml`: add staging keystore secrets, restore `apps/mobile/android/key-stg.properties` from them and drop the `allowDevKeystoreForStaging` opt-in
- [ ] `code_review.yml`: decide whether to uncomment `exit 1`
- [ ] `platforms_full.yml`: create the `ci:platforms` label and run the workflow once by hand: its macOS, Windows, iOS and emulator legs have never run in this repository
- [ ] `flutter_build.yml`: make `FIREBASE_ANDROID_APP_ID` per flavor
- [ ] `fastlane.yml`: set up iOS code signing (e.g. `match`) if iOS is to build on GitHub-hosted runners

---

## See also

- [`02_fastlane_release.md`](02_fastlane_release.md): lanes, signing and the release process
- [`../getting-started/01_setup.md`](../getting-started/01_setup.md): first run, Firebase bootstrap, flavors
- [`../reference/03_tooling.md`](../reference/03_tooling.md): every script under `tools/`
