# Guide: Cross-Module Communication

## Goal

Module A needs something from module B. You pick the right one of the six sanctioned models (RULE-25) and wire it so that deleting either module leaves the app running.

## The rule in one paragraph

Another module is reached only through its public library `lib/<id>.dart`, and only from the feature layer (RULE-04, `arch_check` R3). That library exports what is in `lib/src/api/`: navigators, action handlers, builders. Module A adds module B as a path dependency, imports `package:<b>/<b>.dart`, and resolves the contract with `getItOrNull` and a fallback (RULE-12, R8), so the app survives B being removed. Contracts that are not owned by one module and are product-neutral live in `platform_core` (`platform/core/lib/src/contracts/`, RULE-08).

## Prerequisites

- Why contracts look this way, and the anti-patterns to reject: [`../architecture/05_features.md`](../architecture/05_features.md).
- Two modules to connect — [`01_new_feature.md`](01_new_feature.md).

---

## 1. Pick a model

| I need to… | Use | Model |
|:--|:--|:--|
| Run the same business operation as another module | The other module's use case, exported by its `lib/<id>.dart` | 1 |
| Read or write storage, call an API, log | A platform service (`StorageManager`, `Dio`, …) from `platform_infra` | 2 |
| React continuously to another module's state (login, logout) | An agnostic stream: in `platform_core` when product-neutral (the session), else in the owner's `lib/src/api/` | 3 |
| Persist a pure-UI preference (theme, locale) | A `platform_core` storage interface, no domain | 4 |
| Embed a widget only another module can build | A builder interface in the owner's `lib/src/api/` | 5 |
| Trigger a one-shot UI action another module owns (logout) | An action handler in the owner's `lib/src/api/` | 6 |
| Just navigate to another module's screen | A navigator in the owner's `lib/src/api/` — [`04_routing.md`](04_routing.md) | — |

Reach for model 1 or 2 first: they are the cheapest.

## 2. Share a business operation through a use case (model 1)

Use it when two modules perform the same business operation. The owner exports the use case (and the entity and params it needs) from its `lib/<id>.dart`; the consumer depends on the owner and injects it. Keep what you export small: it is that module's public contract.

## 3. Use a platform service (model 2)

Inject `StorageManager`, `Dio`, `IDatabaseHandle<TDb>` and friends from `platform_infra`. Nothing module-specific is involved, so there is no coupling to break — [`06_storage.md`](06_storage.md), [`08_networking.md`](08_networking.md), [`07_database.md`](07_database.md).

## 4. Share continuous state through an agnostic stream (model 3)

Use it when module A must react continuously to state owned by module B, and the two may use different state libraries. In the sample, `auth` uses Provider and `home` uses BLoC; neither may learn the other's tool (RULE-54).

### Declare a neutral interface

`ISessionStatusStream` (`platform/core/lib/src/contracts/session/i_session_status_stream.dart`) carries a value type `platform_core` owns, `SessionPrincipal`, never a domain entity (RULE-08):

```dart
abstract class ISessionStatusStream {
  /// Emits on every session change; `null` means signed out.
  Stream<SessionPrincipal?> get sessionStatusStream;

  /// The principal now, or `null`. A broadcast stream does not replay its
  /// last value, so read this first, then listen.
  SessionPrincipal? get currentUser;
}
```

### Implement it in the owning module

`modules/auth/lib/src/feature/session/auth_status_stream_impl.dart`: a `@singleton` that owns a broadcast `StreamController<SessionPrincipal?>`. `updateAuthStatus(UserEntity?)` is the one place the entity is narrowed to a `SessionPrincipal`; the `@disposeMethod` closes the controller.

### Bind the interface to that same instance

GetIt resolves the exact registered type, so each interface an implementation serves is bound in a `@module` (RULE-14), here `modules/auth/lib/src/feature/di/auth_di_module.dart`:

```dart
@module
abstract class AuthDiModule {
  @singleton
  ISessionStatusStream bindISessionStatusStream(AuthStatusStreamImpl impl) =>
      impl;
}
```

The owner injects `AuthStatusStreamImpl` and writes through it; everyone else reads the read-only interface.

### Consume it from another module

`modules/home/lib/src/feature/bloc/home_profile_bloc.dart` takes the stream as an optional `@factoryParam`, and the route supplies it (`modules/home/lib/src/feature/routing/home_route_module.dart`):

```dart
create: (_) => getIt<HomeProfileBloc>(
  param1: getItOrNull<ISessionStatusStream>(),
),
```

An app composed without `auth` registers no stream, and Home shows the signed-out state. A required constructor parameter would compile, but DI could then not build the bloc at all in a build without auth. The constructor still receives its dependency; only the optional lookup moves to the route. Always cancel the subscription in `close()` / `dispose()`.

## 5. Persist a UI preference without a domain (model 4)

Use it for a preference that never leaves the device, such as theme mode or locale. Domain cannot import Flutter's `ThemeMode` (RULE-03), so the chain skips it: `ThemeProvider` → `IThemeStorage` (`platform/core/lib/src/contracts/i_theme_storage.dart`) → `ThemeStorageImpl` (`platform/shell/lib/src/adapters/theme_storage_impl.dart`) → `StorageValue`. How to write one: [`06_storage.md`](06_storage.md).

## 6. Embed a widget another module builds (model 5)

Use it when module A must render a widget whose content only module B can build. Generic UI belongs in `platform_ui`, not here. Declare the builder in the owner's `lib/src/api/builders/`, export it from `lib/<id>.dart`, implement it in the owner's feature with `@Injectable(as: IProfileCardBuilder)`, and resolve it defensively (illustrative: the template has no `profile` module):

```dart
final builder = getItOrNull<IProfileCardBuilder>();
return builder?.build(context, userId: id) ?? const SizedBox.shrink();
```

## 7. Trigger another module's UI action (model 6)

Use it for a one-shot, UI-bound action another module owns; logout is the canonical case. The contract is `modules/auth/lib/src/api/actions/i_auth_action_handler.dart`, exported by `modules/auth/lib/auth.dart`:

```dart
abstract class IAuthActionHandler {
  /// Signs the user out; the app shell navigates to sign-in on its own.
  Future<void> logout(BuildContext context);
}
```

The implementation is `modules/auth/lib/src/feature/handlers/auth_action_handler_impl.dart`: an `@Injectable(as: IAuthActionHandler)` class named `*ActionHandlerImpl` (RULE-78) that calls `context.read<AuthProvider>().logout()`. `settings` resolves `getItOrNull<IAuthActionHandler>()` and offers the logout row only when it is non-null (`modules/settings/lib/src/feature/pages/settings_page.dart`). It never learns that logout is a Provider call.

## 8. Make every lookup survive the owner's removal

Every consumer of a contract implemented only under `modules/` must tolerate it being absent (RULE-12):

| Situation | Use | Not |
|:--|:--|:--|
| Zero or more implementations | `getAllOrEmpty<T>()` | `getIt.getAll<T>()` |
| Optional single implementation | `getItOrNull<T>()` plus a fallback | `getIt<T>()` |

`getIt<T>()` throws when nothing is registered, so a bare lookup of another module's type is a crash waiting for the day that module is deleted. The shell does this itself: `platform/shell/lib/src/shell/navigation/app_router.dart` builds routes from `getAllOrEmpty<IFeatureRouteModule>()` and falls back to the bare branch widget when no `IDashboardRouteModule` is registered. An empty `SizedBox` there would open the app on a blank screen.

`apps/<id>/lib/di/injection.dart` naming module packages is the composition root's one intentional hard reference. No other app file imports a module (R10), and `platform/shell` cannot (R1).

---

## Verify

```bash
dart tools/arch_check/check.dart                          # R3 (module imports), R8 (optional lookups), R10 (app imports)
cd apps/mobile && flutter test test/di_smoke_test.dart    # contracts resolve from the real graph
dart tools/sample_cleanup/remove_sample.dart <module>     # dry run: does the removal leave the rest consistent?
```

To prove the removal works, drop the owning module (`remove_sample <module> --apply`, or in a scratch branch delete its line from `injection.dart` and its pubspec entry), then `flutter pub get`, `build_runner`, `flutter analyze` and the smoke test. The consumer must still compile and boot.

Review checklist:

- [ ] Another module is imported only as `package:<id>/<id>.dart`, and only from `src/feature`
- [ ] The contract lives in the owner's `lib/src/api/` and is exported by `lib/<id>.dart`, or, if product-neutral, in `platform_core`; it names no domain entity
- [ ] Shared state is a neutral stream, never a Bloc or `ChangeNotifier`
- [ ] Every consumer resolves with `getItOrNull` / `getAllOrEmpty` and has a fallback
- [ ] Subscriptions are cancelled in `close()` / `dispose()`
- [ ] Action handlers are `*ActionHandlerImpl`; navigation uses a navigator, not a handler

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `arch_check` R3 fails on a module import | Importing `package:<b>/src/...`, or from `src/data` or `src/domain` | Import `package:<b>/<b>.dart` from `src/feature`, and export what you need from `lib/<b>.dart` |
| `arch_check` R8 fails | A module-owned contract resolved with `getIt` / `getAll` | Use `getItOrNull` / `getAllOrEmpty` with a fallback |
| The app crashes at boot after a module was removed | A bare `getIt<T>()` or a required constructor parameter needs the removed type | Resolve it optionally, at the route, as a factory param (step 4) |
| A consumer sees no state until the next change | It subscribed to a broadcast stream after the last event | Read `currentUser` first, then listen |
| Every consumer now depends on the auth domain | A `platform_core` contract names a domain entity | Give the contract its own value type, like `SessionPrincipal` |
| A disposed screen keeps reacting | The subscription was never cancelled | Cancel it in `close()` / `dispose()` |

## Related

- Rules: RULE-04, RULE-08, RULE-12, RULE-14, RULE-22, RULE-25, RULE-54 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/05_features.md`](../architecture/05_features.md) — why the contracts look this way
- [`04_routing.md`](04_routing.md) — navigators and route contracts
- [`05_di.md`](05_di.md) — registration scopes, `@module` bindings, ordering
- [`12_module_isolation.md`](12_module_isolation.md) — keeping a module removable
- Skills: `.claude/skills/create_api_package`, `.claude/skills/implement_action_handler`
