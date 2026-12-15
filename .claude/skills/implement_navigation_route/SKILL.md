---
name: implement_navigation_route
description: Use when adding a screen or route, linking navigation between modules, or adding a tab — "create a new page and navigate to it", "navigate from feature A to feature B", "add a bottom-nav tab", "add route parameters". Covers GoRouteDataCustom typed routes (path and query parameters), path constants in utils/, the navigator contract in the owner's lib/src/api/, the controller created at the route, and IFeatureRouteModule / INavDestinationModule registration. Not for exposing other contracts (use create_api_package) or for triggering another module's dialog or provider method (use implement_action_handler).
---

# Skill: Implement navigation and routes

Use this skill to add a screen inside a module, link navigation between modules, add a bottom-nav tab or pass
route parameters.

> **Use [`create_api_package`](../create_api_package/SKILL.md)** for the general "expose a contract" steps and
> **[`implement_action_handler`](../implement_action_handler/SKILL.md)** when module A must trigger a dialog, a sheet
> or a provider method of B rather than show B's screen.

**Guide:** [`04_routing.md`](../../../docs/en/guides/04_routing.md); read "Pick the routing contract" first.
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-04, RULE-09, RULE-12, RULE-20,
RULE-21, RULE-22, RULE-23, RULE-24, RULE-78. Cite them; do not restate them.

All paths below are inside the module: `modules/<id>/lib/src/feature/…`.

## Pick the contract (one)

| Need | Contract | Notes |
| :--- | :--- | :--- |
| Bottom-nav primary tab | `INavDestinationModule` | `order`, `path`, `routes`, `destination(context)`; `order` is unique across tabs. Two or more tabs show their chrome through the `dashboard` module |
| Stack / pushed screen (login, detail, onboarding) | `IFeatureRouteModule` | `routes` only |
| First-launch path | `IAppEntryLocation` | optional; used until the onboarding-seen flag is set |
| Dashboard chrome | `IDashboardRouteModule` | **only** the `dashboard` module |

The generator writes the stub for `--route stack|tab`. A route you add later is a further `@TypedGoRoute` in
`routing/<id>_route_module.dart`, listed in the contract implementation. Never append a route to `app_router.dart`
(RULE-20).

## Steps

### Step 1: Path constants in `utils/`

Constants live in `utils/`, not `routing/` (RULE-09). The generated `utils/<id>_path.dart`
(`modules/home/lib/src/feature/utils/home_path.dart` is the shape):

```dart
class ProfilePath {
  ProfilePath._();

  static const String PROFILE = '/profile';
  static const String DETAIL = '/profile/:id';
}
```

### Step 2: The typed route

In `routing/<id>_route_module.dart`, extend `GoRouteDataCustom` (`platform_core`). A stack route sits on the app
navigator, above the tabs, so it names `NavigatorKeys.appKey`; a tab's route names none
(`modules/auth/lib/src/feature/routing/auth_route_module.dart` is the stack example,
`modules/home/lib/src/feature/routing/home_route_module.dart` the tab).

```dart
@TypedGoRoute<LoginRoute>(path: AuthPath.LOGIN)
class LoginRoute extends GoRouteDataCustom with $LoginRoute {
  const LoginRoute();

  static final $parentNavigatorKey = NavigatorKeys.appKey;

  @override
  Widget build(BuildContext context, GoRouterState state) => const LoginPage();
}
```

**Parameters.** A path parameter is a `:name` segment; any other constructor field is a query parameter:

```dart
@TypedGoRoute<ProfileDetailRoute>(path: ProfilePath.DETAIL)
class ProfileDetailRoute extends GoRouteDataCustom with $ProfileDetailRoute {
  const ProfileDetailRoute({required this.id, this.tab});

  final String id; // path parameter  — /profile/42
  final int? tab;  // query parameter — /profile/42?tab=2

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ChangeNotifierProvider(
      create: (_) => getIt<ProfileDetailProvider>(param1: id),
      child: ProfileDetailPage(initialTab: tab ?? 0),
    );
  }
}
```

Navigate with the typed class (`const ProfileDetailRoute(id: '42', tab: 2).go(context)`), never a built string. The
controller takes the id as `ProfileDetailProvider(@factoryParam this._id)`. A factory with a **non-nullable**
`@factoryParam` cannot be built by the smoke test: list its type in `_factoriesNeedingArguments` in
`apps/<id>/test/di_smoke_test.dart` with the reason (`F01`).

### Step 3: Create the controller at the route, never in the `Page` (RULE-21)

```dart
create: (_) => getIt<HomeProfileBloc>(
  param1: getItOrNull<ISessionStatusStream>(),
),
child: const HomePage(),
```

inside a `BlocProvider`. A Provider screen wraps the page in `ChangeNotifierProvider(create: (_) =>
getIt<ProfileProvider>(), …)`; a BLoC route adds `..add(const XEvent.started())`. The page must **not** wrap itself
again. A screen backed by a global controller (`LoginPage` with the `@lazySingleton` `AuthProvider`) builds the page
directly. See [`implement_provider_ui`](../implement_provider_ui/SKILL.md) and
[`implement_bloc_ui`](../implement_bloc_ui/SKILL.md).

### Step 4: Register the contract

`@LazySingleton(as: …)` in `routing/` (the generator wrote `*_feature_route_module.dart` or `*_nav_destination.dart`):

```dart
@LazySingleton(as: IFeatureRouteModule)
class ProfileFeatureRouteModule implements IFeatureRouteModule {
  @override
  List<RouteBase> get routes => [$profileRoute, $profileDetailRoute];
}
```

The module is composed by the app's `injection.dart` (the generator adds it). Where the contract needs the app to
provide something, the shell falls back when it is absent (RULE-12).

### Step 5: Let other modules navigate here

Module A never imports module B's internals (RULE-04) and never uses a path string (RULE-22). B's public API holds
a navigator: **one method per route B owns, and only its own**. The generator writes it for a module with a route;
by hand, see [`create_api_package`](../create_api_package/SKILL.md). Add a method for the detail route:

```dart
// modules/profile/lib/src/api/navigators/profile_navigator.dart
abstract class ProfileNavigator {
  void toProfile(BuildContext context);
  void toProfileDetail(BuildContext context, {required String id});
}

// modules/profile/lib/src/feature/routing/profile_navigator_impl.dart
@LazySingleton(as: ProfileNavigator)
class ProfileNavigatorImpl implements ProfileNavigator {
  @override
  void toProfile(BuildContext context) => const ProfileRoute().go(context);

  @override
  void toProfileDetail(BuildContext context, {required String id}) =>
      ProfileDetailRoute(id: id).go(context);
}
```

Real examples: `modules/auth/lib/src/api/navigators/auth_navigator.dart`,
`modules/home/lib/src/api/navigators/home_navigator.dart`. Implementation classes are `*NavigatorImpl` (RULE-78).

### Step 6: Call it

```dart
getItOrNull<ProfileNavigator>()?.toProfileDetail(context, id: '42');
```

`getItOrNull`, not `getIt` (RULE-12), and `context` straight from the widget (RULE-23), never
`NavigatorKeys.*.currentContext`. The shell uses no module navigator: it sends a signed-out user to
`ISignInLocation.path` and a signed-in one to `IPostSignInLocation.path`.

### Step 7: Codegen and restart

`dart run build_runner build --workspace` after any route or DI annotation change, then restart (hot reload does
not pick up new DI registrations). A tab's label comes from the module's ARB:
[`localize_feature`](../localize_feature/SKILL.md).

## `NavigatorKeys`

`platform/core/lib/src/contracts/routing/navigator_keys.dart`: `appKey` (a stack route's `$parentNavigatorKey`),
`rootKey` (a full-screen route that must escape the shell) and `nested(String id)`. **Never add a key to the
class.** A module that needs its own back stack uses `static final $navigatorKey = NavigatorKeys.nested('checkout');`.

## Keep modules removable

The shell talks to `platform_core` contracts, never to module types, and degrades when one is missing
(`platform/shell/lib/src/shell/navigation/app_router.dart`): no route modules gives empty lists, no destination a
placeholder branch, no `IAppEntryLocation` the first destination's path, no `IDashboardRouteModule` bare tabs.
Router assembly: [`06_app_shell.md`](../../../docs/en/architecture/06_app_shell.md).

## Verify

```bash
dart run build_runner build --workspace                  # routes ($fooRoute) and DI
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R3 module boundaries, R8 getItOrNull, R10
cd modules/<id> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # the router assembles
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
