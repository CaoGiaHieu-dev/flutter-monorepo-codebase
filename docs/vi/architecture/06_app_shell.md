<!-- translated-from: docs/en/architecture/06_app_shell.md@8240431 -->
# App shell

`platform_shell` biến ba file của một app — profile, hook và danh sách DI — thành một app đang chạy. Trang này nói một app chứa gì, trình tự boot, DI được lắp ra sao, shell tìm những hợp đồng nào từ module và chuyện gì xảy ra khi thiếu chúng, và router được dựng thế nào.

---

## 1. Một app chứa gì

Mọi thứ riêng của một app nằm trong `apps/<id>/` (RULE-80). `apps/mobile` và `apps/admin` là hai app đi kèm.

```text
apps/<id>/
  lib/main.dart               runShellApp(profile:, hooks:, configureDependencies:)
  lib/app/app_profile.dart    const AppProfile — app là gì và shell hành xử ra sao với nó
  lib/app/app_hooks.dart      const ShellHooks — code của app tại các điểm cố định khi boot
  lib/di/injection.dart       các package app lắp vào, theo thứ tự DI
  pubspec.yaml                một path dependency tới mỗi package được lắp
  test/di_smoke_test.dart     boot đồ thị DI cho mọi platform đã khai (trừ web) × flavor
  integration_test/boot_test.dart   boot trên thiết bị tới BootStage.shown (RULE-83)
  .gitignore                  /web/, /linux/, … = runner do `composer runners` sinh ra
```

`main.dart` giống nhau ở mọi app:

```dart
// apps/mobile/lib/main.dart
void main() => runShellApp(
  profile: appProfile,
  hooks: appHooks,
  configureDependencies: configureDependencies,
);
```

Một app mới: `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>]`. Hướng dẫn: [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

---

## 2. Trình tự boot

`runShellApp` (`platform/shell/lib/src/shell/bootstrap.dart`) chạy các bước sau trong một zone được bảo vệ:

1. **Hook lỗi.** `FlutterError.onError`, `PlatformDispatcher.onError` và handler của zone đều in lỗi ra, rồi chuyển nó cho `ShellHooks.onError` và cho `IErrorReporter` đã đăng ký, nếu có.
2. **Kiểm tra profile** cho platform và flavor hiện tại. Một vấn đề sẽ dừng boot ở màn hình lỗi trước khi DI chạy:
   - `P01` platform không được khai trong `platforms:`;
   - `P02` flavor không được khai trong `flavors:`;
   - `P03` một `EnvRule` bắt buộc bị rỗng (kiểm ở bản profile và release);
   - `P04` flavor không có quyết định `sslPinning` trên platform có thể ghim;
   - `P05` một platform khai `window` nhưng app không truyền hook `configureWindow`.
3. **Đăng ký profile** và các phần của nó (`AppProfile`, `PlatformFacts`, `RouterProfile`, `NetworkProfile`, …), các hook và `AppRuntime` vào `getIt`, trước DI, để mọi class inject được.
4. `ShellHooks.beforeDependencies` — cho `Firebase.initializeApp`, `Sentry.init` và những thứ tương tự.
5. **Ghim chứng chỉ** được cài (`AppInitializer.initBeforeRunApp`), nên không kết nối nào mở trước nó.
6. **`configureDependencies()`** dựng đồ thị DI.
7. **Splash.** Khi `PlatformFacts.splash == SplashMode.dart` và có `IAppSplashScreen` được đăng ký thì hiển thị nó; nếu không, khung hình đầu bị giữ lại (màn hình khởi động native vẫn hiện).
8. **Khởi tạo**: `AppInitializer.init`, `configureWindow` (desktop), `afterBoot`, rồi chờ khôi phục session nếu có `ISessionState` được đăng ký (tối đa `NetworkProfile.connectTimeout`).
9. **`RootApp`** hiển thị cùng router. Lúc này `debugBootStage()` trả về `BootStage.shown`.

Nếu bất cứ bước nào từ bước 3 trở đi ném lỗi, lỗi được báo đúng một lần và boot kết thúc ở màn hình thất bại có nút thử lại, nút này reset `getIt` và chạy lại boot. Bản release production hiển thị thông báo chung thay vì nội dung lỗi.

### Profile của app

`AppProfile` là một giá trị `const` trong `apps/<id>/lib/app/app_profile.dart`. IDE liệt kê các trường của nó.

| Trường | Bắt buộc | Ý nghĩa |
|:--|:--|:--|
| `id`, `name` | có | id của app (tên thư mục) và tên hiển thị |
| `flavors` | có | các flavor nó build: `{Flavor.dev, Flavor.staging, Flavor.prod}` |
| `platforms` | có | `AppPlatform` → `PlatformFacts`: `splash`, `orientation`, `deepLinks`, `push`, `window`, `secureStorage` |
| `sslPinning` | có | một quyết định cho mỗi flavor: `SslPinning.pinned(leaf, backup)` hoặc `SslPinning.disabled('<reason>')` (RULE-48) |
| `env` | không | các `EnvRule`: một key `--dart-define`, giá trị của nó, các flavor bắt buộc nó |
| `display` | không | kích thước thiết kế, giới hạn cỡ chữ, chính sách co giãn theo lớp cửa sổ |
| `router` | không | chính sách `entry` (lần mở đầu, luôn luôn, không bao giờ) và `fallbackPath` |
| `locale` | không | ngôn ngữ hỗ trợ, ngôn ngữ dự phòng, ngôn ngữ ban đầu |
| `theme` | không | chế độ theme và ghi đè bảng màu |
| `network` | không | timeout, header thêm, `authorizedHosts` |

Khác biệt giữa các platform được đọc từ `PlatformFacts`, không bao giờ từ `Platform.is*` hay `kIsWeb` (RULE-82).

### Hook

`ShellHooks` là một giá trị `const` trong `apps/<id>/lib/app/app_hooks.dart`. Mọi hook đều tuỳ chọn.

| Hook | Chạy khi |
|:--|:--|
| `onError` | mỗi lỗi không được bắt |
| `onNonFatalError` | một failure mà `ErrorHandler` không phân loại được |
| `beforeDependencies` | trước DI; không được resolve từ `getIt` |
| `afterBoot` | sau DI và phần khởi tạo của shell, trước màn hình đầu tiên |
| `navigatorObservers` | một lần, khi router được dựng; thêm cạnh observer riêng của shell |
| `redirect` | mỗi lần điều hướng, trước redirect riêng của route |
| `configureWindow` | một lần, trên platform desktop có khai `window` |

Để báo crash, hoặc truyền `onError`, hoặc đăng ký một `IErrorReporter` trong `lib/` của app (RULE-67).

---

## 3. Dependency injection: `injection.dart`

Mỗi package đăng ký kiểu của chính nó qua `@InjectableInit.microPackage()` trong `lib/di/module.dart` (RULE-15). `lib/di/injection.dart` của app liệt kê các module package đó, theo thứ tự, và được sửa bằng tay (hoặc bởi module generator và `remove_sample`) (RULE-16):

```dart
// apps/mobile/lib/di/injection.dart
const _modulesBefore = [
  ExternalModule(PlatformCorePackageModule),
  ExternalModule(PlatformInfraPackageModule),
];

const _modulesAfter = [
  ExternalModule(PlatformNotificationsPackageModule),
  ExternalModule(PlatformShellPackageModule),
  ExternalModule(PlatformUiPackageModule),
  ExternalModule(AuthPackageModule),
  ExternalModule(CachePackageModule),
  ExternalModule(HomePackageModule),
  // … settings, onboarding, splash, dashboard
];
```

Thứ tự là: core và infra, rồi `lib/` riêng của app (ví dụ `apps/mobile/lib/firebase/firebase_module.dart`), rồi notifications, shell, ui, rồi các module.

Để thêm một module vào app: thêm path dependency trong `pubspec.yaml` của app, import `di/module.module.dart` của module và thêm một dòng `ExternalModule(<Name>PackageModule)`. `dart tools/module_generator/generate.dart <name> --apps <id>` làm cả ba việc.

**Thứ tự có ý nghĩa.** Một `@Singleton` eager được dựng ngay khi đồ thị còn đang đăng ký, nên nó chỉ được inject kiểu mà một module đứng trước đã đăng ký. Dùng `@LazySingleton` trừ khi một kiểu phải tồn tại lúc khởi động (RULE-13). `analyze` không thấy được thứ tự sai; `apps/<id>/test/di_smoke_test.dart` boot đồ thị thật và báo lỗi (RULE-63). Chạy nó sau mọi thay đổi DI:

```bash
cd apps/mobile && flutter test test/di_smoke_test.dart
```

Hướng dẫn: [`../guides/05_di.md`](../guides/05_di.md).

---

## 4. Các hợp đồng tuỳ chọn mà shell resolve

Shell không import module nào (RULE-05). Nó hỏi DI các hợp đồng của `platform_core` bằng `getItOrNull` / `getAllOrEmpty` (RULE-12). App nào không lắp module hiện thực một hợp đồng thì đơn giản là không đăng ký nó, và shell lùi về mặc định:

| Hợp đồng | Dùng cho | Khi không có | Do ai đăng ký |
|:--|:--|:--|:--|
| `IFeatureRouteModule` (nhiều) | route dạng stack | không có route stack | auth, onboarding |
| `INavDestinationModule` (nhiều) | tab điều hướng, sắp theo `order` | một nhánh giữ chỗ rỗng | home, settings |
| `IDashboardRouteModule` | khung bao quanh các tab | tab hiển thị không có khung | dashboard |
| `IAppEntryLocation` | màn hình lần mở đầu | bắt đầu ở vị trí dự phòng | onboarding |
| `ISignInLocation` | nơi người dùng chưa đăng nhập được đưa tới | không chuyển hướng đăng nhập | auth |
| `IPostSignInLocation` | nơi người dùng đã đăng nhập được đưa tới | vị trí dự phòng | home |
| `ISessionState` | khôi phục session, điều hướng đăng nhập/đăng xuất | coi như chưa đăng nhập; không chờ khôi phục | auth |
| `ISessionRefreshListenable` | chạy lại redirect khi session đổi | redirect chỉ chạy khi điều hướng | auth |
| `ISessionGateway` | token và refresh cho HTTP | không token; `401` về thẳng nơi gọi | auth |
| `IAppSplashScreen` | splash bằng Dart | giữ khung hình đầu (splash native) | splash |
| `IAppTreeWrapper` (nhiều) | widget bọc phía trên child của app, theo `order` | không bọc gì | auth |
| `IFeatureLocalization` (nhiều) | delegate bản dịch của một module | chỉ có chuỗi toàn cục | auth, home, onboarding, settings |
| `IErrorReporter` | báo crash | lỗi chỉ được in ra và chuyển cho `onError` | app |
| `IAnalytics` | lượt xem màn hình từ `GoRouteDataCustom` | không có sự kiện màn hình | app |

`ISessionStatusStream` dành cho module lắng nghe session (home); shell không dùng nó.

---

## 5. Lắp ráp router

`AppRouter` (`platform/shell/lib/src/shell/navigation/app_router.dart`) dựng một `GoRouter` từ những gì đã đăng ký. Nó không gọi tên route của feature nào (RULE-20):

```text
GoRouter (rootKey)
└── ShellRoute (appKey) — NavigatorWrapperWidget
    ├── route của mọi IFeatureRouteModule
    └── StatefulShellRoute.indexedStack — IDashboardRouteModule.builder, hoặc các tab trơn
        └── mỗi INavDestinationModule một nhánh, theo order
```

- **Vị trí ban đầu.** Đường dẫn của `IAppEntryLocation` ở lần mở đầu (theo `RouterProfile.entry`), nếu không thì là **vị trí dự phòng**: `RouterProfile.fallbackPath`, nếu không có thì đường dẫn của tab đầu tiên.
- **Redirect.** `ShellHooks.redirect` là guard duy nhất cho toàn app; một route thêm guard riêng trong `GoRouteData.redirect` của nó. `ISessionRefreshListenable` chạy lại chúng khi session đổi.
- **Observer.** Observer route của shell trước, rồi đến `ShellHooks.navigatorObservers`.
- **Navigator key.** `NavigatorKeys.rootKey` và `NavigatorKeys.appKey` nằm trong `platform_core`, để route của module nhắm tới một navigator mà không cần import shell.

### Điều hướng đăng nhập

`NavigatorWrapperWidget` bọc mọi trang được route. Khi boot nó quyết định lần điều hướng đầu tiên (entry → đăng nhập → sau đăng nhập). Sau đó nó lắng nghe `ISessionState`: đăng xuất thì tới `ISignInLocation`, đăng nhập thì tới `IPostSignInLocation` hoặc vị trí dự phòng, và lỗi session thì hiện một toast đã dịch. Hướng dẫn: [`../guides/04_routing.md`](../guides/04_routing.md).

---

## 6. Cây app

`RootApp` dựng `AppMaterialWrapper.router` quanh router. Cùng nhau chúng:

- cung cấp `ThemeProvider` và `LanguageProvider` và dựng lại `MaterialApp` khi một trong hai đổi;
- lần lượt bọc mọi `IAppTreeWrapper` quanh app, theo `order`;
- gom mọi delegate `IFeatureLocalization` đặt trước delegate toàn cục và của Material;
- giới hạn cỡ chữ của hệ điều hành ở `DisplayProfile.textScaleMax` (ít nhất 2×);
- cài `AppOverlay` (hộp thoại, toast, loading) và bỏ focus bàn phím khi chạm ra ngoài.

Phía trên nó, `MainScope` thiết lập kích thước responsive từ `DisplayProfile`.

---

## Liên quan

- [`../guides/13_app_composition.md`](../guides/13_app_composition.md) — đổi profile, hook hay platform; tạo app
- [`../guides/05_di.md`](../guides/05_di.md) — annotation, lỗi "not registered"
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-05, RULE-12, RULE-13, RULE-16, RULE-80, RULE-82, RULE-83
