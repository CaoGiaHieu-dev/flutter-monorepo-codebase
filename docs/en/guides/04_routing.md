# Routing & Navigation

## Goal

You add a screen from inside a module, without touching the app shell. You build it as a type-safe route with `go_router_builder`, register it through DI, and let other modules navigate to it through an interface instead of a hardcoded path. Optionally, you make it reachable from a deep link.

## Prerequisites

- A module with a screen — [`01_new_feature.md`](01_new_feature.md).
- How the router is assembled from DI contributions and how it degrades when a module is missing — [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md). The short version: `app_router.dart` is assembly only and never names a module's routes (RULE-20).

---

## 1. Pick the routing contract

The contracts live in `platform/core/lib/src/contracts/routing/`.

| Contract | Use for | Implemented by |
|:--|:--|:--|
| `IFeatureRouteModule` | Stack routes on top of the app shell. No order: GoRouter matches by path | auth, onboarding |
| `INavDestinationModule` | One primary tab and its branch. Sorted by ascending `order` | home, settings |
| `IAppEntryLocation` | Where the first launch starts, until it has been shown once | onboarding |
| `ISignInLocation` | Where the shell sends a signed-out user | auth |
| `IPostSignInLocation` | Where the shell sends a signed-in user | home |
| `IDashboardRouteModule` | The dashboard chrome (bottom bar or rail) | only `dashboard` |

Use `INavDestinationModule` only for a real bottom-nav destination with its own back stack. A screen you push belongs in `IFeatureRouteModule` (RULE-24).

What the app, not a module, decides about the router lives in `apps/<id>/lib/app/`: `RouterProfile` in `app_profile.dart` (`entry`: `EntryPolicy.firstLaunch`, `always` or `never`; `fallbackPath`) and, in `app_hooks.dart`, `ShellHooks.navigatorObservers` and `ShellHooks.redirect`, one app-wide guard. A module's own guard goes in its route's `redirect`. See [`13_app_composition.md`](13_app_composition.md).

## 2. Add the path constant

Path constants live in the module's `utils/`, not in `routing/` (RULE-09). From [`auth_path.dart`](../../../modules/auth/lib/src/feature/utils/auth_path.dart):

```dart
class AuthPath {
  AuthPath._();
  static const String LOGIN = '/auth/login';
}
```

## 3. Declare the typed route

A route is an annotated class, generated into `*_route_module.g.dart`. From [`auth_route_module.dart`](../../../modules/auth/lib/src/feature/routing/auth_route_module.dart):

```dart
@TypedGoRoute<LoginRoute>(path: AuthPath.LOGIN)
class LoginRoute extends GoRouteDataCustom with $LoginRoute {
  const LoginRoute();

  static final $parentNavigatorKey = NavigatorKeys.appKey;

  @override
  Widget build(BuildContext context, GoRouterState state) => const LoginPage();
}
```

A stack route sits on the app navigator, so it names `NavigatorKeys.appKey` as its `$parentNavigatorKey`. A tab's route (`HomeRoute`) names none: the shell mounts it in the tab's own `StatefulShellBranch`. Add more screens as more `@TypedGoRoute` classes in the same file and list their `$…Route` getters in the module's route contribution (step 5).

**Route parameters.** A path parameter is a `:name` segment in the constant. Any other constructor field is a query parameter. `go_router_builder` matches both by name:

```dart
// ProfilePath: static const String DETAIL = '/profile/:id';
@TypedGoRoute<ProfileDetailRoute>(path: ProfilePath.DETAIL)
class ProfileDetailRoute extends GoRouteDataCustom with $ProfileDetailRoute {
  const ProfileDetailRoute({required this.id, this.tab});

  final String id; // path parameter: /profile/42
  final int? tab; // query parameter: /profile/42?tab=2

  @override
  Widget build(BuildContext context, GoRouterState state) {
    return ChangeNotifierProvider(
      create: (_) => getIt<ProfileDetailProvider>(param1: id),
      child: ProfileDetailPage(initialTab: tab ?? 0),
    );
  }
}
```

Navigate with the typed class, `const ProfileDetailRoute(id: '42', tab: 2).go(context)`, never by building the string. The controller takes the id as `@factoryParam` (RULE-11). A factory with a non-nullable `@factoryParam` is the one kind the DI smoke test cannot build alone: list its type in `_factoriesNeedingArguments` in `apps/<id>/test/di_smoke_test.dart`, with the reason ([`05_di.md`](05_di.md)).

**Page behaviour.** `GoRouteDataCustom` builds the page for you on every platform. It reports each screen to the optional `IAnalytics` and picks the platform's transition. Two getters change the page:

```dart
class CheckoutRoute extends GoRouteDataCustom with $CheckoutRoute {
  const CheckoutRoute();

  @override
  bool get canPop => false; // the back gesture does not dismiss it

  @override
  ValueKey<Object?>? get pageKey => const ValueKey('checkout');

  @override
  Widget build(BuildContext context, GoRouterState state) => const CheckoutPage();
}
```

`canPop` defaults to `true`. `pageKey` defaults to `null` (go_router's own key); return a stable key only when one page should update in place. Do not override `buildPage`.

## 4. Create the controller in the route

The route's `build()` creates a screen controller (RULE-21). BLoC, from [`home_route_module.dart`](../../../modules/home/lib/src/feature/routing/home_route_module.dart):

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

Provider has the same shape with `ChangeNotifierProvider(create: (_) => getIt<ProfileProvider>(), child: const ProfilePage())`. A screen backed by an app-wide controller (`LoginPage` and the `@lazySingleton` `AuthProvider`) builds the page directly. The page never adds a second provider ([`03_state_management.md`](03_state_management.md)).

## 5. Register the route contract

Register it in the module with `@LazySingleton(as: ...)`. Never add the route to `app_router.dart` (RULE-20).

**A stack route**, from [`onboarding_route_module.dart`](../../../modules/onboarding/lib/src/feature/routing/onboarding_route_module.dart), which also shows the first-launch contract:

```dart
@LazySingleton(as: IFeatureRouteModule)
class OnboardingFeatureRouteModule implements IFeatureRouteModule {
  @override
  List<RouteBase> get routes => [$onboardingRoute];
}

@LazySingleton(as: IAppEntryLocation)
class OnboardingAppEntryLocation implements IAppEntryLocation {
  @override
  String get path => OnboardingPath.ONBOARDING;
}
```

Use unique paths and avoid overlapping catch-alls: the order between modules is not guaranteed.

**A tab**, from [`home_nav_destination.dart`](../../../modules/home/lib/src/feature/routing/home_nav_destination.dart):

```dart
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

`order` is an ascending sort key, not an index, and must be unique across tabs. `destination` returns a neutral `NavDestination`, so the same tab renders as a bottom-bar item or a rail item. The `dashboard` module builds that chrome from every registered tab through `IDashboardRouteModule` ([`dashboard_route_module_impl.dart`](../../../modules/dashboard/lib/src/feature/routing/dashboard_route_module_impl.dart)) and drops it when fewer than two tabs exist. An app with two or more tabs must compose `dashboard` too, or only the first tab is reachable. Why the chrome changes with the window size: [`11_design_system.md`](11_design_system.md).

## 6. Let other modules navigate to your screen

Module A never imports the screens of module B (RULE-04). Navigation crosses the boundary through an interface in B's `src/api/`, exported by `lib/<id>.dart` (RULE-22). `platform_core` holds no module's navigator.

**1. Declare** — [`auth_navigator.dart`](../../../modules/auth/lib/src/api/navigators/auth_navigator.dart):

```dart
abstract class AuthNavigator {
  void toLogin(BuildContext context);
}
```

One method per route the module owns, and only routes it owns. Export the file from `modules/auth/lib/auth.dart`; that file is hand-written.

**2. Implement it in the owning module** — [`auth_navigator_impl.dart`](../../../modules/auth/lib/src/feature/routing/auth_navigator_impl.dart):

```dart
@LazySingleton(as: AuthNavigator)
class AuthNavigatorImpl implements AuthNavigator {
  @override
  void toLogin(BuildContext context) => const LoginRoute().go(context);
}
```

**3. Call it from any module that lists `auth` in its `dependencies:`:**

```dart
// From any module except the owner: the owner is removable.
getItOrNull<AuthNavigator>()?.toLogin(context);

// Only inside the auth module itself:
getIt<AuthNavigator>().toLogin(context);
```

At the call site:

- Never hardcode a path or call `GoRouter.of(context).go('/auth/login')` to reach another module (RULE-22).
- Pass `BuildContext` from the calling widget. Do not use `NavigatorKeys.*.currentContext` (RULE-23).
- Use `getItOrNull` wherever the call must survive the target module being removed (RULE-12).
- The shell uses no module navigator. A signed-out user goes to `ISignInLocation.path`, a signed-in one to `IPostSignInLocation.path`. `AuthSignInLocation` and `HomePostSignInLocation` contribute them.

## 7. Give a module its own back stack

[`navigator_keys.dart`](../../../platform/core/lib/src/contracts/routing/navigator_keys.dart) holds two fixed keys: `appKey`, the navigator of the shell route that wraps every in-app route, and `rootKey`, the root navigator for a full-screen route that must escape the shell. Ask for `NavigatorKeys.nested('<id>')` only when a module needs its own nested navigator. The shell route and its children must name the same id:

```dart
class CheckoutShellRoute extends ShellRouteData {
  static final $navigatorKey = NavigatorKeys.nested('checkout');
}
```

Tabs inside `StatefulShellRoute` get a branch navigator from GoRouter and need none.

## 8. Generate the routes

```bash
dart run build_runner build --workspace
```

Run it after any change to a route annotation, then restart the app fully.

## 9. Set up deep links

Two link shapes reach the app and land on the same router location:

| Link | Router location |
|:--|:--|
| `https://<WEB_DOMAIN>/settings?tab=2` (Android App Link, iOS universal link) | `/settings?tab=2` |
| `<scheme>://settings?tab=2` (custom scheme; the first segment is in the host position) | `/settings?tab=2` |

The platform hands the URI to `app_links`. `DeeplinkProvider` ([`deeplink_provider.dart`](../../../platform/shell/lib/src/shell/provider/deeplink_provider.dart)) turns it into a location and routes it, only after it checked the session, so never over onboarding or login. A path no module registered lands on `UndefinedRouteWidget`. The location keeps the path, every query parameter and the fragment.

Deep links are on by default per platform. An app turns them off for a platform with `PlatformFacts(deepLinks: false)` in its `AppProfile` (`apps/mobile/lib/app/app_profile.dart` does it for the web and Linux).

**Keep Flutter's own deep linking off.** Since Flutter 3.27 the engine also handles deep links. It would push the URI straight into `GoRouter`, skipping the session check and routing each link twice. Both platforms switch it off:

- Android — `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` in `apps/mobile/android/app/src/main/AndroidManifest.xml`;
- iOS — `FlutterDeepLinkingEnabled` = `false` in `apps/mobile/ios/Runner/Info.plist`.

**Per-flavor values.** One custom scheme per flavor, so dev, staging and prod can be installed side by side:

| Flavor | Custom scheme | Android application id |
|:--|:--|:--|
| `dev` | `codebase-dev` | `com.example.codebase.dev` |
| `staging` | `codebase-stg` | `com.example.codebase.stg` |
| `prod` | `codebase` | `com.example.codebase` |

The scheme is declared twice and the two must agree: `resValue("string", "DEEP_LINK_SCHEME", …)` per flavor in `apps/mobile/android/app/build.gradle.kts`, and the `DEEP_LINK_SCHEME` build setting of each Runner configuration in the iOS project. `WEB_DOMAIN` comes from the flavor's env file (`apps/mobile/env.dev`); the committed files leave it empty, and Android then uses the never-resolving `example.invalid`.

**Android App Links.** `AndroidManifest.xml` declares two `VIEW` intent filters on `MainActivity`: an `https` one with `android:autoVerify="true"` and the host `@string/WEB_DOMAIN`, and a custom-scheme one with `@string/DEEP_LINK_SCHEME`. For verification, serve `https://<WEB_DOMAIN>/.well-known/assetlinks.json` over https, with no redirect, as `application/json`, listing the SHA-256 fingerprint of the key the installed APK is signed with (under Play App Signing, the app signing key from Play Console, not your upload key). Check on a device:

```bash
adb shell pm get-app-links com.example.codebase            # "verified" per domain
adb shell am start -a android.intent.action.VIEW -d "codebase-dev://settings?tab=2"
```

**iOS.** `Info.plist` registers the custom scheme under `CFBundleURLTypes` with `$(DEEP_LINK_SCHEME)`; `xcrun simctl openurl booted "codebase-dev://settings?tab=2"` opens the dev build. Universal links stay off until you own the domain. To turn them on, enable Associated Domains on each App ID, uncomment the `com.apple.developer.associated-domains` block in `apps/mobile/ios/Runner/Runner.entitlements`, build through a flavor scheme, and serve `https://<WEB_DOMAIN>/.well-known/apple-app-site-association` (no extension, `application/json`, no redirect) with one `appIDs` entry per bundle id.

---

## Verify

```bash
dart run build_runner build --workspace   # the *.g.dart route files and DI registrations
flutter analyze                           # No issues found!
dart tools/arch_check/check.dart          # R3, R8, R10
cd apps/mobile && flutter test test/di_smoke_test.dart   # every route module resolves
```

[`app_router_test.dart`](../../../platform/shell/test/shell/app_router_test.dart) shows how to test routing against a real `AppRouter`. For deep links use the `adb` and `xcrun` commands of step 9.

Review checklist:

- [ ] `app_router.dart` untouched
- [ ] Path constants under `utils/`, not `routing/`
- [ ] Controller created in the route's `build()`; the page does not re-wrap
- [ ] Each tab has a unique `order`
- [ ] Cross-module navigation goes through the target module's navigator, from `package:<id>/<id>.dart`
- [ ] `BuildContext` passed from the UI, never taken from `NavigatorKeys`
- [ ] `build_runner` re-run after touching route annotations
- [ ] `flutter_deeplinking_enabled` / `FlutterDeepLinkingEnabled` stay `false`

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `Undefined name '$myRoute'` or a missing `*.g.dart` | `build_runner` has not run since the annotation changed | `dart run build_runner build --workspace` (step 8) |
| The new screen is unreachable; `UndefinedRouteWidget` shows | The route contract is not registered, or the app was hot-reloaded | Check the `@LazySingleton(as: IFeatureRouteModule)` annotation, `build_runner`, then restart fully |
| `Undefined name 'MyNavigator'` in another module | `lib/<id>.dart` does not export it, or the dependency is missing | Add the `export` and the `dependencies:` entry (step 6) |
| Tabs appear in the wrong order, or one replaces another | Two `INavDestinationModule`s share an `order` | Give each tab a unique `order` (step 5) |
| No bottom bar or rail | Fewer than two tabs are registered, or `dashboard` is not composed | Expected below two tabs; otherwise compose `dashboard` (step 5) |
| A deep link opens a screen while signed out, or routes twice | Flutter's own deep linking was turned back on | Restore `flutter_deeplinking_enabled` / `FlutterDeepLinkingEnabled` = `false` (step 9) |
| `pm get-app-links` does not report `verified` | `assetlinks.json` is missing, redirected, or lists the wrong fingerprint | Serve it as in step 9 with the installed APK's signing key |

## Related

- Rules: RULE-04 (no module imports another's internals), RULE-12 (optional lookups), RULE-20 (never edit `app_router.dart`), RULE-21 (controller at the route), RULE-22 (navigators in `src/api/`), RULE-23 (`BuildContext` from the caller), RULE-24 (tabs vs pushed screens) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md) — router assembly and graceful degradation
- [`13_app_composition.md`](13_app_composition.md) — `RouterProfile`, the routing hooks, the per-platform deep-link switch
- [`03_state_management.md`](03_state_management.md) · [`05_di.md`](05_di.md) · [`10_cross_feature.md`](10_cross_feature.md)
