# Tooling Reference

**This page answers:** which script do I run, with what arguments, what does its exit code mean, and which CI gate runs it?

Every tool lives in `tools/`, is plain Dart (bar the 16 KB check) and runs from the **repository root**. Tools detect FVM through `tools/shared/toolchain.dart` (RULE-73) and print with `stdout.writeln` / `stderr.writeln` (RULE-65). Longer notes per tool: [`tools/README.md`](../../../tools/README.md).

Exit codes: `0` success, `1` the check failed or the work could not be done, `64` a bad argument (nothing written). The single `unused_checker` scripts use `2` for "findings".

---

## Problem → tool

| Problem | Command |
|---|---|
| Fresh clone, wire everything up | `dart tools/workspace_setup/configure.dart` (`--stub-firebase` without a Firebase project) |
| Check the layering rules | `dart tools/arch_check/check.dart` |
| Check the docs still describe the tree | `dart tools/docs_check/check.dart` |
| Changed a gate tool | `cd tools && dart test` |
| Create a module | `dart tools/module_generator/generate.dart <name> --sm <provider\|bloc\|none> --route <stack\|tab\|none>` |
| Remove a module (sample or not) | `dart tools/sample_cleanup/remove_sample.dart <module>...` (dry run), then `--apply` |
| Create an app | `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>]` |
| Generate the web / desktop runners an app's `.gitignore` lists | `dart tools/composer/composer.dart runners --app <id>` (`--force` after a Flutter upgrade) |
| Prove a declared platform boots | `cd apps/<id> && flutter test integration_test/boot_test.dart -d <device> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` |
| Added, renamed or deleted a file under a platform `lib/` | `dart tools/barrel_generator/generate.dart platform/<group>/lib` |
| Changed a dependency version | edit `pubspec_dependencies.yaml`, then `dart tools/dependency_sync.dart` |
| Dead assets, files, translations, packages | `dart tools/unused_checker/check_script.dart` |
| What is outdated on pub.dev | `dart tools/check_outdated.dart` |
| Test coverage per package | `flutter test --coverage` per package, then `dart tools/coverage_report/report.dart` |
| Firebase for dev / staging / prod | `dart tools/firebase/firebase_config.dart --app mobile` |
| Splash screen and app icons | `dart tools/theme_generator/theme_setting.dart --app mobile` |
| Android 15+ 16 KB page-size check | `./tools/android_compliance/16kb_check.sh <apk>` |
| AI review of a change | `dart tools/code_review/code_review.dart --changed` |

## CI gates at a glance

`.github/workflows/pr_quality_check.yml`, job `quality`, in this order. Pipelines in full: [`../operations/01_cicd.md`](../operations/01_cicd.md).

| Gate | Command | Blocks the merge? |
|:--|:--|:--|
| 1 | `dart tools/arch_check/check.dart`, then `cd tools && dart test` | Yes |
| — | `dart tools/workspace_setup/configure.dart --stub-firebase`, then the barrel-drift check (RULE-75) | Yes |
| 2 | `flutter analyze` | Yes |
| 3 | `flutter test --coverage` in every package with a `test/`, then `dart tools/coverage_report/report.dart` | Tests yes; coverage no |
| 4 | `dart tools/dependency_sync.dart --check` | Yes |
| 5 | `dart tools/docs_check/check.dart` | Yes |
| — | `dart tools/unused_checker/check_unused_packages.dart` | Yes |
| — | `dart tools/composer/composer.dart matrix pr`, then the `platforms` job: each app's boot test on web and Linux (RULE-83) | Yes |

Jobs after `quality`: `generator-smoke` and `generator-smoke-compose` (generate modules and an app, then analyze, test and boot them), `platforms`, and `build` (the debug APK, RULE-77). macOS, Windows, iOS and Android boot in `platforms_full.yml`.

---

## `arch_check`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/arch_check/check.dart` | Check rules R1–R8, R10–R15, R17–R22 on imports, pubspecs, file names and source | `0` clean · `1` a violation · `64` any argument but `--help` | 1 |
| `dart tools/arch_check/check.dart --help` | Describe every rule | `0` | — |

Rule → registry row: R1 RULE-01 · R2 RULE-03 · R3 RULE-04 · R4 RULE-09 · R5 RULE-06 · R6 RULE-76 · R7 RULE-30 · R8 RULE-12 · R10 RULE-05 · R11 RULE-02 · R12 RULE-72 · R13 RULE-71 · R14 RULE-40 · R15 RULE-78 · R17 RULE-82 (platform forks, allow-list in `tools/arch_check/platform_forks.dart`) · R18 RULE-52 · R19 RULE-65 · R20 RULE-30 / RULE-33 · R21 RULE-34 / RULE-35 · R22 RULE-82. R9 and R16 are retired. It needs no codegen and runs in seconds.

## `module_generator`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/module_generator/generate.dart <name> [--sm provider\|bloc\|none] [--route stack\|tab\|none] [--no-ui] [--apps <id,id>] [--no-build]` | Write `modules/<name>/` (one package: `lib/<name>.dart`, `lib/di/module.dart`, `lib/src/{api,domain,data,feature}/`, tests), add it to the root `workspace:` and to each app's `pubspec.yaml` and `injection.dart`, then `pub get`, `gen-l10n` and `build_runner` | `0` · `1` the module exists, or a build step failed (files stay written; the rest is printed) · `64` bad argument | `generator-smoke` jobs |

- Defaults: `--sm provider`, `--route stack`, every app. `--route tab` makes an `INavDestinationModule`. `--no-ui` writes domain and data only.
- The generated module's tests pass as generated. Walked example: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md).

## `sample_cleanup`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/sample_cleanup/remove_sample.dart --list` | Every module, its description and the modules that depend on it | `0` | — |
| `dart tools/sample_cleanup/remove_sample.dart <module>...` | Dry run: the directories it deletes and the files it edits | `0` · `1` a module another module still depends on · `64` unknown flag | — |
| `dart tools/sample_cleanup/remove_sample.dart <module>... --apply` | Delete `modules/<module>/`, its root `workspace:` line, and its path dependency, import and `ExternalModule` line in every app | as above | — |

Name dependent modules together (onboarding and settings depend on auth; onboarding on home). Afterwards: `flutter pub get`, `dart run build_runner build --workspace`, arch_check, analyze and each app's tests. `docs_check` reports references into a removed sample module as INFO, not as failures.

## `composer`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>] [--name "<Name>"]` | Create `apps/<id>/` from `tools/composer/app_template/` (profile, hooks, `injection.dart`, smoke and boot tests) and add it to the root `workspace:`; generates no runner | `0` · `1` a refusal (id exists, unknown module or platform), nothing written · `64` bad arguments | `generator-smoke-compose` |
| `dart tools/composer/composer.dart runners [--app <id>] [--platform <a,b>] [--org <domain>] [--force] [--offline]` | Generate the runner of every platform whose `/<platform>/` line is in the app's `.gitignore`: `flutter create` in a temporary directory, the platform folder copied in, `pub get`, then a fixed patch set (macOS network entitlement; on Linux `gcc_s` linked ahead of `flutter`, a Flutter 3.50.3 engine workaround; `sqlite3.wasm` and `drift_worker.js` for a web app with a database) | `0` · `1` a failed step · `64` bad arguments | `configure.dart` (last step) |
| `dart tools/composer/composer.dart matrix pr\|full` | One line of JSON: the rows CI boots (`pr`: web and Linux per app; `full`: Android, iOS, Windows, macOS) | `0` · `64` neither `pr` nor `full` | `platforms` jobs |

`runners` writes nothing twice: an existing runner is only patched; `--force` regenerates it. A committed runner (mobile's `android/`, `ios/`) is simply not listed in `.gitignore`. Recipes: [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

## `barrel_generator`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/barrel_generator/generate.dart platform/<group>/lib` | Write the platform package's one barrel, `lib/<package>.dart`, exporting every library under `lib/`, then `dart format` it | `0` · `1` generation or format failed · `64` not a package's `lib/` | Barrel-drift check after `configure.dart` |

Run it after `build_runner` / `gen-l10n` (generated libraries on disk are exported too). It replaces every `export` in the barrel. A module's `lib/<id>.dart` is hand-written; do not run the generator on a module (RULE-75).

## `docs_check`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/docs_check/check.dart` | Every backticked repo path and relative link in every `*.md` exists; en ↔ vi parity (headings per level, code blocks, table rows); every `RULE-NN` is in the registry | `0` · `1` a dead reference, parity mismatch or unknown RULE-ID · `64` bad argument | 5 |
| `dart tools/docs_check/check.dart --stale-translations` | List `docs/vi` files behind their English source | `0` (advisory) | — |
| `dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md` | Stamp a synced translation (commit the English first) | `0` | — |

A path span with a `<placeholder>` segment is checked only up to the placeholder. Correctly absent paths go in `tools/docs_check/allowlist.txt`, intentional shape differences in `tools/docs_check/parity_allowlist.txt`, each with a reason.

## `dependency_sync`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/dependency_sync.dart` | Write the catalog's versions into every package, then `pub get` | `0` · `1` invalid catalog or pubspec, or an unpinned hosted dependency · `64` | — |
| `dart tools/dependency_sync.dart --check` | Report drift, write nothing | `0` · `1` drift · `64` | 4 |

## `workspace_setup`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/workspace_setup/configure.dart [--stub-firebase] [--no-runners]` | `flutter clean`, `pub get`, `gen-l10n` in every package with an `l10n.yaml`, `build_runner`, the platform barrels, then `composer runners` | `0` · the failing command's code · `64` | Before Gate 2 |

`--stub-firebase` first writes compile-only Firebase files where none exist (what CI does). `--no-runners` skips the runners (an Android-only build, an offline machine).

## `unused_checker`

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/unused_checker/check_script.dart` | All four checks, with a summary | `0` · `1` a check failed · `64` | — |
| `dart tools/unused_checker/check_unused_packages.dart` | Dependencies declared but never imported (RULE-06) | `0` · `2` findings · `1` failure · `64` | Blocking step |
| `dart tools/unused_checker/check_unused_assets.dart` | Unreferenced assets | `0` · `2` · `1` · `64` | — |
| `dart tools/unused_checker/check_unused_translate.dart` | ARB keys never used | `0` · `2` · `1` · `64` | — |
| `dart tools/unused_checker/check_unused_file.dart` | Orphaned Dart files | `0` · `2` · `1` · `64` | — |

The asset, file and translation checks match text, so anything reached dynamically is a false positive.

## Other tools

| Command | Purpose | Exit codes | CI gate |
|:--|:--|:--|:--|
| `dart tools/check_outdated.dart` | Catalog packages with newer versions; on a terminal, offer to bump them | `0` · `1` · `64` | — |
| `dart tools/coverage_report/report.dart [--min <pct>] [--min-package <pct>]` | Per-package line coverage from every `coverage/lcov.info` | `0` · `1` no data or a threshold missed · `64` | 3 (advisory) |
| `dart tools/firebase/firebase_config.dart --app <id>` | `flutterfire configure` per flavor (interactive; needs the Firebase CLI logged in) | `0` · `1` · `64` | — |
| `dart tools/theme_generator/theme_setting.dart --app <id>` | Splash screen and app icons, for an app with `android/` and `ios/` | `0` · `1` (files restored) · `64` | — |
| `./tools/android_compliance/16kb_check.sh <apk>` | Android 15+ 16 KB page-size compliance (`.bat` beside it for Windows) | `0` · `1` | — |
| `dart tools/code_review/code_review.dart --changed \| --staged \| --all \| --file <f>` | Gemini review against `tools/code_review/review_prompt.md`; needs `GEMINI_API_KEY` | `0` · `1` · `64` | Advisory workflow |
| `cd tools && dart test` | Every gate tool against throwaway workspaces (RULE-64) | `0` · `1` | 1 |

---

**Next:** [`04_review_checklist.md`](04_review_checklist.md) · [`01_rules.md`](01_rules.md) · [`../getting-started/03_daily_workflow.md`](../getting-started/03_daily_workflow.md)
