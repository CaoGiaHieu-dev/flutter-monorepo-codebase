# Keeping a Module Removable

## Goal

Every module in this template can be taken out of an app, or out of the repository, and the rest still builds and boots. You learn the rule that makes that true, what `remove_sample` checks, and how to prove it for a module you wrote.

## Prerequisites

- A full checkout that builds — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- A module to check — [`01_new_feature.md`](01_new_feature.md).
- Why the layers look like this: [`../architecture/01_overview.md`](../architecture/01_overview.md).

---

## 1. The dependency rule

A module is one package, `modules/<id>`, with its public API in `lib/<id>.dart` and its code in `lib/src/{api,domain,data,feature}`. Removability rests on three rules, each held by `arch_check`:

| Rule | What it forbids | Why |
|:--|:--|:--|
| R1 (RULE-01) | A `platform/*` package importing or declaring a module | The shell and the platform must build without any module |
| R3 (RULE-04) | A module importing another module's `src/`, or importing another module from `src/domain` or `src/data` | Only `package:<other>/<other>.dart`, only from `src/feature`, so the surface another module can break is small and explicit |
| R10 (RULE-05) | An app file other than `lib/di/injection.dart` importing a module | One file lists what the app composes; deleting a module edits that file and the pubspec, nothing else |

R8 (RULE-12) completes them: a contract implemented only under `modules/` is resolved outside its module with `getItOrNull` / `getAllOrEmpty` and a fallback, so the app boots when the implementer is gone.

## 2. What `remove_sample` checks

```bash
dart tools/sample_cleanup/remove_sample.dart --list                  # every module and who depends on it
dart tools/sample_cleanup/remove_sample.dart <module>...             # dry run
dart tools/sample_cleanup/remove_sample.dart <module>... --apply     # write
```

It refuses a module that another module depends on, and tells you to name them together or drop the dependency first. In the sample, `onboarding` and `settings` depend on `auth`, and `onboarding` depends on `home`. When it applies, it deletes `modules/<id>/`, removes the module from the root `workspace:` list, and removes its path dependency, import and `ExternalModule` line from every app. Afterwards:

```bash
flutter pub get
dart run build_runner build --workspace
dart tools/arch_check/check.dart && flutter analyze
cd apps/<id> && flutter test      # each app's DI smoke test
```

The same steps by hand remove a module from one app only: delete its pubspec dependency and its two lines in that app's `injection.dart`, and leave the module in the repository.

## 3. Make your module removable

1. **Depend on others only through their public library.** Add the other module as a path dependency and import `package:<other>/<other>.dart` from `src/feature` (R3).
2. **Expose what others need from `lib/src/api/`**, and export it from your `lib/<id>.dart`: navigators, action handlers, builders — [`10_cross_feature.md`](10_cross_feature.md). Keep it small; it is your public contract. Anything not exported there is private.
3. **Resolve other modules' contracts optionally.** `getItOrNull` with a fallback, never `getIt` (R8).
4. **Keep registration inside the module.** The module registers its own routes, localization and handlers through DI; no shell or app file names it except `injection.dart` (R1, R10).
5. **Declare dependencies honestly.** Every `package:` import is in your `pubspec.yaml` (R5); if you depend on a module, `remove_sample` will make its owner remove both together.

## 4. Prove it

Remove the module in a scratch branch and let the gates answer:

```bash
dart tools/sample_cleanup/remove_sample.dart <module> --apply
flutter pub get && dart run build_runner build --workspace
dart tools/arch_check/check.dart
flutter analyze
cd apps/mobile && flutter test test/di_smoke_test.dart
```

If the analyzer fails in another module, that module imports yours without a fallback: fix the dependent, not the check. If the smoke test fails with "not registered", something resolves your contract with a bare `getIt` (RULE-12). A debug APK build (`cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`) is the final proof (RULE-77).

---

## Verify

```bash
dart tools/arch_check/check.dart                         # R1, R3, R8, R10
dart tools/sample_cleanup/remove_sample.dart --list      # dependents of your module
cd apps/mobile && flutter test test/di_smoke_test.dart
```

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `remove_sample`: `<a>` depends on `<b>` | Another module lists the module in its pubspec | Remove them together, or drop the dependency from the dependent first |
| `arch_check` R3 on an import | A module imports `package:<other>/src/...`, or from `src/data` or `src/domain` | Import `package:<other>/<other>.dart` from `src/feature`; export what is missing from the owner |
| `arch_check` R10 on an app file | An app file other than `injection.dart` imports a module | Move the use behind a contract resolved with `getItOrNull` |
| `arch_check` R1 on a platform package | A `platform/*` package names a module | Move the code into the module, or turn the dependency into a contract in `platform_core` |
| Smoke test: "not registered" after a removal | A bare `getIt` of a removed module's type | Resolve it with `getItOrNull` and a fallback |
| `flutter pub get` fails after a manual removal | The root `workspace:` or an app pubspec still names the module | Remove the path from both, or use `remove_sample` |

## Related

- Rules: RULE-01, RULE-04, RULE-05, RULE-12, RULE-77 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`10_cross_feature.md`](10_cross_feature.md) — contracts between modules
- [`13_app_composition.md`](13_app_composition.md) — `injection.dart` and the app pubspec
- [`../reference/03_tooling.md`](../reference/03_tooling.md) — `arch_check` and `remove_sample`
- Skill: `.claude/skills/remove_module`
