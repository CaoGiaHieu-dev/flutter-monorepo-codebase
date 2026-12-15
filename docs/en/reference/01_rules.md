# Architecture Rules

**This file answers:** what is allowed, what is forbidden, why, and what enforces it.

Step-by-step instructions are in [`../guides/`](../guides/); the layering itself is explained in [`../architecture/01_overview.md`](../architecture/01_overview.md).

> [!IMPORTANT]
> **Every rule of the repository is stated here, once, with a stable `RULE-NN` id.** Other pages (`CLAUDE.md`, `.agents/AGENTS.md`, the guides, the skills in `.claude/skills/`, the review checklist, `tools/code_review/review_prompt.md`) cite the id and link here. If another page disagrees with this one, fix the other page.

---

## Rule registry

### How to read the registry

- **ID** — `RULE-NN`, never renumbered or reused. A retired rule keeps its row. Families: 01–09 layering · 10–19 DI · 20–29 routing · 30–39 UI, l10n, a11y · 40–49 data, storage, network · 50–59 state · 60–69 testing, logging, errors · 70–79 tooling and docs · 80–89 apps.
- **Enforced by** — what stops a violation from merging:

  | Value | Meaning |
  |---|---|
  | `arch_check Rn` | `dart tools/arch_check/check.dart` rule *n* — CI Gate 1 |
  | `analyzer` | `flutter analyze`, 0 issues including infos — CI Gate 2 |
  | `test (<file>)` | a test that fails on a violation — CI Gate 3 |
  | `CI gate N` | a step of `.github/workflows/pr_quality_check.yml`: 1 arch_check + `tools/test` · 2 analyze · 3 per-package tests · 4 catalog sync · 5 docs_check |
  | `CI barrel gate` | the step "Barrels match the generator" — the platform barrels equal what the generator writes |
  | `CI unused-deps step` | `dart tools/unused_checker/check_unused_packages.dart`, the last step of the `quality` job |
  | `CI build` / `CI platforms` | the debug APK job / the boot test on web and Linux per PR (`platforms_full.yml` for the rest) |
  | `boot` | `AppProfile.validate` (problems P01–P05) stops the app at start, and the smoke test asks the same through `checkDeclaredStarts` |
  | `docs_check` | Gate 5 — documented paths exist, en ↔ vi parity, RULE-ID citations |
  | `review` | nothing mechanical — a reviewer holds it with [`04_review_checklist.md`](04_review_checklist.md) |

- **Verify** — a command to run from the repository root, or `review`.
- **Details** — the section below that explains the rule.

### 01–09 · Layering and dependencies

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-01 | No `platform/*` package imports (in `lib/` or `test/`) or declares (`dependencies:`, `dev_dependencies:`) a package under `modules/` | The platform is the inner ring; an edge outward makes modules unremovable | arch_check R1 | `dart tools/arch_check/check.dart` | [§1](#1-dependency-direction) |
| RULE-02 | The platform is five packages, one per group folder — `platform_core` (`platform/core`), `platform_infra`, `platform_notifications`, `platform_ui`, `platform_shell` — and their `dependencies:` follow the group direction of §1 | Each group stays replaceable on its own | arch_check R11 | `dart tools/arch_check/check.dart` | [§1](#1-dependency-direction) |
| RULE-03 | Domain is pure Dart: a module's `lib/src/domain/**` (and `platform_core`'s `lib/domain.dart`) imports only its own domain files, `package:platform_core/domain.dart`, `dart:` libraries the VM has, and hosted packages that are neither Flutter-bound nor transport / persistence (`dio`, `retrofit`, `drift`, `http`); domain tests use `package:test` | Domain outlives framework choices | arch_check R2 (imports under `lib/`), review (tests) | `dart tools/arch_check/check.dart` | [§2](#2-modules-and-removability) |
| RULE-04 | Inside a module the direction is `Feature → Domain ← Data`: `src/feature/` never imports `src/data/`, `src/data/` never imports `src/feature/`, `src/api/` imports none of `src/{domain,data,feature}`. Another module is reached only through its public `lib/<id>.dart`, and only from `src/feature/` | Modules stay ownable and removable | arch_check R3, arch_check R2 (the domain side) | `dart tools/arch_check/check.dart` | [§2](#2-modules-and-removability) |
| RULE-05 | Every module is removable: in `apps/*` only `lib/di/injection.dart` imports a module; no platform package imports one | A type import fails at compile time, before `getItOrNull` can help | arch_check R10, arch_check R1 | `dart tools/arch_check/check.dart` | [§2](#2-modules-and-removability) |
| RULE-06 | Every `package:` import under `lib/` is declared in that package's `dependencies:` (never only `dev_dependencies`); a declared dependency nothing imports is removed | One shared `package_config.json` hides an undeclared import until extraction | arch_check R5 (undeclared), CI unused-deps step (unused) | `dart tools/arch_check/check.dart` · `dart tools/unused_checker/check_unused_packages.dart` | [§1](#1-dependency-direction) |
| RULE-07 | **Retired.** The pure-Dart kernel package merged into `platform_core`; its pure-Dart entry, `lib/domain.dart`, is held by RULE-03 | — | — (was arch_check R9, retired) | — | [§1](#1-dependency-direction) |
| RULE-08 | `platform_core`'s contracts (`platform/core/lib/src/contracts/`) are product-neutral: no module type, a contract carries its own value type (`SessionPrincipal`), returns plain `Widget`s and prefers a Dart 3 `sealed class` over Freezed | A module type in the hub makes every consumer depend on that module | arch_check R1 (the platform cannot import a module), review | `dart tools/arch_check/check.dart` | [§10](#10-cross-module-communication) |
| RULE-09 | A package's public constants live in a `utils/` folder (routes `*_path.dart`, keys `*_storage_keys.dart`, endpoints `*_api_constants.dart`, or both in one `<owner>_constants.dart`) as `UPPER_SNAKE_CASE`; design tokens stay in `styles/`; no shared cross-module constants file | A constant has exactly one owner | arch_check R4 (a public `static const` outside `utils/` / `styles/`), review | `dart tools/arch_check/check.dart` | [§3](#3-constants-and-storage) |

### 10–19 · Dependency injection

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-10 | Screen controllers (Provider, Bloc, Cubit) are `@injectable` factories; only app-wide controllers — `ThemeProvider`, `LanguageProvider`, `DeeplinkProvider`, `AuthProvider` — are `@lazySingleton` | GetIt never frees a singleton — the next visit reuses stale state | review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-11 | Constructor injection only — no `getIt<T>()` inside a ViewModel, Bloc, Repository, UseCase or widget; the lookup sites are a route module's `build` (RULE-21) and the shell's composition code; a widget may resolve an optional contract (RULE-12) with `getItOrNull` / `getAllOrEmpty` | Dependencies stay visible and replaceable by a fake | review | review | [guides/05_di](../guides/05_di.md) |
| RULE-12 | A contract implemented only under `modules/` (a `platform_core` contract or a type in a module's `lib/src/api/`) is resolved outside its module with `getItOrNull` / `getAllOrEmpty` + a fallback — never `getIt` / `getAll`, never a required constructor parameter of an injectable class outside the module | `getIt` throws when nothing is registered; removing the module crashes the app | arch_check R8 | `dart tools/arch_check/check.dart` | [§2](#2-modules-and-removability) |
| RULE-13 | An eager `@Singleton` never depends on a type a later DI module registers — use `@LazySingleton`. The order is the one in `apps/<id>/lib/di/injection.dart` | GetIt throws `"<Type> is not registered"` at boot; `flutter analyze` cannot see it | test (`apps/*/test/di_smoke_test.dart`), CI gate 3 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§4](#4-di-registration-order) |
| RULE-14 | A second interface on one implementation is bound through a `@module` (`ISessionState` and `ISessionRefreshListenable` ← `AuthProvider`, in `modules/auth/lib/src/feature/di/auth_di_module.dart`) | GetIt resolves the exact type, never a supertype — the lookup silently returns `null` | review | review | [§10](#10-cross-module-communication) |
| RULE-15 | Every package an app composes declares `@InjectableInit.microPackage()` at `lib/di/module.dart`, even when it registers nothing (sole argument allowed: `platform_notifications`' `ignoreUnregisteredTypesInPackages: ['firebase_core']`) | `injection.dart` composes a package through its generated `di/module.module.dart` | analyzer (`injection.dart` imports `module.module.dart`, which only exists with the marker), CI build | `dart run build_runner build --workspace` | [§4](#4-di-registration-order) |
| RULE-16 | Composition is hand-edited and small: an app composes a package through its `pubspec.yaml` path dependency, one import of the package's `di/module.module.dart` and one `ExternalModule(...)` line in `lib/di/injection.dart`; the module generator and `remove_sample` make these edits for you. The order of `_modulesBefore` / `_modulesAfter` is load-bearing (RULE-13) | One place lists what an app is made of, in boot order | test (`apps/*/test/di_smoke_test.dart`), arch_check R10 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§4](#4-di-registration-order) |

### 20–29 · Routing, navigation and module boundaries

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-20 | Never edit `app_router.dart` to add a route: contribute `IFeatureRouteModule` / `INavDestinationModule` / `IAppEntryLocation` through DI | The router is assembled from DI, so a module stays removable | review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-21 | Controllers are created at the route (`*_route_module.dart` `build`); the `Page` never wraps itself in another `BlocProvider` / `ChangeNotifierProvider` | Double-wrapping builds two controllers; the UI reads the wrong one | review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-22 | Cross-module navigation goes through the owner's navigator in its `lib/src/api/navigators/` (exported by `lib/<id>.dart`, implemented in its `src/feature/routing/`), resolved with `getItOrNull`; never a hardcoded path or `GoRouter.of(context).go(...)` into another module; the shell uses `ISignInLocation` / `IPostSignInLocation` | A route path is its owner's private detail | arch_check R3 (the import), arch_check R8 (the lookup), review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-23 | `BuildContext` is passed from the UI caller — never read from a global such as `NavigatorKeys.*.currentContext` | A global context outlives its widget | review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-24 | One bounded UI concern per module; `dashboard` is chrome only; `INavDestinationModule` is for primary destinations only, with a unique `order` | A module bundling unrelated screens cannot be removed alone | review | review | [§7](#7-routing-and-controller-lifetime) |
| RULE-25 | A cross-module need uses one of the six models of §10; a UI action goes through an `I*ActionHandler` in the owner's `lib/src/api/actions/` (implemented in its `src/feature/handlers/`) — never for plain navigation or domain logic | Coupling stays explicit and one-directional | review | review | [§10](#10-cross-module-communication) |

### 30–39 · UI, responsive layout, localization and accessibility

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-30 | Every dimension is scaled through `BuildContext` (`context.w/h/sp/r`, `context.edgeInsets`, tokens): no raw numbers in layout, no bare `16.w`; in an async method read the value before the first `await` | Only a context read rebuilds on rotation, split screen and resize | arch_check R7 (bare form), arch_check R20 (raw number in a listed constructor), review (the rest) | `dart tools/arch_check/check.dart` | [§8](#8-responsive-ui) |
| RULE-31 | Reusable `platform_ui` widgets use their parameters as received and scale only their own constants; an already-scaled token is never re-scaled | Scaling twice — or never — is a silent layout bug | review | review | [§8](#8-responsive-ui) |
| RULE-32 | A layout is chosen by window size class (`context.windowSizeClass`, `context.adaptive`, `AdaptiveLayout`) — never by `Platform.is*`, a device model or an ad-hoc `shortestSide` | One device shows many window sizes | review, arch_check R17 (`Platform.is*` / `kIsWeb` forks, RULE-82) | `dart tools/arch_check/check.dart` | [§8](#8-responsive-ui) |
| RULE-33 | Colours, typography, spacing and radii come from the design tokens (`context.colors`, `AppTextStyles.*(context)`, `AppSpacing` / `AppRadius`); numbers change in their `raw*` constants | One place to rebrand; light/dark for free | arch_check R20 (raw numbers), review | `dart tools/arch_check/check.dart` | [guides/11_design_system](../guides/11_design_system.md) |
| RULE-34 | All user-facing text is translated: a module's ARBs in its `assets/language/`, registered through `IFeatureLocalization` — never by editing the shell's `app_material_wrapper.dart`; global strings only in `platform_ui`'s design system. `AppFailure.message` is developer text: the screen maps the failure's `code` to a translated string | Delegates collected from DI keep a module removable | arch_check R21 (every locale has `en.arb`'s keys), review (that a string is translated at all) | `dart tools/arch_check/check.dart` | [§9](#9-localization-dialogs-and-accessibility) |
| RULE-35 | ARB keys are `lowerCamelCase` | `gen-l10n` copies the key into a getter, and generated code is not analysed | arch_check R21 | `dart tools/arch_check/check.dart` | [§9](#9-localization-dialogs-and-accessibility) |
| RULE-36 | Every dialog and bottom sheet is its own widget class (`*_dialog.dart` → `…Dialog`, `*_bottom_sheet.dart` → `…BottomSheet`), never an inline tree in a `showDialog` / `showModalBottomSheet` builder | Reusable, testable, reviewable | review | review | [§9](#9-localization-dialogs-and-accessibility) |
| RULE-37 | Module-specific assets live in the module's `assets/`; `platform_ui`'s `assets/` holds only global assets (logo, icons, fonts) and global strings | A global asset dump couples every module | review | review | [§9](#9-localization-dialogs-and-accessibility) |
| RULE-38 | Text follows the OS font size: never `withNoTextScaling` or `TooltipVisibility(visible: false)` (the shell caps the scale at `DisplayProfile.textScaleMax`, 2.0 by default, never below 2.0), never a fixed-height text container; an icon-only button carries a `tooltip`, a meaningful image a `semanticLabel` | Low-vision and screen-reader users | test (`platform/shell/test/shell/accessibility_test.dart`, `modules/auth/test/feature/login_page_test.dart`, `modules/dashboard/test/feature/dashboard_text_scale_test.dart`), analyzer (the const assert on `textScaleMax`), review (other screens) | `cd platform/shell && flutter test test/shell/accessibility_test.dart` | [§9](#9-localization-dialogs-and-accessibility) |
| RULE-39 | Tap targets are at least 48 × 48 dp (`kMinInteractiveDimension`); a start/end side uses `edgeInsetsDirectional`, not physical `left` / `right` | Motor accessibility; right-to-left locales | test (`platform/ui/test/ui_kit/default_sizes_test.dart`, `accessibility_states_test.dart`, `modal_overlay_test.dart`, `platform/ui/test/design_system/palette_contrast_test.dart`), review (other widgets) | `cd platform/ui && flutter test test/ui_kit test/design_system` | [§9](#9-localization-dialogs-and-accessibility) |

### 40–49 · Domain, data, storage, database and network

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-40 | Data sources live in `data_sources/remote/` and `data_sources/local/` — never `datasources/` | One convention in every module | arch_check R14 | `dart tools/arch_check/check.dart` | [§5](#5-domain-and-data) |
| RULE-41 | A data source returns Models (the one wrapper: `BaseEntity<T>`), never Entities or a generated type (a Drift row converts at the boundary); Models implement `BaseModel<E>` with `.toEntity()` | Transport and persistence types stay in `src/data/` | review | review | [§5](#5-domain-and-data) |
| RULE-42 | `RepositoryImpl` extends `BaseRepository` and wraps work in `execute()` / `executeSync()`; the data layer never throws to UI — it returns `Result.failure(AppFailure)` | Failures cross the boundary as values | review | review | [§5](#5-domain-and-data) |
| RULE-43 | Errors are classified with `ErrorHandler.handleError(e)` — never an invented `AppFailure.fromException()`; a new exception family registers an `ErrorClassifier` | An unclassified error collapses to code 9999, "Unknown error occurred" | review | review | [§5](#5-domain-and-data) |
| RULE-44 | `platform_infra`'s storage defines no keys: each owner declares its own `StorageValue<T>`, keyed from its own `utils/` (RULE-09), never hands it to another package (publish an interface instead — in `platform_core`'s contracts when product-neutral, like `IThemeStorage`; in the owner's `lib/src/api/` when it belongs to a module), and picks `secure` for tokens/PII, `pref` for settings | A shared key object lets any package read another's data | review | review | [§3](#3-constants-and-storage) |
| RULE-45 | A storage owner is a singleton (`@singleton` / `@lazySingleton` / `@Singleton(as:)`) with `@PostConstruct(preResolve: true)` — never `@injectable` | A factory hands out empty caches; getters return `null` silently | review | review | [§3](#3-constants-and-storage) |
| RULE-46 | A module that needs SQL declares its own Drift database (tables, DAO as `part of` it) on `platform_infra`'s database layer; there is no shared `AppDatabase` | Drift binds tables at compile time — a shared database owns every table | review | review | [guides/07_database](../guides/07_database.md) |
| RULE-47 | A migration is registered typed to its database — `@LazySingleton(as: IDatabaseMigration<YourDatabase>)` — and the database's `@preResolve` open carries `@Order(1)` | An untyped registration is never collected; the step silently never runs | review | review | [guides/07_database](../guides/07_database.md) |
| RULE-48 | SSL pinning is an explicit per-flavor decision in `AppProfile.sslPinning`: `SslPinning.pinned('<leaf>', '<backup>')` (two pins at least — leaf and backup; on Windows, macOS and Linux the leaf's key must be among them) or `SslPinning.disabled('<reason>')`; a flavor with no decision on a platform that can pin (every one but the web) stops the boot (P04). Pins apply to every host the main isolate reaches through `dart:io`. A `disabled` decision is not a pin: the template's `TEMPLATE PLACEHOLDER` for staging and prod must be replaced before release | Unpinned traffic must be a decision, not an accident | boot (P04), analyzer (the const asserts of `PinnedSsl` / `DisabledSsl`), test (`platform/core/test/common/pin_policy_matrix_test.dart`, `platform/core/test/common/ssl_pinning_enforcement_test.dart`, each app's smoke test through `checkDeclaredStarts`) | `cd platform/core && flutter test test/common/pin_policy_matrix_test.dart` | [guides/08_networking](../guides/08_networking.md) |
| RULE-49 | Entities are Freezed with `const Class._()`; a use case is `@injectable`, does one thing and returns `Result<T>` | One immutable, uniform domain surface | review | review | [§5](#5-domain-and-data) |

### 50–59 · State management

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-50 | A BLoC screen uses `BaseBloc` + Freezed events (`BaseCubit` only when events are unnecessary); a Provider screen extends `BaseProvider<T>` and uses `executeOperation` | One pattern per state library | review | review | [§6](#6-bloc-and-state) |
| RULE-51 | Freezed event subclasses are private (`= _HomeProfileStarted`), and the Bloc uses `part` / `part of` for its `<name>_event.dart`, `<name>_state.dart` and `<name>_bloc.freezed.dart` | Events are the Bloc's private API | review | review | [§6](#6-bloc-and-state) |
| RULE-52 | Every `on<Event>` handler is `async` and takes `(event, emit)` — never a sync closure calling unawaited async work | Otherwise: "emit was called after an event handler completed normally" | arch_check R18, review (a handler declared in another file) | `dart tools/arch_check/check.dart` | [§6](#6-bloc-and-state) |
| RULE-53 | A `BlocViewState<T>` state that settles a use case's `Result` does so through `emitResult` (`BlocResultMixin` / `CubitResultMixin`); a state mapped from a stream is emitted by hand; generic code writes the type argument (`BlocViewState<T>.loading()`, never `const BlocViewState.loading()`) | A `const` state inside a `<T>` helper is `BlocViewState<Never>` and never compares equal | review | review | [§6](#6-bloc-and-state) |
| RULE-54 | Cross-module state is shared through a neutral `Stream` / `ValueListenable` interface, never a Bloc or Provider instance; the owner registers the concrete `@singleton` and binds the interface (RULE-14) | Modules on different state libraries stay decoupled | review | review | [§10](#10-cross-module-communication) |

### 60–69 · Testing, logging and error reporting

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-60 | Tests live in the package's own `test/` (a module's in `test/{domain,data,feature}/`); Flutter code uses `flutter_test`, pure-Dart code (domain, `tools`) `package:test` | CI Gate 3 discovers every `test/` directory by itself | CI gate 3 (discovery; fails if it finds none), review | `cd <package> && flutter test` | [§11](#11-testing-logging-and-errors) |
| RULE-61 | Fakes are hand-written — no mockito, no mocktail | No test codegen; a fake documents its contract | review | `grep -rnE "mockito\|mocktail" --include=pubspec.yaml .` (empty) | [§11](#11-testing-logging-and-errors) |
| RULE-62 | A widget test that scales wraps the widget under test in `ResponsiveInit` | `ResponsiveScope.of` asserts instead of silently using unscaled values | test (the assert fails the test) | `cd <package> && flutter test` | [§11](#11-testing-logging-and-errors) |
| RULE-63 | Each app keeps `test/di_smoke_test.dart`: it boots the real DI graph for every platform the profile declares but the web (the boot test proves the web, RULE-83) × every flavor, builds every lazy singleton and `@injectable` factory, and asks `checkDeclaredStarts` whether every platform and flavor can start; a plugin touched during DI gets its test double there | It catches DI ordering and missing registrations before a device does | test (`apps/*/test/di_smoke_test.dart`), CI gate 3 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§11](#11-testing-logging-and-errors) |
| RULE-64 | A change to a gate tool (`arch_check`, `docs_check`, `dependency_sync`, `composer`, the generators, …) adds the case that would have caught the bug to `tools/test/` | An untested gate rots silently | review (CI gate 1 runs `tools/test`; nothing checks a case was added) | `cd tools && dart test` | [§11](#11-testing-logging-and-errors) |
| RULE-65 | Runtime diagnostics go through `DynamicLogger.log`, never `print` or `debugPrint`; CLI tools write with `stdout.writeln` / `stderr.writeln` | `print` reaches release logs and cannot be filtered | analyzer (`avoid_print`), arch_check R19 | `flutter analyze` · `dart tools/arch_check/check.dart` | [§11](#11-testing-logging-and-errors) |
| RULE-66 | Secrets are never committed (prod env files, release keystores and API keys stay gitignored; the one tracked keystore is the public dev key `apps/mobile/android/keystore-dev.jks`) and never logged (`Authorization` / `Cookie` headers and credential fields are redacted; network logging is `kDebugMode`-gated) | Git history and device logs leak | `.gitignore`, test (`platform/infra/test/network/logging_interceptor_test.dart`), review | review | [§11](#11-testing-logging-and-errors) |
| RULE-67 | Crash and error reporting plugs in by registering an `IErrorReporter` (and optionally `IAnalytics`) in the app — never by setting `FlutterError.onError` / `PlatformDispatcher.instance.onError` yourself (`runShellApp` owns and chains them) | Overwriting one handler drops the others | review | review | [§11](#11-testing-logging-and-errors) |

### 70–79 · Tooling, repository hygiene and documentation

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-70 | `flutter analyze` reports 0 issues — infos included — under `strict-casts`, `strict-inference`, `strict-raw-types` and the extra lints | Strict typing catches what review misses | analyzer, CI gate 2 | `flutter analyze` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-71 | No `// ignore:` / `// ignore_for_file:` in hand-written Dart and no package-local `analysis_options.yaml`; the root file switches a lint off only with a comment saying why; a deprecation is migrated, not silenced | A suppression hides the next real bug | arch_check R13, review (changes to the root `analysis_options.yaml`) | `dart tools/arch_check/check.dart` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-72 | No PowerShell (`.ps1`) scripts: write a cross-platform `.dart` tool; `.sh` / `.bat` only when Dart cannot do the job | Windows execution policy blocks `.ps1` | arch_check R12 | `dart tools/arch_check/check.dart` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-73 | Commands are written without an `fvm` prefix; a tool that shells out detects FVM through `tools/shared/toolchain.dart` | `.fvmrc` does not mean `fvm` is installed | review | review | [§12](#12-tooling-codegen-and-barrels) |
| RULE-74 | Dependency versions live only in `pubspec_dependencies.yaml` and reach packages through `dart tools/dependency_sync.dart` | One catalog, no per-package drift | CI gate 4 | `dart tools/dependency_sync.dart --check` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-75 | Each platform package has one generated barrel, `lib/<package>.dart` (`platform_core` also has the hand-written `lib/domain.dart`); a module's `lib/<id>.dart` is its hand-written public API, exporting `src/api/` only; no directory barrels; nobody hand-adds an `export` to a generated barrel; inside a package a file imports the concrete file, never its own barrel | The generator replaces every `export`; a module exposes only its contracts | CI barrel gate, analyzer (`prefer_relative_imports`), arch_check R3 (another module only through `lib/<id>.dart`), review | `dart tools/barrel_generator/generate.dart platform/<group>/lib` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-76 | Generated files (`*.g.dart`, `*.freezed.dart`, `*.module.dart`, `*.config.dart`, `gen/`) are never committed and never hand-edited; codegen is `dart run build_runner build --workspace`, without `-d` | The next run destroys the edit | `.gitignore`, arch_check R6, review | `dart run build_runner build --workspace` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-77 | A clean analyze is not a build: a DI, dependency or type-move change ends with a debug APK build; a type used by generated code is imported from its real home, never through a `show`-limited re-export | Analysis excludes generated code | CI build, CI platforms (RULE-83), review | `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev` | [§12](#12-tooling-codegen-and-barrels) |
| RULE-78 | Names follow [`02_naming.md`](02_naming.md): a platform package is `platform_<group>`, a module package is its id; file suffixes (`_page`, `_provider`, `_bloc`, `_usecase`, `_entity`, `i_<name>_repository`, `_repository_impl`, …); the `I` prefix marks an interface, never a concrete class | A name says what a file is | arch_check R15 (`I` prefix), review | `dart tools/arch_check/check.dart` | [02_naming](02_naming.md) |
| RULE-79 | Docs change in the same PR as the code, in `docs/en` **and** `docs/vi` with the same shape; every repo path they name exists; a rule is stated once — here — and cited elsewhere as `RULE-NN` | Drifting docs teach the wrong pattern | docs_check (CI gate 5), review | `dart tools/docs_check/check.dart` | [CONTRIBUTING § 5](../../../CONTRIBUTING.md#5-documentation-contract) |

### 80–89 · Apps

| ID | Rule | Why | Enforced by | Verify | Details |
|---|---|---|---|---|---|
| RULE-80 | Everything per-app lives in `apps/<id>/`: `lib/app/app_profile.dart` (what the app is — id, name, flavors, platforms, env, pins — and how the shell behaves: display, router, locale, theme, network), `lib/app/app_hooks.dart` (code at fixed boot points), `lib/di/injection.dart` (what it composes). A platform package never hardcodes a value one app may want different | A second app must differ without editing `platform/` | analyzer (the profile's const asserts), boot (P01–P05), test (`apps/*/test/di_smoke_test.dart`), review | `cd apps/mobile && flutter test` | [§13](#13-apps) |
| RULE-81 | **Retired.** App capabilities are gone: an optional shell contract an app does not provide is simply not registered, and the shell falls back (`getItOrNull`, RULE-12) | — | — (was composer verify and arch_check R16, both removed) | — | [§13](#13-apps) |
| RULE-82 | Platform differences are an app decision read from `PlatformFacts`; `Platform.is*`, `kIsWeb`, `defaultTargetPlatform`, `TargetPlatform.*` and a configurable import (`if (dart.library.…)`) appear only in `resolveAppPlatform()` and the sites of `kPlatformForkAllowList`, each with a reason; a native-only library (`dart:ffi`, `package:drift/native.dart`, `package:sqlite3/sqlite3.dart`, `package:path_provider/path_provider.dart`) is imported in a web-capable `lib/` only by the native target of an allow-listed configurable import | One place to get the web guard right; a native-only import breaks the web build while analyze stays clean | arch_check R17, R22 | `dart tools/arch_check/check.dart` | [§13](#13-apps) |
| RULE-83 | Every platform an app declares is reproducible and boots: its runner is committed (mobile's `android/`, `ios/`) or generated by `composer runners` because the app's `.gitignore` lists `/<platform>/` (never committed); each app keeps `integration_test/boot_test.dart`, which runs `main()` and fails unless `debugBootStage()` reaches `BootStage.shown`, and the `dev` flavor with its `env.dev` | A build is not a boot: a web build once compiled clean and showed a blank page | CI platforms (`pr_quality_check.yml` for web and Linux, `platforms_full.yml` for the rest) | `dart tools/composer/composer.dart runners --app admin && cd apps/admin && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` | [§13](#13-apps) |

### Adding or changing a rule

1. Add a row in the matching range with the next free id. A retired rule keeps its row, marked **Retired**.
2. Name what enforces it. If nothing mechanical does, write `review`.
3. Explain it in a section below or in a guide, and link it from **Details**.
4. Mirror the row in [`docs/vi/reference/01_rules.md`](../../vi/reference/01_rules.md). If the rule is often broken, add its id to the top-rules table in `CLAUDE.md`.

---

## 1. Dependency direction

Registry: RULE-01 · RULE-02 · RULE-06 · RULE-07.

Dependencies point inward: apps → modules → platform. **No platform package depends on a module** (R1), so any module can be deleted. Inside `platform/`, each folder is one package and R11 holds this direction (only `dependencies:`; dev dependencies never ship):

| Group (folder) | Package | May depend on |
|---|---|---|
| `platform/core` | `platform_core` | nothing — the leaf |
| `platform/infra` | `platform_infra` | core |
| `platform/notifications` | `platform_notifications` | core, infra |
| `platform/ui` | `platform_ui` | core, infra |
| `platform/shell` | `platform_shell` | core, infra, notifications, ui |

`platform_core` carries the domain base types (`Result`, `AppFailure`, `BaseEntity`, `UseCase`, exported for module domains by `lib/domain.dart`), the kernel (`ErrorHandler`, profile types, getIt helpers), the shell contracts and `BaseRepository`. The pure-Dart rule that RULE-07 once held for a separate kernel package is now RULE-03 on `lib/domain.dart`.

Every `package:` import under `lib/` is declared under `dependencies:` (R5); the unused-dependency audit catches the opposite.

```bash
dart tools/arch_check/check.dart                        # R1, R5, R11
dart tools/unused_checker/check_unused_packages.dart    # declared, never imported
```

---

## 2. Modules and removability

Registry: RULE-03 · RULE-04 · RULE-05 · RULE-12.

A module is one package, `modules/<id>`, named `<id>`. Its layers are folders:

| Folder | Holds | May import |
|---|---|---|
| `lib/<id>.dart` | the public API: exports `src/api/` only | — |
| `lib/src/api/` | navigators, action handlers, storage interfaces other modules use | `platform_core`, Flutter, pub packages — none of its own `src/{domain,data,feature}` |
| `lib/src/domain/` | entities, repository interfaces, use cases, params | its own domain, `package:platform_core/domain.dart` (R2) |
| `lib/src/data/` | models, `data_sources/`, repository impls | domain, platform — never `src/feature/` |
| `lib/src/feature/` | pages, `provider/` or `bloc/`, `routing/`, `localization/` | domain, api, platform, another module's `lib/<id>.dart` — never `src/data/` |

Another module is reached only through `package:<other>/<other>.dart`, and only from `src/feature/` (R3). In an app, only `lib/di/injection.dart` imports a module (R10): any other import would stop the app compiling the moment the module is removed.

What the shell or another module resolves from a module may be absent, so it is resolved optionally (R8):

| Lookup | When nothing is registered |
|---|---|
| `getAllOrEmpty<T>()` | empty list |
| `getItOrNull<T>()` | `null` |
| `getIt<T>()` / `getAll<T>()` | **throws** — not for a module's contract |

R8 derives the set from code: every type under `platform/core/lib/src/contracts/` or a module's `lib/src/api/` implemented only under `modules/`. The implementing module itself may resolve its own contracts eagerly.

**Removing a module:** `dart tools/sample_cleanup/remove_sample.dart <id> --apply` deletes `modules/<id>/`, its root `workspace:` line, and its path dependency, import and `ExternalModule` line in every app. It refuses a module another module depends on (onboarding and settings depend on auth; onboarding on home) unless you name them together. Then:

```bash
flutter pub get && dart run build_runner build --workspace
dart tools/arch_check/check.dart && flutter analyze
cd apps/mobile && flutter test
```

---

## 3. Constants and storage

Registry: RULE-09 · RULE-44 · RULE-45.

**Constants.** Public constants live in a `utils/` folder of the package that owns them (R4), in a class with a private constructor and `UPPER_SNAKE_CASE` members. Design tokens (`AppSpacing`, `AppRadius`, `AppTextStyles`, …) stay in `platform/ui/lib/src/design_system/styles/` — that is deliberate.

| Kind | Example |
|---|---|
| Route paths | `modules/home/lib/src/feature/utils/home_path.dart` |
| Storage keys | `platform/shell/lib/src/adapters/utils/theme_storage_keys.dart` |
| API endpoints (+ keys) | `modules/auth/lib/src/data/utils/auth_constants.dart` |

```dart
// modules/auth/lib/src/data/utils/auth_constants.dart
class AuthStorageKeys {
  AuthStorageKeys._();

  static const String TOKEN = 'token';
}
```

**Storage.** `platform_infra` gives the mechanism (`StorageManager`, `StorageValue<T>`) and no keys. The owner declares its own value, keyed from its `utils/`, as a singleton hydrated at start:

```dart
// modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart
@lazySingleton
class AuthLocalDataSource {
  AuthLocalDataSource(this._storageManager);

  final StorageManager _storageManager;

  late final _token = StorageValue<String>(
    _storageManager.getStorage(StorageType.secure),
    AuthStorageKeys.TOKEN,
  );

  @PostConstruct(preResolve: true)
  Future<void> initialize() => _token.readFromStorage();
```

An `@injectable` storage owner would build a new, empty cache on every injection: getters return `null`, silently. Use `StorageType.secure` for tokens and PII, `StorageType.pref` for settings. Walkthrough: [`../guides/06_storage.md`](../guides/06_storage.md).

---

## 4. DI registration order

Registry: RULE-13 · RULE-15 · RULE-16.

Each app's `lib/di/injection.dart` is a short hand-written list. Packages register in this order:

1. `_modulesBefore`: `PlatformCorePackageModule`, `PlatformInfraPackageModule`;
2. the app's own `lib/` registrations (e.g. mobile's `FirebaseOptions`);
3. `_modulesAfter`: `PlatformNotificationsPackageModule` (mobile only), `PlatformShellPackageModule`, `PlatformUiPackageModule`, then one `<Module>PackageModule` per module.

Two constraints are real: `shell` before `ui` (`ThemeProvider` injects `IThemeStorage`, which the shell registers), and `notifications` after the app (`PushNotificationService` is eager and injects the app's `FirebaseOptions`). An eager `@Singleton` that needs a type registered later must be `@LazySingleton`.

Every composed package declares `@InjectableInit.microPackage()` at `lib/di/module.dart`; build_runner writes `lib/di/module.module.dart` beside it, and `injection.dart` imports that. Adding a module by hand is three edits — path dependency in the app's `pubspec.yaml`, the import, the `ExternalModule(...)` line — which the module generator makes for you.

`flutter analyze` cannot see an ordering bug. The smoke test boots the graph:

```bash
cd apps/mobile && flutter test test/di_smoke_test.dart
grep -rn -A4 "gh.singleton" platform/*/lib/di/module.module.dart modules/*/lib/di/module.module.dart   # eager registrations
```

---

## 5. Domain and data

Registry: RULE-03 · RULE-40 · RULE-41 · RULE-42 · RULE-43 · RULE-49.

- **Domain** (`lib/src/domain/`): `entities/` (Freezed, `const Class._()`), `params/`, `repositories/` (interfaces), `usecases/` (`@injectable`, return `Result<T>`). No Flutter, no Dio, no Drift — R2 reads every import.
- **Data** (`lib/src/data/`): `data_sources/remote/` and `data_sources/local/` (R14), `models/`, `repositories_impl/`. A data source returns Models — never Entities, never a Drift row (`modules/cache/lib/src/data/models/cache_entry_model.dart` is that boundary). `RepositoryImpl` extends `BaseRepository` and wraps work in `execute()`; errors go through `ErrorHandler.handleError(e)`; the UI receives `Result.failure(AppFailure)`, never an exception.

---

## 6. BLoC and state

Registry: RULE-50 · RULE-51 · RULE-52 · RULE-53.

- Event subclasses are private: `const factory HomeProfileEvent.started() = _HomeProfileStarted;`, with `part` / `part of` (`modules/home/lib/src/feature/bloc/home_profile_bloc.dart`).
- Every handler is `async (event, emit)`. A sync closure that starts async work returns at once, and the late `emit` throws.
- Two state types: `ViewState` for Provider (`platform/ui/lib/src/provider/base/view_state_model.dart`) and `BlocViewState<T>` for BLoC (`platform/ui/lib/src/bloc/bloc_view_state.dart`). `BaseBloc` / `BaseCubit` are empty; mix in `BlocResultMixin<T>` / `CubitResultMixin<T>` and call `emitResult` to settle a `Result`.

---

## 7. Routing and controller lifetime

Registry: RULE-10 · RULE-20 · RULE-21 · RULE-22 · RULE-23 · RULE-24.

Never edit `platform/shell/lib/src/shell/navigation/app_router.dart` to add a route. A module registers a `platform_core` contract:

| Contract | Purpose |
|---|---|
| `IFeatureRouteModule` | stack routes |
| `INavDestinationModule` | a primary tab, sorted by a unique `order` |
| `IAppEntryLocation` | where the first launch starts |
| `IDashboardRouteModule` | dashboard chrome only |

Navigation into another module goes through its navigator (`modules/home/lib/src/api/navigators/home_navigator.dart`), resolved with `getItOrNull`. The shell uses `ISignInLocation` / `IPostSignInLocation`. Pass the caller's `BuildContext`; never `NavigatorKeys.*.currentContext`.

Screen controllers are `@injectable` and created in the route's `build`. The `Page` never wraps itself in a second provider — the UI would read a controller nobody drives.

---

## 8. Responsive UI

Registry: RULE-30 · RULE-31 · RULE-32.

Every dimension goes through `BuildContext`: `context.w(x)`, `context.h(x)`, `context.sp(x)`, `context.r(x)`. `context.h(16)` subscribes to `ResponsiveScope`, so it rebuilds on rotation, split screen or resize; a bare `16.h` could only read a global and goes stale. `platform_ui` ships no `num` extension, and R7 refuses one anywhere.

```dart
SizedBox(height: context.h(16))   // not SizedBox(height: 16) — R20
```

- Tokens take context too: `AppSpacing.lg(context)`, `AppTextStyles.bodyMediumStyle(context)`; their numbers live in `raw*` constants.
- In an `async` method, read from context before the first `await`.
- Reusable widgets use their parameters as received; the caller scales.
- Sizes do not grow on a tablet by default (`ScaleBounds.downOnly()`); an app opts in per window class in its profile ([design system](../guides/11_design_system.md)).
- Choose a layout by window class (`context.windowSizeClass`, `context.isExpandedOrWider`, `AdaptiveLayout`), never by device.

---

## 9. Localization, dialogs and accessibility

Registry: RULE-34 · RULE-35 · RULE-36 · RULE-37 · RULE-38 · RULE-39.

- **Strings.** A module owns `assets/language/{en,vi}.arb` and `l10n.yaml` at its root (output `lib/src/feature/gen/language`), registers an `IFeatureLocalization`, and reads `context.l10nAuth.someKey`. The shell collects delegates with `getAllOrEmpty`. Global strings live in `platform_ui` (`platform/ui/assets/language/`). Keys are `lowerCamelCase`; every locale has `en.arb`'s keys (R21).
- **Failures.** A screen shows a string chosen from `failure.code` (`context.l10n.failureMessage(code)`), never `AppFailure.message`.
- **Dialogs.** One widget class per dialog or sheet, e.g. `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart`.
- **Accessibility.** Text follows the OS font size up to `DisplayProfile.textScaleMax`; text containers grow with their text; icon-only buttons have a `tooltip`; tap targets are at least 48 dp; start/end padding uses `context.edgeInsetsDirectional`.

```bash
cd platform/shell && flutter test test/shell/accessibility_test.dart
cd platform/ui && flutter test test/ui_kit test/design_system
```

---

## 10. Cross-module communication

Registry: RULE-08 · RULE-14 · RULE-25 · RULE-54.

| # | Need | Mechanism |
|---|---|---|
| 1 | Business logic | a use case in the owning module |
| 2 | Infrastructure | a platform service (`platform_infra`, …) |
| 3 | Shared state | a neutral `Stream` / `ValueListenable` contract, dual-registered |
| 4 | UI preferences (theme, locale) | a `platform_core` storage contract, implemented by the shell |
| 5 | Another module's widget | a builder interface in the owner's `lib/src/api/` |
| 6 | Another module's UI action | an `I*ActionHandler` in the owner's `lib/src/api/actions/` |

Dual registration: the owner registers the concrete class, then binds each interface in a `@module` — GetIt resolves the exact type, never a supertype:

```dart
// modules/auth/lib/src/feature/di/auth_di_module.dart
@module
abstract class AuthDiModule {
  @lazySingleton
  ISessionState bindISessionState(AuthProvider provider) => provider;
  // …
}
```

`platform_core` contracts stay neutral (RULE-08): they declare their own value types (`SessionPrincipal`), return plain `Widget`s, and use `sealed class` rather than Freezed.

---

## 11. Testing, logging and errors

Registry: RULE-60 · RULE-61 · RULE-62 · RULE-63 · RULE-64 · RULE-65 · RULE-66 · RULE-67.

CI Gate 3 runs `flutter test` in every directory with a `pubspec.yaml` and a `test/` (`tools/` excepted — it runs at Gate 1). Fakes are hand-written. A widget that scales is wrapped in `ResponsiveInit`.

| Test | Holds |
|---|---|
| `apps/<id>/test/di_smoke_test.dart` | The real DI graph boots for every declared platform but the web × every flavor; every lazy singleton and factory builds; `checkDeclaredStarts` is empty (RULE-13, RULE-48, RULE-63) |
| `apps/<id>/integration_test/boot_test.dart` | `main()` on a device reaches `BootStage.shown` (RULE-83) |
| `platform/shell/test/shell/accessibility_test.dart` | Tooltips stay semantic labels; text scale passes through (RULE-38) |
| `tools/test/` | every gate tool, in throwaway workspaces (RULE-64) |

**Logging.** `DynamicLogger.log`, never `print` (R19). `LoggingInterceptor` is debug-only and redacts credentials. Prod env files, release keys and API keys are gitignored; `env.dev` and `env.stg` hold no secret and are tracked.

**Errors.** `runShellApp` (`platform/shell/lib/src/shell/bootstrap.dart`) installs the zone handler, `FlutterError.onError` and `PlatformDispatcher.instance.onError`, and sends each error to the app's `IErrorReporter` if one is registered. To add Crashlytics or Sentry, register `@LazySingleton(as: IErrorReporter)` in the app. A new exception family registers an `ErrorClassifier` with `ErrorHandler.registerClassifier`.

---

## 12. Tooling, codegen and barrels

Registry: RULE-70 · RULE-71 · RULE-72 · RULE-73 · RULE-74 · RULE-75 · RULE-76 · RULE-77.

- **Analyzer.** One root `analysis_options.yaml`: `strict-casts`, `strict-inference`, `strict-raw-types`, plus `unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `avoid_dynamic_calls`, `empty_catches`. 0 issues, infos included. No `// ignore:`.
- **FVM is optional.** Write commands bare; tools detect FVM through `tools/shared/toolchain.dart`.
- **Versions** only in `pubspec_dependencies.yaml`, then `dart tools/dependency_sync.dart`.
- **Codegen.** `dart run build_runner build --workspace` (no `-d`); generated files are gitignored.
- **Barrels.** Each platform package has one generated barrel, `lib/<package>.dart`. `tools/workspace_setup/configure.dart` regenerates them after codegen; CI fails when a committed barrel differs. After adding, renaming or deleting a file under a platform `lib/`, run `dart tools/barrel_generator/generate.dart platform/<group>/lib`. A module has no generated barrel: its `lib/<id>.dart` is written by hand and exports only `src/api/`.
- **Analyze is not a build.** Generated code is excluded from analysis, so a DI or type-move change ends with the debug APK build. Import a type that generated code uses from its real home, not through a `show`-limited re-export.

```bash
dart run build_runner build --workspace
flutter analyze
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

`dart tools/workspace_setup/configure.dart --stub-firebase` writes compile-only Firebase files for a checkout without a Firebase project.

---

## 13. Apps

Registry: RULE-80 · RULE-81 · RULE-82 · RULE-83.

An app says what it is in three files:

| File | Holds |
|---|---|
| `lib/app/app_profile.dart` | `const AppProfile`: id, name, flavors, platforms (a `PlatformFacts` each: splash, push, deep links, secure storage, orientation, window), env rules, SSL pinning; optional `display`, `router`, `locale`, `theme`, `network` |
| `lib/app/app_hooks.dart` | `const ShellHooks`: code at fixed boot points |
| `lib/di/injection.dart` | the packages it composes, in order |

`main.dart` passes them to `runShellApp(profile:, hooks:, configureDependencies:)`. The boot checks the profile (P01 undeclared platform, P02 undeclared flavor, P03 empty required env key, P04 no pin decision, P05 a window without its hook) and stops with the problem named. A platform package keeps the mechanism and a default; it never owns a per-app value.

There are no capability declarations any more (RULE-81, retired): an optional contract nobody registers is simply absent, and the shell falls back.

**Platform forks** (RULE-82). The one policy fork is `resolveAppPlatform()`. Any other `Platform.is*`, `kIsWeb` or `if (dart.library.…)` needs an entry with a reason in `tools/arch_check/platform_forks.dart` (R17). Native-only libraries stay behind an allow-listed configurable import, like `platform/infra/lib/src/database/database_connection_factory.dart` (R22).

**Runners** (RULE-83). A runner is either committed (mobile's `android/` and `ios/`) or generated: the app's `.gitignore` lists `/web/`, `/linux/`, … and `composer runners` writes those with `flutter create` plus a patch set. Generated runners have no native flavors; pass `--dart-define=APP_FLAVOR=<f>`.

**The boot test** (RULE-83). `debugBootStage()` reports `shown` once `RootApp` is mounted and frames reach the engine. Each app's `integration_test/boot_test.dart` waits for it. CI boots web and Linux per PR and the other platforms in `platforms_full.yml`.

```bash
dart tools/composer/composer.dart runners --app <id>
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

How-tos (a platform, a flavor, pins, a locale, a hook, a third app): [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

---

## Rule → command cheat sheet

| Check | Command |
|---|---|
| Layering, imports, hygiene (R1–R8, R10–R15, R17–R22) | `dart tools/arch_check/check.dart` |
| Unused dependencies | `dart tools/unused_checker/check_unused_packages.dart` |
| Version catalog drift | `dart tools/dependency_sync.dart --check` |
| Static analysis | `flutter analyze` |
| DI order and registrations | `cd apps/<id> && flutter test test/di_smoke_test.dart` |
| Platform barrels match the generator | `dart tools/workspace_setup/configure.dart`, then `git status` |
| Docs paths, en ↔ vi parity, RULE-IDs | `dart tools/docs_check/check.dart` |
| Generated code compiles | `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev` |
| A declared platform boots | `cd apps/<id> && flutter test integration_test/boot_test.dart -d <device> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` |

---

**Next:** [`02_naming.md`](02_naming.md) · [`03_tooling.md`](03_tooling.md) · [`04_review_checklist.md`](04_review_checklist.md)
