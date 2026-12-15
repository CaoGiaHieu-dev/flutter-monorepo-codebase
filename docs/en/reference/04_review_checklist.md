# PR Review Checklist

**This file answers:** what must hold before this PR merges?

Each box names the registry row it checks; the rule itself lives in [`01_rules.md`](01_rules.md). Skip sections the PR does not touch. Run what a gate can check instead of eyeballing it.

---

## 0. Run the gates first

The order of `.github/workflows/pr_quality_check.yml`:

```bash
dart tools/arch_check/check.dart                     # Gate 1 — R1–R8, R10–R15, R17–R22
(cd tools && dart test)                              # Gate 1 — the gate tools' own tests
dart tools/workspace_setup/configure.dart            # pub get, gen-l10n, build_runner, platform barrels, runners
git status --short -- '*.dart'                       # barrel drift — must be empty
flutter analyze                                      # Gate 2 — 0 issues
# Gate 3 — `flutter test` in every package with a test/ (apps/*: the DI smoke test)
dart tools/dependency_sync.dart --check              # Gate 4
dart tools/docs_check/check.dart                     # Gate 5
dart tools/unused_checker/check_unused_packages.dart # declared but never imported
```

- [ ] All of the above pass
- [ ] **RULE-63** — each touched app's DI smoke test passes
- [ ] **RULE-76** — no generated file was hand-edited or committed
- [ ] **RULE-75** — platform barrels were regenerated after codegen if a platform `lib/` file was added, renamed or deleted; a module's `lib/<id>.dart` exports only `src/api/`
- [ ] **RULE-77** — a DI, dependency or type-move change was followed by the debug APK build
- [ ] **RULE-83** — a platform-touching change ran the boot test of those platforms; no generated runner was committed

---

## 1. Layering

- [ ] **RULE-01 · RULE-02** — no platform package depends on a module; platform dependencies follow core ← infra ← notifications / ui ← shell
- [ ] **RULE-03** — `lib/src/domain/` imports only its own domain and `package:platform_core/domain.dart` (no Flutter, Dio, Drift)
- [ ] **RULE-04** — `src/feature/` does not import `src/data/` (nor the reverse); another module is imported only as `package:<m>/<m>.dart`, from `src/feature/`
- [ ] **RULE-05** — no app file but `lib/di/injection.dart` imports a module
- [ ] **RULE-06** — every import is declared under `dependencies:`; unused entries were removed
- [ ] **RULE-09** — public constants live in a `utils/` folder
- [ ] **RULE-78** — names follow [`02_naming.md`](02_naming.md)

---

## 2. Domain and data

- [ ] **RULE-49** — entities are Freezed with `const Class._()`; a use case is `@injectable`, does one thing, returns `Result<T>`
- [ ] **RULE-40** — data sources under `data_sources/remote/` and `data_sources/local/`
- [ ] **RULE-41** — data sources return Models, never Entities or Drift rows
- [ ] **RULE-42 · RULE-43** — `RepositoryImpl` uses `execute()`; errors go through `ErrorHandler.handleError(e)`; nothing throws to UI

---

## 3. Storage, database and network

- [ ] **RULE-44 · RULE-45** — a new key lives in the owner's `utils/`; the owner is a singleton with `@PostConstruct(preResolve: true)`; `secure` / `pref` chosen deliberately; shared only through an interface
- [ ] **RULE-46 · RULE-47** — tables live in the owning module's own database; a schema change bumped `schemaVersion` and registered a typed `IDatabaseMigration<YourDatabase>`
- [ ] **RULE-48** — each flavor still has a pinning decision in `AppProfile.sslPinning`

---

## 4. Dependency injection and composition

- [ ] **RULE-10** — screen controllers are `@injectable`; singletons are genuinely app-wide
- [ ] **RULE-11** — dependencies arrive through the constructor
- [ ] **RULE-12** — a module's contract is resolved outside it with `getItOrNull` / `getAllOrEmpty` + a fallback
- [ ] **RULE-13** — no eager `@Singleton` depends on a later module; a plugin touched during DI has its test double in the smoke test
- [ ] **RULE-14** — a second interface is bound through a `@module`
- [ ] **RULE-15 · RULE-16** — a new package has `lib/di/module.dart`, and each app that composes it has the path dependency, the import and the `ExternalModule` line in the right place

```bash
cd apps/mobile && flutter test test/di_smoke_test.dart
cd apps/admin && flutter test test/di_smoke_test.dart
```

---

## 5. Routing and cross-module work

- [ ] **RULE-20** — `app_router.dart` was not edited; the module contributes `IFeatureRouteModule` / `INavDestinationModule` / `IAppEntryLocation`
- [ ] **RULE-21** — controllers are created at the route; the `Page` does not wrap itself again
- [ ] **RULE-22 · RULE-25** — navigation and UI actions into another module go through its `lib/src/api/` contracts
- [ ] **RULE-23** — `BuildContext` comes from the caller, not `NavigatorKeys`
- [ ] **RULE-24** — one UI concern per module; a nav tab has a unique `order`
- [ ] **RULE-08 · RULE-54** — a new `platform_core` contract is product-neutral; shared state is a neutral `Stream` / `ValueListenable`

---

## 6. UI and state

- [ ] **RULE-50 · RULE-51 · RULE-52 · RULE-53** — `BaseProvider` / `BaseBloc`; private `part` events; `async (event, emit)` handlers; `emitResult` for a `Result`
- [ ] **RULE-30 · RULE-31** — all sizing through `BuildContext`; nothing scaled twice
- [ ] **RULE-32 · RULE-33** — layout by window class; colours, type and spacing from tokens
- [ ] **RULE-34 · RULE-35** — no hardcoded user-facing string; ARB keys `lowerCamelCase`, every locale complete
- [ ] **RULE-36 · RULE-37** — dialogs and sheets are their own classes; module assets in the module's `assets/`
- [ ] **RULE-38 · RULE-39** — no text-scale override; icon buttons have a `tooltip`; tap targets ≥ 48 dp; start/end padding is directional

---

## 7. Apps and platforms

- [ ] **RULE-80** — a per-app value lives in `apps/<id>/` (profile, hooks, `injection.dart`), not as a constant in `platform/`
- [ ] **RULE-82** — no new platform fork outside the R17 allow-list; no native-only import in a web-capable `lib/`

---

## 8. Hygiene, tests and docs

- [ ] **RULE-70 · RULE-71** — analyze clean, no suppression added
- [ ] **RULE-72 · RULE-73 · RULE-74** — no `.ps1`; no hardcoded `fvm`; versions changed in the catalog and synced
- [ ] **RULE-65 · RULE-66 · RULE-67** — no `print`; nothing secret committed or logged; error reporting through `IErrorReporter`
- [ ] **RULE-60 · RULE-61 · RULE-62 · RULE-64** — tests in the package's `test/`; hand-written fakes; `ResponsiveInit` for scaled widgets; a gate change added a `tools/test/` case
- [ ] **RULE-79** — docs updated in `docs/en/` **and** `docs/vi/`; a new or changed rule is a registry row in both

---

**See also:** [`01_rules.md`](01_rules.md) · [`02_naming.md`](02_naming.md) · [`03_tooling.md`](03_tooling.md)
