# 03 · Daily Workflow

**This page answers:** which command do I run, and when? What breaks if I skip it?

**After reading you can:** work in this monorepo without the classic time-sinks: stale generated code and a stale barrel.

---

## 1. The loop

```text
   edit source
        │
        ├─ touched an annotation?  ──► dart run build_runner build --workspace
        │
        ├─ added/renamed/deleted a file in a platform/ package's lib/?  ──► dart tools/barrel_generator/generate.dart platform/<pkg>/lib
        │
        ├─ added a platform, or upgraded Flutter?  ──► dart tools/composer/composer.dart runners --app <id> [--force]
        │
        ├─ edited pubspec_dependencies.yaml?  ──► dart tools/dependency_sync.dart
        │
        ▼
   flutter analyze  ──►  flutter test (per package)  ──►  commit
```

---

## 2. `build_runner` — after touching an annotation

```bash
dart run build_runner build --workspace
```

Run it whenever you add, remove, or edit any of these:

| Annotation / change | Generator | Produces |
| :--- | :--- | :--- |
| `@freezed`, a new union case, a new field | `freezed` | `*.freezed.dart` |
| `@JsonSerializable`, `fromJson` / `toJson` | `json_serializable` | `*.g.dart` |
| `@injectable`, `@lazySingleton`, `@Singleton(as:)`, `@module`, `@PostConstruct`, `@disposeMethod` | `injectable_generator` | `*.module.dart`, and each app's `lib/di/injection.config.dart` |
| `@RestApi`, `@GET`, `@POST` | `retrofit_generator` | `*.g.dart` |
| `@DriftDatabase`, `@DriftAccessor`, a new table | `drift_dev` | `<name>_database.g.dart`, next to your database |
| `@TypedGoRoute`, `@TypedShellRoute` | `go_router_builder` | `*_route_module.g.dart` |
| A new asset in `platform/ui/assets/` | `flutter_gen_runner` | `lib/src/design_system/gen/assets.gen.dart` |

> [!WARNING]
> Symptoms of forgetting: `Undefined class '_$SomethingImpl'`, `The getter '$myRoute' isn't defined`, `Type X is not registered inside GetIt`.

> [!CAUTION]
> Never hand-edit generated files (`*.g.dart`, `*.freezed.dart`, `*.module.dart`, `injection.config.dart`). Your edit is destroyed on the next run (RULE-76). Change the annotated source instead.

For a tight edit loop: `dart run build_runner watch --workspace`.

---

## 3. Barrel generator — after changing a platform package's files

Each `platform/` package exposes its public API through one generated barrel, `lib/<package_name>.dart` (RULE-75). A module's `lib/<id>.dart` is different: it is hand-written and exports only what other modules may use, so there is nothing to regenerate there.

```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
dart tools/barrel_generator/generate.dart platform/infra/lib
```

The tool takes a `platform/<pkg>/lib` path and nothing else (any other path exits `64`). It skips `*.g.dart`, `*.freezed.dart`, `*_test.dart` and `part of` files, but exports the other generated libraries on disk, so run it after `build_runner` and `flutter gen-l10n`. Inside a package a file imports the concrete file, never the barrel.

> [!WARNING]
> Symptom of forgetting: your new class compiles inside its own package but is invisible to importers. CI catches a stale barrel too: after `configure.dart` it fails if the generator changed or added any `.dart` file.

---

## 4. `dependency_sync` — after editing the version catalog

Package versions are never written by hand into a package's `pubspec.yaml`. The single source of truth is `pubspec_dependencies.yaml` at the repo root (RULE-74).

```bash
# 1. Edit pubspec_dependencies.yaml
# 2. Push the versions down into every workspace member:
dart tools/dependency_sync.dart

# Verify only — exits 1 on any mismatch. Use in CI / pre-commit:
dart tools/dependency_sync.dart --check
```

Native Android dependencies in `apps/mobile/android/app/build.gradle.kts` (today `coreLibraryDesugaring`) are outside this catalog; bumping them is a manual Gradle edit.

---

## 5. The rest of `tools/`

| Tool | Command | Use it when |
| :--- | :--- | :--- |
| **Module generator** | `dart tools/module_generator/generate.dart <name> [--sm provider\|bloc\|none] [--route stack\|tab\|none] [--no-ui] [--apps <id,id>] [--no-build]` | Scaffolding a new module (one package under `modules/<name>`). It adds the package to the workspace and to each composing app's `pubspec.yaml` and `injection.dart`. `apps/admin` composes only auth and settings, so pass `--apps mobile` for a module that does not belong there |
| **Composer** | `dart tools/composer/composer.dart new` / `runners` / `matrix` | `new` creates an app, `runners` generates the runners of an app's git-ignored platforms, `matrix` prints the platforms CI boots — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| **Remove a sample** | `dart tools/sample_cleanup/remove_sample.dart <module>... [--apply]` | Dropping a module from the repo; dry run by default — [`../guides/12_module_isolation.md`](../guides/12_module_isolation.md) |
| **Unused checker** | `dart tools/unused_checker/check_script.dart` | Periodic cleanup. It runs all four checks (assets, files, packages, translations); each has its own script. The packages check is a CI step |
| **Outdated checker** | `dart tools/check_outdated.dart` | Before a dependency-bump session. It lists what pub.dev has newer; in a terminal it offers an interactive checklist to apply them to the catalog |
| **AI code review** | `dart tools/code_review/code_review.dart --changed` | Optional pre-PR pass, never a merge gate. Needs a Gemini API key |
| **Workspace setup** | `dart tools/workspace_setup/configure.dart` | First setup of a clone, after a big rebase, or when things are inexplicably broken ([`01_setup.md`](01_setup.md)) |

Module generator examples:

```bash
# Module 'profile', Provider, a stack route (the defaults):
dart tools/module_generator/generate.dart profile

# Module 'chat', BLoC, a bottom-nav tab, composed only by mobile:
dart tools/module_generator/generate.dart chat --sm bloc --route tab --apps mobile

# Domain and data only, no UI, for 'payment':
dart tools/module_generator/generate.dart payment --no-ui
```

All CLI tools in `tools/` use `stdout.writeln()` / `stderr.writeln()`; `print()` is forbidden (RULE-65).

---

## 6. Before you commit

The commands CI runs, in its order ([`../operations/01_cicd.md`](../operations/01_cicd.md)). Run the ones your change touches:

```bash
# Gate 1 — the layering rules, and the gate tools' own tests (only if you changed tools/)
dart tools/arch_check/check.dart
(cd tools && dart test)

# Gate 2 — static analysis, clean across the whole workspace (infos count)
flutter analyze

# Gate 3 — tests live per package, so run every package that has a test/ directory
for pubspec in $(find apps modules platform -name pubspec.yaml -not -path '*/build/*' -not -path '*/.dart_tool/*' | sort); do
  dir=$(dirname "$pubspec")
  [ -d "$dir/test" ] || continue
  (cd "$dir" && flutter test) || { echo "FAILED: $dir"; break; }
done

# Gate 4 — the version catalog is in sync
dart tools/dependency_sync.dart --check

# Gate 5 — the docs still describe this tree
dart tools/docs_check/check.dart

# Also blocking in CI — no declared dependency that nothing imports (RULE-06)
dart tools/unused_checker/check_unused_packages.dart
```

Tests live at `<package>/test/`. The loop finds them rather than listing them, so it keeps working when you add a package with tests or remove one. CI applies the same rule but runs every package and fails at the end; the loop stops at the first failing package and names it. Use hand-written fakes (RULE-61), `flutter_test` in a Flutter package and `package:test` in a pure-Dart one. On Windows, run the loop in Git Bash.

An undeclared import is caught by `arch_check` (R5); the unused checker covers the reverse.

> [!CAUTION]
> `flutter analyze` cannot catch DI ordering faults (RULE-13): an eager `@Singleton` that depends on a type a later module registers compiles fine and throws `not registered` at boot. The Gate 3 loop catches it: each app's `test/di_smoke_test.dart` boots the real graph for every declared platform but the web, times every flavor (RULE-63). When it fails, [`../guides/05_di.md`](../guides/05_di.md) shows how to find the culprit.

### Prove the app still builds

Static analysis passing does not mean the Android build passes. After a DI, dependency or type-location change (RULE-77):

```bash
cd apps/mobile
flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

### Run and boot the web and desktop

Generated runners take the flavor as a define, not `--flavor`. A fixed web port keeps the browser's storage between runs (admin 5310, mobile 5320):

```bash
cd apps/mobile
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

A change that touches a platform (the shell's boot, storage, the database, a runner, the composer) runs the boot test of each platform it touches (RULE-83). It waits until the first screen is drawn, so it fails on a blank page that every unit test passes:

```bash
cd apps/mobile
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

The web variant (`flutter drive`) needs a chromedriver; see [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

---

## 7. Common traps

| Trap | Symptom | Fix |
| :--- | :--- | :--- |
| Forgot `build_runner` after an annotation change | `Undefined class '_$…Impl'`, DI type not registered | `dart run build_runner build --workspace` |
| Forgot the barrel generator after adding a file to a platform package | New class invisible outside its package | `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` |
| Hand-edited a generated file | Change vanishes on next codegen | Edit the annotated source |
| Added a module to an app by hand and forgot a step | `not registered`, or the module is missing from the app | The pubspec dependency, the `injection.dart` import and the `ExternalModule` line must all exist — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| Ran `pub get` inside a sub-package | Stray `pubspec.lock` files | Delete them, run `flutter pub get` at the root |
| Ran `flutter build apk` from the repo root | `Target file "lib\main.dart" not found` | `cd apps/mobile` first |
| Named the flavor with `--flavor` on the web or a generated runner | They have no native flavors to select | `--dart-define=APP_FLAVOR=<flavor>` |
| Ran `flutter run -d chrome` without `--web-port` | Every run is a first launch: browser storage belongs to the origin | `--web-port 5310` (admin) or `5320` (mobile) |
| Hardcoded a version in a package pubspec | `dependency_sync --check` fails | Move it to `pubspec_dependencies.yaml`, re-sync |
| Imported a package without declaring it | Compiles locally, breaks when extracted | Declare it in that package's `pubspec.yaml`; `arch_check` R5 catches it |
| Registered a screen controller as a singleton | State leaks between screen visits | Screen controllers are `@injectable` (RULE-10) — [`../guides/05_di.md`](../guides/05_di.md) |

---

## Where to go next

| You want to… | Read |
| :--- | :--- |
| Understand the architecture | [../architecture/01_overview.md](../architecture/01_overview.md) |
| Create your first feature | [../guides/01_new_feature.md](../guides/01_new_feature.md) |
| See the full rule list | [../reference/01_rules.md](../reference/01_rules.md) |
| Tooling reference | [../reference/03_tooling.md](../reference/03_tooling.md) |
