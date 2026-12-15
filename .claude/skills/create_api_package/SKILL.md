---
name: create_api_package
description: Use when another module must reach a module without importing its internals — "let feature A navigate to feature B", "expose a contract from my module", "add a navigator", "share an interface between modules". Puts the type under modules/<id>/lib/src/api/, exports it from lib/<id>.dart, implements it in the module's feature, and shows the consumer how to depend on the module and resolve it with getItOrNull. Not for a screen's own route inside a module (use implement_navigation_route).
---

# Skill: Expose a module contract to other modules

There are no `<id>_api` packages. A module's contracts for other modules are plain files under
`modules/<id>/lib/src/api/`, exported by its public library `lib/<id>.dart` — the **only** library another
module may import (RULE-04).

**Guide:** [`12_module_isolation.md`](../../../docs/en/guides/12_module_isolation.md) ·
[`10_cross_feature.md`](../../../docs/en/guides/10_cross_feature.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-04, RULE-05, RULE-08, RULE-12, RULE-22,
RULE-25. Cite them; do not restate them.

The samples: `auth` exports `AuthNavigator` and `IAuthActionHandler`, `home` exports `HomeNavigator`.

## Step 1: Add the type

| Contract | File in `modules/<id>/lib/src/api/` | Implemented in |
| :--- | :--- | :--- |
| Navigator | `navigators/<id>_navigator.dart` | `src/feature/routing/<id>_navigator_impl.dart` |
| Action handler (`I*ActionHandler`) | `actions/i_<name>_action_handler.dart` — [`implement_action_handler`](../implement_action_handler/SKILL.md) | `src/feature/handlers/` |
| Widget-builder interface | `src/api/…` | the feature |
| Storage interface the module owns | `src/api/…` — [`implement_package_storage`](../implement_package_storage/SKILL.md) | the module's data layer |

`dart tools/module_generator/generate.dart <id> --route stack` already writes a navigator with one method per route
(`toProfile(BuildContext)`) and its implementation. Keep **one method per route the module owns, and only its
own routes**.

`src/api/` imports nothing from `src/domain`, `src/data` or `src/feature` (R3). A contract carries its own value
types.

## Step 2: Export it

```dart
// modules/<id>/lib/<id>.dart
library;

export 'src/api/navigators/<id>_navigator.dart';
```

`lib/<id>.dart` is hand-written and exports `src/api/**` only. Never export `domain`, `data` or `feature`.

## Step 3: Implement it in the module

In the module's feature, with `@LazySingleton(as: …)` (or `@Injectable(as: …)` for a handler):

```dart
@LazySingleton(as: AuthNavigator)
class AuthNavigatorImpl implements AuthNavigator {
  @override
  void toLogin(BuildContext context) => const LoginRoute().go(context);
}
```

Real file: `modules/auth/lib/src/feature/routing/auth_navigator_impl.dart`. Implementation classes are
`*Impl`; the `I` prefix is for interfaces only (RULE-78).

## Step 4: Consume it from another module

1. In the consumer's `pubspec.yaml` add the module under `dependencies:` with a workspace path
   (`<id>:` with `path: ../<id>`).
2. Import `package:<id>/<id>.dart` from the consumer's `src/feature/` only (R3).
3. Resolve it with `getItOrNull`, never `getIt` (RULE-12, R8), and hide the control when it is `null`:

```dart
getItOrNull<AuthNavigator>()?.toLogin(context);
```

Both modules stay removable: the consumer still builds and runs with the contract unregistered.
The route side is [`implement_navigation_route`](../implement_navigation_route/SKILL.md).

A contract the **shell** consumes (not another module) is product-neutral and belongs in `platform_core`
(`lib/src/contracts/`, RULE-08).

## Verify

```bash
dart run build_runner build --workspace
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R3 boundaries, R8 getItOrNull
dart tools/unused_checker/check_unused_packages.dart     # the consumer imports what it declares
cd modules/<id> && flutter test                          # and the consumer's package
cd apps/mobile && flutter test test/di_smoke_test.dart   # the implementation resolves
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
