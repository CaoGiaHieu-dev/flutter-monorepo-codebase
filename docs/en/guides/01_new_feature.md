# Guide: Create a New Module

## Goal

You add a new area to the app, from an empty folder to a route the app can reach. The worked example is a `profile` module. A module is one package, `modules/<name>/`, with four folders under `lib/src/`: `api`, `domain`, `data`, `feature`. At the end you have:

- a package composed into the apps you chose;
- a route found through DI, never added to `app_router.dart`;
- a controller created at the route;
- the module's own translations;
- a navigator other modules can call without importing your screens.

## Prerequisites

- A working setup — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- New to the repo? Do [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md) first.
- What a module may import — [`../architecture/05_features.md`](../architecture/05_features.md).

---

## 1. Generate the module

```bash
dart tools/module_generator/generate.dart profile --sm provider --route stack
```

| Flag | Values | Default | Meaning |
| :-- | :-- | :-- | :-- |
| `<name>` | `lower_snake_case` | required | The package name and the folder `modules/<name>/` |
| `--sm` | `provider`, `bloc`, `none` | `provider` | How the screen keeps its state ([`03_state_management.md`](03_state_management.md)) |
| `--route` | `stack`, `tab`, `none` | `stack` | A pushed screen, a bottom-nav tab, or no route |
| `--no-ui` | flag | off | Domain and data only: no `feature/` folder, no route |
| `--apps` | `mobile,admin` | every app | The apps that compose the module |
| `--no-build` | flag | off | Write and wire the files, skip `pub get`, `gen-l10n` and `build_runner` |

`--help` prints the same list. The generator exits 1 if `modules/<name>/` already exists. It never overwrites a module.

> [!WARNING]
> Choose `--route tab` only for a real bottom-nav destination (RULE-24). A screen you push on the stack is `--route stack`. A fake tab breaks the dashboard's `order`.

## 2. See what the generator did

The generator:

1. writes the package: `pubspec.yaml`, `lib/<name>.dart`, `lib/di/module.dart`, the four `lib/src/` folders and the l10n files;
2. adds `  - modules/<name>` to the root `pubspec.yaml` `workspace:` list;
3. adds the module to each chosen app: a path dependency in `apps/<id>/pubspec.yaml`, and an import plus one `ExternalModule(...)` line at the end of `_modulesAfter` in `apps/<id>/lib/di/injection.dart`;
4. runs `flutter pub get`, `flutter gen-l10n` and `build_runner`;
5. writes tests that pass as generated: a page test and a provider or bloc test, under `test/feature/`.

> [!IMPORTANT]
> Without `--apps` every app composes the new module, `apps/admin` included. For a module meant for `mobile` only, pass `--apps mobile`. To take a module out of one app afterwards, delete its three lines in that app (the pubspec entry, the import, the `ExternalModule`) and run `flutter pub get`.

Then do by hand what the tool prints: fill in the route, translate `vi.arb`, and run `build_runner` again after you change an annotation. Restart the app fully, because hot reload does not rebuild the DI graph.

## 3. Find your way around the package

```text
modules/profile/
├── assets/language/               en.arb, vi.arb — the module's translations
├── l10n.yaml                      gen-l10n config
├── lib/
│   ├── profile.dart               the public API: exports src/api/** only
│   ├── di/module.dart             @InjectableInit.microPackage()
│   └── src/
│       ├── api/navigators/        profile_navigator.dart — what other modules may call
│       ├── domain/                entities, repositories, usecases, params (pure Dart)
│       ├── data/                  models, data_sources, repositories
│       └── feature/
│           ├── extensions/        l10n_profile_extension.dart — context.l10nProfile
│           ├── gen/language/      gen-l10n output (do not edit)
│           ├── localization/      profile_localization_impl.dart
│           ├── pages/             profile_page.dart
│           ├── provider/          or bloc/ (bloc, event, state)
│           ├── routing/           route, route module or nav destination, navigator impl
│           └── utils/             profile_path.dart — constants this module owns
└── test/{domain,data,feature}/
```

`lib/profile.dart` is hand-written and is the only library another module may import (RULE-04). Add an `export` there only for a contract you want other modules to use. Folder names are singular for the controller (`provider/`, `bloc/`); see [`../reference/02_naming.md`](../reference/02_naming.md). Domain and data are filled in by [`02_new_domain_data.md`](02_new_domain_data.md).

Paths are constants in `utils/` (RULE-09). Edit the generated file, do not make a second one:

```dart
// modules/profile/lib/src/feature/utils/profile_path.dart
class ProfilePath {
  ProfilePath._();

  static const String PROFILE = '/profile';
}
```

It has the same shape as [`modules/home/lib/src/feature/utils/home_path.dart`](../../../modules/home/lib/src/feature/utils/home_path.dart).

## 4. Write the route

The route is a typed `go_router` route. A route module registers it through DI, so the shell finds it without naming it (RULE-20).

**A tab** (`--route tab`) registers an `INavDestinationModule`. Real code from [`modules/home/lib/src/feature/routing/home_nav_destination.dart`](../../../modules/home/lib/src/feature/routing/home_nav_destination.dart):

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

`order` must be unique across tabs. The generator picks 10 above the highest one that exists.

**A stack route** (`--route stack`) registers an `IFeatureRouteModule`, from [`modules/auth/lib/src/feature/routing/auth_feature_route_module.dart`](../../../modules/auth/lib/src/feature/routing/auth_feature_route_module.dart):

```dart
@LazySingleton(as: IFeatureRouteModule)
class AuthFeatureRouteModule implements IFeatureRouteModule {
  @override
  List<RouteBase> get routes => [$loginRoute];
}
```

The typed route itself, parameters, and the other routing contracts: [`04_routing.md`](04_routing.md).

## 5. Create the controller at the route

The route's `build` creates the controller. The page never creates it (RULE-21). From [`modules/home/lib/src/feature/routing/home_route_module.dart`](../../../modules/home/lib/src/feature/routing/home_route_module.dart):

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

A Provider screen has the same shape with `ChangeNotifierProvider(create: (_) => getIt<ProfileProvider>(), child: const ProfilePage())`.

> [!CAUTION]
> Never wrap the controller again inside the page. A second wrapper creates a second instance: the page reads state nothing writes to.

A screen controller is `@injectable`, a factory disposed with the route. Only app-wide controllers (`AuthProvider`, `ThemeProvider`) are `@lazySingleton` (RULE-10). See [`05_di.md`](05_di.md).

## 6. Edit the translations

The module owns its strings. Nothing is added to the shell (RULE-34). The generator already wrote:

- `l10n.yaml` and `assets/language/{en,vi}.arb`, each with one key, `title`;
- `context.l10nProfile`, in `lib/src/feature/extensions/l10n_profile_extension.dart`;
- `ProfileLocalizationImpl`, an `IFeatureLocalization` the shell collects with `getAllOrEmpty`.

Add your keys next to `title`, in `lowerCamelCase` (RULE-35), in both ARB files. The generator copies the English text into `vi.arb`, so translate it. Then regenerate:

```bash
cd modules/profile && flutter gen-l10n
```

For the text of a failed operation use `context.l10n.failureMessage(failure.code)`, never `failure.message` ([`03_state_management.md`](03_state_management.md)). The rest — locale setup, global strings, adding a language — is in [`09_localization_theming.md`](09_localization_theming.md).

## 7. Let other modules reach yours

Another module never imports your `src/`. It calls a navigator that you declare in `src/api/` and export from `lib/profile.dart` (RULE-04, RULE-22). With a route, the generator wrote both halves:

```dart
// modules/profile/lib/src/api/navigators/profile_navigator.dart
abstract class ProfileNavigator {
  void toProfile(BuildContext context);
}
```

```dart
// modules/profile/lib/src/feature/routing/profile_navigator_impl.dart
@LazySingleton(as: ProfileNavigator)
class ProfileNavigatorImpl implements ProfileNavigator {
  @override
  void toProfile(BuildContext context) => const ProfileRoute().go(context);
}
```

Add one method per route you own, in both files. A caller in another module lists `profile` in its `dependencies:`, imports `package:profile/profile.dart`, and calls it with a fallback, because your module can be removed (RULE-12):

```dart
getItOrNull<ProfileNavigator>()?.toProfile(context);
```

Never use a hardcoded path, and pass the `BuildContext` from the calling widget (RULE-23). More patterns: [`10_cross_feature.md`](10_cross_feature.md).

## 8. Regenerate and restart

Run `build_runner` after you add a file, change an annotation or edit a route, then restart the app fully:

```bash
dart run build_runner build --workspace
flutter analyze
```

A module needs no barrel run: `lib/profile.dart` is yours. Only a `platform/<package>` has a generated barrel (RULE-75).

## 9. Remove a module

Use the tool. It deletes `modules/<name>/`, its line in the root `workspace:` list, and its pubspec entry, import and `ExternalModule` line in every app:

```bash
dart tools/sample_cleanup/remove_sample.dart --list          # every module and who depends on it
dart tools/sample_cleanup/remove_sample.dart profile         # dry run, writes nothing
dart tools/sample_cleanup/remove_sample.dart profile --apply
flutter pub get && dart run build_runner build --workspace
```

It refuses a module another module depends on. In the samples, `onboarding` and `settings` depend on `auth`, and `onboarding` depends on `home`; name them together or remove the dependants first. The app keeps running when an optional module is gone, because the shell and the other modules look it up with `getItOrNull` / `getAllOrEmpty` (RULE-12). After removal, run the app's smoke test: it fails if something still needs what you removed.

---

## Verify

```bash
flutter analyze                                           # No issues found!
dart tools/arch_check/check.dart                          # all architecture rules hold
cd modules/profile && flutter test                        # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart    # the whole DI graph builds
dart tools/unused_checker/check_unused_packages.dart      # no unused packages
```

After a DI or dependency change, finish with a debug APK (RULE-77): `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`.

Review checklist:

- [ ] `resolution: workspace` in the module `pubspec.yaml`; every import declared (RULE-06)
- [ ] Constants live in `utils/`
- [ ] Route registered through `IFeatureRouteModule` or `INavDestinationModule`; `app_router.dart` untouched
- [ ] Controller created at the route, page does not re-wrap it; screen controller is `@injectable`
- [ ] No hardcoded user-facing strings; sizes go through `context.w/h/sp/r`
- [ ] Other modules reach yours only through `package:profile/profile.dart`

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| The generator exits 1 | `modules/<name>/` exists, the name is not `lower_snake_case`, or an `--apps` id has no `apps/<id>/pubspec.yaml` | Pick another name or fix the flag (step 1) |
| The module shows up in `apps/admin` | Generated without `--apps` | Delete its pubspec entry, import and `ExternalModule` in that app (step 2) |
| A new route or registration has no effect | Hot reload does not rebuild the DI graph | `build_runner`, then restart fully (step 8) |
| The screen state never updates | The page wraps a second provider | Remove the wrapper from the page (step 5) |
| `context.l10nProfile.<key>` does not exist | `gen-l10n` has not run since the ARB edit | `cd modules/profile && flutter gen-l10n` (step 6) |
| `Undefined name 'ProfileNavigator'` in another module | `lib/profile.dart` does not export it, or the dependency is missing | Add the `export` and the `dependencies:` entry (step 7) |

## Related

- Rules: RULE-04, RULE-05, RULE-09, RULE-10, RULE-12, RULE-16, RULE-20, RULE-21, RULE-22, RULE-23, RULE-24, RULE-34, RULE-35 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md) — this path once, end to end
- [`02_new_domain_data.md`](02_new_domain_data.md) — the domain and data layers of a module
- [`03_state_management.md`](03_state_management.md) · [`04_routing.md`](04_routing.md) · [`05_di.md`](05_di.md)
- [`10_cross_feature.md`](10_cross_feature.md) — talking to other modules
- [`../architecture/05_features.md`](../architecture/05_features.md) — layer rules
