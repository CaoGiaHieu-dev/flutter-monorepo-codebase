<!-- translated-from: docs/en/architecture/05_features.md@c3e750c -->
# Tầng Feature

Tầng feature là thứ người dùng nhìn thấy: các trang, controller phía sau chúng, route và bản dịch. Nó nằm trong `modules/<id>/lib/src/feature/`. Ví dụ: `modules/auth/lib/src/feature/` (Provider) và `modules/home/lib/src/feature/` (BLoC).

---

## 1. Những gì đặt ở đây

| Thư mục | Chứa |
|:--|:--|
| `pages/` | mỗi màn hình một widget (`login_page.dart`) |
| `widgets/` | widget chỉ module này dùng |
| `provider/` hoặc `bloc/` | controller của màn hình |
| `routing/` | route có kiểu, và các class đăng ký chúng với shell |
| `utils/` | đường dẫn route (`*_path.dart`) và các hằng số công khai khác (RULE-09) |
| `extensions/`, `localization/` | getter `context.l10n<Name>` và delegate `IFeatureLocalization` |
| `handlers/` | hiện thực các action handler của module |
| `di/` | các class `@module`, khi cần gắn interface bằng tay |

Bản dịch của module nằm ở gốc module: `l10n.yaml` và `assets/language/{en,vi}.arb` (RULE-34, RULE-35).

Một feature import domain của chính nó, `src/api/` của chính nó, các package platform, và `lib/<id>.dart` công khai của module khác. Nó không bao giờ import `src/data/` của chính nó (RULE-04): nó gọi use case, và DI cung cấp repository phía sau.

---

## 2. Feature gắn vào shell ra sao

Shell không bao giờ import module (RULE-05). Một feature góp phần bằng cách đăng ký một hiện thực của hợp đồng trong `platform_core`; shell gom chúng lại bằng `getItOrNull` / `getAllOrEmpty`.

| Muốn thêm… | Đăng ký | Ví dụ |
|:--|:--|:--|
| một route dạng stack | `IFeatureRouteModule` | `modules/auth/lib/src/feature/routing/auth_feature_route_module.dart` |
| một tab điều hướng | `INavDestinationModule` (`order` duy nhất) | `modules/home/lib/src/feature/routing/home_nav_destination.dart` |
| màn hình lần mở đầu | `IAppEntryLocation` | `modules/onboarding/lib/src/feature/routing/onboarding_route_module.dart` |
| nơi người dùng đã đăng nhập được đưa tới | `IPostSignInLocation` | `modules/home/lib/src/feature/routing/home_post_sign_in_location.dart` |
| khung dashboard bao quanh các tab | `IDashboardRouteModule` | `modules/dashboard/lib/src/feature/routing/dashboard_route_module_impl.dart` |
| một widget bọc phía trên child của `MaterialApp` | `IAppTreeWrapper` | `modules/auth/lib/src/feature/app/auth_tree_wrapper.dart` |
| bản dịch của module | `IFeatureLocalization` | `modules/auth/lib/src/feature/localization/auth_localization_impl.dart` |
| splash bằng Dart | `IAppSplashScreen` | `modules/splash/lib/src/feature/app/splash_screen_impl.dart` |

Shell làm gì với từng cái, và khi thiếu từng cái: [06_app_shell.md](06_app_shell.md#4-các-hợp-đồng-tuỳ-chọn-mà-shell-resolve).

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

## 3. Controller được tạo tại route

Controller của màn hình (một `BaseProvider` hoặc `BaseBloc`) là factory `@injectable`, không bao giờ là singleton (RULE-10). Route tạo ra nó, nên nó sống đúng bằng màn hình; trang không bọc nó thêm lần nữa (RULE-21):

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

Ở đây `ISessionStatusStream` là tuỳ chọn: trong app không có `auth` nó là `null` và home hiển thị trạng thái chưa đăng nhập. Route kế thừa `GoRouteDataCustom`, lớp này báo lượt xem màn hình cho `IAnalytics` khi có đăng ký. Provider hay BLoC: [`../guides/03_state_management.md`](../guides/03_state_management.md). Route: [`../guides/04_routing.md`](../guides/04_routing.md).

`AuthProvider` là controller cấp app, không phải controller màn hình: nó là `@lazySingleton` vì nó *chính là* session (`ISessionState`) của cả app (RULE-10 liệt kê các ngoại lệ này).

---

## 4. Dùng một module khác

Một module chỉ lộ cho module khác những gì nó đặt dưới `lib/src/api/` và export từ `lib/<id>.dart`:

```dart
// modules/auth/lib/auth.dart
export 'src/api/actions/i_auth_action_handler.dart';
export 'src/api/navigators/auth_navigator.dart';
```

API chỉ chứa interface — navigator (RULE-22) và action handler (RULE-25). Module sở hữu hiện thực chúng trong feature của nó. Bên dùng khai phụ thuộc vào module trong `pubspec.yaml`, import `package:auth/auth.dart` từ feature của mình, và resolve hợp đồng bằng `getItOrNull`, vì một app có thể lắp bên dùng mà không có bên sở hữu (RULE-12):

```dart
// modules/settings/lib/src/feature/pages/settings_page.dart
final authActions = getItOrNull<IAuthActionHandler>();
```

Hiện tại `settings` dùng `auth`, và `onboarding` dùng `auth` và `home`. Thứ gì module không export thì giữ riêng, và `arch_check` R3 đánh hỏng mọi import vào `src/` của module khác. Hướng dẫn: [`../guides/10_cross_feature.md`](../guides/10_cross_feature.md).

---

## 5. Dashboard chỉ là khung

`modules/dashboard` vẽ phần điều hướng bao quanh các tab: thanh dưới đáy trên cửa sổ hẹp, thanh bên từ cỡ medium trở lên. Nó không biết có những tab nào; nó nhận các `INavDestinationModule` đã đăng ký, sắp theo `order`. Nó không được sở hữu trang, state hay route của một tab. Không có dashboard thì các tab vẫn hiển thị, chỉ không có khung.

---

## 6. Luật UI tóm tắt

- Kích thước qua `context.w/h/sp/r` (RULE-30).
- Mọi chuỗi người dùng đọc lấy từ ARB của module (RULE-34).
- Hộp thoại hay bottom sheet là một class widget riêng (RULE-36).
- Widget dùng lại được đặt trong `platform_ui`, không chép qua lại giữa các module.

---

## Liên quan

- [`../guides/01_new_feature.md`](../guides/01_new_feature.md) — tạo module bằng `dart tools/module_generator/generate.dart <name>`
- [06_app_shell.md](06_app_shell.md) — các phần góp được lắp ráp ra sao
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-04, RULE-10, RULE-12, RULE-21, RULE-22, RULE-25
