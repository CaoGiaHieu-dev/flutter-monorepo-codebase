---
name: run_repo_tooling
description: Use when a task needs one of the repo's maintenance tools — regenerating a platform package's barrel after adding, renaming or deleting a lib/ file; composer new / runners / matrix (generated runners, the boot test); syncing or checking dependency versions; docs_check and translation stamps; finding unused files, assets, translations or packages; coverage_report; setting up a fresh checkout; the tools' own tests; or the Gemini AI code review. Covers which tool to run, from where, and how to read its exit code. Removing a module is remove_module, not this skill.
---

# Run repo tooling

> **Use [`remove_module`](../remove_module/SKILL.md) for** removing a module, [`create_feature_module`](../create_feature_module/SKILL.md)
> for a new one, [`configure_app`](../configure_app/SKILL.md) for per-app decisions.

Every tool runs from the **repository root** with plain `dart` (no `fvm` prefix, RULE-73), prints with
`stdout.writeln` / `stderr.writeln` (RULE-65) and takes `--help`. Exit codes: `0` success, `1` the check failed
or the work could not be done, `64` a bad argument. The unused-package checker uses `2` for findings. Full
reference: [`03_tooling.md`](../../../docs/en/reference/03_tooling.md).

| Situation | Command | Rule |
|:--|:--|:--|
| Fresh clone | `dart tools/workspace_setup/configure.dart` (`--stub-firebase` for compile-only Firebase files, `--no-runners` to skip the generated runners) | — |
| Added, renamed or deleted a file under a **platform** package's `lib/` | `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` | RULE-75 |
| Create a new app | `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>] [--name "<Name>"]` | RULE-80 |
| Generate the runners of every platform in an app's `.gitignore` (`--force` after a Flutter upgrade) | `dart tools/composer/composer.dart runners [--app <id>] [--platform <p>] [--org <domain>] [--force] [--offline]` | RULE-83 |
| The rows CI boots | `dart tools/composer/composer.dart matrix pr` or `full` | RULE-83 |
| Prove a declared platform boots | `cd apps/<id> && flutter test integration_test/boot_test.dart -d <device> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` (web: `flutter drive`) | RULE-83 |
| Changed a version in `pubspec_dependencies.yaml` | `dart tools/dependency_sync.dart` | RULE-74 |
| Verify versions only | `dart tools/dependency_sync.dart --check` | RULE-74 |
| Layering and hygiene rules (R1–R8, R10–R15, R17–R22) | `dart tools/arch_check/check.dart` | — |
| A dependency is declared but maybe unused | `dart tools/unused_checker/check_unused_packages.dart` | RULE-06 |
| Docs reference a path or rule that does not exist; en/vi parity | `dart tools/docs_check/check.dart` | RULE-79 |
| Changed a gate tool | `cd tools && dart test` (add the case that would have caught the bug) | RULE-64 |
| Dead files, assets, translations | `dart tools/unused_checker/check_script.dart` | — |
| Propose version upgrades | `dart tools/check_outdated.dart` | — |
| Coverage per package | `flutter test --coverage` in each package, then `dart tools/coverage_report/report.dart` | — |
| Review a change with the AI reviewer | `dart tools/code_review/code_review.dart --changed` | — |

## Barrels

There is **one barrel per platform package**, `lib/<package_name>.dart`, generated and committed
(RULE-75). A module's `lib/<id>.dart` is **not** generated: it is hand-written and exports `src/api/**` only.

- Pass a package's `lib` directory: `dart tools/barrel_generator/generate.dart platform/ui/lib`. It exports every
  library file under `lib/`, sorted, runs `dart format`, also exports generated libraries present on disk
  (`module.module.dart`, gen-l10n output) and deletes directory barrels. A file named by a configurable
  `import` / `export` (`if (dart.library.…)`) is not exported; the file holding the directive is.
- Run it after adding, renaming or deleting a `lib/` file, and **after** `flutter gen-l10n` and
  `dart run build_runner build --workspace` so generated exports are listed.
- It replaces every `export` in the barrel. A deliberate re-export of another package goes in a normal source file
  (`platform/ui/lib/src/provider/base/base_provider.dart` re-exports `provider` that way). Never hand-add an `export`.
- Exit `64`: no path, a path that is not a package's `lib/`, or a flag. CI fails the PR when a barrel drifts: after
  `configure.dart --stub-firebase`, `git diff` over `*.dart` must be empty.

## Composer: new and runners

- `new <id> --platforms <a,b> [--modules <x,y>] [--name "<Name>"]` renders `tools/composer/app_template/` into
  `apps/<id>/`, adds it to the root `workspace:` and **generates no runner**. It refuses an existing id and an
  unknown platform or module before writing. Then `flutter pub get`, `dart run build_runner build --workspace`,
  `cd apps/<id> && flutter test`, `composer runners --app <id>` ([`configure_app`](../configure_app/SKILL.md)).
- `runners` generates the runner of every platform whose `/<platform>/` line is in the app's `.gitignore`:
  `flutter create` in a temporary directory, only `<platform>/` copied in, `flutter pub get` when needed, then a
  fixed patch set (the macOS network entitlement; for a web app linking `platform_infra`'s database,
  `sqlite3.wasm` and a compiled `drift_worker.js`). On Linux it links `gcc_s` before Flutter (a Flutter 3.50.3
  engine workaround). A second run prints "up to date" and writes nothing. `--force` regenerates, `--offline`
  downloads nothing. A platform not in `.gitignore` (a committed runner) is left alone. Exit `0` ok (a missing
  download is a warning), `1` a failed step, `64` usage. `configure.dart` runs it last.
- `matrix pr|full` prints, as one line of JSON, the rows CI boots: `pr` one row per app declaring web or Linux,
  `full` one per (app, Android / iOS / Windows / macOS).

## Dependency sync

- `pubspec_dependencies.yaml` holds shared pub.dev versions only; workspace packages use `path:` entries. A package
  writes a third-party dependency with an empty value (`dio:`) and the sync fills it in. Native Gradle / CocoaPods
  dependencies are edited by hand.
- A plain run rewrites drifted versions **and runs `pub get`**; `pubspec.lock` is generated and git-ignored.
  `--check` only reports. Exit `1` on drift, an invalid catalog, or a hosted dependency the catalog does not pin.

## docs_check

`dart tools/docs_check/check.dart` (Gate 5): every repo path and relative link in every `*.md` exists, en ↔ vi parity
(same count of headings per level, fenced code blocks and table rows), every `RULE-NN` is a registry row.
`--verbose` adds an allowlist block; `--stale-translations` lists `docs/vi` files behind their English source
(advisory); `--stamp-translations docs/vi/<file>.md` stamps a synced translation, English change committed first.
Workflow: [`update_docs`](../update_docs/SKILL.md).

## Unused checker

- `check_unused_packages.dart` is a **blocking** CI step (a declared dependency nothing imports, RULE-06): exit `2`
  on findings, `1` on failure, `0` clean.
- `check_script.dart` runs all four checks (assets, translations, files, packages). The asset, file and translation
  checks are **advisory** text matches: confirm before deleting (a file may be reached only through a `part`
  directive, an asset only from an `.arb` or native code).
- `cache` is a sample module with no production caller on purpose; remove it with `remove_module`, not on the
  checker's word.

## The boot test (RULE-83)

Each app's `integration_test/boot_test.dart` runs `main()` on a device until `debugBootStage()` reports
`BootStage.shown`. From `apps/<id>`, after `composer runners`:

- desktop / device: `flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev`
  (a committed Android or iOS runner takes `--flavor dev` instead). Linux needs a display (`xvfb-run`) and an
  unlocked Secret Service, or `DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent/bus` for the memory fallback.
- web: a chromedriver of the same build as Chrome on port 4444, then
  `flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart -d web-server --browser-name=chrome --headless --chrome-binary=<chrome> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev`.

CI runs the same: [`01_cicd.md`](../../../docs/en/operations/01_cicd.md).

## Coverage

`flutter test --coverage` in each package, then
`dart tools/coverage_report/report.dart [--min <pct>] [--min-package <pct>]`. Advisory in CI; exit `1` on a missed
threshold or no `lcov.info`.

## Tests for the tools

`cd tools && dart test` runs every gate tool against throwaway workspaces (CI Gate 1). When you change a gate tool
(`arch_check`, `composer`, `module_generator`, `remove_sample`, `docs_check`, `dependency_sync`, the barrel
generator) add the case that would have caught the bug (RULE-64).

## AI code review

```bash
dart tools/code_review/code_review.dart --changed                    # uncommitted changes
dart tools/code_review/code_review.dart --staged                     # what is staged
dart tools/code_review/code_review.dart --file <path> --file <path>  # specific files
dart tools/code_review/code_review.dart --folder modules/home/lib/src/feature
dart tools/code_review/code_review.dart --all --focus architecture   # slow
```

Needs a Gemini key: `GEMINI_API_KEY`, `--api-key`, or the gitignored `tools/code_review/.gemini_api_key`. Without a
terminal and without a key it exits `1`. Never write a key into `code_review_config.json`. It is advisory, never a
merge gate. Its checklist is `tools/code_review/review_prompt.md`, built from the rule registry; when you relay
findings, cite the `RULE-NN` it names ([`01_rules.md`](../../../docs/en/reference/01_rules.md)).

## Verify

```bash
dart tools/arch_check/check.dart                         # Gate 1
cd tools && dart test                                    # Gate 1, after any change to a tool
dart tools/dependency_sync.dart --check                  # Gate 4
dart tools/docs_check/check.dart                         # Gate 5
dart tools/unused_checker/check_unused_packages.dart     # blocking audit
```
