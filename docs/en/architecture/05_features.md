# Feature layer

The feature layer is what the user sees: pages, the controllers behind them, routes and translations. It lives in `modules/<id>/lib/src/feature/`. Examples: `modules/auth/lib/src/feature/` (Provider) and `modules/home/lib/src/feature/` (BLoC).

---

## 1. What goes here

| Folder | Holds |
|:--|:--|
| `pages/` | one widget per screen (`login_page.dart`) |
| `widgets/` | widgets used only by this module |
| `provider/` or `bloc/` | the screen controllers |
| `routing/` | typed routes, and the classes that register them with the shell |
| `utils/` | route paths (`*_path.dart`) and other public constants (RULE-09) |
| `extensions/`, `localization/` | the `context.l10n<Name>` getter and the `IFeatureLocalization` delegate |
| `handlers/` | implementations of the module's action handlers |
| `di/` | `@module` classes, when an interface needs binding by hand |

The module's translations live at its root: `l10n.yaml` and `assets/language/{en,vi}.arb` (RULE-34, RULE-35).

A feature imports its own domain, its own `src/api/`, the platform packages, and another module's public `lib/<id>.dart`. It never imports its own `src/data/` (RULE-04): it calls use cases, and DI supplies the repository behind them.

---

## 2. How a feature plugs into the shell

The shell never imports a module (RULE-05). A feature contributes by registering an implementation of a `platform_core` contract; the shell collects them with `getItOrNull` / `getAllOrEmpty`.

| To add… | Register | Example |
|:--|:--|:--|
| a stack route | `IFeatureRouteModule` | `modules/auth/lib/src/feature/routing/auth_feature_route_module.dart` |
| a navigation tab | `INavDestinationModule` (unique `order`) | `modules/home/lib/src/feature/routing/home_nav_destination.dart` |
| the first-launch screen | `IAppEntryLocation` | `modules/onboarding/lib/src/feature/routing/onboarding_route_module.dart` |
| where a signed-in user lands | `IPostSignInLocation` | `modules/home/lib/src/feature/routing/home_post_sign_in_location.dart` |
| the dashboard chrome around tabs | `IDashboardRouteModule` | `modules/dashboard/lib/src/feature/routing/dashboard_route_module_impl.dart` |
| a widget above `MaterialApp`'s child | `IAppTreeWrapper` | `modules/auth/lib/src/feature/app/auth_tree_wrapper.dart` |
| the module's translations | `IFeatureLocalization` | `modules/auth/lib/src/feature/localization/auth_localization_impl.dart` |
| the Dart splash | `IAppSplashScreen` | `modules/splash/lib/src/feature/app/splash_screen_impl.dart` |

What the shell does with each, and without each: [06_app_shell.md](06_app_shell.md#4-optional-contracts-the-shell-resolves).

```dart
// modules/home/lib/src/feature/routing/home_nav_destination.dart
@LazySingleton(as: INavDestinationModule)
class HomeNavDestination extends INavDestinationModule {
  @override
  int get order => 0;

  @override
  String get path => HomePath.HOME;

  @override
  List<RouteBase> get routes => [$homeRoute];

  @override
  NavDestination destination(BuildContext context) => NavDestination(
    label: context.l10nHome.tabLabel,
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  );
}
```

---

## 3. Controllers are created at the route

A screen controller (a `BaseProvider` or a `BaseBloc`) is an `@injectable` factory, never a singleton (RULE-10). The route creates it, so it lives exactly as long as the screen; the page does not wrap it again (RULE-21):

```dart
// modules/home/lib/src/feature/routing/home_route_module.dart
@TypedGoRoute<HomeRoute>(path: HomePath.HOME)
class HomeRoute extends GoRouteDataCustom with $HomeRoute {
  const HomeRoute();

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return BlocProvider(
      create: (_) => getIt<HomeProfileBloc>(
        param1: getItOrNull<ISessionStatusStream>(),
      ),
      child: const HomePage(),
    );
  }
}
```

`ISessionStatusStream` is optional here: in an app without `auth` it is `null` and home shows the signed-out state. Routes extend `GoRouteDataCustom`, which reports screen views to `IAnalytics` when one is registered. Provider or BLoC: [`../guides/03_state_management.md`](../guides/03_state_management.md). Routes: [`../guides/04_routing.md`](../guides/04_routing.md).

`AuthProvider` is an app-wide controller, not a screen controller: it is a `@lazySingleton` because it *is* the session (`ISessionState`) for the whole app (RULE-10 lists these exceptions).

---

## 4. Using another module

A module exposes to other modules only what it puts under `lib/src/api/` and exports from `lib/<id>.dart`:

```dart
// modules/auth/lib/auth.dart
export 'src/api/actions/i_auth_action_handler.dart';
export 'src/api/navigators/auth_navigator.dart';
```

The API holds interfaces only — navigators (RULE-22) and action handlers (RULE-25). The owning module implements them in its feature. A consumer depends on the module in its `pubspec.yaml`, imports `package:auth/auth.dart` from its feature, and resolves the contract with `getItOrNull`, because an app may compose the consumer without the owner (RULE-12):

```dart
// modules/settings/lib/src/feature/pages/settings_page.dart
final authActions = getItOrNull<IAuthActionHandler>();
```

Today `settings` uses `auth`, and `onboarding` uses `auth` and `home`. Anything a module does not export stays private, and `arch_check` R3 fails an import of another module's `src/`. Guide: [`../guides/10_cross_feature.md`](../guides/10_cross_feature.md).

---

## 5. The dashboard is chrome only

`modules/dashboard` draws the navigation around the tabs: a bottom bar on a compact window, a side rail from medium up. It does not know which tabs exist; it receives the registered `INavDestinationModule`s, sorted by `order`. It must not own a tab's page, state or route. Without a dashboard the tabs still render, without chrome.

---

## 6. UI rules in short

- Sizes through `context.w/h/sp/r` (RULE-30).
- Every user-facing string from the module's ARB (RULE-34).
- A dialog or bottom sheet is its own widget class (RULE-36).
- Reusable widgets belong in `platform_ui`, not copied between modules.

---

## Related

- [`../guides/01_new_feature.md`](../guides/01_new_feature.md) — create a module with `dart tools/module_generator/generate.dart <name>`
- [06_app_shell.md](06_app_shell.md) — how contributions are assembled
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-04, RULE-10, RULE-12, RULE-21, RULE-22, RULE-25
