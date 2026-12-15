# State Management

## Goal

You write a screen controller in either branch — Provider or BLoC. It is created at the route, runs a use case, renders every state and reacts to side effects. At the end you know the traps of each branch.

## Prerequisites

- A module with a screen — [`01_new_feature.md`](01_new_feature.md).
- A use case to call — [`02_new_domain_data.md`](02_new_domain_data.md).
- How the two branches differ, row by row — [`../architecture/02_core.md`](../architecture/02_core.md).

Both branches live in `platform_ui` (`platform/ui/lib/src/provider/` and `platform/ui/lib/src/bloc/`). `package:platform_ui/platform_ui.dart` re-exports `provider` and `flutter_bloc`.

---

## 1. Choose a branch

- **Provider** when you want the automation: CRUD screens, forms, list and detail. `executeOperation` removes real boilerplate.
- **BLoC** when event modelling is the value: many discrete triggers, replayable event streams, or a team that already uses BLoC.
- Do not pick BLoC expecting all of Provider's machinery. `emitResult` covers the load-then-settle path. Global hooks, `errorStateBuilder`, `LoadMoreMixin` and `ensureInitialized` have no BLoC counterpart.

Both can live in one app: `auth` uses Provider, `home` uses BLoC. Steps 2–5 are Provider, steps 6–8 are BLoC, step 9 is both.

---

## 2. Write a Provider controller

Extend `BaseProvider<T>` and run each use case through `executeOperation`. From [`modules/auth/lib/src/feature/provider/auth_provider.dart`](../../../modules/auth/lib/src/feature/provider/auth_provider.dart):

```dart
@lazySingleton
class AuthProvider extends BaseProvider<UserEntity>
    implements ISessionState, ISessionRefreshListenable {
  AuthProvider(this._loginUseCase, this._repository, this._authStream);

  Future<void> login(String email, String password) async {
    if (isLoading) return; // one sign-in at a time
    await executeOperation(
      OperationConfig(
        operation: () =>
            _loginUseCase(LoginParams(email: email, password: password)),
        onSuccess: _authStream.updateAuthStatus,
        onFailure: (failure) => _failures.add(/* a SessionFailure */),
        errorStateBuilder: mapAuthFailure,
      ),
    );
  }
}
```

`AuthProvider` is `@lazySingleton` because session state outlives any screen. A screen controller is `@injectable` (step 9). The callbacks split the outcome: `onSuccess` hands over the data, `onFailure` publishes the failure, `errorStateBuilder` classifies the error state the page reads.

`OperationConfig` ([`operation_config.dart`](../../../platform/ui/lib/src/provider/management/operation_config.dart)) has `operation`, `onSuccess`, `onFailure`, `showLoading` (default true) and `errorStateBuilder`. `executeOperation` runs: the global `onStart` hook, an optional loading state, `operation()`, the four `Result` branches, then the global `onFinish` hook on every path. An exception that escapes `operation()` is a bug, but it never leaves the screen on `loading`: it is reported and the state settles on `error` like a `Result.failure`.

**Convert a result of another type.** When the use case returns a `UserEntity` but the provider holds a `ProfileViewData`, pass `convert` to `executeOperation` (it is not a field of `OperationConfig`):

```dart
await executeOperation(
  OperationConfig(operation: () => _getUserUseCase(GetUserParams(id: id))),
  convert: (user) => user == null ? null : ProfileViewData.fromUser(user),
);
```

Without `convert`, the result must already be a `T`. If it is not, debug builds fail an `assert`, and release builds settle on `success` with `data: null`, a silently empty screen. `onSuccess` receives the converted value.

> [!CAUTION]
> `showLoading: true` does not always show loading. Once the provider holds data, later calls skip the loading state, so a refresh keeps the stale content instead of flashing a spinner. There is no flag to override it. If a refresh must show a spinner, call `updateState(state: const ViewState.loading())` first, as `AuthProvider.initialize` does.

## 3. Render the Provider states

`ViewState` is only the phase (`initial`, `loading`, `success`, `error`, `loadingMore`) and carries no data. The data lives on `ViewStateModel<T>`: `provider.viewState.state` is the phase and `provider.viewState.data` is the payload. Both are in [`view_state_model.dart`](../../../platform/ui/lib/src/provider/base/view_state_model.dart).

**Map a failure to your own error state.** An `ErrorState` is extensible. A module declares a Freezed union that extends `CustomErrorState` and returns it from `errorStateBuilder`. Real code from [`auth_error_state.dart`](../../../modules/auth/lib/src/feature/provider/auth_error_state.dart):

```dart
@freezed
abstract class AuthErrorState extends CustomErrorState with _$AuthErrorState {
  const AuthErrorState._();

  const factory AuthErrorState.invalidCredentials() = _InvalidCredentials;

  const factory AuthErrorState.failed({int? code}) = _Failed;
}
```

The error state carries no text. `AppFailure.message` is an English diagnostic and never reaches the screen (RULE-34). The screen words a failure from its code with `context.l10n.failureMessage(code)`.

**Render with `BaseViewWidget<P, T>`.** It selects on one provider and renders per phase:

```dart
BaseViewWidget<ProfileProvider, ProfileViewData>(
  builder: (context, profile, child) => Text(profile.displayName),
  loadingWidget: (context, child) => const MyBrandedSpinner(),
  emptyWidget: (context, child) => const MyEmptyState(),
  onErrorBuilder: (context, profile, message, child) => const MyErrorState(),
)
```

> [!WARNING]
> Omit `emptyWidget` and you get a blank screen: the default is `SizedBox.shrink()`. The defaults are minimal on purpose: a platform package has no branded widgets of your product. Pass your own `emptyWidget`, `loadingWidget` and `onErrorBuilder` on any user-facing screen. The page the generator writes already passes an `onErrorBuilder`.

**Page through a list.** Mix `LoadMoreMixin<T>` into the provider (`currentPage`, `totalPage`, `nextPage`, `isLoadingMore`, `canLoadMore`) and render with `LoadMoreListView<P>`. The mixin only holds the counters: the screen's `ScrollController` decides when to call `loadMore()`.

```dart
@injectable
class OrdersProvider extends BaseProvider<List<OrderEntity>>
    with LoadMoreMixin<List<OrderEntity>> {
  OrdersProvider(this._getOrders);

  final GetOrdersUseCase _getOrders;

  Future<void> loadMore() async {
    if (!canLoadMore) return;
    isLoadingMore = true;
    try {
      await _load(nextPage);
    } finally {
      isLoadingMore = false;
    }
  }
}
```

## 4. React to side effects

Use `ProviderStateListener` for anything that is not rendering: toasts, navigation, dialogs. It fires only on real state transitions, with one exception: a repeated identical error is passed through, so a second wrong password still reaches `onError`. If you write a `listenWhen`, let errors through:

```dart
ProviderStateListener<AuthProvider, UserEntity>(
  listenWhen: (previous, current) =>
      (previous.state != current.state || current.isError) &&
      (current.isSuccess || current.isError),
  onError: (context, error, message) {
    if (error is AuthErrorState) {
      AppOverlay.showToast(
        content: error.when(
          invalidCredentials: () => context.l10n.invalidCredentials,
          failed: (code) => context.l10n.failureMessage(code),
        ),
      );
    }
  },
  onSuccess: (context, data) =>
      getItOrNull<HomeNavigator>()?.toHome(context),
  child: child,
)
```

This is illustrative; the real sign-in page ([`login_page.dart`](../../../modules/auth/lib/src/feature/pages/login_page.dart)) is smaller, because the shell already shows the failure. Navigate through navigators resolved with `getItOrNull`, never a hardcoded path ([`04_routing.md`](04_routing.md)). `MultiProviderStateListener` nests several listeners. `failureMessage` is an extension in [`failure_message_extension.dart`](../../../platform/ui/lib/src/design_system/extensions/failure_message_extension.dart): codes for no connection and timeouts get their own sentence, an HTTP 5xx reads as the server being unavailable, anything else as "something went wrong".

The shell does the same job for the session without this widget. [`navigator_wrapper_widget.dart`](../../../platform/shell/lib/src/shell/widgets/navigator_wrapper_widget.dart) listens to `ISessionState` and goes to `ISignInLocation` or `IPostSignInLocation`; it imports no module.

## 5. Run async setup first

Override `initialize()` for setup that must finish before the screen trusts the provider, then `await provider.ensureInitialized()`:

```dart
@override
Future<void> initialize() async {
  updateState(state: const ViewState.loading());
  final result = await _repository.refreshToken();
  _setUser(result.dataOrNull);
  await super.initialize();
}
```

---

## 6. Write a BLoC

Extend `BaseBloc<Event, State>`. From [`modules/home/lib/src/feature/bloc/home_profile_bloc.dart`](../../../modules/home/lib/src/feature/bloc/home_profile_bloc.dart):

```dart
@injectable
class HomeProfileBloc
    extends BaseBloc<HomeProfileEvent, BlocViewState<SessionPrincipal?>> {
  HomeProfileBloc(@factoryParam this._sessionStatusStream)
    : super(const BlocViewState.initial()) {
    on<_HomeProfileStarted>(_onLoad);
    on<_HomeProfileRefreshed>(_onLoad);
    on<_HomeProfileAuthStatusChanged>(_onAuthStatusChanged);

    add(const HomeProfileEvent.started());
  }

  // …

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
```

This sample maps a stream another module publishes, so it emits by hand. A bloc that runs a use case settles with `emitResult` (step 7); that is what the generator's BLoC template writes. Cleaning up resources, like the `close()` above, is yours.

**Events are private Freezed subclasses** in a `part` file (RULE-51), from [`home_profile_event.dart`](../../../modules/home/lib/src/feature/bloc/home_profile_event.dart):

```dart
part of 'home_profile_bloc.dart';

@freezed
abstract class HomeProfileEvent with _$HomeProfileEvent {
  const factory HomeProfileEvent.started() = _HomeProfileStarted;
  const factory HomeProfileEvent.refreshed() = _HomeProfileRefreshed;
  const factory HomeProfileEvent.authStatusChanged(SessionPrincipal? user) =
      _HomeProfileAuthStatusChanged;
}
```

Handlers take `(event, emit)` and are `async` (RULE-52).

> [!CAUTION]
> Never register a synchronous closure that starts async work, such as `on<E>((event, emit) { _loadAsync(emit); })`. The handler completes at once and the later `emit` throws `emit was called after an event handler completed normally`. Register an `async` method reference, as above. `arch_check` R18 catches it.

## 7. Settle a use case with `emitResult`

[`result_emitter.dart`](../../../platform/ui/lib/src/bloc/result_emitter.dart) is the BLoC branch's `executeOperation`. Mix `BlocResultMixin<T>` into a bloc whose state is `BlocViewState<T>` and hand each handler's `emit` to `emitResult`:

```dart
@injectable
class OrdersBloc extends BaseBloc<OrdersEvent, BlocViewState<List<OrderEntity>>>
    with BlocResultMixin<List<OrderEntity>> {
  OrdersBloc(this._getOrders) : super(const BlocViewState.initial()) {
    on<_OrdersRequested>(_onRequested);
  }

  final GetOrdersUseCase _getOrders;

  Future<void> _onRequested(
    _OrdersRequested event,
    Emitter<BlocViewState<List<OrderEntity>>> emit,
  ) => emitResult(emit, () => _getOrders(const NoParams()));
}
```

A Cubit mixes in `CubitResultMixin<T>` and calls `emitResult(() => ...)`. What it emits:

| Outcome | Emitted |
|:--|:--|
| Before the call | `loading`, unless `showLoading: false` or a `success` is already shown |
| `Result.success(data)` | `success(data)`; pass `convert:` when the payload is not already a `T` |
| `Result.failure(f)` | `error(f)` |
| `Result.none` / `Result.cancel` | the state from before the call; never left stuck on `loading` |
| The operation throws | `error(ErrorHandler.handleError(e))`, and `addError(e)` so `BlocObserver.onError` sees it |

`onSuccess:` and `onFailure:` run after the state was emitted; use them for follow-up work, not for state.

A custom Freezed state (`BaseBloc<Event, CheckoutState>`) gets no helper. Unwrap the `Result` by hand with `result.when(...)` and make every branch end in a terminal state, so the screen is never left on a spinner.

## 8. Render the BLoC state

`BlocViewState<T>` ([`bloc_view_state.dart`](../../../platform/ui/lib/src/bloc/bloc_view_state.dart)) has `initial`, `loading`, `success(T data)` and `error(AppFailure)`. Render it with `BlocBuilder`:

```dart
BlocBuilder<HomeProfileBloc, BlocViewState<SessionPrincipal?>>(
  builder: (context, state) => state.when(
    initial: () => const SizedBox.shrink(),
    loading: () => const Center(child: CircularProgressIndicator.adaptive()),
    success: (user) => Text(user?.displayName ?? ''),
    error: (failure) => Text(context.l10n.failureMessage(failure.code)),
  ),
)
```

Send events with `context.read<HomeProfileBloc>().add(const HomeProfileEvent.refreshed())`. A screen with richer needs declares its own Freezed state in a `_state.dart` part.

---

## 9. Register the controller and create it at the route

| Controller kind | Annotation | Why |
|:--|:--|:--|
| Screen controller | `@injectable` (factory) | A fresh instance per screen, disposed when the route pops |
| App-wide controller | `@lazySingleton` | Lives for the process (`AuthProvider`, `ThemeProvider`, `LanguageProvider`, `DeeplinkProvider`) |

A screen controller is never a singleton (RULE-10): GetIt would hold it forever, so popping the screen leaks it and the next visit shows stale state.

Create the controller in the route, not in the page (RULE-21), as in `HomeRoute.build`:

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

> [!CAUTION]
> Do not double-wrap. The route already provides the controller, so the page must not wrap itself in another `BlocProvider` or `ChangeNotifierProvider`. That makes a second instance: the page reads one while events go to the other.

App-wide controllers are not wrapped by routes. They are provided once near the app root (`AuthTreeWrapper`, an `IAppTreeWrapper`, mounts `AuthProvider`) and read with `context.read`, `Selector` or `Consumer`.

---

## Verify

```bash
dart run build_runner build --workspace   # Freezed events/states and the DI registration
flutter analyze                           # No issues found!
cd modules/<name> && flutter test         # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart   # every @injectable factory builds
```

Model your tests on [`auth_provider_test.dart`](../../../modules/auth/test/feature/auth_provider_test.dart) (a provider with hand-written fakes), [`home_profile_bloc_test.dart`](../../../modules/home/test/feature/home_profile_bloc_test.dart) (a bloc) and [`result_emitter_test.dart`](../../../platform/ui/test/bloc/result_emitter_test.dart) (`emitResult`).

Review checklist:

- [ ] Branch chosen knowing what BLoC lacks
- [ ] A `BlocViewState<T>` bloc settles use cases through `emitResult`
- [ ] Screen controller is `@injectable`; app-wide controller is `@lazySingleton`
- [ ] Controller created in the route's `build()`; the page does not re-wrap
- [ ] BLoC events are private Freezed subclasses under `part` / `part of`; handlers are `async (event, emit)`
- [ ] `BaseViewWidget` has an explicit `emptyWidget` on user-facing screens
- [ ] Side effects live in a listener, not in `build()`
- [ ] Failure text comes from `failureMessage(code)`, never `failure.message`

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `emit was called after an event handler completed normally` | A sync `on<Event>` closure starts async work | Register an `async (event, emit)` method reference (step 6) |
| The screen is blank after loading | No `emptyWidget` and the data is `null` | Pass `emptyWidget` to `BaseViewWidget` (step 3) |
| A refresh shows no spinner | `executeOperation` skips loading once data exists | Call `updateState(state: const ViewState.loading())` first (step 2) |
| State never updates on screen | The page wraps a second provider around itself | Remove the page's wrapper (step 9) |
| Stale data when the screen is opened again | The screen controller is a singleton | Make it `@injectable` (step 9) |
| A second identical error shows no toast | `listenWhen` filters equal states | Add `|| current.isError` (step 4) |
| A release build shows an empty success state | The result is not a `T` and no `convert:` was passed | Pass `convert:` (step 2) |
| A test comparing `BlocViewState` fails although the values look equal | A `const` state in generic code is `BlocViewState<Never>` | Write the type argument: `BlocViewState<T>.loading()` (step 7) |

## Related

- Rules: RULE-10 (screen controllers are factories), RULE-11 (constructor injection), RULE-21 (created at the route), RULE-34 (translated failure text), RULE-50 (base classes), RULE-51 (private Freezed events), RULE-52 (async handlers), RULE-53 (`emitResult`) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — the two branches compared
- [`04_routing.md`](04_routing.md) — where controllers get created
- [`05_di.md`](05_di.md) — scopes and module order
