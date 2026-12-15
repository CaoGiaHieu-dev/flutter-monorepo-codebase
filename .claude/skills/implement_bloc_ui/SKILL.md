---
name: implement_bloc_ui
description: Use when a screen's logic is written with BLoC — "create a bloc", "implement UI logic using BLoC", "listen to bloc state to show a toast or dialog". Covers BaseBloc with private Freezed events (part / part of), BlocViewState<T> settled by emitResult or a custom Freezed state, BlocBuilder / BlocListener with translated errors, the route-level BlocProvider and the bloc's tests. Cubit only when events are unnecessary. For the translated text itself (ARB key, getter) use localize_feature.
---

# Skill: Screen logic with BLoC

Use this skill to give a screen a `BaseBloc` controller: load data through a use case, render loading / success /
error, react to failures.

> **Use [`localize_feature`](../localize_feature/SKILL.md) for** the text a toast, dialog or error state shows; this
> skill decides when it appears. The Provider branch is [`implement_provider_ui`](../implement_provider_ui/SKILL.md).

**Guide:** [`03_state_management.md`](../../../docs/en/guides/03_state_management.md); package notes:
[`platform/ui/docs/bloc.md`](../../../platform/ui/docs/bloc.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-10, RULE-21, RULE-34, RULE-35,
RULE-36, RULE-50, RULE-51, RULE-52, RULE-53, RULE-61. Cite them; do not restate them.

Default is `BaseBloc` + Freezed events. `BaseCubit` only when events are unnecessary (one method, no concurrent
intents); the file stays `*_cubit.dart`. `BaseBloc` / `BaseCubit` are extension points only; the counterpart of
Provider's `executeOperation` is **opt-in**: mix in `BlocResultMixin<T>` (`CubitResultMixin<T>`) when the state is
`BlocViewState<T>` and call `emitResult(emit, () => useCase(params))`
(`platform/ui/lib/src/bloc/result_emitter.dart`).

Paths are inside the module: `modules/<id>/lib/src/…`.

## 1. What the generator gave you

`generate.dart <id> --sm bloc` writes, under `src/feature/`:

- `bloc/<id>_bloc.dart`: an `@injectable` `<Name>Bloc extends BaseBloc<<Name>Event, BlocViewState<<Name>StateData>>
  with BlocResultMixin<<Name>StateData>`, with `part` lines for the event, the state and `.freezed.dart`;
- `bloc/<id>_event.dart` (`part of`): a Freezed event with private subclasses (`= _<Name>Started`);
- `bloc/<id>_state.dart` (`part of`): `<Name>StateData`, a placeholder payload;
- `pages/<id>_page.dart`: a `BlocBuilder` over `BlocViewState<<Name>StateData>`;
- the route that creates the bloc **and dispatches `started`**, and passing tests
  (`test/feature/<id>_page_test.dart`, `<id>_bloc_test.dart`).

Everything below **replaces those placeholders**; keep the file names and the `part` structure.

## 2. Dependencies

`platform_ui` re-exports `flutter_bloc` and holds `LoadingWidget`, `AppOverlay` and `context.l10n`; the generated
module already depends on it and on `platform_core`. The use case and entity are in the same module's
`src/domain/`. Nothing to add.

## 3. Events: private Freezed subclasses

```dart
// product_event.dart
part of 'product_bloc.dart';

@freezed
abstract class ProductEvent with _$ProductEvent {
  const factory ProductEvent.started() = _ProductStarted;
  const factory ProductEvent.refreshed() = _ProductRefreshed;
}
```

The bloc file holds `part 'product_event.dart';`, `part 'product_state.dart';` and `part 'product_bloc.freezed.dart';`
(RULE-51). Handlers are `async (event, emit)` method references (RULE-52, R18); a sync closure that starts async
work ends in "emit was called after an event handler completed normally".

## 4. A bloc that loads through a use case

`BlocViewState<T>` (`platform/ui/lib/src/bloc/bloc_view_state.dart`) has `initial`, `loading`, `success(T data)`,
`error(AppFailure)` and `T? get data`. `emitResult` emits `loading` (skipped once a `success` is on screen),
settles the `Result` into `success` / `error`, restores the previous state on `none` / `cancel` and turns a thrown
error into `error(ErrorHandler.handleError(e))` (RULE-53).

```dart
@injectable
class ProductBloc
    extends BaseBloc<ProductEvent, BlocViewState<List<ProductEntity>>>
    with BlocResultMixin<List<ProductEntity>> {
  ProductBloc(this._getProducts) : super(const BlocViewState.initial()) {
    on<_ProductStarted>(_load);
    on<_ProductRefreshed>(_load);
  }

  final GetProductsUseCase _getProducts;

  Future<void> _load(
    ProductEvent event,
    Emitter<BlocViewState<List<ProductEntity>>> emit,
  ) async => emitResult(emit, () async => _getProducts(const NoParams()));
}
```

When the use case returns another type than the payload, pass `convert:`. The generated `<Name>StateData` is a
placeholder: replace it with your entity and delete `<id>_state.dart` with its `part` line. Generic code writes the
type argument (`BlocViewState<T>.loading()`), or the state is `BlocViewState<Never>` and never compares equal.

Reference sample: `modules/home/lib/src/feature/bloc/home_profile_bloc.dart`, a **stream-mapping** bloc with no
use case; it emits `BlocViewState.success` by hand and reads a nullable `@factoryParam ISessionStatusStream?` that
its route passes with `getItOrNull`.

## 5. A custom Freezed state, unwrapped by hand

For forms and wizards, declare a state in the module and extend `BaseBloc<Event, YourState>`. The state carries the
failure's **code**, not its text (RULE-34):

```dart
@freezed
abstract class CheckoutState with _$CheckoutState {
  const factory CheckoutState({
    @Default([]) List<CartLine> lines,
    @Default(false) bool isSubmitting,
    int? failureCode,
  }) = _CheckoutState;
}
```

Every handler emits a loading state, unwraps `Result<T>` (`success` / `failure` / `none` / `cancel`, `when` is
exhaustive) and ends in a terminal state:

```dart
Future<void> _onSubmitted(
  _CheckoutSubmitted event,
  Emitter<CheckoutState> emit,
) async {
  emit(state.copyWith(isSubmitting: true, failureCode: null));
  final result = await _submit(SubmitParams(lines: state.lines));
  result.when(
    success: (_) => emit(state.copyWith(isSubmitting: false)),
    failure: (f) => emit(state.copyWith(isSubmitting: false, failureCode: f.code)),
    none: () => emit(state.copyWith(isSubmitting: false)),
    cancel: () => emit(state.copyWith(isSubmitting: false)),
  );
}
```

## 6. Render and react

```dart
BlocBuilder<ProductBloc, BlocViewState<List<ProductEntity>>>(
  builder: (context, state) => state.when(
    initial: () => const Center(child: LoadingWidget()),
    loading: () => const Center(child: LoadingWidget()),
    success: (products) => ProductList(products: products),
    // `failure.message` is an English diagnostic, never shown (RULE-34).
    error: (failure) => Center(child: Text(context.l10n.failureMessage(failure.code))),
  ),
)
```

For a side effect (a toast, navigation) use a `BlocListener`, never `build`:

```dart
BlocListener<ProductBloc, BlocViewState<List<ProductEntity>>>(
  listenWhen: (previous, current) => current.maybeWhen(error: (_) => true, orElse: () => false),
  listener: (context, state) => state.maybeWhen(
    error: (failure) => AppOverlay.showToast(content: context.l10n.failureMessage(failure.code)),
    orElse: () {},
  ),
  child: const ProductListContent(),
)
```

A dialog is its own widget class (`*_dialog.dart`, extending `OverlayDialogWidget`, shown with
`AppOverlay.showDialog`, RULE-36); `RetryDialog` is the example. Dispatch with
`context.read<ProductBloc>().add(const ProductEvent.refreshed())`.

## 7. Create it at the route; dispatch the first event in one place

The route creates the bloc; the `Page` never wraps itself in a second `BlocProvider` (RULE-21). The generated route
dispatches the first event:

```dart
create: (context) => getIt<ProductBloc>()..add(const ProductEvent.started()),
```

Dispatch `started` **either** there **or** in the bloc's constructor (`HomeProfileBloc` does), never both. Routes and
factory parameters: [`implement_navigation_route`](../implement_navigation_route/SKILL.md); the `@injectable` rule
(RULE-10): [`implement_dependency_injection`](../implement_dependency_injection/SKILL.md).

## 8. Translated text

Keys in the module's `assets/language/en.arb` **and** `vi.arb`, `cd modules/<id> && flutter gen-l10n`, read through
`context.l10n<Name>` (RULE-34, RULE-35): [`localize_feature`](../localize_feature/SKILL.md).

## 9. Update the tests

Once the bloc takes a use case, the generated tests (`<Name>Bloc()` with no argument) stop compiling. Build the bloc
from the use case over a **hand-written fake** repository (RULE-61), as
`modules/home/test/feature/home_profile_bloc_test.dart` builds its bloc from a fake stream. Keep the fake's data
`const` so the expected state is `const` too (`prefer_const_constructors`):

```dart
class FakeProductRepository implements IProductRepository {
  static const products = [ProductEntity(id: 1, name: 'Pen', price: 2)];

  @override
  Future<Result<List<ProductEntity>>> getProducts() async =>
      const Result.success(products);
}

test('started emits loading, then success', () async {
  final bloc = ProductBloc(GetProductsUseCase(FakeProductRepository()));
  addTearDown(bloc.close);

  bloc.add(const ProductEvent.started());

  await expectLater(
    bloc.stream,
    emitsInOrder([
      const BlocViewState<List<ProductEntity>>.loading(),
      const BlocViewState<List<ProductEntity>>.success(
        FakeProductRepository.products,
      ),
    ]),
  );
});
```

The page test provides a bloc built the same way above the page under `ResponsiveInit`. The generated
`expect(find.text(title), findsNWidgets(2))` counts the title in the app bar **and** the placeholder body: assert the
app bar title once and the fake's data instead.

## Verify

```bash
cd modules/<id> && flutter gen-l10n                      # after ARB edits
dart run build_runner build --workspace                  # events, state and the DI registration
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R18 async handlers, R7 / R20 no raw sizes
cd modules/<id> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # the bloc factory builds from the real graph
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
