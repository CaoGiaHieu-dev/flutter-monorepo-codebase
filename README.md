🌍 *Choose Language:* [English](README.md) | [Tiếng Việt](README.vi.md)

# 🏛️ Flutter Monorepo Template
## 🌟 Clean Architecture, Provider and BLoC on Pub Workspaces — CaoGiaHieu-dev

A Flutter **Pub Workspaces monorepo template**: Clean Architecture, SOLID and MVVM, with **Provider** and **BLoC** both supported, GetIt / injectable for DI and go_router for routing. It has **12 workspace packages**: five `platform/` packages, seven sample modules (one package each) and two apps. Layering is enforced by CI, not by review alone.

**Six platforms.** Android, iOS, the web, macOS, Windows and Linux. `apps/mobile` runs on Android and iOS (committed runners, native flavors) and on the web and Linux; `apps/admin` runs on the web, macOS, Windows and Linux. Every platform an app declares must be reproducible and must boot (RULE-83); see [`apps/mobile/README.md`](apps/mobile/README.md).

> **Template disclaimer:** the modules shipped here (auth, cache, home, settings, onboarding, splash, dashboard) are **sample reference code**. Copy their patterns or delete them (`remove_sample`); they are not product logic. Agents start from [`CLAUDE.md`](CLAUDE.md) (Claude Code) or [`.agents/AGENTS.md`](.agents/AGENTS.md) (other tools).

---

## 🗺️ 1. Architecture

```mermaid
graph TD
    App["Apps<br/>apps/mobile, apps/admin<br/>(composition roots)"]
    Mod["Modules<br/>modules/&lt;id&gt; — one package each<br/>src/feature → src/domain ← src/data"]
    Plat["Platform<br/>platform/ui · shell · notifications · infra · core"]

    App --> Mod
    App --> Plat
    Mod --> Plat
```

- **Direction:** `Feature → Domain ← Data` inside a module; a module reaches another only through that module's public `lib/<id>.dart`, and only from its feature (RULE-04). `platform/*` never points at `modules/` (RULE-01).
- **Platform groups** (RULE-02): `core` reaches nothing; `infra` → `core`; `notifications` → `core`, `infra`; `ui` → `core`, `infra`; `shell` → all four.
- **Domain is pure Dart** (RULE-03): `platform_core` exposes it through `package:platform_core/domain.dart` (`Result`, `AppFailure`, `BaseEntity`, `UseCase`), and a module's `lib/src/domain/` imports nothing else from the workspace.
- **Apps** compose modules. Only `apps/<id>/lib/di/injection.dart` imports one (RULE-05), so any module can be deleted and the app still boots (RULE-12).

---

## 📂 2. Folder Structure

```text
/ (workspace root)
├── apps/
│   ├── mobile/                    # Android, iOS (committed runners) + web, Linux (generated)
│   │   ├── lib/main.dart          # runShellApp(profile:, hooks:, configureDependencies:)
│   │   ├── lib/app/               # app_profile.dart (const AppProfile), app_hooks.dart (const ShellHooks)
│   │   ├── lib/di/injection.dart  # The packages this app composes, in DI order — hand-written
│   │   ├── lib/firebase/          # This app's FirebaseOptions (options files git-ignored)
│   │   ├── test/                  # di_smoke_test.dart and the boot-validation tests
│   │   ├── integration_test/      # boot_test.dart — runs main() until the first screen is drawn
│   │   ├── test_driver/           # The driver of the web boot (`flutter drive`)
│   │   └── android/  ios/  fastlane/  env.dev  env.stg
│   └── admin/                     # Web, macOS, Windows, Linux — all generated runners
├── modules/                       # ONE package per module, named after its id
│   └── <id>/
│       ├── lib/<id>.dart          # Public API (hand-written; exports src/api/** only)
│       ├── lib/di/module.dart     # @InjectableInit.microPackage()
│       ├── lib/src/api/           # Contracts for other modules: navigators, action handlers
│       ├── lib/src/domain/        # Pure Dart: entities, repository interfaces, use cases
│       ├── lib/src/data/          # Models, data_sources/{remote,local}, repository implementations
│       ├── lib/src/feature/       # Pages, provider/ or bloc/, routing/, localization/
│       ├── assets/language/       # en.arb, vi.arb
│       └── test/{domain,data,feature}/
├── platform/                      # Infrastructure — five packages
│   ├── core/                      # platform_core: Result, AppFailure, UseCase, getIt helpers, ErrorHandler, contracts, AppConfig, BaseRepository
│   ├── infra/                     # platform_infra: Dio + Retrofit, StorageManager, Drift database mechanism
│   ├── notifications/             # platform_notifications: Firebase messaging, local notifications
│   ├── ui/                        # platform_ui: responsive scaling, design system + global l10n, UI kit, BaseProvider, BaseBloc
│   └── shell/                     # platform_shell: boot, router, material wrapper, storage adapters
├── tools/                         # Command-line tools — see tools/README.md
├── docs/                          # en/ and vi/ twins (start at docs/en/README.md), history/
├── .claude/skills/  .agents/      # Task recipes and the entry point for AI agents
├── .github/                       # CI workflows, CODEOWNERS, issue forms, PR template
├── assets/branding/               # Launcher-icon source images (read by theme_generator)
├── fastlane/                      # Root Fastfile: runs apps/mobile/fastlane from the root
├── pubspec.yaml                   # The one workspace node: workspace: [...]
├── pubspec_dependencies.yaml      # The version catalog — the only place versions live (RULE-74)
├── analysis_options.yaml          # The one lint set (RULE-71)
└── CLAUDE.md  CONTRIBUTING.md  SECURITY.md  LICENSE  README.md  README.vi.md
```

A module's constants live in its own `utils/` folder; design tokens stay in `platform/ui/lib/src/design_system/styles/`.

---

## 🛠️ 3. Tools

Run from the repository root. Every tool, its arguments and exit codes: [`tools/README.md`](tools/README.md).

```bash
dart tools/workspace_setup/configure.dart                 # a fresh clone: pub get, gen-l10n, build_runner, barrels, runners
dart tools/module_generator/generate.dart profile --sm bloc --route tab   # a new module, wired into every app
dart tools/sample_cleanup/remove_sample.dart --list       # remove a sample module: add <module>... --apply
dart tools/composer/composer.dart new kiosk --platforms android,web   # a whole new app
dart tools/composer/composer.dart runners --app admin     # generate the git-ignored web/desktop runners
dart tools/arch_check/check.dart                          # the layering rules R1–R22
dart tools/docs_check/check.dart                          # doc paths, en↔vi parity, RULE-IDs
dart tools/dependency_sync.dart --check                   # versions match the catalog
```

---

## 🏛️ 4. The Rules

Every rule is stated once, with its reason and its enforcement, in the [rule registry](docs/en/reference/01_rules.md#rule-registry). This is the map, not the law.

1. **Domain** (`lib/src/domain/` of a module) — entities, use cases, repository interfaces, `Result<T>`, `AppFailure`. Pure Dart (RULE-03).
2. **Data** (`lib/src/data/`) — implements the domain's repositories over `platform_infra` (network, storage, database). Data sources return models, mapped with `.toEntity()`; a repository returns `Result.failure`, never throws to the UI (RULE-41, RULE-42).
3. **Feature** (`lib/src/feature/`) — UI and state (Provider or BLoC). It talks to the domain through use cases only, and never imports another module's internals (RULE-04).
4. **Platform** (`platform/*`) — mechanism only; never depends on a module (RULE-01).

**Cross-module calls** go through the owner's public API. A navigator or action handler is an interface in the owner's `lib/src/api/`, exported by its `lib/<id>.dart`, implemented in the owner's feature, and resolved by the caller with `getItOrNull` (RULE-12, RULE-22, RULE-25):

```text
[onboarding feature]  ──►  HomeNavigator            (modules/home/lib/src/api/navigators/home_navigator.dart)
                                ▲
                                └── HomeNavigatorImpl   (modules/home/lib/src/feature/routing/)
```

---

## 💉 5. Dependency Injection

Every package an app composes declares its own DI with `injectable` (RULE-15):

```dart
// modules/<id>/lib/di/module.dart
@InjectableInit.microPackage()
void initMicroPackage() {}
```

An app lists the packages in `apps/<id>/lib/di/injection.dart` — a plain, hand-written file (RULE-16):

```dart
const _modulesBefore = [
  ExternalModule(PlatformCorePackageModule),
  ExternalModule(PlatformInfraPackageModule),
];

const _modulesAfter = [
  ExternalModule(PlatformNotificationsPackageModule), // mobile only
  ExternalModule(PlatformShellPackageModule),
  ExternalModule(PlatformUiPackageModule),
  ExternalModule(AuthPackageModule),
  ExternalModule(HomePackageModule),
  // … one line per module
];
```

Order: `_modulesBefore`, then the app's own `lib/` registrations, then `_modulesAfter`. To add a module: add the path dependency to the app's `pubspec.yaml`, import its `di/module.module.dart`, add one `ExternalModule` line. The module generator does all three. Boot sequence: [`06_app_shell.md`](docs/en/architecture/06_app_shell.md).

> [!CAUTION]
> **RULE-13** — an eager `@Singleton` must not depend on a type registered later; it throws *"not registered"* at boot and `flutter analyze` cannot see it. Each app's `test/di_smoke_test.dart` boots the real graph for every declared platform (except the web) and flavor, and names the failing type.
>
> **RULE-14** — GetIt does not resolve supertypes: bind a second interface through an `@module` (see `modules/auth/lib/src/feature/di/auth_di_module.dart`).

---

## 🚦 6. Routing

`go_router` with `go_router_builder`. Each module owns its routes and contributes them through DI; routes extend `GoRouteDataCustom`. `platform/shell/lib/src/shell/navigation/app_router.dart` hardcodes none; it collects:

- `getAllOrEmpty<IFeatureRouteModule>()` — top-level stack routes
- `getAllOrEmpty<INavDestinationModule>()`, sorted by `order` — the bottom-nav branches
- `getItOrNull<IDashboardRouteModule>()` — dashboard chrome (optional)
- `getItOrNull<IAppEntryLocation>()` — the first-launch location (optional)
- `getItOrNull<ISessionRefreshListenable>()` — redirect refresh
- `getItOrNull<ShellHooks>()` — the app's `redirect` guard and navigator observers

The shell holds no feature type, which is what makes every module removable. Guide: [`04_routing.md`](docs/en/guides/04_routing.md).

**Removing a module:** `dart tools/sample_cleanup/remove_sample.dart <module> --apply`, then `flutter pub get` and `dart run build_runner build --workspace`. By hand: delete `modules/<id>/`, its line in the root `workspace:`, and its dependency, import and `ExternalModule` line in each app.

---

## 🚀 7. CI/CD

Every pull request runs `.github/workflows/pr_quality_check.yml`: `arch_check`, the tools' tests, setup and codegen, the barrel-drift check, `flutter analyze`, per-package tests, the catalog check, `docs_check` and the unused-dependency audit; then a debug APK build, the web and Linux boot of every app that declares them, and two generator smoke tests. `platforms_full.yml` boots macOS, Windows, iOS and Android on `main`, in the merge queue, weekly and on the `ci:platforms` label. The commands, in order: [`CONTRIBUTING.md`](CONTRIBUTING.md) § 3. Full description: [`01_cicd.md`](docs/en/operations/01_cicd.md).

Release builds go through Fastlane from the root:

```bash
bundle install                                                                  # once
cp apps/mobile/fastlane/Config.example.yaml apps/mobile/fastlane/Config.yaml    # once — the lanes stop without it
bundle exec fastlane android build flavor:dev build_type:apk distribute_store:false distribute_firebase:false skip_setup:true change_log:test build_number:1 flutter_version:stable version:1.0.0
```

`Config.yaml` is git-ignored; fill it in before you distribute: [`02_fastlane_release.md`](docs/en/operations/02_fastlane_release.md). The APK lands in `apps/mobile/build/app/outputs/flutter-apk/`.

---

## 🚀 8. Local Development

**Requirements:** Flutter >= 3.50.3, Dart >= 3.14.3, JDK 17+, Ruby >= 3.2 (Fastlane only), Node.js + a Firebase project (real Firebase config only). FVM is optional.

```bash
dart tools/workspace_setup/configure.dart --stub-firebase   # setup; the stubs are compile-only Firebase files
cd apps/mobile                                              # the workspace root has no android/ or ios/
flutter run --flavor dev --dart-define-from-file=env.dev
```

- **Firebase is required to compile.** `apps/mobile/lib/firebase/firebase_module.dart` imports three git-ignored `firebase_options_*.dart` files. Either `--stub-firebase` (above, no push) or `dart tools/firebase/firebase_config.dart --app mobile` for a real project. See [`01_setup.md`](docs/en/getting-started/01_setup.md) § 3.
- **The sample sign-in cannot sign in.** `env.dev` leaves `BASE_URL` empty and the repository ships no backend, so submitting the form shows "A network error occurred". Set `BASE_URL` to a server that answers the sample call: [`08_networking.md`](docs/en/guides/08_networking.md).
- **After changing an annotation:** `dart run build_runner build --workspace` (no `-d`, RULE-76). After adding, renaming or deleting a file in a `platform/*/lib`: `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` (RULE-75).
- **Build an APK:** `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`.

> [!WARNING]
> `flutter analyze` excludes generated files, so a clean analyze does **not** prove the app compiles. Finish a DI or dependency change with a debug APK (RULE-77).

Lock files are generated and never committed; versions live only in `pubspec_dependencies.yaml` and `.fvmrc` (RULE-74). To rename the template (`com.example.codebase`, the Apple team ID, `@your-org` handles), see [`01_setup.md`](docs/en/getting-started/01_setup.md) § 8.

---

## 📚 Documentation

**Start here → [`docs/en/README.md`](docs/en/README.md)** *(Vietnamese: [`docs/vi/README.md`](docs/vi/README.md))*

| Section | Answers |
|:--|:--|
| [Getting started](docs/en/getting-started/01_setup.md) | Install, run the app, tour the packages, daily commands, a first feature |
| [Architecture](docs/en/architecture/01_overview.md) | Overview, platform packages, domain, data, features, the app shell |
| [Guides](docs/en/guides/01_new_feature.md) | New module, state management, routing, DI, storage, database, networking, l10n, design system, app composition |
| [Rules](docs/en/reference/01_rules.md) | The registry: every rule once as `RULE-NN`, with why and what enforces it |
| [Tooling](docs/en/reference/03_tooling.md) | Every script in `tools/`, its arguments and exit codes |
| [Operations](docs/en/operations/01_cicd.md) | CI workflows, Fastlane, signing, secrets |

AI agents start from [`CLAUDE.md`](CLAUDE.md) or [`.agents/AGENTS.md`](.agents/AGENTS.md); task recipes are in [`.claude/skills/`](.claude/skills/). How the repository got to its current shape (English only): [`docs/history/`](docs/history/restructure-log.md).

---

## 🤝 Contributing, Security & License

| File | What it covers |
|:--|:--|
| [CONTRIBUTING.md](CONTRIBUTING.md) | Setup, branch and commit conventions, the checks before a PR |
| [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) | Contributor Covenant 2.1 |
| [SECURITY.md](SECURITY.md) | Supported versions and private vulnerability reporting |
| [LICENSE](LICENSE) | BSD 3-Clause License |

---
*© CaoGiaHieu-dev. Released under the [BSD 3-Clause License](LICENSE).*
