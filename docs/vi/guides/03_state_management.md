<!-- translated-from: docs/en/guides/03_state_management.md@161e838 -->
# State Management

## Mục tiêu

Bạn viết controller của một màn hình ở một trong hai nhánh — Provider hoặc BLoC. Nó được tạo ở route, chạy một use case, hiển thị mọi state và phản ứng với side effect. Xong bước cuối bạn biết các cái bẫy của từng nhánh.

## Điều kiện cần

- Một module có màn hình — [`01_new_feature.md`](01_new_feature.md).
- Một use case để gọi — [`02_new_domain_data.md`](02_new_domain_data.md).
- Hai nhánh khác nhau thế nào, từng hàng một — [`../architecture/02_core.md`](../architecture/02_core.md).

Cả hai nhánh nằm trong `platform_ui` (`platform/ui/lib/src/provider/` và `platform/ui/lib/src/bloc/`). `package:platform_ui/platform_ui.dart` re-export `provider` và `flutter_bloc`.

---

## 1. Chọn nhánh

- **Provider** khi bạn muốn tự động hoá: màn hình CRUD, form, danh sách và chi tiết. `executeOperation` bỏ được nhiều boilerplate thật.
- **BLoC** khi việc mô hình hoá event là giá trị: nhiều trigger rời rạc, luồng event cần replay, hoặc đội đã dùng BLoC sẵn.
- Đừng chọn BLoC rồi mong có đủ bộ máy của Provider. `emitResult` chỉ phủ đường load rồi settle. Hook toàn cục, `errorStateBuilder`, `LoadMoreMixin` và `ensureInitialized` không có tương ứng ở BLoC.

Cả hai sống chung trong một app được: `auth` dùng Provider, `home` dùng BLoC. Bước 2–5 là Provider, bước 6–8 là BLoC, bước 9 áp dụng cho cả hai.

---

## 2. Viết controller Provider

Kế thừa `BaseProvider<T>` và chạy mỗi use case qua `executeOperation`. Từ [`modules/auth/lib/src/feature/provider/auth_provider.dart`](../../../modules/auth/lib/src/feature/provider/auth_provider.dart):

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

`AuthProvider` là `@lazySingleton` vì state phiên sống lâu hơn mọi màn hình. Controller của màn hình là `@injectable` (bước 9). Các callback chia kết quả: `onSuccess` trao dữ liệu đi, `onFailure` phát failure, `errorStateBuilder` phân loại error state mà page đọc.

`OperationConfig` ([`operation_config.dart`](../../../platform/ui/lib/src/provider/management/operation_config.dart)) có `operation`, `onSuccess`, `onFailure`, `showLoading` (mặc định true) và `errorStateBuilder`. `executeOperation` chạy: hook toàn cục `onStart`, một loading state tuỳ chọn, `operation()`, bốn nhánh `Result`, rồi hook toàn cục `onFinish` ở mọi đường. Exception lọt ra khỏi `operation()` là bug, nhưng nó không bao giờ để màn hình kẹt ở `loading`: nó được báo cáo và state settle ở `error` như một `Result.failure`.

**Chuyển kết quả sang type khác.** Khi use case trả `UserEntity` nhưng provider giữ `ProfileViewData`, truyền `convert` cho `executeOperation` (nó không phải field của `OperationConfig`):

```dart
await executeOperation(
  OperationConfig(operation: () => _getUserUseCase(GetUserParams(id: id))),
  convert: (user) => user == null ? null : ProfileViewData.fromUser(user),
);
```

Không có `convert`, kết quả phải sẵn là `T`. Nếu không, build debug fail một `assert`, còn build release settle ở `success` với `data: null`, một màn hình rỗng âm thầm. `onSuccess` nhận giá trị đã convert.

> [!CAUTION]
> `showLoading: true` không phải lúc nào cũng hiện loading. Khi provider đã giữ data, các lần gọi sau bỏ qua loading state, nên refresh giữ nội dung cũ thay vì nháy spinner. Không có cờ để ghi đè. Nếu refresh phải hiện spinner, gọi `updateState(state: const ViewState.loading())` trước, như `AuthProvider.initialize` làm.

## 3. Hiển thị các state của Provider

`ViewState` chỉ là pha (`initial`, `loading`, `success`, `error`, `loadingMore`) và không mang data. Data nằm ở `ViewStateModel<T>`: `provider.viewState.state` là pha còn `provider.viewState.data` là payload. Cả hai ở [`view_state_model.dart`](../../../platform/ui/lib/src/provider/base/view_state_model.dart).

**Ánh xạ failure sang error state riêng.** `ErrorState` mở rộng được. Một module khai báo một union Freezed kế thừa `CustomErrorState` và trả nó từ `errorStateBuilder`. Code thật từ [`auth_error_state.dart`](../../../modules/auth/lib/src/feature/provider/auth_error_state.dart):

```dart
@freezed
abstract class AuthErrorState extends CustomErrorState with _$AuthErrorState {
  const AuthErrorState._();

  const factory AuthErrorState.invalidCredentials() = _InvalidCredentials;

  const factory AuthErrorState.failed({int? code}) = _Failed;
}
```

Error state không mang chữ. `AppFailure.message` là chẩn đoán tiếng Anh và không bao giờ tới màn hình (RULE-34). Màn hình diễn đạt failure từ code của nó bằng `context.l10n.failureMessage(code)`.

**Hiển thị bằng `BaseViewWidget<P, T>`.** Nó select trên một provider và render theo pha:

```dart
BaseViewWidget<ProfileProvider, ProfileViewData>(
  builder: (context, profile, child) => Text(profile.displayName),
  loadingWidget: (context, child) => const MyBrandedSpinner(),
  emptyWidget: (context, child) => const MyEmptyState(),
  onErrorBuilder: (context, profile, message, child) => const MyErrorState(),
)
```

> [!WARNING]
> Bỏ `emptyWidget` là bạn có màn hình trắng: mặc định là `SizedBox.shrink()`. Các mặc định tối giản có chủ ý: package platform không có widget mang thương hiệu của sản phẩm bạn. Hãy truyền `emptyWidget`, `loadingWidget` và `onErrorBuilder` của bạn ở mọi màn hình người dùng thấy. Page mà generator ghi đã truyền sẵn một `onErrorBuilder`.

**Phân trang danh sách.** Mix `LoadMoreMixin<T>` vào provider (`currentPage`, `totalPage`, `nextPage`, `isLoadingMore`, `canLoadMore`) và render bằng `LoadMoreListView<P>`. Mixin chỉ giữ bộ đếm: `ScrollController` của màn hình quyết định khi nào gọi `loadMore()`.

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

## 4. Phản ứng với side effect

Dùng `ProviderStateListener` cho mọi thứ không phải render: toast, điều hướng, dialog. Nó chỉ kích hoạt khi state chuyển thật, trừ một ngoại lệ: một lỗi lặp lại y hệt vẫn được cho qua, nên lần sai mật khẩu thứ hai vẫn tới `onError`. Nếu bạn tự viết `listenWhen`, hãy cho lỗi đi qua:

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

Đây chỉ là minh hoạ; trang đăng nhập thật ([`login_page.dart`](../../../modules/auth/lib/src/feature/pages/login_page.dart)) gọn hơn, vì shell đã hiện failure. Điều hướng qua navigator resolve bằng `getItOrNull`, không bao giờ path hardcode ([`04_routing.md`](04_routing.md)). `MultiProviderStateListener` lồng nhiều listener. `failureMessage` là một extension trong [`failure_message_extension.dart`](../../../platform/ui/lib/src/design_system/extensions/failure_message_extension.dart): code mất kết nối và timeout có câu riêng, HTTP 5xx đọc là máy chủ không khả dụng, còn lại là "something went wrong".

Shell làm cùng việc đó cho phiên mà không cần widget này. [`navigator_wrapper_widget.dart`](../../../platform/shell/lib/src/shell/widgets/navigator_wrapper_widget.dart) lắng nghe `ISessionState` và đi tới `ISignInLocation` hoặc `IPostSignInLocation`; nó không import module nào.

## 5. Chạy setup bất đồng bộ trước

Override `initialize()` cho phần setup phải xong trước khi màn hình tin provider, rồi `await provider.ensureInitialized()`:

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

## 6. Viết BLoC

Kế thừa `BaseBloc<Event, State>`. Từ [`modules/home/lib/src/feature/bloc/home_profile_bloc.dart`](../../../modules/home/lib/src/feature/bloc/home_profile_bloc.dart):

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

Sample này ánh xạ một stream mà module khác phát, nên nó emit bằng tay. Bloc chạy một use case thì settle bằng `emitResult` (bước 7); đó là điều template BLoC của generator ghi ra. Dọn tài nguyên, như `close()` ở trên, là việc của bạn.

**Event là các subclass Freezed private** trong một file `part` (RULE-51), từ [`home_profile_event.dart`](../../../modules/home/lib/src/feature/bloc/home_profile_event.dart):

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

Handler nhận `(event, emit)` và là `async` (RULE-52).

> [!CAUTION]
> Không bao giờ đăng ký closure đồng bộ mà khởi chạy việc async, như `on<E>((event, emit) { _loadAsync(emit); })`. Handler hoàn tất ngay và `emit` đến sau ném `emit was called after an event handler completed normally`. Hãy đăng ký một method reference `async`, như trên. `arch_check` R18 bắt lỗi này.

## 7. Settle một use case bằng `emitResult`

[`result_emitter.dart`](../../../platform/ui/lib/src/bloc/result_emitter.dart) là `executeOperation` của nhánh BLoC. Mix `BlocResultMixin<T>` vào một bloc có state là `BlocViewState<T>` và đưa `emit` của mỗi handler cho `emitResult`:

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

Cubit mix `CubitResultMixin<T>` và gọi `emitResult(() => ...)`. Nó emit gì:

| Kết quả | Được emit |
|:--|:--|
| Trước lời gọi | `loading`, trừ khi `showLoading: false` hoặc một `success` đang hiện |
| `Result.success(data)` | `success(data)`; truyền `convert:` khi payload chưa phải `T` |
| `Result.failure(f)` | `error(f)` |
| `Result.none` / `Result.cancel` | state trước lời gọi; không bao giờ kẹt ở `loading` |
| Operation ném lỗi | `error(ErrorHandler.handleError(e))`, và `addError(e)` để `BlocObserver.onError` thấy |

`onSuccess:` và `onFailure:` chạy sau khi state được emit; dùng chúng cho việc nối tiếp, không phải cho state.

State Freezed tuỳ biến (`BaseBloc<Event, CheckoutState>`) không có helper. Hãy unwrap `Result` bằng tay với `result.when(...)` và cho mọi nhánh kết thúc ở một state cuối, để màn hình không bao giờ kẹt ở spinner.

## 8. Hiển thị state của BLoC

`BlocViewState<T>` ([`bloc_view_state.dart`](../../../platform/ui/lib/src/bloc/bloc_view_state.dart)) có `initial`, `loading`, `success(T data)` và `error(AppFailure)`. Hiển thị bằng `BlocBuilder`:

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

Gửi event bằng `context.read<HomeProfileBloc>().add(const HomeProfileEvent.refreshed())`. Màn hình có nhu cầu phong phú hơn thì tự khai báo state Freezed trong một part `_state.dart`.

---

## 9. Đăng ký controller và tạo nó ở route

| Loại controller | Annotation | Vì sao |
|:--|:--|:--|
| Controller của màn hình | `@injectable` (factory) | Instance mới cho mỗi màn hình, dispose khi route pop |
| Controller toàn app | `@lazySingleton` | Sống suốt tiến trình (`AuthProvider`, `ThemeProvider`, `LanguageProvider`, `DeeplinkProvider`) |

Controller của màn hình không bao giờ là singleton (RULE-10): GetIt giữ nó mãi, nên pop màn hình là rò rỉ và lần vào sau hiện state cũ.

Tạo controller ở route, không phải ở page (RULE-21), như trong `HomeRoute.build`:

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

> [!CAUTION]
> Đừng bao đôi. Route đã cung cấp controller rồi, nên page không được tự bao thêm `BlocProvider` hay `ChangeNotifierProvider` khác. Việc đó tạo instance thứ hai: page đọc một cái trong khi event đi vào cái kia.

Controller toàn app không được route bao. Chúng được cung cấp một lần gần gốc app (`AuthTreeWrapper`, một `IAppTreeWrapper`, mount `AuthProvider`) và đọc bằng `context.read`, `Selector` hoặc `Consumer`.

---

## Kiểm tra

```bash
dart run build_runner build --workspace   # event/state Freezed và đăng ký DI
flutter analyze                           # No issues found!
cd modules/<name> && flutter test         # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart   # mọi factory @injectable dựng được
```

Lấy test thật làm mẫu: [`auth_provider_test.dart`](../../../modules/auth/test/feature/auth_provider_test.dart) (provider với fake viết tay), [`home_profile_bloc_test.dart`](../../../modules/home/test/feature/home_profile_bloc_test.dart) (một bloc) và [`result_emitter_test.dart`](../../../platform/ui/test/bloc/result_emitter_test.dart) (`emitResult`).

Checklist review:

- [ ] Chọn nhánh khi đã biết BLoC thiếu gì
- [ ] Bloc `BlocViewState<T>` settle use case qua `emitResult`
- [ ] Controller màn hình là `@injectable`; controller toàn app là `@lazySingleton`
- [ ] Controller tạo trong `build()` của route; page không bao lại
- [ ] Event BLoC là subclass Freezed private dưới `part` / `part of`; handler là `async (event, emit)`
- [ ] `BaseViewWidget` có `emptyWidget` tường minh ở màn hình người dùng thấy
- [ ] Side effect nằm trong listener, không nằm trong `build()`
- [ ] Chữ của failure đến từ `failureMessage(code)`, không bao giờ `failure.message`

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `emit was called after an event handler completed normally` | Closure `on<Event>` đồng bộ khởi chạy việc async | Đăng ký method reference `async (event, emit)` (bước 6) |
| Màn hình trắng sau khi load | Không có `emptyWidget` và data là `null` | Truyền `emptyWidget` cho `BaseViewWidget` (bước 3) |
| Refresh không hiện spinner | `executeOperation` bỏ qua loading khi đã có data | Gọi `updateState(state: const ViewState.loading())` trước (bước 2) |
| State không bao giờ cập nhật trên màn hình | Page tự bao thêm provider thứ hai | Bỏ wrapper của page (bước 9) |
| Dữ liệu cũ khi mở lại màn hình | Controller màn hình là singleton | Đổi sang `@injectable` (bước 9) |
| Lỗi giống hệt lần hai không hiện toast | `listenWhen` lọc các state bằng nhau | Thêm `|| current.isError` (bước 4) |
| Bản release hiện success rỗng | Kết quả không phải `T` và không truyền `convert:` | Truyền `convert:` (bước 2) |
| Test so sánh `BlocViewState` fail dù giá trị nhìn giống nhau | State `const` trong code generic là `BlocViewState<Never>` | Viết type argument: `BlocViewState<T>.loading()` (bước 7) |

## Liên quan

- Luật: RULE-10 (controller màn hình là factory), RULE-11 (inject qua constructor), RULE-21 (tạo ở route), RULE-34 (chữ failure được dịch), RULE-50 (base class), RULE-51 (event Freezed private), RULE-52 (handler async), RULE-53 (`emitResult`) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — so sánh hai nhánh
- [`04_routing.md`](04_routing.md) — nơi controller được tạo
- [`05_di.md`](05_di.md) — scope và thứ tự module
