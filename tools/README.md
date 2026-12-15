🌍 *Choose Language:* [English](README.md) | [Tiếng Việt](README.vi.md)

# 🛠️ Development Tools

This folder holds the developer CLI tools that automate the workflow and keep code quality up in this Flutter Clean Architecture monorepo. `tools/` is a workspace member (package `core_tools`, see `tools/pubspec.yaml`), so every tool runs after a root `flutter pub get`. **Always run them from the repository root.**

One-page reference (command, purpose, exit codes, CI gate): [`docs/en/reference/03_tooling.md`](../docs/en/reference/03_tooling.md). Every tool's full detail — arguments, refusals, failure modes — is in [§ Full reference](#-full-reference-tool-by-tool) below.

> **Rule**: CLI tools in this folder **must not** use `print()`; they write with `stdout.writeln()` / `stderr.writeln()` (RULE-65). A tool that shells out to `dart` / `flutter` detects FVM through `tools/shared/toolchain.dart` — never hardcode an `fvm` prefix (RULE-73).

---

## 📁 Directory Structure

```text
tools/
├── pubspec.yaml                     # The core_tools package (a workspace member)
├── arch_check/                      # 🛡️ Enforces the layering rules (CI Gate 1)
│   ├── check.dart                   # R1-R22: dependency direction, pure-Dart domain, feature boundaries, scaling through context, the shell catalog, platform forks, async Bloc handlers, no console diagnostics, no raw layout numbers, translations that agree, native-only libraries kept off the web…
│   ├── dart_source.dart             # The Dart lexer: every `import` / `export` with every URI it names; comments and strings blanked for the scans
│   ├── source_rules.dart            # The lexical scans behind R8 (throwing lookups), R18 (`on<>` handlers), R19 (`print`) and R20 (raw layout numbers)
│   ├── platform_forks.dart          # R17's allow-list (every entry with its reason) and the fork scan
│   └── native_imports.dart          # R22: native-only libraries only on the native side of an allow-listed configurable import
├── composer/                        # 🧩 Composes apps from app_manifest.yaml (CI Gate 0)
│   ├── composer.dart                # sync / verify / list / describe / reconcile / new / runners — generates the workspace list, app dependencies, injection.dart, facts, report, the .gitignore runners region; declares orphaned capabilities absent; creates an app; generates its web and desktop runners
│   ├── src/                         # manifest_v2 (schema), catalog, package_facts, provisions, facts_emit, report, profile_summary, native_flavors (Gradle / Xcode flavors), checks (V3, V6–V8, V10–V13, V15–V17), platform_notes, new_app, runners (`composer runners`)
│   ├── app_template/                # Mustache files `composer new` renders into apps/<id>/ (manifest, pubspec, README, lib/, test/, integration_test/, test_driver/, env.dev)
│   └── bootstrap.dart               # Partial checkout: prunes absent members so `pub get` resolves (no package imports)
├── docs_check/                      # 📚 Every path the docs name must exist (CI Gate 5)
│   ├── check.dart
│   ├── parity.dart                  # en <-> vi parity: headings per level, code blocks, table rows
│   ├── rule_ids.dart                # RULE-NN citations against the registry
│   ├── translations.dart            # translated-from stamps and stale translations
│   ├── allowlist.txt                # Deliberately absent paths, each with its reason
│   └── parity_allowlist.txt         # Intentional en/vi shape differences, each with its reason
├── shared/                          # 🔗 Code shared between tools
│   ├── app_locator.dart             # Finds apps by app_manifest.yaml, picks one with --app <id>
│   ├── contract_scan.dart           # Static reading of DI contracts: implementers (R8) and exact-type registrations (R16, V3, V10) — one scanner for arch_check and composer
│   ├── toolchain.dart               # FVM detection (.fvmrc + `fvm --version`) for every tool that runs dart/flutter
│   └── workspace.dart               # The one discovery walk (pubspecs, app manifests, lcov) and its skip set
├── sample_cleanup/                  # 🧹 Classifies and safely removes sample code
│   └── remove_sample.dart           # --list / dry-run / --apply, with rollback
├── sample_manifest.yaml             # 📑 Source of truth: which package is sample/framework/shell
├── module_generator/                # 🏗️ New-module CLI (Feature/Domain/Data/Core/Custom/API)
│   ├── generate.dart                # Main entry point
│   ├── src/
│   │   ├── input_actions.dart       # CLI arguments & interactive input, name validation
│   │   ├── module_type.dart         # ModuleType, StateManagementType, FeatureRouteContribution enums; ModuleConfig
│   │   ├── pubspec_generator.dart   # Generates pubspec.yaml with the right dependencies for the layer
│   │   └── common_helpers.dart      # Creates folders/templates, writes app_manifest.yaml, runs commands, rollback
│   └── templates/                   # Mustache templates (api, common, domain, data, feature/{bloc,provider,default,routing,localization,test})
├── barrel_generator/                # 📦 Generates barrel files (export *.dart)
│   └── generate.dart                # Writes a package's one barrel, lib/<package_name>.dart
├── code_review/                     # 🤖 AI-powered code review (Gemini)
│   ├── code_review.dart             # Entry point
│   ├── lib/                         # The tool's core
│   ├── review_prompt.md             # The detailed AI prompt
│   ├── code_review_config.json      # Settings (language, batching) — never holds the API key
│   └── README.md                    # Detailed docs (README.vi.md: Vietnamese)
├── unused_checker/                  # 🧹 Finds and cleans up unused resources
│   ├── check_script.dart            # Runs every check at once
│   ├── check_unused_assets.dart     # Unused assets
│   ├── check_unused_file.dart       # Orphaned files
│   ├── check_unused_packages.dart   # Packages declared but never imported
│   ├── check_unused_translate.dart  # Unused translation keys
│   ├── monorepo_helper.dart         # Shared: repo root, package discovery
│   └── output_formatter.dart        # Shared: output formatting
├── workspace_setup/                 # ⚙️ Whole-workspace setup
│   ├── configure.dart               # Cross-platform script (Windows/macOS/Linux)
│   └── firebase_stubs.dart          # --stub-firebase: compile-only Firebase options + google-services.json (dart:io only)
├── coverage_report/                 # 📊 Per-package line coverage from lcov.info (CI Gate 3, advisory)
│   └── report.dart
├── test/                            # ✅ The tools' own tests (`cd tools && dart test`, CI Gate 1)
├── firebase/                        # 🔥 Multi-environment Firebase configuration
│   └── firebase_config.dart
├── theme_generator/                 # 🎨 Splash screen & app icons
│   └── theme_setting.dart
├── android_compliance/              # 📱 Android 15+ 16KB page-size check
│   ├── 16kb_check.sh                # macOS/Linux (the actual implementation)
│   └── 16kb_check.bat               # Windows — runs the .sh through Git Bash
├── dependency_sync.dart             # 📦 Syncs dependency versions from the catalog (Gate 4 with --check)
└── check_outdated.dart              # 🔄 Checks for outdated packages on pub.dev
```

---

## 🚀 Quick Usage

### 🛡️ Architecture Check (layering rules)
```bash
# Check the architecture rules (R1–R22) — exits 1 on a violation (CI-ready):
dart tools/arch_check/check.dart

# Full description of each rule:
dart tools/arch_check/check.dart --help
```

It runs before `flutter analyze` in CI: it only reads imports and pubspecs and needs no codegen,
so it finishes in a few seconds, and it is the only thing that
can see layering — `analysis_options.yaml` has no idea that core must not import a feature. Any
argument other than `--help` is refused (exit 64).

R7 is also beyond the analyzer. `core_responsive` ships no extension on `num`, so `16.h` does not
compile — but an extension left over in another package, or one someone adds, would still
type-check while reading a global that notifies nobody. Only `context.h(16)` registers an
`InheritedWidget` dependency and rebuilds when the metrics change.

### 🧩 Composer (composing apps from manifests)
```bash
# Regenerate the workspace list, each app's dependencies and injection.dart from every app_manifest.yaml:
dart tools/composer/composer.dart sync

# Check only (CI Gate 0) — exits 1 on drift, writes nothing; implies --strict:
dart tools/composer/composer.dart verify

# Show what an app composes (--app narrows to one app; works with list/sync/verify):
dart tools/composer/composer.dart list --app admin

# What an app declares and what the shell resolves from it, and every manifest key:
dart tools/composer/composer.dart describe --app admin
dart tools/composer/composer.dart describe --catalog

# A third app, by command (it generates no runner — `runners` does, next):
dart tools/composer/composer.dart new reports --name "Codebase Reports" --platforms web,windows --modules auth,settings --org com.acme

# Generate the runner of every `runner: scaffold` platform (git ignores them; configure.dart runs this last):
dart tools/composer/composer.dart runners --app admin
dart tools/composer/composer.dart runners --app admin --platform linux --force   # regenerate one, after a Flutter upgrade

# The matrix CI boots, as one line of JSON (pr: web and Linux per app; full: Android, iOS, Windows, macOS):
dart tools/composer/composer.dart describe --ci-matrix pr
```

Only the region between the `composer:managed` and `composer:end` markers is generated; the rest
of those files stays hand-written. `--strict` turns a module declared in a manifest but absent
from disk into an error instead of a warning. An unknown command or flag is refused (exit 64). A
pubspec/manifest that is not valid YAML (usually a duplicate key) is refused with the file and line
instead of crashing; a package both inside the `composer:managed:deps` region and declared by hand
gets its own message. A structurally invalid manifest (a `phase` other than `before`/`after`, an
unknown layer, a duplicate id, an unknown key, …) is refused before any command with
`apps/<id>/app_manifest.yaml: <key>: <problem>`, exit 1, nothing written. When a module declared in
a manifest is not on disk, the PARTIAL COMPOSITION warning lists only the files that run actually
rewrote.
The opposite case — a package directory under `modules/` or `platform/` that no app composes (left
behind after a module was dropped from every manifest) — fails `verify` and is a warning under
`sync`, naming the directory and the fix: delete it, or re-add it to a manifest.

```bash
# Partial checkout (a module submodule not initialised): composer needs a resolved workspace, and pub
# refuses one that lists a member with no pubspec.yaml. This imports no package, so it runs first:
dart tools/composer/bootstrap.dart            # --dry-run to report only
flutter pub get
dart tools/composer/composer.dart sync
dart tools/workspace_setup/configure.dart
```

`bootstrap` only removes — from the root `composer:managed:workspace` region and each app's
`composer:managed:deps` region — entries whose directory has no `pubspec.yaml`, and prints the
`git checkout --` line that undoes it. A full checkout has nothing to prune (exit 0, nothing
written). Exit 1, nothing written, when a present package has a hand-written path dependency on a
missing one — initialise that submodule too. See `docs/en/guides/12_module_isolation.md` § 2.

### 📚 Docs Check (paths named in the docs)
```bash
# Every repo path a Markdown file names must exist — CI Gate 5:
dart tools/docs_check/check.dart

# Plus a copy-paste allowlist block for the dead references:
dart tools/docs_check/check.dart --verbose
```

The same run checks **en ↔ vi parity**: every `docs/en/**.md` with a `docs/vi` counterpart, and
every `<name>.md` with a `<name>.vi.md` beside it, must have the same number of headings per level,
fenced code blocks and table rows in both languages. A difference exits 1 with both counts; an
intentional one goes in `tools/docs_check/parity_allowlist.txt` as `<english file> <metric>` with a
reason.

It checks every `*.md` in the repository: backticked spans that start with a real top-level
directory, and Markdown links (resolved relative to the file containing them). Deliberately absent
paths (generated files, secrets, "create this file yourself") live in
`tools/docs_check/allowlist.txt` with their reason. Exits 1 on an unexplained dead reference, 64 on
an unknown argument.

### 🧹 Sample Cleanup (removing sample code)
```bash
# Which packages are sample, framework or shell:
dart tools/sample_cleanup/remove_sample.dart --list

# Preview removing the 'auth' bundle (dry-run by default, writes nothing):
dart tools/sample_cleanup/remove_sample.dart auth

# Remove it for real:
dart tools/sample_cleanup/remove_sample.dart auth --apply

# List every documentation reference that will go dead (only the first 15 by default):
dart tools/sample_cleanup/remove_sample.dart auth --verbose
```

The dry-run also prints which other samples would break and where — information the manual
feature-removal guide cannot give you.

`--apply` then runs `composer reconcile --reason "sample <bundle> removed"` and `composer sync` itself
(when the workspace has the composer). `reconcile` declares `absent`, with the reason
`sample <bundle> removed: <what the shell does without it>`, **every** `provided` capability in every
app's `capabilities:` that nothing registers any more — composer's own scan (V3), not a list, so a
contract two modules shared is flipped exactly when the second one goes — and `sync` regenerates the
regions from the manifests, so `composer verify` is green when it finishes. The tool exits `1` with the
composer's reason if either refuses. Removing the last module leaves a `modules/.gitkeep`, so the empty
directory survives a commit. All bundles together leave a [fully stripped
template](../docs/en/guides/01_new_feature.md#a-fully-stripped-template): no app composes a module, `verify`,
`arch_check` and `docs_check` pass, and each app's DI smoke test fails with `C05` until a first feature exists.

The dry-run does not list the capabilities that will flip — which ones depends on what the other modules still
register — it names the contracts the bundle alone provided (`capabilities:` in `tools/sample_manifest.yaml`,
information only).

Both the dry-run and `--apply` count the documentation references (`docs/`, `.claude/`, every
`*.md`) to paths about to be deleted. They are informational: after the removal,
`dart tools/docs_check/check.dart` (CI Gate 5) recognises them as pointing into a removed sample
bundle (every package of the bundle absent, per `tools/sample_manifest.yaml` — the removal tool
never edits that file), prints one INFO line per bundle and still passes. Fix those docs whenever
convenient. An unknown flag (e.g. `--aply`) or a wrong bundle name is refused with exit 64 rather
than ignored. Bundles: `auth`, `home`, `settings`, `onboarding`, `cache`, `dashboard`, `splash`.


### 🏗️ Module Generator (new modules)
```bash
# Syntax: dart tools/module_generator/generate.dart <type> <name> [<prefix>] [<SM>] [<route>] [--group <g>] [--apps <id,id>]
# <type>: 1=Feature, 2=Domain, 3=Data, 4=Core (core_<name>), 5=Custom, 6=API (<name>_api at modules/<name>/api)
# <prefix> (Custom only): package-name prefix -> <prefix>_<name> at platform/<group>/<name>; pass "" for other types
# <SM> (Feature only): 1=Provider, 2=BLoC, 3=None
# <route> (Feature only): 1=IFeatureRouteModule, 2=INavDestinationModule (primary nav tab), 3=none
# --group (Core/Custom only): foundation|layers|infra|ui|state|shell — the platform/ group folder; default infra
# Pick 2 only for a primary tab after sign-in — see docs/{en,vi}/guides/04_routing.md.

# Feature 'profile' + Provider + stack routes (IFeatureRouteModule):
dart tools/module_generator/generate.dart 1 profile "" 1 1

# Feature 'chat' + BLoC + primary nav tab (INavDestinationModule):
dart tools/module_generator/generate.dart 1 chat "" 2 2

# Domain micro-package 'payment':
dart tools/module_generator/generate.dart 2 payment

# Data micro-package 'payment':
dart tools/module_generator/generate.dart 3 payment

# Core package 'logging' (core_logging at platform/infra/logging):
dart tools/module_generator/generate.dart 4 logging

# Core package 'charts' in the ui group (core_charts at platform/ui/charts):
dart tools/module_generator/generate.dart 4 charts --group ui

# Custom package 'billing' with prefix 'acme' (acme_billing at platform/infra/billing):
dart tools/module_generator/generate.dart 5 billing acme

# The 'chat' module's API package (chat_api: a ChatNavigator stub; feature_chat, if it exists, implements it):
dart tools/module_generator/generate.dart 6 chat

# Interactive (no arguments, needs a terminal):
dart tools/module_generator/generate.dart

# Only some apps: compose into mobile, leave admin alone (ids = app.id in apps/*/app_manifest.yaml):
dart tools/module_generator/generate.dart 1 chat "" 2 2 --apps mobile

# Show the syntax:
dart tools/module_generator/generate.dart --help
```

The CLI adds the module to every `app_manifest.yaml` (or only those `--apps` names) (Feature/Domain/Data/API to the `modules:` list,
Core/Custom to the `core` DI group), scaffolds the route DI stub, then **runs by itself**
`dart tools/composer/composer.dart sync` (regenerating the workspace list, the apps' dependencies
and `injection.dart`), `dependency_sync`, `flutter pub get`, `gen-l10n` (Feature only), the barrel
generator, `build_runner`, the barrel generator again (so generated files are exported too), and
`dart fix --apply`. There is no need to run composer sync by hand.
There is **no** need (and you **should not**) edit a `$…Route` list in `app_router.dart` — the host
collects routes through DI. A failure midway rolls back and exits 1.

Arguments are validated **before** anything is written (an error → exit 64 with the usage):
- `<name>` (and `<prefix>`) must be a valid Dart package name: lowercase letters, digits, `_`, starting with a letter, not a Dart keyword (`Bad-Name` is refused at once); a package name already in the repo is refused too.
- `<SM>` and `<route>` accept only `1`/`2`/`3`; `<prefix>`, `<SM>`, `<route>` passed to the wrong module type are refused; unknown flags are refused.
- `--apps` must name at least one existing app id; an unknown id (or an empty value, or the flag twice) is refused and the known ids are listed.
- A feature missing `<SM>` or `<route>` is prompted for the missing value on a terminal (empty = `1`); with no terminal (or stdin at end of input) it fails instead of silently taking a default.
- Adding to `app_manifest.yaml` parses the manifest as YAML (no substring matching: `core_net` is not "already present" because of `core_network`); if a manifest cannot be updated the tool exits 1 and rolls back.

A Feature starts with tests that pass as generated: `test/<name>_page_test.dart` (the page under
`ResponsiveInit` and its localizations, controller provided as the route provides it) plus
`test/<name>_provider_test.dart` or `test/<name>_bloc_test.dart` (none for SM `3`).

### 📦 Barrel Files Generator
```bash
# Generate for one package:
dart tools/barrel_generator/generate.dart modules/profile/feature/lib

# Generate for a domain micro-package:
dart tools/barrel_generator/generate.dart modules/auth/domain/lib

# Show the syntax:
dart tools/barrel_generator/generate.dart --help
```

It writes the package's one barrel, `lib/<package_name>.dart`, and takes exactly one `<package>/lib` path. Run it **after** `gen-l10n` / `build_runner`: the barrel also exports the generated files on disk. Every `export` directive in the barrel is replaced, and a directory barrel is deleted. `dart format` runs through the repo's toolchain (FVM when present). Exits 64 when the path is not a package's `lib/` (or is missing, repeated, or a flag), 1 when generation or formatting fails.

### 📦 Dependency Sync (version catalog)
```bash
# Sync versions from pubspec_dependencies.yaml down to every package, then pub get:
dart tools/dependency_sync.dart

# Report drift only (writes nothing) — exits 1 on any; CI Gate 4 / pre-commit:
dart tools/dependency_sync.dart --check
```

### 🔄 Outdated Dependencies Checker
```bash
# Check for outdated packages on pub.dev:
dart tools/check_outdated.dart
```

Resolves every catalog package in a sandbox, runs `pub outdated`, then (on a terminal) offers a
checklist to bump the catalog and re-runs `dependency_sync` + `pub get`. Without a terminal it only
reports and leaves the catalog alone. Exits non-zero when resolution, `pub outdated` or applying an
update fails.

### 🤖 Code Review (AI-powered)
```bash
# Review every file (every lib/ under apps/, modules/, platform/):
dart tools/code_review/code_review.dart --all

# Review one file:
dart tools/code_review/code_review.dart --file apps/mobile/lib/main.dart

# Review uncommitted changes (git diff HEAD):
dart tools/code_review/code_review.dart --changed

# Focus on architecture + security:
dart tools/code_review/code_review.dart --all --focus architecture,security

# Vietnamese report for this run (not written to code_review_config.json):
dart tools/code_review/code_review.dart --all --language vi
```

Generated files (`*.g.dart`, `*.freezed.dart`, `*.config.dart`, `*.module.dart`, `*.gen.dart`,
`*.mocks.dart`, anything under `gen/` / `generated/`, `firebase_options_*.dart`), tests and
gitignored files are always excluded. Reports are always Markdown; `--format` accepts only
`markdown`. API key: `--api-key`, the `GEMINI_API_KEY` variable, or the gitignored
`tools/code_review/.gemini_api_key`; get one at https://aistudio.google.com/app/apikey. Details:
[`code_review/README.md`](code_review/README.md).

### 🧹 Unused Checker (cleanup)
```bash
# Run every check (recommended) — exits 1 if any check fails:
dart tools/unused_checker/check_script.dart

# Or run one kind at a time (each script has --help):
dart tools/unused_checker/check_unused_assets.dart
dart tools/unused_checker/check_unused_packages.dart
dart tools/unused_checker/check_unused_translate.dart
dart tools/unused_checker/check_unused_file.dart
```

The results are suggestions: there is sample code and deliberately unused scaffolding.
`check_unused_packages.dart` runs in CI as a **blocking** step (RULE-06; the tree is clean, so an unused
declaration fails the PR). Unused *files* (`check_unused_file.dart`) stay advisory and are not run in CI. Remove a
sample with `remove_sample.dart`, not on the word of `unused_checker`.

### ⚙️ Workspace Setup & Config
```bash
# Workspace setup (the setup step on a fresh clone):
dart tools/workspace_setup/configure.dart   # cross-platform
# ...plus compile-only Firebase stubs where no real file exists (no Firebase project yet; what CI runs):
dart tools/workspace_setup/configure.dart --stub-firebase
# ...without its last step, the generated runners (an Android-only build, an offline machine):
dart tools/workspace_setup/configure.dart --no-runners

# Firebase config (writes to apps/<id>/lib/firebase/ and that app's ios/, android/):
dart tools/firebase/firebase_config.dart --app mobile

# Theme (splash + icons):
dart tools/theme_generator/theme_setting.dart --app mobile

# The workspace holds two apps today (mobile, admin), so --app is required. Both tools have --help.
```

- `configure.dart` runs, in order: `dart pub global activate flutterfire_cli` (not with `--stub-firebase`: the stubs replace what it would generate, so a stubbed CI run needs neither the CLI nor pub.dev for it) →
  `flutter clean` → `flutter pub get` → `flutter gen-l10n` in every package with an `l10n.yaml` →
  `dart run build_runner build --workspace` → the barrel generator for every package with a `lib/`
  (apps skipped) → `dart tools/composer/composer.dart runners` (step 7: every `runner: scaffold`
  runner, after codegen because the web database assets need the resolved packages; it writes no
  Dart, so the barrel gate never sees it; `--no-runners` skips it). It stops at the first failing
  command with that command's exit code.
  `--stub-firebase` also writes — first, before codegen, and listed at the end — **only where absent**, a `firebase_options_<flavor>.dart` per
  flavor for each app with `lib/firebase/firebase_module.dart` and an
  `android/app/src/<flavor>/google-services.json` per Gradle flavor (package name read from
  `build.gradle.kts`). They make the app compile and build; nothing Firebase-backed works with them.
- `firebase_config.dart` is interactive (needs a terminal on both stdin and stdout) and needs the Firebase CLI installed
  (`npm install -g firebase-tools`) and logged in (`firebase login`) — the tool does **not** install
  the Firebase CLI (it does install the FlutterFire CLI through `dart pub global activate` when
  missing); without the Firebase CLI it prints install instructions and exits 1, and when not logged
  in it offers `firebase login` at most twice, then exits 1.
- `theme_setting.dart` uses the `flutter_native_splash-<flavor>.yaml` / `icons_launcher-<flavor>.yaml`
  configs at the repo root, needs `android/` and `ios/` in the app, and `flutter_native_splash` +
  `icons_launcher` in the app's `pubspec.yaml` — anything missing is reported before anything is
  written (`--app admin` is refused today because admin has no `android/` or `ios/` runner). If a generator
  fails, every file it created or changed under `android/`, `ios/`, `web/` is restored.

### 📊 Coverage Report
```bash
# After `flutter test --coverage` in each package — a per-package table, total included:
dart tools/coverage_report/report.dart
# Make it a gate: total below 60 %, or any package below 40 %, exits 1:
dart tools/coverage_report/report.dart --min 60 --min-package 40
```

Reads every `*/coverage/lcov.info`, excludes generated files (`*.g.dart`, `*.freezed.dart`,
`*.config.dart`, `*.module.dart`, `gen/`, …) and appends the table to `$GITHUB_STEP_SUMMARY` on
GitHub Actions. CI Gate 3 runs it after the tests, advisory (no threshold).

### 📱 Android 16KB Page Size
```bash
# Build a flavor's release APK, then check it (from the repo root):
./tools/android_compliance/16kb_check.sh apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-release.apk   # macOS/Linux
.\tools\android_compliance\16kb_check.bat apps\mobile\build\app\outputs\flutter-apk\app-<flavor>-release.apk   # Windows (Git Bash)
```

The argument can be an APK, an APEX or a directory of native libraries. The `.bat` only locates Git
Bash and runs the `.sh`.

---

## 📖 Full reference, tool by tool

Everything each tool does, refuses and prints — the long form of the one-page table in [`docs/en/reference/03_tooling.md`](../docs/en/reference/03_tooling.md). All tools are plain Dart; run them from the **repository root**.

### `arch_check`

Enforces the layering rules mechanically. **Gate 1 of `pr_quality_check.yml`** — it runs before `flutter analyze` because it only reads imports and `pubspec.yaml` files, needs no codegen, and finishes in a few seconds.

```bash
dart tools/arch_check/check.dart          # exits 1 on any blocking violation
dart tools/arch_check/check.dart --help   # full rule descriptions
```

It takes no other argument: anything besides `--help` (a `--fix`, a typo of `--help`) exits `64` instead of passing for a clean run.

| Rule | What it checks |
|---|---|
| R1 | Dependency direction — no package under `platform/` (every group; `data_core` and `domain_core` included, recognised by folder, not by name) may import or declare a **workspace** package living under `modules/` (domain, data, feature, API or custom), nor `domain_core` / `data_core` beyond the four approved edges. Checked in `lib/` imports and `dependencies:`, and — for module targets, which have no approved edge — in `dev_dependencies:` and in `test/` / `integration_test/` imports too (a dev dependency on a module still makes the package unextractable). A hosted package named `feature_x` / `data_x` is third-party code, not a module |
| R2 | Domain is pure Dart (`modules/<m>/domain` and `domain_core`) — no `flutter` / `flutter_test` / UI / `go_router` / `provider` / `flutter_bloc` / `dio` / `retrofit` / `drift` / `http`, no Flutter plugin or package that depends on the Flutter SDK, and no engine- or browser-only Dart library (`dart:ui`, `dart:html`, `dart:js`, `dart:js_interop`, `dart:js_util`, `dart:web_ui`, …), imported, under `dependencies:` **or** `dev_dependencies:`, or in `test/` (a domain test runs on `package:test`); the only workspace edges are `domain_core` and a domain package of its **own** module — no platform, data, feature, API, custom or other-module package. `dart:io` is not banned (undecided) |
| R3 | Module layer boundaries (Feature → Domain ← Data), in imports, `dependencies:`, `dev_dependencies:` **and** `test/` / `integration_test/` imports — no feature imports or declares another feature, a `data_*` package or another module's domain / custom package (another module's `<id>_api` is fine, for features only); no data package imports or declares a feature or another module's data / domain / API / custom package (`data_core` and its own module's are fine); a module API package (`modules/<id>/api`) imports and declares only `platform/foundation/*` and Flutter/pub packages. A package at `modules/<m>/<layer>` must be named `domain_<m>` / `data_<m>` / `feature_<m>` / `<m>_api` — the layer is read from the folder, so a mis-named package is reported, not silently unclassified |
| R4 | Public `static const` live in a `utils/` directory (files under `styles/` — `core_base_ui`'s design tokens — are exempt). A package with no public constants needs no `utils/` |
| R5 | Every `package:` import used in `lib/` is declared under that package's `dependencies:` — a `dev_dependencies` entry does not count |
| R6 | A file named `*.g.dart` / `*.freezed.dart` / `*.config.dart` / `*.module.dart` carries its generator header (blocking). One without it is hand-written code under a name that hides it, so it is reported **and** read by every other rule as the hand-written file it is |
| R7 | Responsive sizing goes through `BuildContext` — no bare `.w` / `.h` / `.r` / `.sp` / `.spMin` / `.dg` / `.dm` on a number literal (`16.w`, `1.5.sp`, `.5.h`, with the dot on the next line too) or a parenthesised arithmetic group (`(4 + 4).h`), in any hand-written Dart file under `lib/` of any package (not only files that mention `core_responsive`); comments and strings are blanked first. A call's result is not a receiver (`Color.fromARGB(…).r`, `c.withValues(alpha: .5).r`, `Size(a, b).h`). Also reported: a workspace `extension … on num` that declares a member named like a sizing extension (what would make the bare form compile). A variable receiver (`p.w`, `Pad.md.w`) is not followed |
| R8 | A `core_di` contract or module API type implemented under `modules/` — any layer — is resolved with `getItOrNull` / `getAllOrEmpty`, never a throwing lookup, outside the module that implements it. Read on comment-stripped source, so `getIt<T>()`, `getIt.get<T>()`, `getIt.getAll<T>()`, `GetIt.I<T>()`, `GetIt.instance<T>()`, a type argument on the next line and an untyped `final T x = getIt();` all count — and so does any alias of a `GetIt` declared or initialised in the same file (`final GetIt _getIt;`, a `GetIt locator` parameter, `final sl = GetIt.instance;`). Who implements a contract is read from code, not prose: a comment saying "implements IFoo" implements nothing, and `implements c.IFoo` (import prefix) counts. Also: an `@injectable` / `@lazySingleton` / `@singleton` class outside every module may not take such a contract as a required constructor parameter (non-nullable, not `@factoryParam`) — injectable resolves it with a throwing get |
| R9 | `platform_kernel` neither imports nor **declares** (`dependencies:`, `dev_dependencies:`, `test/`) Flutter or a Flutter-bound package (`flutter_test` included), a transport library (`dio`, `retrofit`, `drift`, `http`), a Flutter plugin, any package that depends on the Flutter SDK (resolved through the workspace pubspecs and `.dart_tool/package_config.json`), or an engine- or browser-only Dart library (the R2 list) |
| R10 | Nothing in an app imports a package living under `modules/` (domain, data, feature, API or custom) — in `lib/`, `test/`, `integration_test/`, `test_driver/`, `tool/`, every `.dart` file under the app root bar generated output. Only `lib/di/injection.dart`, the composition root (that exact path), may name one. A hosted package with a module-like name is not a module package. (`platform/shell/app_shell` is core, so R1 covers it) |
| R11 | Platform group direction — a `platform/*` package sits at `platform/<group>/<package>` and its `dependencies:` (not dev) name only platform packages its group may reach: `layers/domain` nothing; foundation → foundation, `layers/domain`; `layers/data` → foundation, `layers/domain`; infra → foundation, layers; ui → foundation, ui; state → foundation, layers, ui; shell → any |
| R12 | No PowerShell — no `*.ps1` anywhere in the working tree (Windows' default execution policy blocks unsigned scripts); write a cross-platform Dart script |
| R13 | No analyzer suppressions — no `// ignore:`, `/// ignore:` or `//// ignore:` (the analyzer honours `ignore:` after any run of slashes), `//ignore:x`, trailing `// ignore:` or `// ignore_for_file:` comment in any hand-written `.dart` (`tools/` and `test/` included). Only a comment that opens with the marker counts: `/// ignore_for_file:`, `/* ignore: */`, `// IGNORE:` and `// why // ignore: x` are not honoured by the analyzer and not reported, nor is text in a string. Generated files are skipped (see below). Also: no `analysis_options.yaml` other than the repository root's — a package-local file would replace the shared lint set and can switch rules off unseen (editing the root file stays a review matter) |
| R14 | Data source folders are `data_sources/` — no directory named `datasources` (any case) under `modules/`, `platform/` or `apps/`, empty ones included |
| R15 | The `I` prefix is reserved for interfaces — under `modules/`, `platform/` and `apps/*/lib` a class named `I[A-Z]…` must be `abstract`, `interface` or `sealed`; a plain / `base` / `final` class or a non-abstract `mixin class` fails. A concrete class starting with a two-letter acronym (`IOClient`) is flagged too |
| R16 | The shell contract catalog is complete — a `core_di` or module-API contract that a `platform/` package resolves with `getItOrNull<X>` / `getAllOrEmpty<X>`, and that only a module (or nobody) registers, needs a `ShellContract<X>` row in `SHELL_CONTRACTS`; every row's type is declared by some package. Skipped when there is no `platform_app_shell` catalog |
| R17 | Platform forks are an app decision — `Platform.isX`, `Platform.operatingSystem`, `kIsWeb`, `defaultTargetPlatform`, `TargetPlatform.` and an `if (dart.library.…)` configuration (a configurable import or export) in hand-written Dart under `platform/<group>/<package>/lib`, `modules/<id>/<layer>/lib` and `apps/<id>/lib` (comments and strings blanked) appear only in the files of the allow-list in `tools/arch_check/platform_forks.dart`, each with a reason; an entry with no reason, or for a file that no longer forks or no longer exists, fails |
| R18 | Bloc event handlers are async (RULE-52) — every `on<Event>(handler)` in the `lib/` of `platform/`, `modules/` and `apps/` packages is an inline closure declared `async`, or a tear-off whose method, declared in the same file, is `Future<void> … async`. A handler declared elsewhere (a `part` file, a mixin) is not judged |
| R19 | Runtime diagnostics go through `DynamicLogger` (RULE-65) — no `print(`, `debugPrint(` or `debugPrintStack(` call in `lib/` of any `platform/` or `modules/` package or of an app (`apps/<id>/lib`); tests and tools are not scanned (tools write with `stdout.writeln`) |
| R20 | No raw numeric literals for layout and paint (RULE-30, RULE-33) — in `lib/` of `platform/`, `modules/` and apps (`apps/<id>/lib`), outside `styles/`, `utils/` and generated files, no number literal as the value of `SizedBox(width:|height:|dimension:)`, `EdgeInsets.all/symmetric/only/fromLTRB` (and `EdgeInsetsDirectional`), `BorderRadius.circular(`, `Radius.circular(` / `.elliptical(`, `Size(` / `Size.square(`, `Rect.fromLTWH(`, `fontSize:`, `blurRadius:`, `spreadRadius:`, `strokeWidth:` or `.strokeWidth =`, nor the size arguments of the known widgets `Container`, `BoxConstraints`, `Icon`, `IconButton`, `Positioned`, `BorderSide`, `Border.all`, `Divider`, `CircleAvatar`, `Image` / `SvgPicture`, `LinearProgressIndicator`, …; `Offset(x, y)` only for an argument above 1 (a fraction is not a pixel distance). `context.w(16)` and tokens pass, `0` passes. A **partial** check — a lexical scan of the listed constructors, not a type check: a raw double reached through a variable, or a widget not listed, stays a review matter. Blocking |
| R21 | Translations agree (RULE-34, RULE-35) — in every package with `assets/language/*.arb`, `en.arb` is the template: every other `.arb` beside it carries exactly its key set (a key missing from `vi.arb` makes the screen show English, and `gen-l10n` only writes `untranslated-messages.txt`), an `.arb` without `en.arb` is reported, and every key is `lowerCamelCase`. Keys are the top-level entries not starting with `@` (metadata, `@@locale`); placeholders are not compared; a file that is not a JSON object is a violation. Blocking |
| R22 | Native-only libraries stay behind a configurable import (RULE-82) — in `lib/` of a package under `platform/` or `modules/` that may link on the web (its pubspec has no `platforms:`, or `platforms:` lists `web`), no file imports or exports `dart:ffi`, `package:drift/native.dart`, `package:sqlite3/sqlite3.dart` or `package:path_provider/path_provider.dart`, unless the file is the native target of a configurable import in a file of the same package that is in `kPlatformForkAllowList`. The native target is read from the conditions, not the position: the compiler takes the first condition that holds, else the default; on the web a `dart.library.<x>` test of a web library (`js_interop`, `html`, `js`, `js_util`, `ui_web`, …) holds, one of `io`, `ffi`, `isolate`, `cli` does not, and any other test may. So `import 'native.dart' if (dart.library.js_interop) 'web.dart';` and `import 'web.dart' if (dart.library.io) 'native.dart';` both name `native.dart`, and every URI a web build may load is judged. File-level only, no reachability; `test/` is not read. A package that wraps a native-only SDK declares `platforms:` without `web` instead (composer V7 then refuses `web` for the apps that link it). Blocking |

The four approved upward exceptions (`→ domain_core`, from `platform_kernel`, `provider_state_management`, `bloc_state_management` and `data_core`) are hardcoded in the tool **and printed on every run**, with the reason for each — so they cannot quietly rot inside a comment. Another one means editing the allow-list in `check.dart` — without that the build fails — and recording the edge under RULE-01 in [`01_rules.md`](../docs/en/reference/01_rules.md) (both locales), which the tool does not read.

Every rule that reads imports (R1, R2, R3, R5, R9, R10) gets them from the lexer in `tools/arch_check/dart_source.dart`, which exposes each `import` / `export` directive with every URI it names — the first one and each `if (...) 'uri'` configuration — so `import'x';`, two directives on one line and a conditional import's package are found, and a directive-looking line inside a block comment or a triple-quoted string is not. A package is judged by where it lives in the workspace (`modules/<m>/{domain,data,feature,api}`, `platform/`), never by its name prefix, and paths are read relative to the repository, so a clone under `~/gen/app` or `/srv/modules/ci` gives the same answer. "Generated" is one definition for every rule (`isGeneratedSource` in `tools/shared/contract_scan.dart`): a generator-style name (`*.g.dart`, `*.freezed.dart`, `*.config.dart`, `*.module.dart`, `*.gr.dart`, `*.mocks.dart`, the plugin registrant) or a `gen/` / `generated/` folder **below the package**, and the generator's header in the file's leading comment — or, for `flutter gen-l10n` output, which has none, the `output-dir` its package's `l10n.yaml` names. A hand-written file that merely looks generated is therefore scanned like any other, and R6 reports it.

R7 exists because `flutter analyze` cannot see the difference. `core_responsive` ships no `num` extension, so `16.h` cannot resolve against it — but an extension declared in another package, or one someone adds locally, would type-check fine while reading a global that never notifies anyone. Only `context.h(16)` registers an `InheritedWidget` dependency on `ResponsiveScope` and therefore rebuilds when metrics change. The bare form is a silent stale-value bug, and a linter has no rule for it. The check runs on every hand-written Dart file under `lib/` (an extension can be declared, or reached, in a file that never imports `core_responsive`), on source with comments and strings blanked, and matches a numeric or closing-paren receiver followed by `.w` / `.h` / `.r` / `.sp` / `.spMin` / `.dg` / `.dm`.

R10 holds removability: a module must be deletable without breaking the app shell. `getItOrNull` cannot help with an *import* — the compiler resolves it long before any lookup runs — so the check is one line of policy: an app may import a module package in exactly one file, the composition root, because that file's job is to name what it composes. What the shell needs from a module (the session, for one) is a contract in `core_di` (`ISessionGateway`, implemented by `data_auth`).

R11 holds the group direction mechanically. The group is read from the folder — the one thing that records it — so a package moved into the wrong group, or left outside any, fails as surely as a bad edge. Dev dependencies are excluded on purpose: they never reach a consumer's graph (`platform_app_shell`'s tests use `core_storage` for fakes).

R8 holds the other half of removability, the lookups. The tool derives the set at run time: every type declared in `core_di` or in a module API package (`<id>_api`), narrowed to those with an `implements` / `extends` / `as:` binding in a package under `modules/` — any layer, so `ISessionGateway`, implemented in `data_auth`, is in the set as surely as a feature's navigator — and keyed by the module that implements it. A throwing lookup against one of those compiles — the calling package depends on `core_di`, not on the module — and then crashes at runtime in any build without that module. Contracts implemented in the app shell (`IThemeStorage`, `ILanguageStorage`) are always registered, so they are deliberately outside the set. A module is removed whole, so every package of the implementing module may resolve its contracts eagerly: if one of its packages is in the build, so is the registration.

R12–R15, R17–R20 and R22 read files, not the package graph: every file git does not ignore — tracked, new, and modules checked out as submodules (outside a git checkout, every file). R13, R15, R17–R20 and R22 run a small Dart lexer (`tools/arch_check/dart_source.dart`) that blanks comments and string literals first, so text inside a string, a template or a doc comment is never reported. Each rule has a registry id: RULE-72 (R12), RULE-71 (R13), RULE-40 (R14), RULE-78 (R15), RULE-81 (R16), RULE-82 (R17), RULE-52 (R18), RULE-65 (R19), RULE-30 / RULE-33 (R20), RULE-34 / RULE-35 (R21), RULE-82 (R22).

R16 exists because an app declares, for each row of the shell's catalog, that it provides the contract or does without it and why (`capabilities:`, RULE-81) — and that only holds while the catalog is complete. R8 already derives which contracts vanish with a module; R16 reads the same set (through `tools/shared/contract_scan.dart`, which holds the scanner `arch_check` and `composer` share, so they cannot disagree) and asks the other question: does the shell look one up without a row? Adding such a lookup fails Gate 1 until the row — and so the `capabilities:` entry of each app — exists. The second half keeps a rename from leaving a row for a type that no longer exists.

R17 keeps "where am I running" an app decision. What an app enables on a platform is declared in its manifest and read from `PlatformFacts`; `resolveAppPlatform()` is the one function that asks the Flutter runtime. The few other forks are OS-API availability (`dart:io`'s `Platform` throws on the web; a page transition follows each OS's convention), listed with the reason in `kPlatformForkAllowList` so the exception is visible in review. A configurable import (`if (dart.library.js_interop)`) is a compile-time fork and counts the same way: `core_database`'s `database_connection_factory.dart`, which opens drift natively or on wasm, is one of the entries.

R22 exists because the analyzer resolves for the VM: a web-capable package that imports `dart:ffi` (directly, or through `drift/native` or `sqlite3`) analyses clean and breaks every web build of an app that links it — the reason `apps/mobile` once could not build for the web. `path_provider` compiles on the web but has no web implementation, so it fails at run time instead. The allowed home is the native side of a reviewed configurable import; the check reads each configuration's `dart.library.*` name rather than trusting the default URI to be the native one.

R8's lookup scan reads the same comment-stripped source as R18–R20 (`tools/arch_check/source_rules.dart`), so a lookup split across lines or spelled `getIt.get<T>()` is seen. Its second half closes the other way a graph crashes without its module: injectable builds `@injectable` / `@lazySingleton` classes with a throwing get for every non-nullable constructor parameter, so a shell or platform class that takes a module-owned contract that way takes the whole container down once the module is removed. Nullable and `@factoryParam` parameters are optional and pass. A parameter the scan cannot type (a `this.x` with no matching field in the class, a default value) is left alone — the scan prefers a miss to a false alarm.

R18 exists because the analyzer cannot see it: a sync `on<Event>((event, emit) { _load(emit); })` type-checks, returns before the work finishes, and the late `emit` throws "emit was called after an event handler completed normally" at runtime. The scan reads the closure's own text (`async` after the parameter list) or the same-file method behind a tear-off (`Future<void>` and `async`). Expression-bodied handlers are written `async => …`; the generator's bloc template does.

R19 exists because `print` reaches release logs and cannot be filtered; `DynamicLogger.log` can. The scan is on code with comments and strings blanked, so a doc comment showing `print(x)` is not a call, and a method merely declared with that name is not one either.

R20 is the numeric half of RULE-30 / RULE-33: a literal where `context.w/h/sp/r` or a token belongs. It looks at the *first characters of each argument*, so `context.w(16)` (starts with a call) and `AppSpacing.md` pass while `16`, `-4` and `.5` do not; `0` and `0.0` pass because zero scales to nothing. `styles/` (design tokens) and `utils/` (constants) are where raw numbers are meant to live. It blocks like every other rule.

R21 exists because `flutter gen-l10n` never fails on a key missing from `vi.arb`: it writes `untranslated-messages.txt` and the screen silently shows English, so "every string is translated" (RULE-34) held only until the next ARB edit. The check reads each package's `assets/language/` directory (not the whole tree), compares every `*.arb` with `en.arb` and applies RULE-35's casing to the keys. A message's placeholders and `@key` metadata are not compared.

R5 is the mirror image of `unused_checker`: that tool finds dependencies *declared but unused*, this one finds them *used but undeclared*. Pub Workspaces hide the second kind entirely — everything resolves locally through the shared `package_config.json` and only breaks when a package is extracted or published.

### `composer`

```bash
dart tools/composer/composer.dart list              # every app and its composition
dart tools/composer/composer.dart list --app admin  # one app only
dart tools/composer/composer.dart describe --app mobile # the app report (what the README report region holds)
dart tools/composer/composer.dart describe --catalog    # every manifest key, the shell contract catalog, the derived defaults, the pubspec keys, the checks V1–V17 and the problem codes
dart tools/composer/composer.dart describe --ci-matrix pr   # one line of JSON for CI (`pr` or `full`)
dart tools/composer/composer.dart new reports --platforms web,windows --modules auth,settings   # create apps/reports from tools/composer/app_template/
dart tools/composer/composer.dart runners --app admin   # generate the app's scaffold runners (git-ignored)
dart tools/composer/composer.dart sync --app mobile # regenerate
dart tools/composer/composer.dart reconcile --reason "module x removed"  # declare absent every provided capability nothing registers any more (then sync)
dart tools/composer/composer.dart verify            # CI gate 0 — fails on drift
dart tools/composer/bootstrap.dart                  # partial checkout only — run before `flutter pub get`
```

`--app <id>` narrows `list`, `describe`, `sync`, `reconcile`, `verify` and `runners` alike; the root `workspace:` list is still computed from every app. An unknown flag, `--app` without an id, or no command at all (usage on stderr) exits `64`. A pubspec or manifest that is not valid YAML — usually a duplicate key — is refused by name, `file:line` and parser message, exit `1`, instead of crashing the tool.

Every `app_manifest.yaml` is also **validated before any command runs**; each problem is printed as `apps/<id>/app_manifest.yaml: <key>: <problem>` (e.g. `di_groups[0].phase: expected \`before\` or \`after\`, got a string (\`befor\`)`), and the tool exits `1` having written nothing. Refused: a manifest that is empty or not a map; an unknown key at any level (`module:` for `modules:`); a missing or empty `di_groups`; a group without a `name` (a Dart identifier, unique per manifest) or with a `phase` other than `before`/`after`, or a `before` group after an `after` one; `packages` that is not a list; a `from_modules` that is not `domain`/`data`/`feature`, or a layer collected by two groups; a group with neither `packages` nor `from_modules`; a module that is not `{ id, layers }`, a duplicate module id, empty `layers`, a layer outside `domain`/`data`/`feature` or not collected by any group's `from_modules`; a package composed twice (by two groups, or by a group and `extra_dependencies`); and two manifests with the same `app.id`.

**An app declares itself in its manifest.** Besides the composition (`di_groups`, `modules`), `app_manifest.yaml` says what the app *is*: `app.name`, `app.org` (the reverse domain `flutter create --org` gets for every generated runner, default `com.example`), `flavors` (and, for each flavor a platform can pin TLS on, an `ssl_pinning` decision — `pins` or `disabled` with a reason), `env` keys (`required_in` flavors, or `native_only`), `platforms` (each with `runner: committed | scaffold` — `scaffold` meaning generated by `composer runners` and never committed — and, optionally, what it enables: `splash`, `push`, `deep_links`, `secure_storage` (`required | memory_fallback`: what the secure store does where the platform offers none), `orientation`, `window` — a desktop window the app applies in `ShellHooks.configureWindow`), `capabilities` (every optional contract of the shell's catalog is `provided`, or `{ state: absent, reason }` — absence is a decision) and a `why` per DI group. `app.kind` is not a key: composer refuses it with a message saying so. `describe --catalog` prints every key with its default, what refuses it and the file that reads it. `sync` turns the declaration into const Dart in the `facts` region of `lib/app/app_profile.dart`, into the report in the `report` region of the app's `README.md`, into the `runners` region of the app's `.gitignore` (one `/<p>/` line per `scaffold` platform), and moves `configureDependencies` into the `modules` region of `injection.dart`, so the file holds those two generated regions and, outside them, only comments. `verify` refuses an incomplete declaration (`<file>: <key>: <problem>`, the line to paste where there is one; `push: true` needs `core_notifications` composed, the platform in its `composition.push_platforms` and a committed runner; `deep_links: true` needs a committed runner and is refused on the web; `window` only a desktop platform) and any of the four regions that differs from regeneration, and code outside the two regions of `injection.dart` (comments and blank lines are fine); a package may carry `platforms:` and `composition.app_provides` in its own `pubspec.yaml`, which the report reads and `verify` **checks**.

**What `verify` holds the declaration to (Gate 0).** Besides the shape of the manifest (V1, V2, V4, V5, V6, V8, V9, V14) and drift (V13, which also refuses code outside the two generated regions of `lib/di/injection.dart`):

| Check | Holds |
|:-:|:--|
| V3 | `capabilities:` equals the code, both directions: a contract declared `provided` that no composed package or the app's own `lib/` registers, or declared `absent` while something does, is refused naming the manifest key, the registering file and the line to paste; every **required** row of the catalog has an implementer among the composed packages (the message names the package that has one, composed or not) |
| V6 | the runner folders: a `committed` platform's `apps/<id>/<p>/` exists (refused before anything is written, in `sync` too); a folder `apps/<id>/<p>/` for one of the six platform names that `platforms:` does not declare fails `verify` — Flutter would build it, boot problem P01 — while `sync` warns and still writes, so a platform is removed by deleting its line, `sync`, then deleting the folder. A `scaffold` folder may be present or absent |
| V7 | every package the app links that declares `platforms:` in its pubspec lists every platform the app declares — no shipped package declares `platforms:` today (each links on all six); a package wrapping a native-only SDK would. The check starts at the composed packages and follows `dependencies:` (not `dev_dependencies:`), so a package reached through another one is held to it too; the message names the package and the DI group or module that pulled it in, or the chain (`feature_foo -> core_database`). Like V8 it refuses before anything is written |
| V10 | `composition.app_provides`: what a composed package needs the app to register — `FirebaseOptions` for `core_notifications` — is registered under `apps/<id>/lib/`, with an `@Environment('<flavor>')` for every declared flavor (a registration with no environment covers all) |
| V11 | the env files that exist (`env.dev`, `env.stg`, `env.prod`) hold exactly the keys `env:` declares: an undeclared key, or a declared key missing (`KEY=` — empty is fine), is refused naming the file. `native_only` keys count here and never at boot |
| V12 | `app.entrypoint` exists and calls `runShellApp(` with `profile:`; `test/di_smoke_test.dart` exists, iterates `appFacts.platforms` — and the loop variable reaches `debugAppPlatformOverride = <v>`, `registerAppProfile(…, platform: <v>)` and `checkAppContract(…, platform: <v>)`, so every pass boots its own platform — calls `checkAppContract(` and builds every `@injectable` factory through `FactoryRecorder` + `.buildEvery(` (RULE-63); `integration_test/boot_test.dart` exists and calls `debugBootStage(`; an app that declares the web has `test_driver/integration_test.dart`; the `dev` flavor is declared and `env.dev` exists, because CI boots every platform as `dev` (RULE-83) |
| V15 | a flavor is also a native fact, and a committed runner holds exactly the flavors `flavors:` declares. An Android runner (`android/app/build.gradle[.kts]` exists) needs a `productFlavor` per flavor; an iOS runner (`ios/Runner.xcodeproj` exists) needs a shared scheme per flavor (`xcshareddata/xcschemes/<flavor>.xcscheme`) **and** the build configurations `Debug-<flavor>`, `Release-<flavor>` and `Profile-<flavor>` in `project.pbxproj`. A flavor the runner lacks is refused naming it, the file and the recipe ([`13_app_composition.md` § Native flavors for a new mobile runner](../docs/en/guides/13_app_composition.md#native-flavors-for-a-new-mobile-runner)) — a runner `flutter create` just wrote, with no flavor, fails; a native flavor the manifest does not declare is refused too. A `scaffold` runner says nothing: it is generated with no native flavors, and its builds name the flavor with `--dart-define=APP_FLAVOR=<f>`; neither does an app with no committed Android or iOS runner (`apps/admin`). V11 adds: an env file for a flavor the manifest does not declare. The report prints each flavor's application ID / bundle ID read from those files |
| V16 | every `di_groups` entry carries a non-empty `why` (`no ordering constraint: <reason>` when there is none), and the groups the template names keep their relative order `core → notifications → shell → ui → domain → data → feature → other` (RULE-13) |
| V17 | the repository root is the only workspace node (RULE-16) — a member pubspec (an app, a package, `tools/`) with a top-level `workspace:` key is refused as `<path>/pubspec.yaml: workspace: …`. It is a workspace-wide check, not an app's: it does not depend on `--app` |

V3, V6 (an undeclared runner folder), V10, V11, V12, V13 (code outside the regions of `injection.dart`), V15, V16 and V17 are source checks: `verify` fails on them, `sync` prints them as warnings and still writes, because the generated files do not depend on them and a half-finished edit must stay possible to regenerate. The registration scan (`tools/shared/contract_scan.dart`) reads source, not the graph, and applies GetIt's exact-type rule (RULE-14): a class carrying `@Injectable` / `@Singleton` / `@LazySingleton` is registered as itself, or as what `as:` binds it to; a member of an `@module` class as its declared type. `implements X` registers nothing. A hand-written `getIt.register…` is invisible to it — `checkAppContract` (the smoke test, and a debug boot) re-derives the truth from the real graph and is the authority. The scan also fills the **Implemented by** column of the report's § 4 (the packages registering each contract, or `—`). When a module's last provider of a contract goes, `composer reconcile [--app <id>] [--reason <text>]` writes the `absent` declaration V3 asks for — `key: { state: absent, reason: "<text>: <what the shell does without it>" }` — for every `provided` key whose catalog rows have no provider left, in every selected manifest (a bundle such as `session` with only some members still registered is left for V3 to name), and prints what it flipped; run `sync` after it. `remove_sample --apply` runs both.

**`composer new` creates an app.** `new <id> --platforms <a,b> [--modules <x,y>] [--name "<text>"] [--org <reverse domain>]` renders `tools/composer/app_template/` — Mustache files for `app_manifest.yaml`, `pubspec.yaml`, `README.md`, `lib/main.dart`, `lib/app/app_profile.dart` and `app_hooks.dart`, `lib/di/injection.dart`, `test/di_smoke_test.dart`, `test/app_profile_test.dart`, `integration_test/boot_test.dart`, `test_driver/integration_test.dart`, `env.dev` and `.gitignore` (ending with the `runners` region) — into `apps/<id>/`. `--org` is written as `app.org` (default `com.example`; anything but a reverse domain is refused). The composition is `apps/admin`'s: the `core`, `shell`, `ui`, `domain`, `data`, `feature` and `other` groups, every layer each requested module has on disk, and `core_database` in `core` only when a requested module links it. `capabilities:` is **derived** by the registration scan from what those packages register — `provided` where something registers the contract, otherwise `absent` with the reason `not composed: no module this app composes registers <Type> — replace this with why the app goes without` (the state of the app, not a restatement of what the shell does without it, which the report's "If absent" column says once; never `TODO`, which V14 refuses; the report lists every such reason under "Decisions to revisit" until its author replaces it) — and dependency versions come from `pubspec_dependencies.yaml`, so Gates 0 and 4 pass at once. Everything that can refuse runs first and writes nothing: the id (a package-name segment that is not an existing app, folder or `<id>_app` package), the name (no quotes, backslash or `$`), the platforms, the modules, a module that links `core_notifications` (push needs `FirebaseOptions` — copy `apps/mobile`), a platform a linked package does not support (the message names the module and the chain) and the rendered manifest, through the same parser and checks `sync` runs. Then it writes the files, runs `sync` and `verify`, and prints what to run next: `flutter pub get`, `build_runner`, the smoke test, then `dart tools/composer/composer.dart runners --app <id>` and one boot-test line per platform (`flutter drive` for the web), the eject line (`runner: committed`, `sync`, commit the folder), and for an app with no screen the generator command with `--apps <id>` (without it the generator adds the module to every app). The generated smoke test boots the graph for every declared platform but the web, times every flavor — an app on the web alone boots it once per flavor with the web's facts instead, and the boot test proves the web itself — and builds every lazy singleton **and every `@injectable` factory** once (RULE-63): `configureDependencies(locator: FactoryRecorder(getIt))` lets `platform_app_shell`'s `FactoryRecorder` watch the registrations, and `recorder.buildEvery(notBuilt: _factoriesNeedingArguments)` builds each one — a nullable `@factoryParam` gets `null`, an async factory is awaited, and a non-nullable one (a detail screen's controller taking the id its route passes) is reported `F01` with its type name unless it is listed in `_factoriesNeedingArguments` with the reason (an entry that matches no factory, or one that needs no argument, is `F03`, one without a reason `F04`; a factory that throws is `F02` and names its type). It also asks `checkDeclaredStarts(appProfile, appHooks)`, so a declared window plus its `configureWindow` hook is a valid start. An app that links `core_database` gets a smoke test that already carries the `path_provider` double and closes each package-owned database between boots (and `drift` as a dev dependency); an app where no composed module contributes a route or a tab is told that its smoke test fails with C05 until one does. It **generates no runner**: every platform is `runner: scaffold`, and `composer runners` writes them once the app resolves. Exit `0` · `1` a refusal, or a failing `verify` after the write · `64` bad arguments.

**`composer runners` generates the runners** of every platform an app declares `runner: scaffold` (RULE-83):

```bash
dart tools/composer/composer.dart runners [--app <id>] [--platform <p>[,<p>…]] [--force] [--offline]
```

1. A runner folder that is missing (or every selected one, with `--force`, deleted first) is generated in a temporary directory — `flutter create --no-pub --platforms=<missing,…> --org <app.org> --project-name <pubspec name>` — and only `<tmp>/<name>/<p>/` is copied into `apps/<id>/<p>/`: no sample `test/widget_test.dart` for the barrel gate, no `analysis_options.yaml` replacing the root's (RULE-70).
2. `flutter pub get` then runs in the app, after a new runner and on any run that finds a runner missing a file pub get writes (`kPubGetRunnerFiles`: `linux/flutter/generated_plugins.cmake`, `windows/flutter/generated_plugins.cmake`, `macos/Flutter/GeneratedPluginRegistrant.swift`, the Android and iOS registrants; the web has none), so `flutter build <p> --no-pub` works at once. A pub get that fails, or passes and still leaves a listed file missing, is an error with exit `1` naming what to run; the next run tries again, so a runner missing its plugin files is never reported up to date.
3. The patch set, on every run and idempotent: `com.apple.security.network.client` in both macOS entitlements files, after the sandbox key; `libgcc_s` linked ahead of `flutter` in `linux/runner/CMakeLists.txt` — Flutter 3.50's `libflutter_linux_gtk.so` exports LLVM `_Unwind_*` symbols that otherwise win, so a C++ exception a plugin throws and catches itself (`flutter_secure_storage_linux` with no Secret Service) aborts the app; and for an app on the web that links `core_database` (composed, or through a composed package's `dependencies:`), `web/sqlite3.wasm` — the binary the *resolved* `sqlite3` names, checked against the sha256 in its `lib/src/hook/asset_hashes.dart`, downloaded once and cached under `$XDG_CACHE_HOME` (else `~/.cache`; `%LOCALAPPDATA%` on Windows), then `flutter_monorepo/sqlite3/<tag>/` — and `web/drift_worker.js`, compiled from `platform/infra/database/web/drift_worker.dart` in a temporary directory and copied in only when its bytes differ (its `.deps` / `.map` never reach `web/`; leftovers of an older run are deleted).

A file whose bytes would not change is never rewritten and a verified `sqlite3.wasm` in place is never downloaded again, so a second run with nothing changed writes nothing and prints `apps/<id>: up to date (<platforms>) — nothing written`; a run that warned about a missing download does not say it. A download that cannot be made (no network, a proxy) is a warning and the run still exits `0`; a download or a cache whose sha256 differs is refused (the cache is deleted). When the resolved `sqlite3` ships no hash table, a `sqlite3.wasm` placed by hand in the web runner is used with a *not verified* warning on every run, and an absent one is an error. An anchor that is not found (the macOS sandbox key) is an error naming the file, so a change in Flutter's templates is loud. `--platform` limits the run to the named scaffold platforms (naming an undeclared one with `--app`, or a committed one, is an error); a `committed` runner is never written. `--offline` makes no network call: `flutter pub get --offline` (from the pub cache — when that fails, run again online) and no `sqlite3.wasm` download (a cached copy is still used). `configure.dart` runs `runners` as its last step. Exit `0` done · `1` a failed step, or an unknown `--app` · `64` bad arguments.

Three things have to agree: the root `workspace:` list, an app's path dependencies, and its `lib/di/injection.dart`. Getting them out of step fails at boot with `"<Type> is not registered"` — invisible to `flutter analyze`.

`composer` generates all three from the apps' `app_manifest.yaml` files — each app's own files from its manifest, and the shared root `workspace:` list from all of them together — but only between `composer:managed:<region>` and `composer:end:<region>` markers. External dependencies, flavors and asset declarations stay hand-written.

The root `workspace:` list is more than what the manifests name: composer follows each composed package's `dependencies` and `dev_dependencies` to every workspace package they reach. That is how `core_responsive`, `core_ui_kit` and `platform_kernel` — which register no DI module, so no `di_groups` entry names them — still become workspace members. A manifest's optional `extra_dependencies:` list is only for a workspace package the app's **own** `lib/` imports without composing it; neither sample app needs one.

A module's `api` layer (`- { id: auth, layers: [api, domain, data, feature] }`) needs no `di_groups` entry: its `<id>_api` package holds contracts only, so it becomes a workspace member and nothing else — no app dependency, no `injection.dart` line. `--strict` / `verify` still require it on disk. A group may collect it with `from_modules: api` should an API package ever register something.

Packages are resolved by **name**, discovered by scanning for `pubspec.yaml`. No directory is encoded anywhere, so moving packages needs no change to the tool or to any manifest. Module packages are matched under either naming convention — `domain_auth` and `auth_domain` both resolve.

`--strict` (implied by `verify`) turns "a manifest names a module that is not on disk" from a warning into an error. Without it, `sync` composes what it can find — which is what lets a developer work with only their own module checked out.

Both `sync` and `verify` also **refuse**, exit `1`, when a file they generate into — the root `pubspec.yaml`, an app's `pubspec.yaml`, `lib/di/injection.dart`, `lib/app/app_profile.dart`, `README.md` or `.gitignore` — is missing, or has lost a region's `composer:managed:<region>` / `composer:end:<region>` marker. They name the file and the marker, and `sync` writes nothing. An app made before generated runners has no `runners` region at all: the message says to add the pair `# composer:managed:runners — generated from app_manifest.yaml` and `# composer:end:runners` at the end of `apps/<id>/.gitignore`, then run `sync`.

Both also **refuse** an app pubspec that declares a managed package by hand outside the markers. Pub rejects a duplicate key, so that one mistake stops the whole workspace resolving.

A non-strict sync that skipped anything prints a **`PARTIAL COMPOSITION`** block: the committed files that run actually rewrote — only those; a file that already held this composition is not listed (the candidates are the root `pubspec.yaml`, plus the `pubspec.yaml` and `injection.dart` of each app it synced) — and the `git checkout --` line that restores them. The composition it wrote is correct locally and wrong to commit, and CI Gate 0 catches it either way, because `verify` regenerates from the manifest on a runner where every module is present. See [`12_module_isolation.md`](../docs/en/guides/12_module_isolation.md).

#### `bootstrap` — before composer can run

```bash
dart tools/composer/bootstrap.dart            # prune, from the managed regions, every member not on disk
dart tools/composer/bootstrap.dart --dry-run  # report only
```

`composer.dart` imports `package:path` and `package:yaml`, so it needs a resolved workspace — and a fresh **partial** checkout (a module submodule left uninitialised, i.e. an empty directory) does not resolve: the committed root `workspace:` list and each app's managed path dependencies still name it, and `flutter pub get` refuses the whole workspace. `tools/composer/bootstrap.dart` imports **no package** (only `dart:io` and the `dart:io`-only `OutputFormatter`), so it runs before pub has ever resolved. It removes, from the root `composer:managed:workspace` region and each app's `composer:managed:deps` region only, every entry whose directory has no `pubspec.yaml`, prints what it pruned and the `git checkout --` line that undoes it, and tells you to run `flutter pub get` → `composer.dart sync` → `workspace_setup/configure.dart`. `sync` then rewrites the regions from the manifests.

Exit `0` when it pruned or found nothing to prune (a full checkout — it writes nothing); `1`, writing nothing, when there is no `composer:managed:workspace` region (not run from the root) or when a present package has a **hand-written** path dependency on a missing directory (`modules/auth/data` without `modules/auth/domain`) — pruning cannot fix that, so it names the line and tells you to initialise that submodule too; `64` on an unknown argument. The full sequence: [`12_module_isolation.md` § 2](../docs/en/guides/12_module_isolation.md#2-work-in-a-partial-checkout).

### `docs_check`

**Gate 5 of `pr_quality_check.yml`.** Resolves every repository path the documentation names, collects every one that is not there, prints them grouped by file, then exits 1. References into a sample bundle you removed with `remove_sample` are the one exception — summarised as INFO, never a failure (below).

```bash
dart tools/docs_check/check.dart            # exits 1 on a dead reference, en ↔ vi parity mismatch or RULE-ID problem
dart tools/docs_check/check.dart --verbose  # plus a copy-paste allowlist block and every removed-sample reference
dart tools/docs_check/check.dart --help     # usage; any other argument exits 64
```

Two kinds of reference are checked in every Markdown file in the repository — only tool state, build output and fetched native dependencies (`.dart_tool`, `build`, `Pods`, …) are skipped:

| Kind | Example | How it is resolved |
|---|---|---|
| Backticked path | `` `platform/foundation/kernel/lib/platform_kernel.dart` `` | Repo-rooted, but only when the span starts with a real top-level directory |
| Markdown link | `[…](arch_check/check.dart)` | Relative to the **file containing the link**, not the working directory |

The top-level-directory test is what makes the check usable. A repository is full of backticked spans that look like paths and are not: `utils/` and `routing/` are conventions that exist in a dozen packages at once, `ViewState` is a type, `flutter pub get` is a command. Treating those as paths would teach everyone to ignore the gate. Anchoring to the top-level directories (`apps/`, `modules/`, `platform/`, `tools/`, `docs/`, `.agents/`, `.claude/`, `.github/`) leaves the genuine references — and the spans that get skipped are exactly the ones a reviewer can verify by eye anyway.

Spans containing a space are skipped: they are shell lines. Spans containing a `*` or a `{` are globs, each describing a *set* rather than one file — they pass when at least one path fits, or when the directory holding the glob's first wildcard exists and is empty (dotfiles aside): a fully stripped template keeps `modules/` with only a `.gitkeep`, and `modules/*/feature` has nothing to fit yet. A glob over a directory that holds anything must still fit something, so a misspelt glob still fails. A span with a `<placeholder>` segment (`modules/<owner>/feature/lib/src/handlers`) is a **template** for the reader's own module, not a reference: only the literal part before the first placeholder must exist (`modules`), so a placeholder path never fails because no current module happens to have that folder. The top-level list also keeps `packages/` and a bare `app/`: nothing lives there, so a document still pointing there fails instead of being skipped.

**Removed samples do not fail the gate.** `remove_sample.dart <bundle> --apply` deletes a bundle's packages but never edits `tools/sample_manifest.yaml`, and `docs_check` reads the bundle definitions there: a bundle whose packages are **all** absent from disk (bar a `modules/<id>/api` package remove_sample kept because something still imports it) is "removed", and a dead reference inside it — a package path, the emptied `modules/<id>` directory, one of its `orphaned_contracts` — is reported as one summary line per bundle instead of a failure:

```text
INFO: 118 reference(s) in 32 document(s) point to removed sample bundle "auth" — expected after remove_sample; update the docs at your leisure.
```

`--verbose` lists them. A brace list naming several samples (`modules/{auth,home}/feature`) is covered when each alternative lies in some removed bundle. A bundle with even one package still on disk is not "removed" — a half-deleted sample is drift and fails as usual — and a dead path outside every removed bundle still exits 1. Once the docs no longer mention a removed sample, you may delete its bundle entry from the manifest.

Paths that are correctly absent live in `tools/docs_check/allowlist.txt`, one per line, each with the reason it is not on disk. Exactly three reasons qualify:

1. **Generated** — `apps/mobile/lib/di/injection.config.dart`, build output.
2. **Secret** — `apps/mobile/env.prod`, `apps/mobile/android/key.properties`; never committed.
3. **Tutorial** — a file the reader is *told to create* (`app_elevation.dart` in the design-system guide), or a placeholder standing in for the reader's own module (`modules/profile/feature`).

Anything else is drift, and the fix is to correct the document. An entry without a stated reason is not allowed — the moment the allowlist becomes a list of paths somebody silenced, the gate stops being worth running.

> [!NOTE]
> The check deliberately says nothing about whether a document is *correct*, only whether the things it points at exist. That is a low bar, and it is the only bar a machine can hold. Line-number citations (`generate.dart:90-101`) fail it by design — they are the fastest-rotting reference there is, and naming the symbol instead survives every edit above it.

**en ↔ vi parity.** The same run compares every translated pair — `docs/en/<path>.md` with `docs/vi/<path>.md`, and `<name>.md` with a `<name>.vi.md` beside it anywhere (`README.md`, `tools/README.md`, package READMEs) — by shape, since a translation cannot be diffed word for word: the count of headings at each level (`h1`–`h6`), of fenced code blocks (`code-blocks`) and of table rows (`table-rows`, quoted tables included) must match. Headings and tables inside a code block do not count. Every difference fails the run:

```text
1 parity mismatch(es):

  docs/en/guides/01_new_feature.md  table-rows: en 18 vs vi 17  (docs/vi/guides/01_new_feature.md)
```

A difference nearly always means a section, command or table row reached one language only — translate it across. A genuinely intentional one goes in `tools/docs_check/parity_allowlist.txt` as `<english file> <metric>` (or `*` for every metric) with a `#` reason; an entry without a reason is refused, and one that no longer matches any difference prints a `WARN` so it can be deleted. The list ships empty: every pair has the same shape. The logic lives in `tools/docs_check/parity.dart`.

**RULE-ID citations.** Every `RULE-<digits>` token in any Markdown file — code blocks, `SKILL.md` files and `tools/code_review/review_prompt.md` included — must be the id of a `| RULE-NN |` row in the registry of [`01_rules.md`](../docs/en/reference/01_rules.md). No id may be defined twice, and `docs/vi/reference/01_rules.md` must define exactly the same ids. Each failure is printed as `file:line` and exits 1. A retired rule keeps its row, marked retired, so old citations still resolve; an id is never reused. While no registry exists the check is skipped with one `INFO` line. The logic lives in `tools/docs_check/rule_ids.dart`.

**Stale translations (advisory).** A `docs/vi` file may start with a stamp naming the English commit it was synced to:

```text
<!-- translated-from: docs/en/<path>.md@<short-sha> -->
```

A normal run prints one `INFO` line counting the translations whose English source has commits after the stamped one — it never fails. `--stale-translations` lists them; `git diff <sha> -- <en file>` shows what to carry across. After syncing, commit the English change first, then run `--stamp-translations docs/vi/<file>.md`; without file arguments it stamps every `docs/vi` file as current, which is right only when first adopting stamps. The logic lives in `tools/docs_check/translations.dart`.

```bash
dart tools/docs_check/check.dart --stale-translations                       # list translations behind their English source
dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md      # after syncing one
```

### `sample_cleanup`

Answers "which of this is example code, and how do I delete it without breaking the app?".

```bash
dart tools/sample_cleanup/remove_sample.dart --list    # classification table
dart tools/sample_cleanup/remove_sample.dart auth      # dry-run (default)
dart tools/sample_cleanup/remove_sample.dart auth --verbose  # dry-run, every doc reference listed
dart tools/sample_cleanup/remove_sample.dart auth --apply
```

Its source of truth is [`tools/sample_manifest.yaml`](sample_manifest.yaml), which classifies every package as `framework`, `sample` or `shell`. No sample code lives inside a framework package: every sample is a package of its own, so removing one is always a whole-bundle operation.

The dry-run output is the part worth reading. Removing `auth` is not just three directories: it prints the exact lines to strip from the root `pubspec.yaml` and from every app's manifest, pubspec and `injection.dart`, the **API packages it keeps** (below), **and which other samples break and how** (the `breaks` list in `tools/sample_manifest.yaml` — empty for every sample today) — as well as the couplings that degrade safely, such as `feature_settings` hiding its logout row when `getItOrNull<IAuthActionHandler>()` is null, or `feature_home` showing the signed-out state when the route's `getItOrNull<ISessionStatusStream>()` is null.

Both the dry-run and `--apply` also count the **Markdown references** to the paths the removal deletes — backticked paths and relative links in every `*.md` (`docs/`, `.claude/`, READMEs), matched the way `docs_check` matches them. They are informational: `dart tools/docs_check/check.dart` (CI Gate 5) recognises them as pointing into a removed sample bundle, prints one INFO summary for the bundle and still passes — update those docs at your leisure. That is also why the tool never edits `tools/sample_manifest.yaml`: the bundle definition staying there is how `docs_check` knows. The first 15 are printed; `--verbose` lists them all.

**A module's API package is kept while something still imports it.** `auth` includes `auth_api`, but `feature_onboarding` and `feature_settings` depend on it; deleting it would break their compile. So any `modules/<id>/api` package of the bundle that a package outside the bundle still declares (`dependencies:` or `dev_dependencies:`) is **kept**: the dry run marks it `k` with its importers, `--apply` says so again, the root `workspace:` entry stays and every manifest entry that listed it is rewritten to `{ id: <id>, layers: [api] }`. Its contracts then have no implementation — the consumers' `getItOrNull` returns null and they take their fallback. Once nothing imports it, run `remove_sample <id> --apply` again and it goes too. `docs_check` treats a bundle whose only survivor is its API package as removed.

Bundles: `auth`, `home`, `settings`, `onboarding`, `dashboard`, `splash`, `cache` (`--list` prints them with the classification).

Writes are opt-in via `--apply`, and shared files are snapshotted first so a mid-run failure rolls back. Arguments are checked first: an unknown flag (`--aply`), flags without a bundle name, an unknown bundle name, or more than one bundle exits `64` (no arguments at all prints the usage and exits `0`) — a misspelt flag is never silently a dry run, nor ignored next to `--apply`.

### `module_generator`

Scaffolds a package and registers it across the workspace.

```bash
dart tools/module_generator/generate.dart <type> <name> [<prefix>] [<sm>] [<route>] [--group <g>] [--apps <id,id>]
dart tools/module_generator/generate.dart --help   # usage
```

| Arg | Values |
|---|---|
| `<type>` | `1` feature · `2` domain · `3` data · `4` core · `5` custom · `6` API (`<name>_api` at `modules/<name>/api`) |
| `<name>` | bare directory name (`profile`) — the package becomes `feature_profile`. Must be a Dart package name: lowercase letters, digits and `_`, starting with a letter, not a Dart keyword |
| `<prefix>` | type `5` only — the package-name prefix: `<prefix>_<name>` at `platform/<group>/<name>`, same naming rule as `<name>`. A layer word (`feature`, `domain`, `data`, `core`) is refused; use types 1–4. For types 1–4 it must be empty — pass `""` |
| `<sm>` | feature only — `1` Provider · `2` BLoC · `3` none |
| `<route>` | feature only — `1` `IFeatureRouteModule` · `2` `INavDestinationModule` · `3` none |
| `--group` | types `4`/`5` only — the `platform/` group folder: `foundation` · `layers` · `infra` · `ui` · `state` · `shell` (`--group ui`, `--group=ui`). Default `infra`. What belongs in each group: [`02_core.md`](../docs/en/architecture/02_core.md). An unknown group, or `--group` on types 1–3, exits 64 |
| `--apps` | optional, any type — compose the module into these apps only: comma-separated `app.id`s from `apps/*/app_manifest.yaml` (`--apps mobile`, `--apps=mobile,admin`). Default: every app |

```bash
dart tools/module_generator/generate.dart 1 profile "" 1 1   # feature + Provider + stack route
dart tools/module_generator/generate.dart 1 chat    "" 2 2   # feature + BLoC + bottom-nav tab
dart tools/module_generator/generate.dart 2 payment          # domain micro-package
dart tools/module_generator/generate.dart 3 payment          # data micro-package
dart tools/module_generator/generate.dart 4 charts --group ui # core_charts at platform/ui/charts
dart tools/module_generator/generate.dart 5 billing acme     # acme_billing at platform/infra/billing
dart tools/module_generator/generate.dart 1 chat    "" 2 2 --apps mobile   # mobile only — admin untouched
```

**Arguments are validated before anything is written**, and every refusal exits `64` with the usage: an invalid `<name>` or `<prefix>` (`Bad-Name`), a `<sm>` / `<route>` other than `1`/`2`/`3`, a `<prefix>` / `<sm>` / `<route>` passed to a type that does not take it, an unknown flag, more than five arguments, an `--apps` with no value, an empty list, given twice, or naming an id no `app_manifest.yaml` declares (the message lists the known ids), or a **package name already taken** by any `pubspec.yaml` in the repository. Pub resolves a workspace by name, and a new directory does not mean a new name: `5 shell platform_app` is `platform_app_shell` (already at `platform/shell/app_shell`), `2 core` / `3 core` are `domain_core` / `data_core`.

With no arguments on a terminal it prompts for everything. A feature missing `<sm>` or `<route>` prompts for what is missing (an empty answer takes `1`). **Without a terminal** — CI, an agent's shell, stdin at end of input — a value that would be prompted for is an error, exit `64`, never a silent default: always pass all five arguments for a feature. All tool output is in English.

**What it does:** creates the directory tree (the barrel pass deletes a directory that is still empty, so a domain package keeps `repositories/`, a data package `repositories_impl/` and a feature the folders its templates fill, `utils/` holding its `<name>_path.dart`; any other folder appears with your first file in it — [`02_new_domain_data.md`](../docs/en/guides/02_new_domain_data.md)), renders templates (the new pubspec copies the root `pubspec.yaml`'s `environment:`), adds the module to every `app_manifest.yaml` — or only to the apps `--apps` names — runs `composer sync` (which regenerates the root `workspace:` list and each app's `pubspec.yaml` and `lib/di/injection.dart`), then dependency sync, `pub get`, `gen-l10n`, the barrel generator, `build_runner`, the barrel generator **again**, and `dart fix --apply` on the new package. The package barrel is written twice: once so the package has its public entry point while `build_runner` reads it, and again after codegen, because it also exports the generated files present on disk (`module.module.dart`, `lib/src/gen/**`).

> [!IMPORTANT]
> It never writes the root `workspace:` list, an app's `pubspec.yaml` or `lib/di/injection.dart` itself. Those sit between `composer:managed` markers, and only `composer sync` writes them — an entry added outside the markers is one composer never removes, and hand edits inside them are the drift CI Gate 0 fails on.

**Safety behaviour**

- **Toolchain is verified first.** `assertToolchainAvailable()` runs before anything shared is touched, so a missing SDK fails immediately instead of at step 8.
- **Existing directories are refused.** It will not silently overwrite a package.
- **Rollback on failure.** The shared files it changes — every `app_manifest.yaml` and what `composer sync` rewrites (the root `pubspec.yaml` and, per app, `pubspec.yaml`, `lib/di/injection.dart`, `lib/app/app_profile.dart` for its `facts` region and `README.md` for its `report` region) — are snapshotted before any write, so a rolled-back run leaves `composer verify` green (lock files are generated and git-ignored, so none is snapshotted); if a later step fails they are restored, the new module directory is deleted, and the tool exits `1`. If the failure came after `pub get` or `build_runner` had started, the rollback also reruns `flutter pub get` and `dart run build_runner build --workspace`: the untracked generated files (`.dart_tool/package_config.json`, each app's `injection.config.dart`, `module.module.dart`) would otherwise still reference the deleted package. It reports the workspace clean only when all of that succeeded; otherwise it lists what is left and prints the commands to run.
- **Registration is verified.** Whether a manifest already lists the package is decided by parsing it as YAML, not by substring Each edit is re-parsed; if the module could not be added to a manifest (no `modules:` list, or no `core` DI group, in the expected shape), the run rolls back and exits `1`.
- **FVM is auto-detected** — by every tool that shells out, through `tools/shared/toolchain.dart` — requiring *both* a config file (`.fvmrc` or `.fvm/fvm_config.json`) *and* a working `fvm --version`. Either signal alone gives a wrong answer: this repo pins a version in `.fvmrc` while a given machine may not have `fvm` installed at all.

**What a new package declares.** Only the packages its templates import, so it passes `check_unused_packages` from the first run — add `core_network`, `core_storage` and the rest when the code needs them. A feature declares `core_di`, `core_common`, `core_base_ui` and `core_responsive` (every generated page lays out through `AdaptiveContent`, with `AppSpacing` / `AppTextStyles` sizing through context), plus `provider_state_management` + `domain_core` for Provider, or `bloc_state_management` + `core_ui_kit` for BLoC (its loading state is the kit's `LoadingWidget`); only a feature gets `flutter_localizations` and `intl`, which its generated `gen-l10n` output imports. A domain package gets `domain_core` and a repository contract `I<Name>Repository` (in `repositories/`, one placeholder `ping()` returning `Result<void>`). A data package gets `data_core` and a `<Name>RepositoryImpl extends BaseRepository` (in `repositories_impl/`); when `domain_<name>` already exists it also declares `domain_core` + `domain_<name>`, implements that contract and registers as it (`@LazySingleton(as: I<Name>Repository)`) — so generate the domain first. Core and custom packages start with no workspace dependency.

**Generated tests.** A feature starts with tests that pass untouched, so CI Gate 3 has something to run from the first commit: `test/<name>_page_test.dart` pumps the page under `ResponsiveInit` and the feature's localizations — with its real controller provided above it exactly as the route provides it — and checks the localized title and that it lays out on a phone and a tablet window; `test/<name>_provider_test.dart` (Provider) waits for `initialize()` and expects success, `test/<name>_bloc_test.dart` (BLoC) expects `initial` and then `success` after the `started` event. SM `3` gets the page test only. `flutter_test` is in the feature pubspec's `dev_dependencies`. Replace the real controller with a fake once it takes use cases (see `modules/auth/feature/test/auth_provider_test.dart`).

**Nav destination order.** A `<route>` `2` feature's `INavDestinationModule.order` is 10 above the highest `order` any existing destination under `modules/*/feature` returns (10 when there is none), so generated tabs never tie. Renumber freely; only the relative order matters.

> [!NOTE]
> Beyond those stubs, entities, use cases, models and data sources are written by hand. See [`../guides/02_new_domain_data.md`](../docs/en/guides/02_new_domain_data.md).

### `barrel_generator`

```bash
dart tools/barrel_generator/generate.dart modules/<module>/<layer>/lib
dart tools/barrel_generator/generate.dart --help   # usage
```

Writes the package's one barrel, `lib/<package_name>.dart` (the `name:` of the `pubspec.yaml` beside `lib/`), exporting every Dart file under `lib/`, sorted, then runs `dart format` on it through the repo's toolchain (FVM when set up). There is exactly one barrel per package; inside a package a file imports the concrete file, never the barrel. Run it after **any** file add / rename / delete under `lib/` — and after `build_runner` / `gen-l10n`, because generated libraries present on disk are exported too.

Exit codes: `64` when the path is not a package's `lib/` (a `lib/` next to a `pubspec.yaml`), when no path is given, for a second path or for a flag; `1` when generation fails or `dart format` fails — the barrel is written but unformatted. `<pkg>/lib/` is the same as `<pkg>/lib`.

Not exported: `*.g.dart`, `*.freezed.dart`, `*.mocks.dart`, `*_test.dart`, `firebase_options*`, files declaring `part of`, hidden directories, the top-level `lib/gen/`, and every file of the package that a configurable `import` / `export` names (`import 'a.dart' if (dart.library.js_interop) 'b.dart';` — the default target and each conditional one): the barrel would otherwise export both sides (`ambiguous_export`) and carry the native side's `dart:ffi` into every web build, so the file holding the directive is exported instead and the compiler picks one side per platform (RULE-75). Exported when present on disk: the other generated libraries — `module.module.dart` and `lib/src/gen/**`. A directory left empty is deleted.

The generator **replaces every `export` directive** in the barrel — found by the lexer, so double quotes, `export'x'` and a `show` / `hide` clause across lines go too — and keeps the rest (the library doc comment, `library;`, imports). It also deletes a **directory barrel**: a lib file whose only content is `export` of files in the same package, with or without the generator's header, so "one barrel per package" holds after a regenerate-and-commit as well. A file that re-exports another package (`export 'package:x/x.dart';`, like `core_common`'s `kernel.dart`) is not one: it stays and the barrel exports it as an ordinary file. To re-export something from another package, put the `export` in a regular source file and let the barrel pick that file up.

**CI barrel-drift gate (RULE-75).** After `configure.dart` — which regenerates every package's barrel once codegen has run — `pr_quality_check.yml` fails the quality job when `git diff --exit-code -- '*.dart'` shows a change, or when the generator wrote a `.dart` file git does not track. A stale barrel (a file added, renamed or deleted without re-running the generator) and a hand-added `export` (the generator deletes it) therefore both fail the PR; the fix is to run the generator for the package and commit the result.

### `dependency_sync`

`pubspec_dependencies.yaml` at the repo root is the single source of truth for versions.

```bash
dart tools/dependency_sync.dart          # write versions into every package
dart tools/dependency_sync.dart --check  # verify only; exits 1 on drift or on a hosted dependency the catalog does not pin
dart tools/dependency_sync.dart --help   # usage; any other flag exits 64 without syncing
```

Also repairs broken local `path:` entries. Use `--check` in CI and pre-commit.

**A hosted dependency the catalog does not pin fails (RULE-74).** A `dependencies:` or `dev_dependencies:` entry in any workspace pubspec that comes from pub.dev (a bare version, no value, or a map with `hosted:` / `version:`) but is absent from `pubspec_dependencies.yaml` is printed as `Not in the catalog: [<pubspec>] <section>.<package>` and exits `1`, in `--check` and in a plain run (which also exits before `pub get`). `sdk:`, `path:` and `git:` sources and workspace packages are not the catalog's business. The fix is to pin the package in the catalog, then run the tool.

> [!NOTE]
> The catalog and every pubspec are read with a YAML parser, so a trailing comment on a header (`dependencies: # runtime`) is fine. The catalog must be a map of at most `dependencies:` and `dev_dependencies:`, each a map of package → **version-constraint string**; anything else — an unknown section, a nested `git:`/`path:` source, an unquoted number, an empty value, a package pinned in both sections, invalid YAML — is refused as `pubspec_dependencies.yaml: <section>.<package>: <problem>` (or `file:line` for invalid YAML), exit `1`, in `--check` too, and nothing is written. An unparsable workspace pubspec is refused the same way before any file is touched. Rewrites replace only the characters of the one value, so comments and formatting stay. `dependency_overrides` is deliberately left alone, and a dependency given as a map (`path:`/`git:`/`sdk:`/`hosted:`) is never overwritten — only a workspace package's `path:` is repaired. Native Gradle dependencies (e.g. `play-services-auth` in `apps/mobile/android/app/build.gradle.kts`) are outside its scope entirely — they have no single source of truth.

### `unused_checker`

```bash
dart tools/unused_checker/check_script.dart              # all four, with a summary
dart tools/unused_checker/check_unused_assets.dart       # assets not referenced
dart tools/unused_checker/check_unused_translate.dart    # .arb keys never used
dart tools/unused_checker/check_unused_file.dart         # orphaned Dart files
dart tools/unused_checker/check_unused_packages.dart     # declared but unused deps
```

Each check resolves the repository root from its own location, so it works from any working directory; a root holding no package is a failure (exit `1`), never a clean result. Every script takes `--help`; any other argument exits `64`.

[RULE-06](../docs/en/reference/01_rules.md) has two halves: `arch_check` R5 catches a package imported but not declared; `check_unused_packages.dart` catches one declared but never imported (it scans `lib/`, `bin/`, `test/`, `tool/` and an app's `integration_test/` and `test_driver/`, where the boot test is the one importer of `integration_test` — a package with no `lib/`, like `core_tools`, is read whole — so a dependency used only by tests counts as used). Run both before every PR.

There is no blanket allowlist: a declaration is accepted without an import only where it is needed — `flutter` always; `flutter_localizations` and `intl` in a package with an `l10n.yaml` (the gen-l10n output imports them); `json_annotation` next to `json_serializable`; `flutter_svg` when `flutter_gen`'s `flutter_svg` integration is on. `check_unused_file.dart` starts from each `lib/main.dart`, `lib/di/`, routing files, injectable classes and any non-barrel file directly under `lib/`. A package barrel export is not a use: a file the barrel exports counts only when a file importing that barrel names one of its public declarations (a file declaring only extensions or re-exports counts once its barrel is imported), so a toolkit file nothing references is reported.

> [!WARNING]
> The asset / file / translation checkers work by textual reference and will report false positives for anything reached dynamically (a string-built asset path, a key looked up at runtime). Confirm before deleting.

### `check_outdated`

```bash
dart tools/check_outdated.dart
```

Reports packages in `pubspec_dependencies.yaml` with newer versions on pub.dev. In a terminal it then offers a checklist (all pre-selected); typing `a` writes the selected versions to the catalog and runs `dependency_sync` and `pub get`, `q` quits. Without a terminal (CI, a pipe) it only reports.

It exits `1` when resolving the catalog, `pub outdated`, reading its JSON, or applying an update (`dependency_sync`, `pub get`) fails, so a script can tell a failed check from an up-to-date one. It takes no arguments besides `--help`; anything else exits `64`.

### `workspace_setup`

```bash
dart tools/workspace_setup/configure.dart
dart tools/workspace_setup/configure.dart --stub-firebase   # plus compile-only Firebase stubs where absent
dart tools/workspace_setup/configure.dart --help   # what it runs, in order — runs nothing
```

Full setup for a fresh clone. It runs, in order: activate `flutterfire_cli` (skipped with `--stub-firebase`), `flutter clean`, `pub get`, `gen-l10n` in every package with an `l10n.yaml`, `build_runner build --workspace`, then the barrel generator for every package with a `lib/` (apps skipped). It is **the** setup step. The barrels it writes export the gitignored generated files (gen-l10n output, flutter_gen's `Assets`, `module.module.dart`), so run `gen-l10n` and `build_runner` before the barrel pass — which is the order `configure.dart` uses. After adding, renaming or deleting a `lib/` file only the barrel pass is needed.

It works on the repository root whatever the working directory. `--help` / `-h` prints the steps and exits `0`; any argument other than `--stub-firebase` exits `64` **before anything runs**.

**`--stub-firebase`** — also write **compile-only** Firebase stand-ins, first, before any codegen (`build_runner` must resolve each `firebase_module.dart`'s imports; the list of what was written is printed at the end), for a checkout with no Firebase project, the same files CI writes (its jobs call this flag): a `firebase_options_<flavor>.dart` for every flavor an app's `lib/firebase/firebase_module.dart` imports, and an `android/app/src/<flavor>/google-services.json` for every product flavor of an app whose `android/app/build.gradle(.kts)` applies the Google Services plugin, with `package_name` = `applicationId` + that flavor's `applicationIdSuffix` read from the same file. **Only absent files are written** — real ones are always kept — and every path is printed, followed by a boxed warning that these are not real configs: the app compiles and an APK builds, but push notifications, the FCM token and every other Firebase call do not work. The content lives in `tools/workspace_setup/firebase_stubs.dart`, which imports only `dart:io`: `configure.dart` runs `pub get` itself, so nothing it imports may need a resolved package.

> [!CAUTION]
> There is **no** `configure.sh` and **no** `configure.bat`. Only `configure.dart` exists — invoke it with `dart`, never through a shell wrapper.

### `firebase`

```bash
dart tools/firebase/firebase_config.dart              # the workspace's only app
dart tools/firebase/firebase_config.dart --app mobile # one of several
dart tools/firebase/firebase_config.dart --help       # usage
```

Runs `flutterfire configure` inside the chosen app for each flavour and build mode, producing the three `lib/firebase/firebase_options_*.dart` files that the app's own `lib/firebase/firebase_module.dart` imports (for the sample app, `apps/mobile/lib/firebase/firebase_module.dart`), plus the per-flavour `GoogleService-Info.plist` and `google-services.json`. With more than one app and no `--app`, it lists the apps and exits rather than configure an arbitrary one.

> [!WARNING]
> Those generated files are git-ignored, and `firebase_module.dart` imports **all three unconditionally**. A fresh clone therefore does not compile until this has been run — even for a dev-only build — or until `configure.dart --stub-firebase` has written compile-only stand-ins. See [`../getting-started/01_setup.md`](../docs/en/getting-started/01_setup.md).

Must be run from the repository root; the script checks for `pubspec.yaml` and exits otherwise.

It needs the **Firebase CLI installed and logged in**: Node.js + npm, `npm install -g firebase-tools`, and an interactive `firebase login` with a Google account that can access your Firebase project. The script does not install the CLI: if `firebase` is not on `PATH` it prints the install instructions and exits `1`. When the session is missing or expired it runs `firebase login` **at most twice**, then exits `1` asking you to log in yourself (`firebase login` returns success without logging in when it cannot open a prompt, so an unbounded retry never ended). The FlutterFire CLI, by contrast, is activated through `dart pub global activate` when missing.

The script is interactive — there is no flag form for its answers — so it **refuses to run unless both stdin and stdout are terminals** (exit `1`; `</dev/null`, a pipe or a redirected stdout all count as no terminal). An argument other than `--app <id>` / `--help` exits `64`. It prompts for one project ID, which it uses for **every** flavor. For one project per flavor, or for compile-only stubs when you have no Firebase project, see [`../getting-started/01_setup.md`](../docs/en/getting-started/01_setup.md) § 3.

### `theme_generator`

```bash
dart tools/theme_generator/theme_setting.dart              # the workspace's only app
dart tools/theme_generator/theme_setting.dart --app mobile # one of several
dart tools/theme_generator/theme_setting.dart --help       # usage
```

Drives `flutter_native_splash` and `icons_launcher` from the per-flavour configs at the repo root (`flutter_native_splash-*.yaml`, `icons_launcher-*.yaml`).

Before writing anything it checks the app can take them: the app needs `android/` and `ios/` (the configs enable both platforms), must declare `flutter_native_splash` and `icons_launcher` in its `pubspec.yaml`, and the config files must be at the repo root. Any gap is listed and the tool exits `1`. **`--app admin` is refused today** — `apps/admin` has no platform directories and declares neither package. If a generator fails midway, every file it created or changed under the app's `android/`, `ios/` and `web/` is restored, and the tool exits `1`; the copied configs are removed either way. An argument other than `--app <id>` / `--help` exits `64`.

### `android_compliance`

```bash
# Build a release APK of one flavor first (cd apps/mobile && flutter build apk --flavor dev --release), then:
./tools/android_compliance/16kb_check.sh apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-release.apk     # macOS / Linux
.\tools\android_compliance\16kb_check.bat apps\mobile\build\app\outputs\flutter-apk\app-<flavor>-release.apk   # Windows (Git Bash)
```

Checks an APK (zip alignment, then the ELF alignment of its native `.so` libraries), an APEX, or a directory of native libraries for Android 15+ 16 KB page-size compliance. It takes exactly one path; with none it prints the usage and exits `1`, and `--help` prints it with exit `0`. A file must be an `.apk`, an `.apex` or a single `.so` — anything else (an `.aab` included) exits `1`. An APK that `unzip` cannot read (not a zip, truncated) exits `1`, and so does one that `zipalign -c -P 16` rejects (a missing or too-old `zipalign` is only a warning: the check could not run); only "no `lib/*` entry" (unzip exit `11`) is the no-native-libraries pass. The `.sh` is executable, so the `./` call works as written; the `.bat` is a thin wrapper that runs the `.sh` through Git Bash and returns its exit code. The only tools in the repo that are shell scripts rather than Dart.

### `code_review`

```bash
dart tools/code_review/code_review.dart --all
dart tools/code_review/code_review.dart --changed
dart tools/code_review/code_review.dart --file apps/mobile/lib/main.dart
dart tools/code_review/code_review.dart --all --focus architecture,security
dart tools/code_review/code_review.dart --all --language vi   # this run only
```

Gemini-backed review driven by `tools/code_review/review_prompt.md`. Needs a Gemini API key: `GEMINI_API_KEY`, `--api-key`, or — when the tool prompts for one and you agree to save it — the gitignored `tools/code_review/.gemini_api_key`. With no key and no terminal to prompt on (CI, a pipe), it says where to set one on stderr and exits `1`. The key is sent in the `x-goog-api-key` header, never in the URL, and is scrubbed from every error message, so a network failure cannot print it to a terminal or CI log. Run from the repository root, `--all` reviews every `lib/` under `apps/`, `modules/` and `platform/`. A `--file` or `--folder` that does not exist exits `1` before the API key is even read. Valid `--focus` values: `security`, `performance`, `bugs`, `style`, `architecture`, `testing`.

- **Always excluded**, whatever `--exclude` adds: generated files (`*.g.dart`, `*.freezed.dart`, `*.config.dart`, `*.module.dart`, `*.gen.dart`, `*.mocks.dart`, `lib/src/gen/**`, `firebase_options_*.dart`), tests, and every git-ignored file.
- **`--language`** applies to that run only and is not saved; the default is `reportLanguage` in the tracked `code_review_config.json`, changed with `--config`.
- **The report is always Markdown.** `--format` accepts only `markdown`, kept so scripts passing `--format markdown` still work.
- An unknown option or a stray positional argument exits `64`.

> [!NOTE]
> The GitHub workflow runs this in **advisory mode** — its "fail on critical issues" step has `exit 1` commented out, so it never blocks a PR, and without `GEMINI_API_KEY` it is skipped, not failed. See [`../operations/01_cicd.md`](../docs/en/operations/01_cicd.md).

### `coverage_report`

```bash
flutter test --coverage                              # in each package: writes <pkg>/coverage/lcov.info (gitignored)
dart tools/coverage_report/report.dart               # every */coverage/lcov.info under the root
dart tools/coverage_report/report.dart --min 60      # exit 1 when the TOTAL is below 60 %
dart tools/coverage_report/report.dart --min-package 40   # exit 1 when ANY package is below 40 %
```

Prints per-package line coverage as a Markdown table — package, path, files, lines, covered, % and a total row — and appends it to `$GITHUB_STEP_SUMMARY` when that is set (`--no-summary` turns that off). CI Gate 3 runs every package's tests with `--coverage` and then this step, advisory: no threshold, `continue-on-error`, and it runs even when a test failed. Generated files — `*.g.dart`, `*.freezed.dart`, `*.config.dart`, `*.module.dart`, `*.gr.dart`, `*.mocks.dart`, anything under `gen/` — are excluded, and a line is counted once however many `DA:` records name it. Only files some test loaded appear in `lcov.info`, so an untested file nothing imports does not lower the number. With no `lcov.info` found it exits `1`; a bad argument exits `64`.

### Tests for the tools (`tools/test/`)

Every gate in `pr_quality_check.yml` is one of the scripts above, and a gate that has quietly stopped failing looks exactly like a clean PR. `tools/test/` is what stops that: it runs as the second half of CI Gate 1, right after `arch_check`.

```bash
cd tools && dart test                            # the whole suite (a couple of minutes)
cd tools && dart test test/arch_check_test.dart  # one tool
```

Each test builds a throwaway workspace with `Directory.systemTemp.createTemp` — a few pubspecs, a manifest, a source file — runs the tool against it as a subprocess and asserts the exit code and the output. Nothing touches the real repository. `test/support/tool_harness.dart` compiles each tool to a kernel snapshot once per test file (and, for `docs_check`, which finds the repository from its own script location, copies the snapshot into the temp workspace at `tools/docs_check/`); `test/support/composer_fixture.dart` builds the composer workspaces; `test/golden/` holds the `describe` reports the report tests compare against.

| File | Covers |
|:---|:---|
| `arch_check_test.dart` | A clean and a violating fixture for every rule R1–R22 (R22: a native-only import in the default target under `if (dart.library.io)` is a violation, the native side of an allow-listed fork is not); edges classified by workspace location (not by package name, not by the checkout path); imports read by the lexer; the generated-file definition; the group DAG; the pure-Dart lists; the module layer rules; every `getIt` lookup spelling and alias (R8); the R17 allow-list; an empty workspace and an unknown flag |
| `contract_scan_test.dart` | The scanner `arch_check` and `composer` share: DI registrations by the exact-type rule, what is not code, the implementer scan R8 uses, declared types, optional lookups |
| `composer_test.dart` | `sync` then `verify`; the `api` layer; a hand-edited region, a module missing from disk, an invalid manifest and a package no app composes; code outside the generated regions of `injection.dart` (V13); no command is exit `64` |
| `composer_manifest_v2_test.dart` | A clean declaration and the manifest checks V1, V2, V4, V5, V6, V9, V13, V14 |
| `composer_platform_switches_test.dart` | Derived defaults against explicit keys, V1 and V8 (`push`, `window`, `deep_links`, `orientation`) |
| `composer_checks_test.dart` | The source checks V3, V7, V10, V11, V12, V17, each with a clean and a violating fixture, `sync` warning where `verify` fails, and `reconcile` flipping what lost its provider |
| `composer_native_profile_test.dart` | The Gradle and Xcode flavor readers, the profile reader, V15 (a runner with every flavor passes, a missing productFlavor / scheme / configuration fails, no runner passes) and V16 |
| `composer_report_test.dart` | `describe --app`, `describe --catalog`, the README `report` region and the `facts` region |
| `composer_new_test.dart` | `composer new`: the generated app passes `verify` at once; every refusal leaves the workspace unchanged (an `--org` that is not a reverse domain included); `app.org` is written; no runner folder is created and `composer runners` is named next; the app's `.gitignore` ignores the Firebase project files; a web-only app still boots its graph with the web's facts |
| `composer_runners_test.dart` | `composer runners` below the command line, with a fake process runner and fetcher: the `flutter create` arguments, only `<p>/` copied, the macOS entitlement once, the wasm tag and hash from the resolved `sqlite3`, a refused download, offline as a warning, `--force`, an existing runner only patched, a second run writing nothing and saying up to date, a wasm in place that the hash does not name replaced, `flutter pub get` for a runner without its plugin files (failed, passed without writing them, `--offline`), a failing `flutter create` |
| `composer_runners_cli_test.dart` | `composer.dart runners` as a process with a fake `flutter` / `dart` on `PATH`: the create argv carries the pubspec name and `app.org`, the web asset step runs, a pub get that fails twice is repaired on the third run and up to date on the fourth, a committed runner is never written, an unknown app exits 1 and an unknown flag 64 |
| `app_sync_test.dart` | The vocabularies, the shell contract catalog and the derived platform defaults equal their sources; the docs quote the catalog as it is; every manifest key and pubspec key has a reader; every R17 allow-list entry names a file that exists; the composer `--help` lists the checks it holds the source to; the Flutter version has one home, `.fvmrc`; the PR workflow's unused-package grep names the packages it generates |
| `dependency_sync_test.dart` | `--check` on a synced, drifted and malformed catalog; a hosted dependency the catalog does not pin (RULE-74) |
| `docs_check_test.dart` | Dead paths and links, placeholders, globs over an empty `modules/` (a fully stripped template passes, a typo still fails), the allowlist, removed sample bundles, en ↔ vi parity, RULE-ID citations, translation stamps |
| `module_generator_test.dart` | `--apps` handling, type 6 (API), registration in the manifests; the rendered output of every type (a feature with and without state management or route, data with and without a domain, core, custom); the package description of each type; a failing toolchain step rolling the shared files back |
| `remove_sample_test.dart` | A kept API package, the manifest rewrite, a second run once nothing imports it, `composer reconcile` then `sync`, `modules/.gitkeep` |
| `unused_checker_test.dart` | `check_unused_packages` and `check_unused_file` findings and allowances; `check_unused_assets` and `check_unused_translate` (used, unused, missing, bare getters inside `extension on AppLocalizations`, exit codes `0` / `1` / `2` / `64`); `check_script` |
| `firebase_stubs_test.dart` | `--stub-firebase`: one Dart stub per imported flavor, one `google-services.json` per Gradle flavor, real files kept |
| `coverage_report_test.dart` | lcov parsing, the table, `--min` / `--min-package`, the exit codes |
| `barrel_generator_test.dart` | One barrel per package; every export spelling replaced; directory barrels deleted; a re-export of another package kept; the targets of a configurable import or export not exported, the file holding it exported |
| `bootstrap_test.dart` | `--dry-run` and the pruning of managed regions |
| `configure_test.dart` | `configure.dart` as a process with fake `flutter` / `dart` on `PATH`: `--help`, an unknown flag exits 64 before anything runs, the seven steps in order and from the repository root (`--no-runners` skips the last; a failing `runners` stops with its exit code), `gen-l10n` per package, no barrel for an app, stop at the first failing command with its exit code, `--stub-firebase` writing before the first command |
| `check_outdated_test.dart` | `check_outdated`: which catalog entries are outdated and how an update rewrites a line (quotes, `^` and comments kept), the checklist toggling, and the process against a fake `dart` — `--help`, exit 64, no catalog, a sandbox that does not resolve, report-only without a terminal |
| `theme_setting_test.dart` | `theme_setting`: `--help`, exit 64, `--app` selection, the preflight (android/ios, generator dependencies, config files), both generators run in the app, and a failing generator restores `android/` `ios/` `web/` and removes the copied configs |
| `firebase_config_test.dart` | `firebase_config`: `--help`, exit 64, app selection, the not-a-terminal exit before any prompt (stdin or stdout, including `/dev/null`), and the per-flavor bundle ids (`staging` is `.staging` on iOS, `.stg` on Android) |
| `android_16kb_check_test.dart` | `16kb_check.sh` on real minimal ELF and APK fixtures: aligned passes, 2**12 fails (exit 1), the 2**14 boundary, a non-critical architecture, no native library, a corrupt APK, temp files removed, every refusal; a failing `zipalign -c -P 16` exits 1, a `zipalign` that cannot check 16 KB is a warning; the `.bat` wrapper checked statically. Skipped, naming the tool, without `objdump` / `unzip` / `file` |
| `code_review_test.dart` | `code_review` below the command line: file type and layer, glob matching, generated-file filter, prompt building, config and key handling, `ApiService` against a mock client (headers, status codes, key never in an error), batch retry, report rendering, parsing a review |
| `code_review_cli_test.dart` | `code_review.dart` as a process: `--help`, exit 64 on a bad flag or value, `--show-config`, `--config` from stdin, not-found and not-a-project exits, where the API key comes from |
| `code_review_files_test.dart` | Which files a review reads: `--all` from the root and from a package, generated / test / gitignored files left out, `--exclude`, `--file`, `--folder`, `--changed`, `--staged`, outside a git repository |

When you change a gate, add the case that would have caught the bug (RULE-64).

---

**Next:** [`04_review_checklist.md`](../docs/en/reference/04_review_checklist.md) · [`01_rules.md`](../docs/en/reference/01_rules.md) · [`../getting-started/03_daily_workflow.md`](../docs/en/getting-started/03_daily_workflow.md)

---

## 🔑 Prerequisites

- **Dart SDK**: >= 3.14.3
- **Flutter SDK**: >= 3.50.3 (`.fvmrc` pins `3.50.3`; FVM is optional)
- **Ruby**: only for Fastlane and CI/CD builds (the Fastlane workflow sets up 3.3)
- **Gemini API key**: Only for the code review tool
- **Firebase CLI** (`npm install -g firebase-tools`, logged in with `firebase login`): Only for `firebase_config.dart`

---

## 💡 Best Practices

### New-module workflow:
```bash
# 1. Create the domain + data micro-packages (the generator runs composer sync, build_runner, barrels itself):
dart tools/module_generator/generate.dart 2 payment
dart tools/module_generator/generate.dart 3 payment

# 2. Implement (Entities → Repository Interfaces → UseCases → Models → DataSources → RepositoryImpl)

# 3. Generate DI / Freezed / JSON code:
dart run build_runner build --workspace

# 4. Generate barrel files — AFTER build_runner, since barrels export generated files too:
dart tools/barrel_generator/generate.dart modules/payment/domain/lib
dart tools/barrel_generator/generate.dart modules/payment/data/lib
```

### Periodic cleanup workflow:
```bash
# 1. Find unused resources:
dart tools/unused_checker/check_script.dart

# 2. Find outdated packages:
dart tools/check_outdated.dart

# 3. Sync versions:
dart tools/dependency_sync.dart
```

---

**Built with ❤️ for Flutter Clean Architecture Development**
