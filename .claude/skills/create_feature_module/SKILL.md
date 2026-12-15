---
name: create_feature_module
description: Use when the user asks to create, scaffold or add a new module — "add a profile feature", "new module for payments", "generate a domain and data layer". Runs tools/module_generator/generate.dart (one package per module under modules/<name>), picks the state management and route kind, chooses which apps compose it, then walks the follow-up (translations, controller, tests, verify). Exposing a module's contract to other modules is create_api_package.
---

# Skill: Create a module

A module is **one package**, `modules/<name>`, named `<name>`. Its layers are folders under `lib/src/`
(`api`, `domain`, `data`, `feature`); its public API is the hand-written `lib/<name>.dart`.

**Guides:** [`01_new_feature`](../../../docs/en/guides/01_new_feature.md) ·
[`02_new_domain_data`](../../../docs/en/guides/02_new_domain_data.md) · generator reference:
[`03_tooling.md`](../../../docs/en/reference/03_tooling.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-04, RULE-05, RULE-09, RULE-16,
RULE-20, RULE-24, RULE-34. Cite them; do not restate them.

## Ask first (if the request does not say)

1. Screen logic: `--sm provider` (default), `bloc` or `none`.
2. How the screen is reached: `--route stack` (default), `tab` or `none`. Use `tab` only for a primary
   bottom-nav destination ([`04_routing.md`](../../../docs/en/guides/04_routing.md), RULE-24); login, detail and
   onboarding screens are `stack`.
3. UI at all? `--no-ui` writes domain and data only.
4. Which apps compose it? Without `--apps` it joins **every** app under `apps/`.

Run the command yourself; it never prompts.

## Step 1: Generate

```bash
dart tools/module_generator/generate.dart <name> [--sm provider|bloc|none] [--route stack|tab|none] [--no-ui] [--apps a,b] [--no-build]
```

```bash
dart tools/module_generator/generate.dart profile                          # Provider, stack route
dart tools/module_generator/generate.dart chat --sm bloc --route tab --apps mobile
dart tools/module_generator/generate.dart payment --no-ui                  # domain + data only
```

`<name>` is `lower_snake_case`, not an existing module, not `app` or `platform*`, not a catalog package. A bad
argument exits `64` with the usage; a clash or a failed step exits `1`. `--help` prints the usage.

What it does, in order:

1. Writes `modules/<name>/` — `pubspec.yaml`, `lib/<name>.dart`, `lib/di/module.dart`
   (`@InjectableInit.microPackage()`), the domain stub `I<Name>Repository` with a placeholder `ping()`, the data
   stub `<Name>RepositoryImpl extends BaseRepository`, and (with UI) the page, the controller, the route, the
   ARB files, the `l10n.yaml` and tests under `test/feature/`.
2. Adds `- modules/<name>` to the root `pubspec.yaml` `workspace:` list.
3. For each app: a path dependency in its `pubspec.yaml`, the import of `package:<name>/di/module.module.dart` and an
   `ExternalModule(<Name>PackageModule)` line at the end of `_modulesAfter` in `lib/di/injection.dart`.
4. Unless `--no-build`: `flutter pub get`, `flutter gen-l10n` (with UI), `build_runner`.

A `tab` route gets `order` = the highest existing tab order + 10. With a route, `lib/<name>.dart` exports
`src/api/navigators/<name>_navigator.dart` and the feature gets a `<Name>NavigatorImpl`.

## Step 2: Fill what the generator left

The generated page, controller, route and tests pass as written. What is yours:

1. **Domain and data.** Replace `ping()` with real operations:
   [`implement_domain_data_flow`](../implement_domain_data_flow/SKILL.md).
2. **Controller.** [`implement_provider_ui`](../implement_provider_ui/SKILL.md) or
   [`implement_bloc_ui`](../implement_bloc_ui/SKILL.md). A Provider's `initialize()` is the hook `BaseProvider`
   calls after construction; a method named anything else never runs.
3. **Routes.** Review `src/feature/routing/` (the controller is created at the route, RULE-21). A tab's
   `*_nav_destination.dart` has a placeholder icon. Never edit `app_router.dart` (RULE-20).
   [`implement_navigation_route`](../implement_navigation_route/SKILL.md).
4. **Translations.** `assets/language/vi.arb` starts as a copy of the English text:
   [`localize_feature`](../localize_feature/SKILL.md) (RULE-34).
5. **Other modules reaching this one:** [`create_api_package`](../create_api_package/SKILL.md).
6. **Codegen.** After your edits run `dart run build_runner build --workspace`, then restart the app (hot reload
   does not apply new DI registrations).

## Step 3: Keep the module removable

- Nothing imports `package:<name>/src/...` from outside the module, and only `apps/<id>/lib/di/injection.dart`
  imports the module's DI (RULE-05, `arch_check` R10).
- Another module imports only `package:<name>/<name>.dart`, and only from its `src/feature` (R3). It resolves
  what it finds there with `getItOrNull` (RULE-12, R8).
- A module that stores data follows [`implement_package_database`](../implement_package_database/SKILL.md) or
  [`implement_package_storage`](../implement_package_storage/SKILL.md).

To remove a module: [`remove_module`](../remove_module/SKILL.md).

## Verify

```bash
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart
dart tools/unused_checker/check_unused_packages.dart     # declared but never imported
cd modules/<name> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # and apps/admin if it composes the module
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
