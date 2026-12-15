---
name: implement_provider_ui
description: Use when a screen's logic is written with Provider — "implement screen logic using Provider", "automate loading/error states", "show a toast or dialog when state changes", "paginate with load-more". Covers BaseProvider<T> with executeOperation, BaseViewWidget rendering, ProviderStateListener side effects, LoadMoreMixin + LoadMoreListView, translated errors and the controller's tests; the route creates the provider. For the translated text itself (ARB key, getter) use localize_feature.
---

# Skill: Screen logic with Provider

Use this skill to give a screen a `BaseProvider<T>` controller: load data through a use case, render loading /
success / empty / error, react to failures, page through a list.

> **Use [`localize_feature`](../localize_feature/SKILL.md) for** the text a toast, dialog or error state shows; this
> skill decides when it appears. The BLoC branch is [`implement_bloc_ui`](../implement_bloc_ui/SKILL.md).

**Guide:** [`03_state_management.md`](../../../docs/en/guides/03_state_management.md); package notes:
[`platform/ui/docs/provider.md`](../../../platform/ui/docs/provider.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-10, RULE-21, RULE-30, RULE-34,
RULE-35, RULE-36, RULE-50, RULE-61. Cite them; do not restate them.

Paths are inside the module: `modules/<id>/lib/src/…`.

## 1. What the generator gave you

`generate.dart <id> --sm provider` writes `src/feature/provider/<id>_provider.dart` (`BaseProvider<Object>` whose
`initialize()` settles a placeholder), `src/feature/pages/<id>_page.dart` (`BaseViewWidget` with an
`onErrorBuilder` showing `somethingWentWrong`), the route that creates the provider, and passing tests
(`test/feature/<id>_page_test.dart`, `<id>_provider_test.dart`). Everything below **replaces those placeholders**.

## 2. Dependencies

The module already depends on `platform_core` and `platform_ui` (providers, `LoadingWidget`, `EmptyWidget`,
`AppOverlay`, tokens, `context.l10n`) — one import each. The use case and entity are in the **same module**
(`src/domain/`), so there is nothing to add. A use case from another module is not reachable: a module reaches
another only through its public library (RULE-04).

## 3. The controller

`BaseProvider<T>` is parameterised with the **domain entity** `T` (`List<ProductEntity>`): `executeOperation` wraps
it in a `ViewStateModel<T>` and drives `loading` / `success` / `error` / `loadingMore`. `ViewState` here is not the
BLoC branch's `BlocViewState<T>`.

```dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_ui/platform_ui.dart';

import '../../domain/entities/product_entity.dart';
import '../../domain/usecases/get_products_usecase.dart';

@injectable
class ProductListProvider extends BaseProvider<List<ProductEntity>> {
  ProductListProvider(this._getProducts);

  final GetProductsUseCase _getProducts;

  // BaseProvider schedules initialize() once after construction. It must be this
  // override: a method named anything else never runs and the page shows loading forever.
  @override
  Future<void> initialize() async {
    await super.initialize();
    await load();
  }

  Future<void> load() => executeOperation(
    OperationConfig(
      operation: () => _getProducts(const NoParams()),
      errorStateBuilder: ProductErrorState.fromFailure,
    ),
  );
}
```

- A use case returning another type than `T` passes `convert:` to `executeOperation`; without it a release build
  ends in `success` with `null` data.
- `executeOperation` emits `loading` only while `data == null`
  (`platform/ui/lib/src/provider/management/operation_executor.dart`). A **refresh** on a populated screen shows no
  spinner; call `updateState(state: const ViewState.loading())` first when one is needed.
- An operation that throws is a bug (repositories return `Result.failure`), but it does not leave the screen on
  `loading`: the executor reports it and settles on `error` through `ErrorHandler.handleError`. Do not wrap
  `executeOperation` in a try/catch.
- `AppFailure.message` is an English diagnostic and never reaches the screen (RULE-34). Carry its `code` in a
  feature error state (a Freezed union extending `CustomErrorState`) and map it with `errorStateBuilder`. Model it
  on `modules/auth/lib/src/feature/provider/auth_error_state.dart` and `AuthProvider.mapAuthFailure`.

## 4. Render with `BaseViewWidget`

(`platform/ui/lib/src/provider/base_view/base_view_widget.dart`)

| State | Renders |
| :--- | :--- |
| `initial` | `initialWidget` → else `loadingWidget` → else the default loading widget |
| `loading` | `loadingWidget` → else the default |
| `error` | `onErrorBuilder(context, data, message, child)`; **without one it falls through** to the success branch, so a first-load error is a blank screen |
| `success` / `loadingMore` | `data == null` → `emptyWidget` (default renders nothing); otherwise `builder(context, data, child)` |

"Empty" means `data == null` only: an empty list arrives in `builder`. So pass `loadingWidget`, `emptyWidget` and
`onErrorBuilder`, and handle `isEmpty` yourself:

```dart
BaseViewWidget<ProductListProvider, List<ProductEntity>>(
  loadingWidget: (context, child) => const LoadingWidget(),
  emptyWidget: (context, child) => const EmptyWidget(),
  // The error text comes from the failure's code, never from `message` (RULE-34).
  onErrorBuilder: (context, products, message, child) =>
      Center(child: Text(context.l10n.somethingWentWrong)),
  builder: (context, products, child) {
    if (products.isEmpty) return const EmptyWidget();
    return ListView.builder(
      itemCount: products.length,
      itemBuilder: (context, index) => Text(products[index].name),
    );
  },
)
```

Sizes, colours and text styles come from the tokens through `context` (RULE-30); the generated page shows the shape
(`AdaptiveContent`, `AppSpacing.lg(context)`, `AppTextStyles.bodyMediumStyle(context)`).

A form or action screen with nothing to render, like `modules/auth/lib/src/feature/pages/login_page.dart`, skips
`BaseViewWidget`: it wraps the button in `Selector<P, bool>` on `isLoading` and runs side effects in a
`ProviderStateListener`. Its `AuthProvider` is a global `@lazySingleton` mounted by an `IAppTreeWrapper`, not at the
route.

## 5. Side effects: `ProviderStateListener`

A toast or navigation is not rendered in `build`. The listener fires on real transitions; a repeated identical
error is passed through, so a `listenWhen` must let errors through (`|| current.isError`):

```dart
ProviderStateListener<ProductListProvider, List<ProductEntity>>(
  onError: (context, error, message) {
    final text = error is ProductErrorState
        ? error.maybeWhen(
            failed: (code) => context.l10n.failureMessage(code),
            orElse: () => context.l10n.somethingWentWrong,
          )
        : context.l10n.somethingWentWrong;
    AppOverlay.showToast(content: text);
  },
  child: const ProductListContent(),
)
```

`AppOverlay.showToast` and the queued `AppOverlay.showDialog` come from `platform_ui`. A dialog is its own widget
class extending `OverlayDialogWidget` (`*_dialog.dart`, RULE-36; `RetryDialog` is the example), never an inline
builder. `MultiProviderStateListener` nests several listeners.

## 6. Paginate with `LoadMoreMixin`

Mix `LoadMoreMixin<T>` into the provider for `currentPage`, `totalPage`, `nextPage`, `isLoadingMore`,
`canLoadMore`; render with `LoadMoreListView<P>` inside `BaseViewWidget`. The mixin holds paging state only; the
screen's `ScrollController` decides when to call `loadMore()`. A full provider + list sample on
`PaginatedEntity<T>` is in [guide 03](../../../docs/en/guides/03_state_management.md).

## 7. Translated text

Every user-facing string is translated (RULE-34, RULE-35): keys in the module's `assets/language/en.arb` **and**
`vi.arb`, `cd modules/<id> && flutter gen-l10n`, read through `context.l10n<Name>`:
[`localize_feature`](../localize_feature/SKILL.md). A generic fault uses `context.l10n.failureMessage(code)`.

## 8. Lifecycle and registration

A screen-scoped provider is an `@injectable` factory (RULE-10), created **at the route**; the `Page` never wraps
itself in a second `ChangeNotifierProvider` (RULE-21): [`implement_navigation_route`](../implement_navigation_route/SKILL.md),
[`implement_dependency_injection`](../implement_dependency_injection/SKILL.md).

## 9. Update the tests

The generated tests build `ProductListProvider()` with no argument, so they stop compiling once the constructor
takes a use case.

- **Provider test:** build it from the use case over a **hand-written fake** repository (RULE-61), as
  `modules/auth/test/feature/auth_provider_test.dart` does: `ProductListProvider(GetProductsUseCase(FakeProductRepository()))`,
  `await provider.ensureInitialized()`, assert `provider.isSuccess` and `provider.data`. Tests import the module's
  own files as `package:<id>/src/…`.
- **Page test:** pump the page under `ResponsiveInit` with a provider that already holds data
  (`ChangeNotifierProvider.value`). The generated `find.text(title)` `findsNWidgets(2)` counts the app bar **and**
  the body; update it once the body no longer repeats the title.
- **Failing-load case:** the generated page test declares `_FailingProvider extends <Name>Provider` and asserts a
  failed first load shows `somethingWentWrong`, never the diagnostic. Give it a constructor that passes a use case
  to `super`, and keep the case.

## Verify

```bash
cd modules/<id> && flutter gen-l10n                      # after ARB edits
dart run build_runner build --workspace                  # the provider's constructor changed
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R5 declared deps, R7 / R20 no raw sizes
cd modules/<id> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # the provider factory builds from the real graph
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
