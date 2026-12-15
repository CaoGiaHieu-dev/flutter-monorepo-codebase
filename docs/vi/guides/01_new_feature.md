<!-- translated-from: docs/en/guides/01_new_feature.md@161e838 -->
# Hướng dẫn: Tạo module mới

## Mục tiêu

Bạn thêm một mảng mới vào app, từ thư mục rỗng đến một route mà app truy cập được. Ví dụ xuyên suốt là module `profile`. Một module là một package, `modules/<name>/`, với bốn thư mục dưới `lib/src/`: `api`, `domain`, `data`, `feature`. Xong bước cuối bạn có:

- một package được ghép vào các app bạn chọn;
- một route được tìm qua DI, không bao giờ thêm vào `app_router.dart`;
- một controller được tạo ở route;
- bản dịch riêng của module;
- một navigator để module khác gọi mà không import các màn hình của bạn.

## Điều kiện cần

- Môi trường đã chạy được — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- Mới làm quen repo? Làm [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md) trước.
- Một module được import những gì — [`../architecture/05_features.md`](../architecture/05_features.md).

---

## 1. Sinh module

```bash
dart tools/module_generator/generate.dart profile --sm provider --route stack
```

| Cờ | Giá trị | Mặc định | Ý nghĩa |
| :-- | :-- | :-- | :-- |
| `<name>` | `lower_snake_case` | bắt buộc | Tên package và thư mục `modules/<name>/` |
| `--sm` | `provider`, `bloc`, `none` | `provider` | Màn hình giữ state thế nào ([`03_state_management.md`](03_state_management.md)) |
| `--route` | `stack`, `tab`, `none` | `stack` | Màn hình được push, một tab bottom-nav, hoặc không có route |
| `--no-ui` | cờ | tắt | Chỉ domain và data: không có thư mục `feature/`, không có route |
| `--apps` | `mobile,admin` | mọi app | Các app ghép module |
| `--no-build` | cờ | tắt | Chỉ ghi và nối file, bỏ qua `pub get`, `gen-l10n` và `build_runner` |

`--help` in cùng danh sách. Generator thoát với mã 1 nếu `modules/<name>/` đã tồn tại. Nó không bao giờ ghi đè một module.

> [!WARNING]
> Chỉ chọn `--route tab` cho một đích bottom-nav thật (RULE-24). Màn hình bạn push lên stack là `--route stack`. Tab giả làm hỏng `order` của dashboard.

## 2. Xem generator đã làm gì

Generator:

1. ghi package: `pubspec.yaml`, `lib/<name>.dart`, `lib/di/module.dart`, bốn thư mục `lib/src/` và các file l10n;
2. thêm `  - modules/<name>` vào danh sách `workspace:` của `pubspec.yaml` gốc;
3. thêm module vào từng app được chọn: một path dependency trong `apps/<id>/pubspec.yaml`, cùng một import và một dòng `ExternalModule(...)` ở cuối `_modulesAfter` trong `apps/<id>/lib/di/injection.dart`;
4. chạy `flutter pub get`, `flutter gen-l10n` và `build_runner`;
5. viết các test pass ngay khi sinh: một page test và một provider hoặc bloc test, dưới `test/feature/`.

> [!IMPORTANT]
> Không có `--apps`, mọi app đều ghép module mới, kể cả `apps/admin`. Với module chỉ dành cho `mobile`, truyền `--apps mobile`. Muốn gỡ module khỏi một app sau đó, xoá ba dòng của nó trong app ấy (mục pubspec, import, `ExternalModule`) rồi chạy `flutter pub get`.

Sau đó làm tay những gì tool in ra: điền route, dịch `vi.arb`, và chạy lại `build_runner` khi bạn đổi annotation. Khởi động lại app hoàn toàn, vì hot reload không dựng lại đồ thị DI.

## 3. Làm quen với package

```text
modules/profile/
├── assets/language/               en.arb, vi.arb — bản dịch của module
├── l10n.yaml                      cấu hình gen-l10n
├── lib/
│   ├── profile.dart               API công khai: chỉ export src/api/**
│   ├── di/module.dart             @InjectableInit.microPackage()
│   └── src/
│       ├── api/navigators/        profile_navigator.dart — thứ module khác được gọi
│       ├── domain/                entities, repositories, usecases, params (Dart thuần)
│       ├── data/                  models, data_sources, repositories
│       └── feature/
│           ├── extensions/        l10n_profile_extension.dart — context.l10nProfile
│           ├── gen/language/      đầu ra gen-l10n (không sửa)
│           ├── localization/      profile_localization_impl.dart
│           ├── pages/             profile_page.dart
│           ├── provider/          hoặc bloc/ (bloc, event, state)
│           ├── routing/           route, route module hoặc nav destination, navigator impl
│           └── utils/             profile_path.dart — hằng số module này sở hữu
└── test/{domain,data,feature}/
```

`lib/profile.dart` do bạn viết tay và là library duy nhất mà module khác được import (RULE-04). Chỉ thêm `export` ở đó cho contract bạn muốn module khác dùng. Thư mục của controller ở dạng số ít (`provider/`, `bloc/`); xem [`../reference/02_naming.md`](../reference/02_naming.md). Domain và data được điền ở [`02_new_domain_data.md`](02_new_domain_data.md).

Đường dẫn là hằng số trong `utils/` (RULE-09). Sửa file đã sinh, đừng tạo file thứ hai:

```dart
// modules/profile/lib/src/feature/utils/profile_path.dart
class ProfilePath {
  ProfilePath._();

  static const String PROFILE = '/profile';
}
```

Nó có cùng dạng với [`modules/home/lib/src/feature/utils/home_path.dart`](../../../modules/home/lib/src/feature/utils/home_path.dart).

## 4. Viết route

Route là một route `go_router` có type. Một route module đăng ký nó qua DI, nên shell tìm thấy mà không cần gọi tên (RULE-20).

**Một tab** (`--route tab`) đăng ký một `INavDestinationModule`. Code thật từ [`modules/home/lib/src/feature/routing/home_nav_destination.dart`](../../../modules/home/lib/src/feature/routing/home_nav_destination.dart):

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

`order` phải duy nhất giữa các tab. Generator chọn số lớn hơn 10 so với số cao nhất đang có.

**Một route stack** (`--route stack`) đăng ký một `IFeatureRouteModule`, từ [`modules/auth/lib/src/feature/routing/auth_feature_route_module.dart`](../../../modules/auth/lib/src/feature/routing/auth_feature_route_module.dart):

```dart
@LazySingleton(as: IFeatureRouteModule)
class AuthFeatureRouteModule implements IFeatureRouteModule {
  @override
  List<RouteBase> get routes => [$loginRoute];
}
```

Bản thân route có type, tham số và các contract routing khác: [`04_routing.md`](04_routing.md).

## 5. Tạo controller ở route

`build` của route tạo controller. Page không bao giờ tự tạo (RULE-21). Từ [`modules/home/lib/src/feature/routing/home_route_module.dart`](../../../modules/home/lib/src/feature/routing/home_route_module.dart):

```dart
return BlocProvider(
  create: (_) => getIt<HomeProfileBloc>(
    param1: getItOrNull<ISessionStatusStream>(),
  ),
  child: const HomePage(),
);
```

Màn hình Provider có cùng dạng với `ChangeNotifierProvider(create: (_) => getIt<ProfileProvider>(), child: const ProfilePage())`.

> [!CAUTION]
> Đừng bao controller lần nữa bên trong page. Wrapper thứ hai tạo instance thứ hai: page đọc state mà không ai ghi vào.

Controller của màn hình là `@injectable`, một factory được dispose cùng route. Chỉ controller toàn app (`AuthProvider`, `ThemeProvider`) mới là `@lazySingleton` (RULE-10). Xem [`05_di.md`](05_di.md).

## 6. Sửa bản dịch

Module sở hữu chuỗi của nó. Không thêm gì vào shell (RULE-34). Generator đã ghi sẵn:

- `l10n.yaml` và `assets/language/{en,vi}.arb`, mỗi file một key, `title`;
- `context.l10nProfile`, trong `lib/src/feature/extensions/l10n_profile_extension.dart`;
- `ProfileLocalizationImpl`, một `IFeatureLocalization` mà shell gom bằng `getAllOrEmpty`.

Thêm key của bạn cạnh `title`, dạng `lowerCamelCase` (RULE-35), ở cả hai file ARB. Generator chép nguyên văn bản tiếng Anh vào `vi.arb`, nên hãy dịch nó. Sau đó sinh lại:

```bash
cd modules/profile && flutter gen-l10n
```

Với chữ của một thao tác thất bại, dùng `context.l10n.failureMessage(failure.code)`, không bao giờ `failure.message` ([`03_state_management.md`](03_state_management.md)). Phần còn lại — thiết lập locale, chuỗi toàn cục, thêm ngôn ngữ — nằm ở [`09_localization_theming.md`](09_localization_theming.md).

## 7. Cho module khác chạm tới module của bạn

Module khác không bao giờ import `src/` của bạn. Nó gọi một navigator mà bạn khai báo trong `src/api/` và export từ `lib/profile.dart` (RULE-04, RULE-22). Khi có route, generator ghi sẵn cả hai nửa:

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

Thêm một method cho mỗi route bạn sở hữu, ở cả hai file. Bên gọi ở module khác liệt kê `profile` trong `dependencies:`, import `package:profile/profile.dart`, và gọi kèm fallback, vì module của bạn có thể bị gỡ (RULE-12):

```dart
getItOrNull<ProfileNavigator>()?.toProfile(context);
```

Không bao giờ dùng path hardcode, và truyền `BuildContext` từ widget gọi (RULE-23). Thêm mẫu khác: [`10_cross_feature.md`](10_cross_feature.md).

## 8. Sinh lại và khởi động lại

Chạy `build_runner` sau khi thêm file, đổi annotation hoặc sửa route, rồi khởi động lại app hoàn toàn:

```bash
dart run build_runner build --workspace
flutter analyze
```

Module không cần chạy barrel: `lib/profile.dart` là của bạn. Chỉ `platform/<package>` mới có barrel được sinh (RULE-75).

## 9. Gỡ một module

Dùng tool. Nó xoá `modules/<name>/`, dòng của nó trong danh sách `workspace:` gốc, cùng mục pubspec, import và dòng `ExternalModule` ở mọi app:

```bash
dart tools/sample_cleanup/remove_sample.dart --list          # mọi module và ai phụ thuộc vào nó
dart tools/sample_cleanup/remove_sample.dart profile         # chạy thử, không ghi gì
dart tools/sample_cleanup/remove_sample.dart profile --apply
flutter pub get && dart run build_runner build --workspace
```

Nó từ chối gỡ module mà module khác còn phụ thuộc. Trong các sample, `onboarding` và `settings` phụ thuộc `auth`, còn `onboarding` phụ thuộc `home`; hãy gọi tên chúng cùng nhau hoặc gỡ module phụ thuộc trước. App vẫn chạy khi một module tuỳ chọn biến mất, vì shell và các module khác tra nó bằng `getItOrNull` / `getAllOrEmpty` (RULE-12). Sau khi gỡ, chạy smoke test của app: nó fail nếu còn thứ gì cần cái bạn vừa gỡ.

---

## Kiểm tra

```bash
flutter analyze                                           # No issues found!
dart tools/arch_check/check.dart                          # mọi luật kiến trúc đều giữ
cd modules/profile && flutter test                        # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart    # toàn bộ đồ thị DI dựng được
dart tools/unused_checker/check_unused_packages.dart      # không có package thừa
```

Sau thay đổi DI hoặc dependency, kết thúc bằng debug APK (RULE-77): `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`.

Checklist review:

- [ ] `resolution: workspace` trong `pubspec.yaml` của module; mọi import đều được khai báo (RULE-06)
- [ ] Hằng số nằm trong `utils/`
- [ ] Route đăng ký qua `IFeatureRouteModule` hoặc `INavDestinationModule`; `app_router.dart` không đụng tới
- [ ] Controller tạo ở route, page không bao lại; controller của màn hình là `@injectable`
- [ ] Không có chuỗi hiển thị cho người dùng bị hardcode; kích thước đi qua `context.w/h/sp/r`
- [ ] Module khác chỉ chạm tới module của bạn qua `package:profile/profile.dart`

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| Generator thoát với mã 1 | `modules/<name>/` đã tồn tại, tên không phải `lower_snake_case`, hoặc id trong `--apps` không có `apps/<id>/pubspec.yaml` | Chọn tên khác hoặc sửa cờ (bước 1) |
| Module xuất hiện trong `apps/admin` | Sinh mà không có `--apps` | Xoá mục pubspec, import và `ExternalModule` của nó trong app ấy (bước 2) |
| Route hay đăng ký mới không có tác dụng | Hot reload không dựng lại đồ thị DI | `build_runner`, rồi khởi động lại hoàn toàn (bước 8) |
| State màn hình không bao giờ cập nhật | Page bao thêm provider thứ hai | Bỏ wrapper khỏi page (bước 5) |
| `context.l10nProfile.<key>` không tồn tại | `gen-l10n` chưa chạy từ lần sửa ARB | `cd modules/profile && flutter gen-l10n` (bước 6) |
| `Undefined name 'ProfileNavigator'` ở module khác | `lib/profile.dart` chưa export nó, hoặc thiếu dependency | Thêm `export` và mục `dependencies:` (bước 7) |

## Liên quan

- Luật: RULE-04, RULE-05, RULE-09, RULE-10, RULE-12, RULE-16, RULE-20, RULE-21, RULE-22, RULE-23, RULE-24, RULE-34, RULE-35 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md) — đúng đường này một lần, từ đầu đến cuối
- [`02_new_domain_data.md`](02_new_domain_data.md) — các lớp domain và data của một module
- [`03_state_management.md`](03_state_management.md) · [`04_routing.md`](04_routing.md) · [`05_di.md`](05_di.md)
- [`10_cross_feature.md`](10_cross_feature.md) — nói chuyện với module khác
- [`../architecture/05_features.md`](../architecture/05_features.md) — luật theo lớp
