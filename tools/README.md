🌍 *Choose Language:* [English](README.md) | [Tiếng Việt](README.vi.md)

# 🛠️ Development Tools

The command-line tools that set up, generate, check and clean this monorepo. `tools/` is a workspace member (package `core_tools`, see `tools/pubspec.yaml`), so every tool runs after a root `flutter pub get`. **Run them from the repository root.**

One-page table (command, purpose, exit codes, CI gate): [`docs/en/reference/03_tooling.md`](../docs/en/reference/03_tooling.md). Every tool also prints its own `--help`.

> **Rule**: tools write with `stdout.writeln()` / `stderr.writeln()`, never `print()` (RULE-65). A tool that shells out to `dart` / `flutter` goes through `tools/shared/toolchain.dart`, which detects FVM; never write an `fvm` prefix (RULE-73).

---

## 📁 Directory Structure

```text
tools/
├── pubspec.yaml                     # The core_tools package (a workspace member)
├── arch_check/                      # Layering rules R1-R22 (CI Gate 1)
│   ├── check.dart                   # The rules and their --help
│   ├── dart_source.dart             # Dart lexer: every import/export, comments and strings blanked
│   ├── source_rules.dart            # Lexical scans behind R8, R18, R19, R20
│   ├── platform_forks.dart          # R17's allow-list, each entry with its reason
│   └── native_imports.dart          # R22: native-only libraries behind a configurable import
├── composer/                        # New apps, their runners, the CI boot matrix
│   ├── composer.dart                # new / runners / matrix
│   ├── src/                         # new_app.dart, runners.dart, matrix.dart
│   └── app_template/                # Mustache files `composer new` renders into apps/<id>/
├── module_generator/                # New-module CLI
│   ├── generate.dart                # Entry point
│   ├── src/module_generator.dart    # Arguments, checks, writing, wiring, build steps
│   └── templates/                   # Mustache templates (api, common, domain, data, feature)
├── sample_cleanup/
│   └── remove_sample.dart           # Lists and removes whole modules
├── workspace_setup/
│   ├── configure.dart               # The fresh-clone setup script
│   └── firebase_stubs.dart          # --stub-firebase: compile-only Firebase files
├── barrel_generator/
│   └── generate.dart                # Writes a platform package's one barrel
├── docs_check/                      # Doc paths, en-vi parity, RULE-ID citations (CI Gate 5)
│   ├── check.dart
│   ├── parity.dart  rule_ids.dart  translations.dart
│   ├── allowlist.txt                # Deliberately absent paths, each with its reason
│   └── parity_allowlist.txt         # Intentional en/vi shape differences, each with its reason
├── unused_checker/                  # Unused packages, files, assets, translation keys
├── code_review/                     # Gemini AI review (advisory)
├── coverage_report/report.dart      # Per-package line coverage from lcov.info (advisory)
├── firebase/firebase_config.dart    # Per-flavor Firebase configuration for one app
├── theme_generator/theme_setting.dart  # Splash screen and app icons
├── android_compliance/              # 16KB page-size check (16kb_check.sh, 16kb_check.bat)
├── dependency_sync.dart             # Version catalog -> every pubspec (CI Gate 4)
├── check_outdated.dart              # Outdated catalog packages on pub.dev
├── shared/                          # app_locator, contract_scan, toolchain (FVM), workspace walk
└── test/                            # The tools' own tests (CI Gate 1)
```

---

## 🚀 Quick Usage

### 🏗️ Module generator
A module is **one package**, `modules/<name>`, with its layers as folders under `lib/src/` and its public API in `lib/<name>.dart`.

```bash
dart tools/module_generator/generate.dart profile                        # Provider screen + a stack route (the defaults)
dart tools/module_generator/generate.dart chat --sm bloc --route tab     # BLoC + a bottom-nav tab
dart tools/module_generator/generate.dart payment --no-ui                # domain + data only, no screen, no route
dart tools/module_generator/generate.dart chat --apps mobile             # compose it into mobile only
```

| Option | Values |
|:--|:--|
| `<name>` | `lower_snake_case`; not `app` or `platform*`; not an existing `modules/<name>` or a catalog package |
| `--sm` | `provider` (default) · `bloc` · `none` |
| `--route` | `stack` (default) · `tab` · `none` |
| `--no-ui` | no feature layer: no screen, no route, no ARB files |
| `--apps` | comma-separated app ids (default: every app) |
| `--no-build` | write and wire only; skip `pub get`, `gen-l10n` and `build_runner` |

It writes `modules/<name>/` (pubspec, `lib/<name>.dart`, `lib/di/module.dart`, the domain repository interface, the data repository, and for a UI module the page, controller, localization, route and tests), adds the package to the root `workspace:` list, and in each composed app adds the path dependency, the `di/module.module.dart` import and one `ExternalModule` line to `lib/di/injection.dart`. Then it runs `flutter pub get`, `gen-l10n` and `build_runner`. A refused argument exits `64`, a refused name exits `1`; nothing is written in either case. If a build step fails the module stays on disk and the remaining commands are printed. A new `tab` gets an `order` 10 above the highest existing one. Walk-through: [`01_new_feature.md`](../docs/en/guides/01_new_feature.md).

### 🧹 Remove a module
```bash
dart tools/sample_cleanup/remove_sample.dart --list           # every module and who depends on it
dart tools/sample_cleanup/remove_sample.dart auth home        # dry run: what would be deleted or edited
dart tools/sample_cleanup/remove_sample.dart auth home --apply
```

It deletes `modules/<id>/` and removes its root `workspace:` line and, in every app, its path dependency, import and `ExternalModule` entry. It refuses a module another module still depends on (`onboarding` and `settings` need `auth`; `onboarding` needs `home`) unless you name them together. Then run `flutter pub get`, `build_runner`, `arch_check`, `flutter analyze` and each app's smoke test. Docs that name the removed module are reported by `docs_check` as INFO, not failure.

### 🧩 Composer (apps and runners)
```bash
dart tools/composer/composer.dart new reports --platforms web,windows --modules auth,settings --name "Codebase Reports"
dart tools/composer/composer.dart runners --app admin                      # generate the git-ignored runners
dart tools/composer/composer.dart runners --app admin --platform linux --force   # after a Flutter upgrade
dart tools/composer/composer.dart matrix pr                                # one line of JSON for CI
```

- `new <id>` creates `apps/<id>` (profile, hooks, `lib/di/injection.dart`, smoke and boot tests, `env.dev`, `.gitignore`) from `tools/composer/app_template/` and adds it to the root workspace. It generates no runner. Edit `lib/app/app_profile.dart` and `lib/di/injection.dart` by hand afterwards.
- `runners` generates the runner of every platform whose `/<platform>/` line is in the app's `.gitignore`: `flutter create` in a temporary directory, then a fixed patch set (macOS network entitlement, `libgcc_s` linked before `flutter` on Linux, `sqlite3.wasm` and `drift_worker.js` for a web app that uses the database). A runner that is not in `.gitignore` (mobile's `android/` and `ios/`) is never written. `--offline` makes no network call. Running it twice writes nothing the second time. This is how a platform is reproducible (RULE-83).
- `matrix pr|full` prints the boot rows CI uses: `pr` one row per app that declares the web or Linux, `full` one per app and Android, iOS, Windows or macOS.

Exit `0` done · `1` a failed step · `64` bad arguments. Recipes: [`13_app_composition.md`](../docs/en/guides/13_app_composition.md).

### 🛡️ Architecture check (Gate 1)
```bash
dart tools/arch_check/check.dart          # exits 1 on a violation
dart tools/arch_check/check.dart --help   # every rule, in full
```
It reads imports and pubspecs only, needs no codegen, and finishes in seconds. Any argument other than `--help` exits `64`.

| Rule | What it holds |
|:--|:--|
| R1 | `platform/*` never imports or declares a package under `modules/` |
| R2 | Domain is pure Dart: `lib/src/domain/**` and `platform_core`'s `lib/domain.dart` |
| R3 | Inside a module, feature and data never import each other and `src/api` imports no other layer; another module only through `package:<m>/<m>.dart`, only from `src/feature` |
| R4 | Public constants live in `utils/` (`styles/` is exempt) |
| R5 | Every imported package is declared |
| R6 | A file named `*.g.dart` / `*.freezed.dart` / `*.config.dart` / `*.module.dart` carries its generator header |
| R7 | Responsive sizing goes through `BuildContext` (`context.w(16)`, never `16.w`) |
| R8 | A removable contract resolves with `getItOrNull` / `getAllOrEmpty` outside its own module |
| R10 | Only `apps/<id>/lib/di/injection.dart` imports a module |
| R11 | Platform direction: `core` reaches nothing; `infra` → `core`; `notifications` → `core`, `infra`; `ui` → `core`, `infra`; `shell` → all four |
| R12 | No `.ps1` |
| R13 | No `// ignore:` / `// ignore_for_file:`; one root `analysis_options.yaml` |
| R14 | `data_sources/`, never `datasources/` |
| R15 | The `I` prefix marks interfaces only |
| R17 | Platform forks (`Platform.isX`, `kIsWeb`, `dart.library.…`) only in the allow-list of `platform_forks.dart` |
| R18 | `on<Event>` handlers are `async` |
| R19 | No `print` / `debugPrint`; use `DynamicLogger` |
| R20 | No raw numbers for layout and paint |
| R21 | Every ARB file has exactly the keys of `en.arb`, in `lowerCamelCase` |
| R22 | Native-only libraries (`dart:ffi`, `drift/native`, …) only behind a configurable import |

R9 and R16 are retired. Each rule's registry id is in [`01_rules.md`](../docs/en/reference/01_rules.md).

### 📚 Docs check (Gate 5)
```bash
dart tools/docs_check/check.dart                                   # exits 1 on a dead path, parity mismatch or RULE-ID problem
dart tools/docs_check/check.dart --verbose                         # plus a copy-paste allowlist block
dart tools/docs_check/check.dart --stale-translations              # vi files behind their en source
dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md   # after syncing one (commit en first)
```
- **Paths.** Every backticked span that starts with a real top-level directory, and every markdown link, must exist. A `<placeholder>` segment makes a span a template: only the part before it must exist. A glob must match something.
- **Parity.** `docs/en/<f>.md` and `docs/vi/<f>.md`, and `<name>.md` and `<name>.vi.md`, must have the same count of headings per level, fenced code blocks and table rows. An intentional difference goes in `parity_allowlist.txt`.
- **RULE-IDs.** Every `RULE-NN` must be a row of the registry, defined once, and the vi registry defines the same ids.
- **Allowlist.** `allowlist.txt` lists paths that are correctly absent, one per line with a reason: generated, secret, tutorial or placeholder, or historical (named only in `docs/history/`). Anything else is drift: fix the document.
- A dead path into a removed sample module (`modules/<id>` gone) is summarised as INFO.

### 📦 Barrel generator (platform packages only)
```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
```
Writes the package's one barrel, `lib/<package_name>.dart`: an `export` of every Dart file under `lib/`, sorted, then `dart format`. Run it after adding, renaming or deleting a `lib/` file, and after `gen-l10n` / `build_runner`, because generated libraries on disk are exported too. It skips `*.g.dart`, `*.freezed.dart`, `part of` files and the targets of a configurable import (the file holding the directive is exported instead). Only the five `platform/` packages have a generated barrel (RULE-75): a module's `lib/<id>.dart` is written by hand. CI fails if the barrel pass changes a tracked `.dart` file.

### ⚙️ Workspace setup
```bash
dart tools/workspace_setup/configure.dart                  # a fresh clone: everything
dart tools/workspace_setup/configure.dart --stub-firebase  # + compile-only Firebase files where absent (what CI runs)
dart tools/workspace_setup/configure.dart --no-runners     # skip the generated runners
```
In order: activate `flutterfire_cli` (not with `--stub-firebase`), `flutter clean`, `flutter pub get`, `gen-l10n` in every package with an `l10n.yaml`, `dart run build_runner build --workspace`, the barrel generator for every `platform/` package, then `composer runners`. It stops at the first failing command with that command's exit code. `--stub-firebase` writes `firebase_options_<flavor>.dart` per flavor and a `google-services.json` per Android flavor, only where absent; the app compiles, but nothing Firebase-backed works.

### 📦 Dependency tools
```bash
dart tools/dependency_sync.dart           # write catalog versions into every pubspec, then pub get
dart tools/dependency_sync.dart --check   # report drift only; exit 1 on drift (CI Gate 4)
dart tools/check_outdated.dart            # newer versions on pub.dev; on a terminal, offers to bump the catalog
```
`pubspec_dependencies.yaml` is the only place versions live (RULE-74). `--check` also fails on a hosted dependency the catalog does not pin.

### 🧹 Unused checker
```bash
dart tools/unused_checker/check_unused_packages.dart   # declared but never imported (CI, blocking; RULE-06)
dart tools/unused_checker/check_script.dart            # every check: packages, files, assets, translation keys
```
Each script takes `--help`. The file, asset and translation checks work by textual reference, so they report false positives for anything reached dynamically. Confirm before deleting.

### 🤖 Code review (AI, advisory)
```bash
dart tools/code_review/code_review.dart --changed
dart tools/code_review/code_review.dart --all --focus architecture,security
```
Needs a Gemini API key (`--api-key`, `GEMINI_API_KEY`, or the git-ignored `tools/code_review/.gemini_api_key`). Details: [`code_review/README.md`](code_review/README.md).

### 🔥 Firebase, theme, coverage, Android
```bash
dart tools/firebase/firebase_config.dart --app mobile       # interactive; needs the Firebase CLI, logged in
dart tools/theme_generator/theme_setting.dart --app mobile  # splash + icons; needs the app's android/ and ios/
dart tools/coverage_report/report.dart                      # after `flutter test --coverage` in each package
dart tools/coverage_report/report.dart --min 60 --min-package 40   # make it a gate
./tools/android_compliance/16kb_check.sh apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-release.apk
```
`--app` is required while the workspace holds more than one app. `firebase_config.dart` needs a terminal on stdin and stdout. The `.bat` twin of the 16 KB check only locates Git Bash and runs the `.sh`.

---

## ✅ Tests for the tools

Each gate is one of these scripts, and a gate that quietly stops failing looks like a clean PR. `tools/test/` runs each tool as a subprocess against a throwaway workspace in a temp directory and asserts the exit code and output. It is the second half of CI Gate 1.

```bash
cd tools && dart test                            # the whole suite
cd tools && dart test test/arch_check_test.dart  # one tool
```

When you change a gate, add the case that would have caught the bug (RULE-64).

---

## 🔑 Prerequisites

- **Dart SDK** >= 3.14.3 and **Flutter SDK** >= 3.50.3 (`.fvmrc` pins it; FVM is optional)
- **Ruby**: only for Fastlane
- **Gemini API key**: only for the code review tool
- **Firebase CLI** (`npm install -g firebase-tools`, then `firebase login`): only for `firebase_config.dart`

---

**Next:** [`04_review_checklist.md`](../docs/en/reference/04_review_checklist.md) · [`01_rules.md`](../docs/en/reference/01_rules.md) · [`03_daily_workflow.md`](../docs/en/getting-started/03_daily_workflow.md)
