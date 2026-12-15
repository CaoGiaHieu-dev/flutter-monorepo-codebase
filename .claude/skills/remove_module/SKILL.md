---
name: remove_module
description: Use when a module must go — "remove the auth sample", "delete this feature", "drop a module from the admin app", "clean up the sample code", "remove_sample". Runs tools/sample_cleanup/remove_sample.dart (dry run, then --apply), or edits one app's pubspec and injection.dart to drop a module from that app only, then pub get, build_runner and the smoke tests. Not for the other maintenance tools (use run_repo_tooling).
---

# Skill: Remove a module

A module is one package, `modules/<id>`. The shipped ones (`auth`, `home`, `settings`, `onboarding`, `dashboard`,
`splash`, `cache`) are **sample** reference code. Every module is removable (RULE-05): only each app's
`lib/di/injection.dart` names it, and the shell and other modules resolve its contributions with `getItOrNull` /
`getAllOrEmpty` (RULE-12).

**Guide:** [`01_new_feature.md`](../../../docs/en/guides/01_new_feature.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-05, RULE-12, RULE-16. Cite them; do not restate them.

## Remove from the repository

```bash
dart tools/sample_cleanup/remove_sample.dart --list                 # every module and who depends on it
dart tools/sample_cleanup/remove_sample.dart auth onboarding        # dry run: writes nothing
dart tools/sample_cleanup/remove_sample.dart auth onboarding --apply
```

It works for any module, not only the samples. `--apply`:

- deletes `modules/<id>/`;
- drops `- modules/<id>` from the root `pubspec.yaml` `workspace:`;
- in every app, drops the path dependency from `pubspec.yaml` and the import and `ExternalModule(...)` line from
  `lib/di/injection.dart`.

It **refuses a module another module depends on** unless that module is named in the same call (today `onboarding`
and `settings` depend on `auth`, `onboarding` on `home`): name them together, or drop the dependency first. It edits
no test.

Then, from the repository root:

```bash
flutter pub get
dart run build_runner build --workspace
dart tools/arch_check/check.dart && flutter analyze
cd apps/<id> && flutter test        # every app: the DI smoke test
```

Fix what the removal left behind:

- `apps/<id>/test/di_smoke_test.dart`: a `_factoriesNeedingArguments` entry for a removed factory fails the test
  with `F03`; delete it.
- Code that imported the module's public library (`package:<id>/<id>.dart`) outside the module: remove it, or keep
  the module. Resolved with `getItOrNull`, a missing contract needs no change.
- Docs that name it: `dart tools/docs_check/check.dart` (a dead path into a removed sample is reported as INFO).

## Remove from one app only

1. Delete the module's path dependency from `apps/<id>/pubspec.yaml`.
2. Delete its `import 'package:<id>/di/module.module.dart';` and its `ExternalModule(<Pascal>PackageModule)` line
   from `apps/<id>/lib/di/injection.dart`.
3. `flutter pub get`, `dart run build_runner build --workspace`, `cd apps/<id> && flutter test`.

The root `workspace:` list keeps the module while another app composes it.

## Verify

```bash
flutter pub get && dart run build_runner build --workspace
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart
dart tools/unused_checker/check_unused_packages.dart
dart tools/docs_check/check.dart                         # no dead path
cd apps/<id> && flutter test                             # every app
cd <each module that imported it> && flutter test
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
