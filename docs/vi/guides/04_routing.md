<!-- translated-from: docs/en/guides/04_routing.md@161e838 -->
# Routing & Navigation

## Mục tiêu

Bạn thêm một màn hình từ bên trong một module, không đụng tới app shell. Bạn dựng nó thành route có type bằng `go_router_builder`, đăng ký qua DI, và cho module khác điều hướng tới nó qua một interface thay vì path hardcode. Tuỳ chọn, bạn làm cho nó mở được từ deep link.

## Điều kiện cần

- Một module có màn hình — [`01_new_feature.md`](01_new_feature.md).
- Router được lắp từ các đóng góp qua DI thế nào và nó suy giảm ra sao khi thiếu một module — [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md). Tóm tắt: `app_router.dart` chỉ để lắp ráp và không bao giờ gọi tên route của module nào (RULE-20).

---

## 1. Chọn contract routing

Các contract nằm ở `platform/core/lib/src/contracts/routing/`.

| Contract | Dùng cho | Do ai cài đặt |
|:--|:--|:--|
| `IFeatureRouteModule` | Route stack nằm trên app shell. Không có thứ tự: GoRouter khớp theo path | auth, onboarding |
| `INavDestinationModule` | Một tab chính và branch của nó. Sắp theo `order` tăng dần | home, settings |
| `IAppEntryLocation` | Nơi lần chạy đầu bắt đầu, cho đến khi nó được hiện một lần | onboarding |
| `ISignInLocation` | Nơi shell đưa người dùng chưa đăng nhập tới | auth |
| `IPostSignInLocation` | Nơi shell đưa người dùng đã đăng nhập tới | home |
| `IDashboardRouteModule` | Chrome của dashboard (bottom bar hoặc rail) | chỉ `dashboard` |

Chỉ dùng `INavDestinationModule` cho đích bottom-nav thật có back stack riêng. Màn hình bạn push thì thuộc `IFeatureRouteModule` (RULE-24).

Điều app, không phải module, quyết định về router nằm ở `apps/<id>/lib/app/`: `RouterProfile` trong `app_profile.dart` (`entry`: `EntryPolicy.firstLaunch`, `always` hoặc `never`; `fallbackPath`) và, trong `app_hooks.dart`, `ShellHooks.navigatorObservers` và `ShellHooks.redirect`, một guard toàn app. Guard riêng của module nằm trong `redirect` của route nó. Xem [`13_app_composition.md`](13_app_composition.md).

## 2. Thêm hằng số path

Hằng số path nằm trong `utils/` của module, không phải `routing/` (RULE-09). Từ [`auth_path.dart`](../../../modules/auth/lib/src/feature/utils/auth_path.dart):

```dart
class AuthPath {
  AuthPath._();
  static const String LOGIN = '/auth/login';
}
```

## 3. Khai báo route có type

Route là một class có annotation, được sinh vào `*_route_module.g.dart`. Từ [`auth_route_module.dart`](../../../modules/auth/lib/src/feature/routing/auth_route_module.dart):

```dart
@TypedGoRoute<LoginRoute>(path: AuthPath.LOGIN)
class LoginRoute extends GoRouteDataCustom with $LoginRoute {
  const LoginRoute();

  static final $parentNavigatorKey = NavigatorKeys.appKey;

  @override
  Widget build(BuildContext context, GoRouterState state) => const LoginPage();
}
```

Route stack nằm trên navigator của app, nên nó gọi `NavigatorKeys.appKey` làm `$parentNavigatorKey`. Route của tab (`HomeRoute`) không gọi key nào: shell mount nó trong `StatefulShellBranch` riêng của tab. Thêm màn hình bằng thêm class `@TypedGoRoute` trong cùng file và liệt kê getter `$…Route` của chúng trong đóng góp route của module (bước 5).

**Tham số route.** Path parameter là một đoạn `:name` trong hằng số. Mọi field constructor khác là query parameter. `go_router_builder` khớp cả hai theo tên:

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

Điều hướng bằng class có type, `const ProfileDetailRoute(id: '42', tab: 2).go(context)`, không bao giờ tự ghép chuỗi. Controller nhận id qua `@factoryParam` (RULE-11). Factory có `@factoryParam` không nullable là loại duy nhất mà smoke test DI không tự dựng được: liệt kê type của nó trong `_factoriesNeedingArguments` ở `apps/<id>/test/di_smoke_test.dart`, kèm lý do ([`05_di.md`](05_di.md)).

**Hành vi của page.** `GoRouteDataCustom` dựng page giúp bạn trên mọi platform. Nó báo mỗi màn hình cho `IAnalytics` tuỳ chọn và chọn transition của platform. Hai getter đổi page:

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

`canPop` mặc định `true`. `pageKey` mặc định `null` (key riêng của go_router); chỉ trả key ổn định khi một page cần cập nhật tại chỗ. Đừng override `buildPage`.

## 4. Tạo controller trong route

`build()` của route tạo controller của màn hình (RULE-21). BLoC, từ [`home_route_module.dart`](../../../modules/home/lib/src/feature/routing/home_route_module.dart):

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

Provider có cùng dạng với `ChangeNotifierProvider(create: (_) => getIt<ProfileProvider>(), child: const ProfilePage())`. Màn hình dựa trên controller toàn app (`LoginPage` và `AuthProvider` kiểu `@lazySingleton`) dựng page trực tiếp. Page không bao giờ thêm provider thứ hai ([`03_state_management.md`](03_state_management.md)).

## 5. Đăng ký route contract

Đăng ký trong module bằng `@LazySingleton(as: ...)`. Không bao giờ thêm route vào `app_router.dart` (RULE-20).

**Route stack**, từ [`onboarding_route_module.dart`](../../../modules/onboarding/lib/src/feature/routing/onboarding_route_module.dart), file này cũng cho thấy contract của lần chạy đầu:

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

Dùng path duy nhất và tránh catch-all chồng nhau: thứ tự giữa các module không được bảo đảm.

**Một tab**, từ [`home_nav_destination.dart`](../../../modules/home/lib/src/feature/routing/home_nav_destination.dart):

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

`order` là khoá sắp xếp tăng dần, không phải chỉ số, và phải duy nhất giữa các tab. `destination` trả một `NavDestination` trung lập, nên cùng một tab hiển thị được như mục bottom-bar hoặc mục rail. Module `dashboard` dựng chrome đó từ mọi tab đã đăng ký qua `IDashboardRouteModule` ([`dashboard_route_module_impl.dart`](../../../modules/dashboard/lib/src/feature/routing/dashboard_route_module_impl.dart)) và bỏ nó khi có ít hơn hai tab. App có từ hai tab trở lên phải ghép cả `dashboard`, nếu không chỉ tab đầu truy cập được. Vì sao chrome đổi theo cỡ cửa sổ: [`11_design_system.md`](11_design_system.md).

## 6. Cho module khác điều hướng tới màn hình của bạn

Module A không bao giờ import các màn hình của module B (RULE-04). Điều hướng vượt ranh giới qua một interface trong `src/api/` của B, được export bởi `lib/<id>.dart` (RULE-22). `platform_core` không giữ navigator của module nào.

**1. Khai báo** — [`auth_navigator.dart`](../../../modules/auth/lib/src/api/navigators/auth_navigator.dart):

```dart
abstract class AuthNavigator {
  void toLogin(BuildContext context);
}
```

Mỗi route module sở hữu một method, và chỉ route nó sở hữu. Export file từ `modules/auth/lib/auth.dart`; file đó do bạn viết tay.

**2. Cài đặt trong module sở hữu** — [`auth_navigator_impl.dart`](../../../modules/auth/lib/src/feature/routing/auth_navigator_impl.dart):

```dart
@LazySingleton(as: AuthNavigator)
class AuthNavigatorImpl implements AuthNavigator {
  @override
  void toLogin(BuildContext context) => const LoginRoute().go(context);
}
```

**3. Gọi từ bất kỳ module nào liệt kê `auth` trong `dependencies:`:**

```dart
// From any module except the owner: the owner is removable.
getItOrNull<AuthNavigator>()?.toLogin(context);

// Only inside the auth module itself:
getIt<AuthNavigator>().toLogin(context);
```

Tại chỗ gọi:

- Không bao giờ hardcode path hay gọi `GoRouter.of(context).go('/auth/login')` để tới module khác (RULE-22).
- Truyền `BuildContext` từ widget gọi. Không dùng `NavigatorKeys.*.currentContext` (RULE-23).
- Dùng `getItOrNull` ở mọi nơi lời gọi phải sống sót khi module đích bị gỡ (RULE-12).
- Shell không dùng navigator của module nào. Người dùng chưa đăng nhập đi tới `ISignInLocation.path`, người đã đăng nhập tới `IPostSignInLocation.path`. `AuthSignInLocation` và `HomePostSignInLocation` đóng góp chúng.

## 7. Cho module back stack riêng

[`navigator_keys.dart`](../../../platform/core/lib/src/contracts/routing/navigator_keys.dart) giữ hai key cố định: `appKey`, navigator của shell route bao mọi route trong app, và `rootKey`, navigator gốc cho route toàn màn hình phải thoát khỏi shell. Chỉ xin `NavigatorKeys.nested('<id>')` khi module cần navigator lồng riêng. Shell route và các con của nó phải gọi cùng một id:

```dart
class CheckoutShellRoute extends ShellRouteData {
  static final $navigatorKey = NavigatorKeys.nested('checkout');
}
```

Các tab bên trong `StatefulShellRoute` được GoRouter cấp navigator cho branch và không cần gì thêm.

## 8. Sinh các route

```bash
dart run build_runner build --workspace
```

Chạy sau mọi thay đổi ở annotation của route, rồi khởi động lại app hoàn toàn.

## 9. Thiết lập deep link

Hai dạng link tới app và đáp xuống cùng một vị trí router:

| Link | Vị trí router |
|:--|:--|
| `https://<WEB_DOMAIN>/settings?tab=2` (Android App Link, iOS universal link) | `/settings?tab=2` |
| `<scheme>://settings?tab=2` (custom scheme; đoạn đầu nằm ở vị trí host) | `/settings?tab=2` |

Platform đưa URI cho `app_links`. `DeeplinkProvider` ([`deeplink_provider.dart`](../../../platform/shell/lib/src/shell/provider/deeplink_provider.dart)) biến nó thành một location và route tới đó, chỉ sau khi đã kiểm tra phiên, nên không bao giờ đè lên onboarding hay login. Path không module nào đăng ký đáp xuống `UndefinedRouteWidget`. Location giữ path, mọi query parameter và fragment.

Deep link bật sẵn theo từng platform. App tắt nó cho một platform bằng `PlatformFacts(deepLinks: false)` trong `AppProfile` (`apps/mobile/lib/app/app_profile.dart` làm vậy cho web và Linux).

**Giữ deep linking riêng của Flutter ở trạng thái tắt.** Từ Flutter 3.27 engine cũng xử lý deep link. Nó sẽ đẩy URI thẳng vào `GoRouter`, bỏ qua kiểm tra phiên và route mỗi link hai lần. Cả hai platform đều tắt nó:

- Android — `<meta-data android:name="flutter_deeplinking_enabled" android:value="false" />` trong `apps/mobile/android/app/src/main/AndroidManifest.xml`;
- iOS — `FlutterDeepLinkingEnabled` = `false` trong `apps/mobile/ios/Runner/Info.plist`.

**Giá trị theo flavor.** Mỗi flavor một custom scheme, để dev, staging và prod cài song song được:

| Flavor | Custom scheme | Android application id |
|:--|:--|:--|
| `dev` | `codebase-dev` | `com.example.codebase.dev` |
| `staging` | `codebase-stg` | `com.example.codebase.stg` |
| `prod` | `codebase` | `com.example.codebase` |

Scheme được khai báo hai nơi và hai nơi phải khớp: `resValue("string", "DEEP_LINK_SCHEME", …)` theo flavor trong `apps/mobile/android/app/build.gradle.kts`, và build setting `DEEP_LINK_SCHEME` của mỗi cấu hình Runner trong project iOS. `WEB_DOMAIN` đến từ file env của flavor (`apps/mobile/env.dev`); các file được commit để trống, và Android khi đó dùng `example.invalid` không bao giờ resolve.

**Android App Links.** `AndroidManifest.xml` khai báo hai intent filter `VIEW` trên `MainActivity`: một cái `https` với `android:autoVerify="true"` và host `@string/WEB_DOMAIN`, một cái custom-scheme với `@string/DEEP_LINK_SCHEME`. Để xác minh, phục vụ `https://<WEB_DOMAIN>/.well-known/assetlinks.json` qua https, không redirect, dạng `application/json`, liệt kê vân tay SHA-256 của khoá ký APK đã cài (với Play App Signing là khoá app signing trong Play Console, không phải upload key). Kiểm tra trên thiết bị:

```bash
adb shell pm get-app-links com.example.codebase            # "verified" per domain
adb shell am start -a android.intent.action.VIEW -d "codebase-dev://settings?tab=2"
```

**iOS.** `Info.plist` đăng ký custom scheme dưới `CFBundleURLTypes` với `$(DEEP_LINK_SCHEME)`; `xcrun simctl openurl booted "codebase-dev://settings?tab=2"` mở bản dev. Universal link giữ tắt cho tới khi bạn sở hữu domain. Để bật, kích hoạt Associated Domains trên từng App ID, bỏ comment khối `com.apple.developer.associated-domains` trong `apps/mobile/ios/Runner/Runner.entitlements`, build qua một flavor scheme, và phục vụ `https://<WEB_DOMAIN>/.well-known/apple-app-site-association` (không đuôi file, `application/json`, không redirect) với một mục `appIDs` cho mỗi bundle id.

---

## Kiểm tra

```bash
dart run build_runner build --workspace   # các file route *.g.dart và đăng ký DI
flutter analyze                           # No issues found!
dart tools/arch_check/check.dart          # R3, R8, R10
cd apps/mobile && flutter test test/di_smoke_test.dart   # mọi route module đều resolve
```

[`app_router_test.dart`](../../../platform/shell/test/shell/app_router_test.dart) cho thấy cách test routing với một `AppRouter` thật. Với deep link dùng các lệnh `adb` và `xcrun` ở bước 9.

Checklist review:

- [ ] `app_router.dart` không đụng tới
- [ ] Hằng số path dưới `utils/`, không phải `routing/`
- [ ] Controller tạo trong `build()` của route; page không bao lại
- [ ] Mỗi tab có `order` duy nhất
- [ ] Điều hướng giữa module đi qua navigator của module đích, từ `package:<id>/<id>.dart`
- [ ] `BuildContext` truyền từ UI, không bao giờ lấy từ `NavigatorKeys`
- [ ] Chạy lại `build_runner` sau khi đụng annotation của route
- [ ] `flutter_deeplinking_enabled` / `FlutterDeepLinkingEnabled` giữ `false`

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `Undefined name '$myRoute'` hoặc thiếu `*.g.dart` | `build_runner` chưa chạy từ lúc annotation đổi | `dart run build_runner build --workspace` (bước 8) |
| Màn hình mới không tới được; hiện `UndefinedRouteWidget` | Route contract chưa đăng ký, hoặc app bị hot reload | Kiểm tra annotation `@LazySingleton(as: IFeatureRouteModule)`, `build_runner`, rồi khởi động lại hoàn toàn |
| `Undefined name 'MyNavigator'` ở module khác | `lib/<id>.dart` chưa export nó, hoặc thiếu dependency | Thêm `export` và mục `dependencies:` (bước 6) |
| Tab xuất hiện sai thứ tự, hoặc cái này đè cái kia | Hai `INavDestinationModule` trùng `order` | Cho mỗi tab một `order` duy nhất (bước 5) |
| Không có bottom bar hay rail | Có ít hơn hai tab đăng ký, hoặc chưa ghép `dashboard` | Bình thường khi dưới hai tab; nếu không thì ghép `dashboard` (bước 5) |
| Deep link mở màn hình khi chưa đăng nhập, hoặc route hai lần | Deep linking riêng của Flutter bị bật lại | Khôi phục `flutter_deeplinking_enabled` / `FlutterDeepLinkingEnabled` = `false` (bước 9) |
| `pm get-app-links` không báo `verified` | `assetlinks.json` thiếu, bị redirect, hoặc ghi sai vân tay | Phục vụ như bước 9 với khoá ký của APK đã cài |

## Liên quan

- Luật: RULE-04 (module không import nội bộ module khác), RULE-12 (tra cứu tuỳ chọn), RULE-20 (không sửa `app_router.dart`), RULE-21 (controller ở route), RULE-22 (navigator trong `src/api/`), RULE-23 (`BuildContext` từ bên gọi), RULE-24 (tab so với màn hình push) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md) — lắp ráp router và suy giảm êm
- [`13_app_composition.md`](13_app_composition.md) — `RouterProfile`, các hook routing, công tắc deep link theo platform
- [`03_state_management.md`](03_state_management.md) · [`05_di.md`](05_di.md) · [`10_cross_feature.md`](10_cross_feature.md)
