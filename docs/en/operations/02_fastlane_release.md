# Fastlane & Release

This page answers: **how the Fastlane setup is wired, which lanes exist and what they take, how the app is signed, and what the full release procedure is.** After reading it you can configure `Config.yaml`, run any lane from the repository root, and ship a build to Firebase App Distribution, Google Play or TestFlight.

> [!IMPORTANT]
> Two files you must supply yourself: a **release keystore** (`key.properties`, plus `key-stg.properties` for staging), without which a staging or prod release build refuses to start ([§4](#4-signing)), and **`apps/mobile/env.prod`**, without which a prod build hard-fails ([§6](#6-flavors-and-env-files)). Read both before your first store upload.

---

## 1. Why you can run it from anywhere

Fastlane normally forces you into the directory holding its `Fastfile`. This repo removes that constraint with a two-file proxy.

```
Gemfile                        ← root: fastlane + cocoapods, loads fastlane/Pluginfile
fastlane/Fastfile              ← root proxy
fastlane/Pluginfile            ← forwards to apps/mobile/fastlane/Pluginfile
apps/mobile/Gemfile            ← same gems, for running from apps/mobile/
apps/mobile/fastlane/Fastfile          ← real entry point
apps/mobile/fastlane/Pluginfile        ← the ONE plugin list
apps/mobile/fastlane/modules/
    helpers.rb                 ← config loading + all shared logic
    android_lanes.rb           ← platform :android
    ios_lanes.rb               ← platform :ios
    flutter_lanes.rb           ← cross-platform lanes
apps/mobile/fastlane/Config.yaml       ← YOUR config (gitignored, created by you)
apps/mobile/fastlane/Config.example.yaml
```

`fastlane/Fastfile` at the root only imports the real modules. It deliberately does not `Dir.chdir`: Fastlane parses a Fastfile inside its own `chdir` block and restores the directory afterwards, so a `chdir` there is undone before any lane runs. Instead, every path inside the modules is resolved absolutely from the file's own location (`apps/mobile/fastlane/modules/helpers.rb`):

```ruby
FASTLANE_DIR = File.expand_path("..", __dir__)   # apps/mobile/fastlane
APP_DIR = File.expand_path("..", FASTLANE_DIR)   # apps/mobile
CONFIG_FILE = File.join(FASTLANE_DIR, "Config.yaml")
```

The dart-define file, `ExportOptions.plist`, the build artifacts, `ios/` for CocoaPods and every credential path from `Config.yaml` are built from `APP_DIR`, and `flutter build` runs inside `APP_DIR`. That is why `bundle exec fastlane android build …` works identically from the repository root and from `apps/mobile/`. Both Fastfiles set `FASTLANE_SKIP_DOCS` so a run does not rewrite `README.md`, and Ruby's default external encoding to UTF-8.

---

## 2. Configuration

`Config.yaml` is required: `helpers.rb` aborts immediately if it is missing. Create it once:

```bash
cp apps/mobile/fastlane/Config.example.yaml apps/mobile/fastlane/Config.yaml
```

`apps/mobile/fastlane/.gitignore` ignores `*.yaml` (except the example), so your filled-in `Config.yaml` and every `*.json` / `*.p8` credential beside it stay out of git. In CI, `fastlane.yml` writes it from the `FASTLANE_CONFIG_YAML_B64` secret ([`01_cicd.md` §7](01_cicd.md#7-secrets)). Relative paths in `Config.yaml` are resolved against `apps/mobile/`, whichever directory you run fastlane from; absolute paths are used as is.

### Fields to fill in

| Key | Meaning |
|:---|:---|
| `flutter.default_version` | Default answer to the "Flutter version" prompt. `stable` means the Flutter this machine resolves (the `.fvmrc` pin when fvm is installed, else the one on PATH); an exact version must match it ([§7](#7-toolchain-setup-inside-a-lane)) |
| `default_app_version` | Default answer to the "app version" prompt |
| `valid_flavors` | Accepted flavor names. `none` is always accepted on top of this list |
| `app_bundle_ids.ios` / `.android` | Base bundle ID, without any flavor suffix |
| `firebase.app_ids.<platform>.<flavor>` | Firebase App ID per platform and flavor, plus a `default` key. A flavor with no entry falls back to `default` with a warning, which uploads to the default app |
| `firebase.credentials_map.<flavor>` | Path to the Firebase service-account JSON per flavor; no entry falls back to `default` |
| `app_store_connect.api_key_id` / `.issuer_id` | App Store Connect API key identifiers |
| `app_store_connect.apple_ids.<flavor>` | Numeric Apple ID per flavor, required by the TestFlight upload |
| `paths.firebase_testers_file` | Text file of tester emails for Firebase App Distribution |
| `paths.google_play_key_prod` / `_dev` | Google Play service-account JSON files |
| `paths.app_store_connect_key_filepath` | The `.p8` API key file. Its name must be `AuthKey_<app_store_connect.api_key_id>.p8`: `xcrun altool --apiKey <id>` takes no key path and finds the key only by that name. Locally a differently named file still uploads through a renamed temporary copy and a warning; `fastlane.yml` refuses it |

### Gems and plugins

The one plugin, `fastlane-plugin-firebase_app_distribution`, is already listed in `apps/mobile/fastlane/Pluginfile`. Install everything once and always run through Bundler:

```bash
bundle install                         # from the repository root (or from apps/mobile/)
bundle exec fastlane android build …   # same from either directory
```

The `Gemfile.lock` files are generated and not committed (the root `.gitignore` ignores every `*.lock`), so each machine and CI run resolves the newest compatible gems; add a version constraint to both Gemfiles to hold one back. They need Ruby 3.2 or newer (`fastlane.yml` uses 3.3). If `bundle exec fastlane` answers `bundler: command not found: fastlane` after a successful install, the gem executables directory is not on your `PATH` (`gem env | grep "EXECUTABLE DIRECTORY"` names it). Do not run `fastlane add_plugin`: the plugin is already there, the command is interactive and fails in CI. Add a new plugin by hand to `apps/mobile/fastlane/Pluginfile`.

---

## 3. Lanes

Every lane is interactive: any parameter you omit is prompted for, and passing it on the command line skips the prompt, which is what makes the lanes CI-friendly. Without a terminal (CI, a pipe) a parameter you omit takes its default and the lane says so: `flutter_version` → `flutter.default_version`, `version` → `default_app_version`, `build_number` → `auto`, `build_type` → `apk`, `track` → `internal`, and `distribute_store` / `distribute_firebase` → `false`, so nothing is uploaded unless the command line asks for it. `flavor` has no default. Command-line values are checked before any setup: `version` is one to three dot-separated integers, `build_number` a positive integer or `auto`, `build_type` `apk` or `aab`, `flavor` one of `valid_flavors`.

### Android — `apps/mobile/fastlane/modules/android_lanes.rb`

| Lane | What it does | Parameters |
|:---|:---|:---|
| `android build` | Build APK or AAB and distribute | `flavor`, `build_type` (`apk`/`aab`), `version`, `build_number`, `flutter_version`, `distribute_store`, `distribute_firebase`, `track`, `change_log`, `change_log_file`, `skip_setup`, `skip_build`, `flutter_upgrade` |
| `android upload` | Upload an already-built artifact to Play (forces `skip_build`, `skip_setup`, `distribute_store:true`) | `flavor`, `build_type`, `version`, `track` |
| `android store` | Prod release to Play (forces `flavor:prod`, `build_type:aab`, `distribute_store:true`) | `version`, `build_number`, `track` |

### iOS — `apps/mobile/fastlane/modules/ios_lanes.rb`

| Lane | What it does | Parameters |
|:---|:---|:---|
| `ios build` | Build IPA and distribute to TestFlight and/or Firebase | `flavor`, `version`, `build_number`, `flutter_version`, `distribute_store`, `distribute_firebase`, `change_log`, `change_log_file`, `skip_setup`, `skip_build`, `flutter_upgrade` |
| `ios upload` | Upload an existing IPA to TestFlight, no rebuild | `flavor`, `version` |
| `ios store` | Prod release to TestFlight (forces `flavor:prod`, `distribute_store:true`) | `version`, `build_number` |

### Cross-platform — `apps/mobile/fastlane/modules/flutter_lanes.rb`

| Lane | What it does | Parameters |
|:---|:---|:---|
| `flutter` | Prompts once for shared inputs, sets up the toolchain once, then runs `fastlane ios build` followed by `fastlane android build` | `flavor`, `version`, `build_number`, `build_type`, `flutter_version`, `distribute_store`, `distribute_firebase`, `track`, `change_log`, `skip_setup`, `flutter_upgrade` |
| `store` | Same orchestration with prod and store defaults: `ios store` then `android store` | `version`, `build_number`, `track`, `flutter_version`, `change_log`, `skip_setup`, `flutter_upgrade` |

Both cross-platform lanes run iOS first and abort the whole run if it fails. Every iOS lane needs macOS with Xcode: on any other host it stops before the first prompt, naming the lane and the host. On Linux, build Android with `android build` / `android store`.

### Change log

A lane takes its change log from, in this order: `change_log:` (always wins), `change_log_file:` (a path passed explicitly; the cross-platform lanes write it once to a temp directory outside the repository and delete it afterwards), then an interactive prompt. Nothing is read implicitly. Valid tracks are `internal`, `alpha` (closed testing), `beta` (open testing) and `production`; a custom closed-testing track created in the Play Console is passed by its own name as `track:<name>`.

### Examples

```bash
# Dev APK to Firebase testers
bundle exec fastlane android build flavor:dev build_type:apk distribute_firebase:true change_log:"Fix login bug"

# Local build only — no distribution, no toolchain setup (fastest)
bundle exec fastlane android build flavor:dev build_type:apk distribute_firebase:false distribute_store:false skip_setup:true

# Prod AAB to the Play internal track
bundle exec fastlane android store version:1.2.0 build_number:45 track:internal

# Prod IPA to TestFlight
bundle exec fastlane ios store version:1.2.0 build_number:45

# Both platforms, dev flavor, Firebase only
bundle exec fastlane flutter flavor:dev version:1.2.0 build_number:auto distribute_firebase:true distribute_store:false

# Both platforms, prod, to both stores
bundle exec fastlane store version:1.2.0 build_number:auto track:internal
```

### Build numbers

`build_number` accepts a positive integer or `auto` (an empty value also means `auto`). With `auto`, `determine_build_number` works it out:

| Distribution | `auto` resolves to |
|:---|:---|
| store, iOS | latest TestFlight build for that version + 1 |
| store, Android | highest Google Play version code on the track + 1 |
| Firebase only | latest Firebase App Distribution release + 1 |
| none (local build) | the build number in `apps/mobile/pubspec.yaml` (`version: 1.0.0+N` gives `N`) |

When `auto` needs a store or Firebase and the lookup fails (credential file missing, an example placeholder still in `Config.yaml`), the lane stops before any setup and tells you to pass `build_number:<n>`. It never falls back to the pubspec number there, which would collide with a release already uploaded. `versionCode` and `versionName` are bound to Flutter in `build.gradle.kts`, so the `--build-number` / `--build-name` the lane passes win over the pubspec.

---

## 4. Signing

`apps/mobile/android/app/build.gradle.kts` declares three signing configs, each reading a properties file from `apps/mobile/android/`:

| Config | Properties file | Used by flavor |
|:---|:---|:---|
| `dev` | `key-dev.properties` | `dev` |
| `staging` | `key-stg.properties` | `staging` |
| `prod` | `key.properties` | `prod` |

### Release builds refuse the dev key

| Build | Flavor `staging` / `prod` without its properties file |
|:---|:---|
| `--debug`, `--profile` | Signed with the committed dev key, so a fresh clone runs every flavor |
| `--release` (APK or AAB) | Fails in `pre<Flavor>ReleaseBuild`, before anything is packaged or signed |

The failure names the missing file. The guard hangs off the `pre…ReleaseBuild` task that every release entry point runs (`flutter build`, the Fastlane lanes, `./gradlew assemble…|bundle…`), so none of them can produce a release signed with the public key. The Android lanes check the same thing before anything else, so a missing file stops `android build flavor:prod|staging` in about two seconds.

Staging alone has an escape hatch, for a pipeline that deliberately ships staging to testers with the dev key: `-PallowDevKeystoreForStaging=true`, or `export ORG_GRADLE_PROJECT_allowDevKeystoreForStaging=true` for a whole CI job. Prod has none. Anyone can sign an update to a dev-key-signed staging app, so prefer a real `key-stg.properties`.

### The committed dev keystore

`apps/mobile/android/key-dev.properties` and `keystore-dev.jks` are tracked in git so a fresh clone builds and runs. That is fine for `dev`; `apps/mobile/android/.gitignore` ignores every other `*.jks`, `*.keystore`, `key.properties` and `key-*.properties`.

> [!CAUTION]
> Never ship a production release with the dev keystore. It is public in the repository: anyone can sign an APK that the OS treats as an update to yours.

Generate your own release key:

```bash
keytool -genkey -v -keystore ~/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `apps/mobile/android/key.properties` (already git-ignored):

```properties
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

Staging reads `key-stg.properties` in the same format, ideally pointing at a second key. Keep the `.jks` outside the repository and back it up somewhere durable: losing it means you can never publish an update to that Play listing again (RULE-66).

---

## 5. Bundle IDs

`helpers.rb` derives the bundle ID by appending a flavor suffix. The staging suffix differs per platform (Gradle uses `.stg`, the Xcode project `.staging`), so the helper takes the platform and matches each native project exactly:

```ruby
def get_bundle_id_with_suffix(base_bundle_id, flavor, platform)
  return base_bundle_id if flavor.nil? || flavor.empty?
  case flavor
  when 'dev' then "#{base_bundle_id}.dev"
  when 'staging' then platform == :ios ? "#{base_bundle_id}.staging" : "#{base_bundle_id}.stg"
  else base_bundle_id
  end
end
```

| Flavor | Android: Gradle `applicationIdSuffix` | Android: Fastlane bundle ID | iOS: Xcode `PRODUCT_BUNDLE_IDENTIFIER` | iOS: Fastlane bundle ID |
|:---|:---|:---|:---|:---|
| `dev` | `.dev` | `<base>.dev` | `com.example.codebase.dev` | `<base>.dev` |
| `staging` | `.stg` | `<base>.stg` | `com.example.codebase.staging` | `<base>.staging` |
| `prod` | none | `<base>` | `com.example.codebase` | `<base>` |

`<base>` is `app_bundle_ids.android` / `app_bundle_ids.ios` from `Config.yaml`. These lists are maintained independently and nothing checks that they agree: if you add a flavor or rename a suffix, change the helper, Gradle and Xcode in the same commit, or a staging upload looks up a store listing that does not match the artifact.

---

## 6. Flavors and env files

| Flavor | applicationId suffix | dart-define file expected by Fastlane | Present |
|:---|:---|:---|:---|
| `dev` | `.dev` | `apps/mobile/env.dev` | yes |
| `staging` | `.stg` | `apps/mobile/env.stg` | yes |
| `prod` | none | `apps/mobile/env.prod` | no: you must create it |

`helpers.rb` maps flavor to file (`env.dev`, `env.stg`, else `env.prod`) and refuses to build when that file is missing. The path is absolute, built from `APP_DIR`, so it is the same file from either entry point.

> [!IMPORTANT]
> A prod release cannot be built until you create `apps/mobile/env.prod`. That is deliberate: skipping the flag with a warning would let a prod build succeed with every `String.fromEnvironment` in `platform/core/lib/src/kernel/utils/env_constants.dart` empty, producing a signed APK that points at an empty API URL. Copy the key names from `apps/mobile/env.dev`.

`env.prod` is git-ignored by name in `apps/mobile/.gitignore`; `env.dev` and `env.stg` are committed on purpose (no secrets, a fresh clone must build). In CI, prod builds get `env.prod` from the `ENV_PROD_B64` secret.

---

## 7. Toolchain setup inside a lane

Unless you pass `skip_setup:true`, every lane calls `setup_flutter_environment`. FVM is optional: it is used only when the workspace pins a version (`.fvmrc`) and `fvm` is installed, the same rule as `tools/shared/toolchain.dart`; `FASTLANE_USE_FVM=true|false` overrides the detection.

| `flutter_version` | With FVM | Without FVM |
|:---|:---|:---|
| `stable` (or empty) | `fvm install`, the `.fvmrc` pin | the `flutter` on PATH, as is |
| exact, e.g. `3.50.3` | must equal the `.fvmrc` pin, else the lane stops | must equal `flutter --version`, else the lane stops |

Nothing is upgraded implicitly; `flutter_upgrade:true` (opt-in, non-FVM only) runs `flutter channel stable` and `flutter upgrade --force` first. It then runs `install_dependencies`: `flutter clean`, `flutter pub get` (no lock files are committed; versions come from `pubspec_dependencies.yaml`, RULE-74), `flutter gen-l10n` for every `l10n.yaml`, `dart run build_runner build --workspace`, and the barrel pass, the same order as `tools/workspace_setup/configure.dart`. Because it runs `flutter clean` and a full `build_runner`, it is slow; use `skip_setup:true` for iterative local builds.

---

## 8. Release procedure

1. **Pick the version.** Decide the `version` (build name). Use `build_number:auto` unless you need a specific code.
2. **Verify signing.** `test -f apps/mobile/android/key.properties`: without it the release build stops in `preProdReleaseBuild` ([§4](#4-signing)).
3. **Verify the env file exists for the flavor** ([§6](#6-flavors-and-env-files)). For prod, create `apps/mobile/env.prod` first.
4. **Confirm `Config.yaml` is filled in**, particularly `firebase.app_ids`, `app_store_connect.apple_ids` and the credential paths.
5. **Dry run locally**, no distribution:
   ```bash
   bundle exec fastlane android build flavor:prod build_type:aab \
     distribute_store:false distribute_firebase:false skip_setup:true
   ```
6. **Ship it.**
   ```bash
   # Testers first
   bundle exec fastlane android build flavor:prod build_type:apk distribute_firebase:true \
     version:1.2.0 build_number:auto change_log:"…"

   # Then the stores
   bundle exec fastlane store version:1.2.0 build_number:auto track:internal
   ```
7. **Promote** from `internal` to `production` in the Play Console once validated. The lane uploads with `release_status: 'draft'`, so nothing goes live without an explicit promotion.
8. **Archive the obfuscation symbols.** Every lane builds with `--obfuscate --split-debug-info=apps/mobile/obfuscate` and prints that path. Without the symbol files `flutter symbolize` cannot read a crash from this release; keep them with the release (`fastlane.yml` uploads them as an artifact). The next build overwrites them.

### Pre-release checklist

- [ ] `apps/mobile/android/key.properties` exists and points at your release keystore, backed up outside the repository
- [ ] The env file for the target flavor exists (`apps/mobile/env.prod` for prod)
- [ ] `Config.yaml` is complete; credential JSON and `.p8` files are present at the configured paths
- [ ] `flutter analyze` is clean and package tests pass: `pr_quality_check.yml` gates this on PRs, but the release pipelines do not ([`01_cicd.md`](01_cicd.md#6-the-quality-gate))
- [ ] `sslPinning` in `apps/mobile/lib/app/app_profile.dart` holds real pins for this flavor if the build faces production traffic: the template declares `disabled` with a reason, which leaves traffic unpinned (RULE-48)
- [ ] Store release notes are written, and the build number does not collide with an existing release

---

## 9. iOS status

The iOS lanes are real and reasonably developed, not stubs:

- `run_flutter_build` deletes `Podfile.lock` and runs `pod deintegrate && pod install --repo-update` before every iOS build.
- It picks `ios/flavors/<flavor>/ExportOptions.plist` when a flavor is set, `ios/ExportOptions.plist` otherwise. If `flutter build ipa` archives but export fails, it retries `xcodebuild -exportArchive` up to three times, only when that file exists. Copy `apps/mobile/fastlane/ExportOptions.example.plist` there, drop the `.example` and replace every `YOUR_*` value.
- `distribute_to_app_store` calls `xcrun altool --upload-app` directly, with `API_PRIVATE_KEYS_DIR` set to the directory of the `.p8` key.

What is not wired up: the iOS steps of `azure-ci-cd.yml` and `flutter_build.yml` are commented out, and no workflow installs signing certificates. `fastlane.yml`'s `self-hosted` option must be a Mac whose keychain already holds them; pick `platform: android` to build Android only. `ios/flavors/<flavor>/GoogleService-Info.plist` is git-ignored; `fastlane.yml` restores it from `GOOGLE_SERVICE_INFO_<FLAVOR>_PLIST_B64` when set.

---

## See also

- [`01_cicd.md`](01_cicd.md): pipelines, secrets, and the open items listed there
- [`../getting-started/01_setup.md`](../getting-started/01_setup.md): flavors, env files, Firebase bootstrap
- [`../reference/03_tooling.md`](../reference/03_tooling.md): the `tools/` scripts Fastlane invokes
