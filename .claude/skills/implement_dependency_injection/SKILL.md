---
name: implement_dependency_injection
description: Use when registering or wiring anything in GetIt/injectable — "register a service/repository", "inject a provider or bloc", "fix <Type> is not registered", adding a package's DI module to an app, binding a second interface, or choosing @injectable vs @lazySingleton. Covers the annotations, the three traps (eager singleton order, exact-type lookup, getAll that throws), and apps/<id>/lib/di/injection.dart with its ExternalModule lists.
---

# Skill: Implement dependency injection

Use this skill to register a class, wire a package into an app, bind a second interface, or find the cause of
"`<Type>` is not registered".

**Guide:** [`05_di.md`](../../../docs/en/guides/05_di.md) · boot and DI order:
[`06_app_shell.md`](../../../docs/en/architecture/06_app_shell.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-06, RULE-10, RULE-11, RULE-12, RULE-13,
RULE-14, RULE-15, RULE-16, RULE-45, RULE-47, RULE-63, RULE-80. Cite them; do not restate them.

## 1. Choose the annotation

| Class | Annotation |
| :--- | :--- |
| Screen controller (Provider, Bloc, Cubit) | `@injectable` factory (RULE-10) |
| Use case | `@injectable`, a factory |
| Repository, service, data source | `@lazySingleton`; for an interface `@LazySingleton(as: IMyRepository)` |
| Stateless contribution (`IFeatureLocalization`, an action handler) | `@Injectable(as: I…)` |
| Storage owner (holds `StorageValue` fields) | `@lazySingleton` + `@PostConstruct(preResolve: true)` (RULE-45), see [`implement_package_storage`](../implement_package_storage/SKILL.md) |
| Third-party or async object you do not own | a `@module` getter; `@preResolve` only where construction is async |

Prefer `@LazySingleton`. `@Singleton` is **eager**, built while its module registers, and may only depend on types
an earlier module registered (RULE-13). Constructor injection only (RULE-11): no `getIt<T>()` inside a controller,
repository or use case; the lookup sites are a route's `build` and the shell.

## 2. Trap 1: an eager `@Singleton` that depends on a later module

Boot throws `… is not registered inside GetIt`. Make it lazy. `NetworkConfigImpl`
(`platform/shell/lib/src/adapters/network_config_impl.dart`) is the shape to copy: `@LazySingleton(as: NetworkConfig)`
that resolves `ISessionGateway` at call time with `getItOrNull`.

`flutter analyze` cannot see this. Each app's `test/di_smoke_test.dart` boots the real graph for every declared
platform but the web, times every flavor, builds every lazy singleton and every `@injectable` factory
(RULE-63). A failure names the type:

- a factory with a non-nullable `@factoryParam` cannot be built without its screen: list its type with the reason in
  `_factoriesNeedingArguments` in the test, or it fails with `F01`; what a factory throws is `F02`; an entry that
  matches no factory is `F03`;
- a plugin the graph touches during DI (`@preResolve`, `@PostConstruct(preResolve: true)`) needs its test double.

To diagnose, read the generated files after `build_runner`: `apps/<id>/lib/di/injection.config.dart` lists the
order (`…PackageModule().init(gh)` per package); a type's registration and its `gh<Dep>()` calls are in its
package's `lib/di/module.module.dart`.

```bash
grep -n "PackageModule().init" apps/mobile/lib/di/injection.config.dart
grep -rn -A4 "YourType" modules/*/lib/di/module.module.dart platform/*/lib/di/module.module.dart
```

## 3. Trap 2: GetIt does not resolve supertypes

GetIt looks up the **exact** registered type. Registering `AuthProvider` leaves `getItOrNull<ISessionState>()`
returning `null` although `AuthProvider implements ISessionState`, and the shell treats every user as signed out
(RULE-14). Bind each further interface in a `@module`
(`modules/auth/lib/src/feature/di/auth_di_module.dart`):

```dart
@module
abstract class AuthDiModule {
  @lazySingleton
  ISessionState bindISessionState(AuthProvider provider) => provider;

  @lazySingleton
  ISessionRefreshListenable bindISessionRefreshListenable(
    AuthProvider provider,
  ) => provider;
}
```

The parameter is the concrete class, so the upcast is compiler-checked. Match the scope of what you bind.

**Third-party objects go through `@module`.** Never call `SomeSdk.instance` or build `Dio` inside a repository.
`modules/auth/lib/src/data/di/auth_data_di_module.dart` builds the Retrofit client from the shared `Dio`:

```dart
@module
abstract class AuthDataDiModule {
  @lazySingleton
  AuthRemoteDataSource authRemoteDataSource(Dio dio) =>
      AuthRemoteDataSource(dio);
}
```

Async construction uses `@preResolve` (`platform/infra/lib/src/storage/di/storage_di_module.dart`).

## 4. Trap 3: `getAll` throws when nothing is registered

`platform/core/lib/src/kernel/service_locator.dart`:

| Function | Missing registration |
| :--- | :--- |
| `getIt<T>()` | **throws** |
| `getItOrNull<T>()` | returns `null` |
| `getAll<T>()` | **throws** |
| `getAllOrEmpty<T>()` | returns an empty iterable |

A contract implemented only under `modules/` is resolved outside its module with the `…OrNull` / `…OrEmpty`
variants and a fallback, never as a required constructor parameter of an injectable class (RULE-12, R8).

## 5. Add a package to DI and compose it

1. The package has `lib/di/module.dart` with `@InjectableInit.microPackage()` and no arguments (RULE-15); the
   module generator writes it. Annotated classes live under `lib/src/`. Declare every import under
   `dependencies:` (RULE-06).

   ```dart
   import 'package:injectable/injectable.dart';

   @InjectableInit.microPackage()
   void initMicroPackage() {}
   ```

2. Compose it in the app. `apps/<id>/lib/di/injection.dart` is **hand-written** (RULE-16). Add the path dependency
   to `apps/<id>/pubspec.yaml`, import `package:<pkg>/di/module.module.dart` and add one `ExternalModule` line.
   The module generator does all three for a new module.

   ```dart
   const _modulesBefore = [
     ExternalModule(PlatformCorePackageModule),
     ExternalModule(PlatformInfraPackageModule),
   ];

   const _modulesAfter = [
     ExternalModule(PlatformNotificationsPackageModule), // mobile only
     ExternalModule(PlatformShellPackageModule),
     ExternalModule(PlatformUiPackageModule),
     ExternalModule(AuthPackageModule),
     // …one line per module
   ];
   ```

   Order is load-bearing: `_modulesBefore` runs, then the app's own `lib/` registrations (its Firebase options),
   then `_modulesAfter` in list order. `platform_notifications` stays first of the "after" list because its eager
   `PushNotificationService` injects the app's `FirebaseOptions`. Put a new module at the end; a platform package
   only where its eager singletons find what they need. The smoke test proves the order.

3. `dart run build_runner build --workspace`, then **restart**; hot reload does not apply new registrations.

### A type that reads the app's profile

`runShellApp` registers `AppProfile`, `AppPlatform` and each section (`PlatformFacts`, `SslPinningPolicy`,
`RouterProfile`, `LocaleProfile`, `ThemeProfile`, `NetworkProfile`) by exact type **before** the graph
(`platform/core/lib/src/kernel/profile/register_app_profile.dart`). A DI-built class takes the section it needs as
a constructor parameter, optional with a `const` default for a hand-built object:

```dart
@lazySingleton
class MyAdapter {
  MyAdapter([this._network = const NetworkProfile()]);
  final NetworkProfile _network;
}
```

Because sections are registered first, even an eager `@Singleton` may inject one. A new per-app value is a profile
field, never a constant in `platform/` (RULE-80): [`configure_app`](../configure_app/SKILL.md). GetIt keeps the
**first** registration of a type, so an app registration beats a type from `_modulesAfter` and loses to one from
`_modulesBefore`.

### A module that opens a database

A package that opens a database with `@preResolve` runs its collected migrations during its own initialisation, so
every step must be registered first. Inside the package `@Order(1)` on the open guarantees that; across packages
the contributing package must come earlier in the list.
[`implement_package_database`](../implement_package_database/SKILL.md).

## Verify

```bash
dart run build_runner build --workspace
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R5 declared deps, R8 optional lookups, R10
dart tools/unused_checker/check_unused_packages.dart     # declared but never imported
cd apps/mobile && flutter test test/di_smoke_test.dart   # and apps/admin for every app that composes the package
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
