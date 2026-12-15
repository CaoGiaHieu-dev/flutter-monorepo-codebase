# CLAUDE.md

Agent brief for Claude Code. **Every rule lives once, in the registry** —
[`docs/en/reference/01_rules.md`](docs/en/reference/01_rules.md), ids `RULE-NN`. This file cites
ids and never restates a rule; if it disagrees with the registry, the registry wins.

## What this repo is

A Flutter **Pub Workspaces monorepo template**: Clean Architecture + SOLID + MVVM, Provider **and**
BLoC, GetIt/injectable DI, go_router. Five platform packages and one package per module, composed
by two apps (mobile, admin). An app is a typed profile (`lib/app/app_profile.dart`) plus a hand-written DI list
(`lib/di/injection.dart`). Layering is enforced by CI (`arch_check`, a DI smoke test, a boot test),
not by review alone. The modules shipped (auth, cache, home, settings, onboarding, splash, dashboard)
are **sample reference code** — copy the patterns or delete them (`remove_sample`). Docs are
bilingual: `docs/en/` and `docs/vi/`. Author: CaoGiaHieu-dev.

## Top rules — the ones that get violated

| Rule | One line | Enforced by |
|:--|:--|:--|
| RULE-30 | All sizing through `context.w/h/sp/r` — no raw doubles, no `16.w` | arch_check R7, R20, review |
| RULE-05 | Only `apps/<id>/lib/di/injection.dart` imports a module; platform imports none | arch_check R10, R1 |
| RULE-12 | Module-owned contracts: `getItOrNull` / `getAllOrEmpty` + fallback, never `getIt` / `getAll` | arch_check R8 |
| RULE-01 | `platform/*` never depends on a package under `modules/` | arch_check R1 |
| RULE-04 | In a module `src/feature` ↛ `src/data`; another module only via its `lib/<id>.dart`, from `src/feature` | arch_check R3 |
| RULE-03 | `lib/src/domain/` is pure Dart: own domain + `package:platform_core/domain.dart` only | arch_check R2 |
| RULE-13 | No eager `@Singleton` on a later-registered type — use `@LazySingleton` | test (`apps/*/test/di_smoke_test.dart`) |
| RULE-10 | Screen controllers are `@injectable` factories, never singletons | review |
| RULE-21 | Controllers are created at the route; a `Page` never double-wraps its provider | review |
| RULE-51 | Freezed BLoC events are private subclasses, via `part` / `part of` | review |
| RULE-52 | `on<Event>` handlers are `async (event, emit)` | arch_check R18 |
| RULE-34 | Every user-facing string translated via the module's ARB + `IFeatureLocalization` | arch_check R21, review |
| RULE-35 | ARB keys are `lowerCamelCase` | arch_check R21 |
| RULE-36 | Dialogs / bottom sheets are their own widget classes | review |
| RULE-80 | Everything per-app lives in `apps/<id>/` (profile, hooks, `injection.dart`) — never a constant in `platform/` | analyzer, boot, test, review |
| RULE-82 | Platform differences come from `PlatformFacts`; no new `Platform.is*` / `kIsWeb` / `if (dart.library…)` fork; no native-only import in a web-capable `lib/` | arch_check R17, R22 |
| RULE-83 | Every declared platform is reproducible and its `integration_test/boot_test.dart` reaches `BootStage.shown` | CI `platforms` |
| RULE-75 | Platform barrels are generated; a module's `lib/<id>.dart` is hand-written and exports `src/api/` only | CI barrel gate, review |
| RULE-71 | No `// ignore:` / `// ignore_for_file:` — fix the cause | arch_check R13 |
| RULE-72 | No `.ps1` scripts | arch_check R12 |
| RULE-40 | `data_sources/`, never `datasources/` | arch_check R14 |
| RULE-78 | The `I` prefix marks interfaces only | arch_check R15 |
| RULE-43 | `ErrorHandler.handleError(e)`; data returns `Result.failure`, never throws to UI (RULE-42) | review |
| RULE-77 | A clean analyze is not a build — finish DI/dependency changes with a debug APK | CI build |

All rules, grouped 01–09 layering · 10–19 DI · 20–29 routing · 30–39 UI/l10n/a11y · 40–49 data ·
50–59 state · 60–69 testing/logging · 70–79 tooling/docs · 80–89 apps:
[registry](docs/en/reference/01_rules.md#rule-registry). RULE-07 and RULE-81 are retired.

## Layout

```text
apps/<id>/                    mobile, admin
  lib/app/app_profile.dart    const AppProfile: id, name, flavors, platforms, env, sslPinning (+ display/router/locale/theme/network)
  lib/app/app_hooks.dart      const ShellHooks
  lib/di/injection.dart       hand-written: imports each package's di/module.module.dart, ExternalModule(...) in _modulesBefore / _modulesAfter
  lib/main.dart               runShellApp(profile:, hooks:, configureDependencies:)
  test/di_smoke_test.dart     boots DI for every declared platform but the web × every flavor
  integration_test/           boot_test.dart (RULE-83); test_driver/ for the web
  .gitignore                  /web/ /linux/ … = runners `composer runners` generates (never committed)
modules/<id>/                 ONE package per module, named <id>
  lib/<id>.dart               public API, hand-written: exports src/api/ only
  lib/di/module.dart          @InjectableInit.microPackage()
  lib/src/api/                navigators, action handlers other modules use
  lib/src/domain/             pure Dart: entities, repository interfaces, use cases, params
  lib/src/data/               models, data_sources/{remote,local}, repositories_impl
  lib/src/feature/            pages, provider/ or bloc/, routing/, localization/, utils/
  l10n.yaml, assets/language/ en.arb, vi.arb
  test/{domain,data,feature}/
platform/                     five packages; direction core ← infra ← notifications, ui ← shell (arch_check R11)
  core                        platform_core: domain base types (lib/domain.dart), kernel, contracts, BaseRepository
  infra                       platform_infra: network, storage, database
  notifications               platform_notifications: Firebase messaging, local notifications
  ui                          platform_ui: responsive, design system (global l10n), ui kit, Provider + BLoC bases
  shell                       platform_shell: boot, router, material wrapper, adapters
tools/                        CI gates and generators (tools/test/ = their tests)
pubspec_dependencies.yaml     the version catalog — the only place versions live (RULE-74)
```

Imports: `package:platform_core/platform_core.dart`, `package:platform_ui/platform_ui.dart`, …; a
module's domain imports `package:platform_core/domain.dart`; another module only
`package:<other>/<other>.dart`. DI order: `_modulesBefore` (core, infra) → the app's own `lib/` →
`_modulesAfter` (notifications, shell, ui, then each module). Boot and router:
[`docs/en/architecture/06_app_shell.md`](docs/en/architecture/06_app_shell.md).

## Commands

FVM is optional — write commands bare (RULE-73). Run from the repository root unless shown.

```bash
# Setup: pub get, gen-l10n, build_runner, platform barrels, generated runners
dart tools/workspace_setup/configure.dart
dart tools/workspace_setup/configure.dart --stub-firebase   # + compile-only Firebase stubs (what CI runs); --no-runners skips runners

dart run build_runner build --workspace                      # codegen — no -d flag (RULE-76)
cd apps/mobile && flutter run --flavor dev --dart-define-from-file=env.dev
cd apps/mobile && flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # generated runners: APP_FLAVOR, not --flavor

# The gates, in CI order (.github/workflows/pr_quality_check.yml)
dart tools/arch_check/check.dart           # Gate 1 — R1–R8, R10–R15, R17–R22; --help describes each
cd tools && dart test                      # Gate 1 — the gate tools' own tests
flutter analyze                            # Gate 2 — 0 issues, infos included
cd <package> && flutter test               # Gate 3 — every package with a test/ except tools/
dart tools/dependency_sync.dart --check    # Gate 4 — catalog in sync (drop --check to apply)
dart tools/docs_check/check.dart           # Gate 5 — doc paths, en↔vi parity, RULE-ID citations
dart tools/unused_checker/check_unused_packages.dart   # declared but never imported (exit 2 = findings)
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # build job
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # platforms job (RULE-83)

# Generate and remove
dart tools/module_generator/generate.dart <name> [--sm provider|bloc|none] [--route stack|tab|none] [--no-ui] [--apps a,b]
dart tools/sample_cleanup/remove_sample.dart --list
dart tools/sample_cleanup/remove_sample.dart <module>... [--apply]          # dry run without --apply
dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules x,y] [--name "<Name>"]
dart tools/composer/composer.dart runners [--app <id>] [--platform <p>] [--force]
dart tools/barrel_generator/generate.dart platform/<group>/lib              # after adding/renaming/deleting a platform lib/ file
```

CI also fails on barrel drift: after `configure.dart --stub-firebase`, `git diff` over `*.dart` must be
empty and no untracked `.dart` file may appear (RULE-75). Every other tool:
[`docs/en/reference/03_tooling.md`](docs/en/reference/03_tooling.md).

## Workflows

**New module.** `generate.dart <name> --sm <sm> --route <route>` writes `modules/<name>/`, adds it to
the root `workspace:` and to every app (pubspec path dependency + `injection.dart`; `--apps` to
narrow), and runs codegen. Then implement domain → data → feature, replacing the generated stubs.
Guides: [`01_new_feature`](docs/en/guides/01_new_feature.md), [`02_new_domain_data`](docs/en/guides/02_new_domain_data.md).

**New app.** `composer new <id> --platforms <a,b> --modules <x,y>` → `flutter pub get` →
`build_runner` → `cd apps/<id> && flutter test` → `composer runners --app <id>` → the boot test per
platform; then edit `lib/app/app_profile.dart`. Guide: [`13_app_composition`](docs/en/guides/13_app_composition.md).

**Drop a module.** `remove_sample.dart <module>` (dry run), then `--apply` → `flutter pub get` →
`build_runner` → arch_check, analyze, each app's tests. To drop it from one app only, delete its path
dependency, import and `ExternalModule` line from that app.

**Before you say "done".** The gate commands above for what you touched, the debug APK build after
any DI, dependency or type-location change (RULE-77), and the boot test of each platform a
platform-touching change touches (RULE-83). A DI change is proven by the smoke test
(`cd apps/mobile && flutter test test/di_smoke_test.dart`), not by reading generated files.

## Task → start here

| Task | Skill (`.claude/skills/`) | Guide (`docs/en/guides/`) |
|:--|:--|:--|
| New module | `create_feature_module` | `01_new_feature`, `02_new_domain_data` |
| New API call, use case, repository, model | `implement_domain_data_flow` | `02_new_domain_data`, `08_networking` |
| Screen logic with Provider / with BLoC | `implement_provider_ui` / `implement_bloc_ui` | `03_state_management` |
| New screen, route, nav tab, cross-module navigation | `implement_navigation_route` | `04_routing` |
| Register something in DI, fix "not registered" | `implement_dependency_injection` | `05_di` |
| Configure an app: platform, flavor, pins, language, palette, hook; a third app | `configure_app` | `13_app_composition` |
| Persist a key-value setting or token | `implement_package_storage` | `06_storage` |
| Tables, offline lists, migrations | `implement_package_database` | `07_database` |
| Expose a module's contract to other modules (`lib/src/api/`) | `create_api_package` | `10_cross_feature` |
| Trigger another module's UI action | `implement_action_handler` | `10_cross_feature` |
| Remove a module or the shipped samples | `remove_module` | `01_new_feature` |
| Barrels, version sync, unused code, runners, AI review | `run_repo_tooling` | `../reference/03_tooling` |
| Translated string, ARB key, new locale | `localize_feature` | `09_localization_theming` |
| Theme, palette, tokens; tablet / foldable layout | — | `09_localization_theming`, `11_design_system` |
| Docs, a rule, a vi translation | `update_docs` | `CONTRIBUTING` § 5 |
| Crash reporting, analytics | — | `../architecture/06_app_shell` |

## Contracts the shell resolves from modules

All in `platform_core` (`platform/core/lib/src/contracts/`), all optional — resolved with
`getItOrNull` / `getAllOrEmpty`, so an app composed without the contributing module still boots
(RULE-05, RULE-12). An app that does not provide one simply registers nothing.

```text
routing     IFeatureRouteModule (stack routes) · INavDestinationModule (nav tab, unique order)
            IAppEntryLocation (first launch) · IDashboardRouteModule (dashboard chrome only)
            IPostSignInLocation (where the shell sends a signed-in user)
session     ISessionState · ISessionRefreshListenable · ISessionGateway · ISignInLocation
app         IAppSplashScreen · IAppTreeWrapper · IFeatureLocalization
observe     IErrorReporter · IAnalytics                      (register one in the app — RULE-67)
```

`ISessionStatusStream` is for modules listening to the session. A module's contracts for other
modules (its navigator, action handlers) live in its own `lib/src/api/` and are exported by
`lib/<id>.dart` (RULE-04, RULE-22, RULE-25).

## Where to look

| Need | Go to |
|:--|:--|
| Is this allowed? Why? What enforces it? | [`docs/en/reference/01_rules.md`](docs/en/reference/01_rules.md) |
| How the system fits together | [`docs/en/architecture/`](docs/en/architecture/01_overview.md) |
| How to do X | [`docs/en/guides/`](docs/en/guides/) |
| Names, tools, PR checklist | [`02_naming`](docs/en/reference/02_naming.md) · [`03_tooling`](docs/en/reference/03_tooling.md) · [`04_review_checklist`](docs/en/reference/04_review_checklist.md) |
| First run, project tour, daily loop | [`docs/en/getting-started/`](docs/en/getting-started/01_setup.md) |
| A first module end to end | [`04_first_feature_tutorial`](docs/en/getting-started/04_first_feature_tutorial.md) |
| CI/CD, Fastlane, release, secrets | [`docs/en/operations/`](docs/en/operations/01_cicd.md) |
| Task recipes for agents | [`.claude/skills/`](.claude/skills/) |
| Docs contract, commits, PR process | [`CONTRIBUTING.md`](CONTRIBUTING.md) |
| Other AI tools' entry point | [`.agents/AGENTS.md`](.agents/AGENTS.md) |

## Conventions for your changes

- **Docs ship with the code**, in `docs/en/` **and** `docs/vi/` (same headings, code blocks and
  table rows — `docs_check` fails otherwise). State a rule only in the registry; elsewhere cite
  `RULE-NN`. Contract: [`CONTRIBUTING.md` § 5](CONTRIBUTING.md#5-documentation-contract).
- **Commits:** Conventional Commits — `<type>(<scope>): <summary>`, lowercase, no trailing period;
  body says why.
- **Generated files are off-limits:** `*.g.dart`, `*.freezed.dart`, `*.module.dart`,
  `*.config.dart`, `gen/`, the platform barrels, and the generated runners.
- **Versions** only in `pubspec_dependencies.yaml`, then `dart tools/dependency_sync.dart`.
- **Tools** in `tools/` print with `stdout.writeln` / `stderr.writeln` (RULE-65) and shell out
  through `tools/shared/toolchain.dart` (RULE-73).
