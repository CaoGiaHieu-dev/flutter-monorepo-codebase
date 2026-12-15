<!-- translated-from: docs/en/guides/13_app_composition.md@63804d7 -->
# Ghép và cấu hình một app

## Mục tiêu

Bạn đọc được một app, đổi được app là gì và shell xử sự ra sao với nó ngay trong file sở hữu điều đó, thêm hoặc bớt một platform và chứng minh nó khởi động được, và tạo app thứ ba bằng một lệnh.

## Điều kiện cần

- Một checkout đầy đủ build được — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- Shell khởi động thế nào và lấy gì từ app: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).
- Các rule guide này phục vụ: RULE-80 (mọi thứ riêng của app nằm trong `apps/<id>/`), RULE-82 (khác biệt platform đọc từ `PlatformFacts`), RULE-83 (mọi platform đã khai báo đều tái tạo được và khởi động được) — [`../reference/01_rules.md`](../reference/01_rules.md).

---

## 1. Đọc một app trong năm phút

Một app là bốn file Dart thường và một pubspec. Không có gì được sinh ra.

| File | Chứa |
|:--|:--|
| `apps/<id>/lib/app/app_profile.dart` | `const AppProfile appProfile`: app là gì và shell xử sự ra sao với nó |
| `apps/<id>/lib/app/app_hooks.dart` | `const ShellHooks appHooks`: code chạy tại các điểm cố định của quá trình boot |
| `apps/<id>/lib/di/injection.dart` | app ghép những package nào, theo thứ tự DI |
| `apps/<id>/lib/main.dart` | `runShellApp(profile: appProfile, hooks: appHooks, configureDependencies: configureDependencies)` |

Bắt đầu từ `apps/mobile/lib/app/app_profile.dart`: file ngắn và có chú thích. `.gitignore` của app cho biết runner nào được sinh ra (mục 5); `test/di_smoke_test.dart` và `integration_test/boot_test.dart` chứng minh app khởi động được.

## 2. Profile

`AppProfile` (`platform/core/lib/src/kernel/profile/app_profile.dart`) có năm field bắt buộc và năm phần tùy chọn.

| Field | Ý nghĩa |
|:--|:--|
| `id`, `name` | tên thư mục, và tiêu đề hiển thị cho người dùng |
| `flavors` | tập con của `Flavor.dev`, `Flavor.staging`, `Flavor.prod` mà app build |
| `platforms` | `Map<AppPlatform, PlatformFacts>`: app chạy ở đâu và mỗi platform bật gì |
| `sslPinning` | `SslPinningPolicy`: một quyết định cho mỗi flavor |
| `env` | `EnvRule(key:, value: String.fromEnvironment('KEY'), requiredIn: {Flavor.prod})`; boot dừng (`P03`) nếu key bắt buộc để trống |
| `display`, `router`, `locale`, `theme`, `network` | tinh chỉnh tùy chọn; mỗi phần có mặc định |

`PlatformFacts` chỉ đặt những gì khác mặc định:

| Field | Mặc định | Giá trị khác |
|:--|:--|:--|
| `splash` | `SplashMode.dart` | `SplashMode.native`: splash native giữ nguyên đến khi boot xong |
| `orientation` | `OrientationPolicy.phonesPortrait` | `free`, `portrait`, `landscape` |
| `deepLinks`, `push` | `true` | `false`: shell ghi một dòng log và không khởi tạo gì |
| `window` | không có | `WindowFacts(initial: SizeSpec(1440, 900), min: ...)`; cần hook `configureWindow` (`P05`) |
| `secureStorage` | `SecureStoragePolicy.required` | `memoryFallback`: giữ giá trị bảo mật trong bộ nhớ khi OS không có keyring (một phiên Linux) |

Platform không có trong `platforms` làm boot dừng (`P01`). Flavor không có trong `flavors` cũng làm boot dừng (`P02`).

Các phần tùy chọn, mỗi phần là một class const bạn gõ ra rồi để IDE liệt kê:

- `DisplayProfile`: `designSize`, `textScaleMax` (2.0 đến 4.0, RULE-38), `scale` theo window class — [`11_design_system.md`](11_design_system.md).
- `RouterProfile`: `entry` (`EntryPolicy.firstLaunch`, `always`, `never`) và `fallbackPath`.
- `LocaleProfile`: `supported`, `fallback`, `initial` — [`09_localization_theming.md`](09_localization_theming.md).
- `ThemeProfile`: `mode` và một palette ghi đè theo từng `PaletteToken` cho `light` và `dark`.
- `NetworkProfile`: ba timeout, `headers` thêm, `followRedirects`, `authorizedHosts` — [`08_networking.md`](08_networking.md).

Khác biệt platform trong code của bạn được đọc từ `PlatformFacts` của profile, không bao giờ rẽ nhánh bằng `Platform.is*` hay `kIsWeb` (RULE-82).

## 3. Hook

`ShellHooks` là một danh sách const các callback tùy chọn: `onError`, `onNonFatalError`, `beforeDependencies`, `afterBoot`, `navigatorObservers`, `redirect`, `configureWindow`. Gõ `const ShellHooks(` và IDE liệt kê từng hook kèm thời điểm chạy. Báo crash đi qua `onError` hoặc một `IErrorReporter` đăng ký trong app (RULE-67). Giá trị nào hợp với profile thì để trong profile, không để trong hook.

## 4. Ghép: `injection.dart`

`apps/<id>/lib/di/injection.dart` import `di/module.module.dart` của từng package và liệt kê chúng trong hai danh sách const, `_modulesBefore` (`PlatformCorePackageModule`, `PlatformInfraPackageModule`) và `_modulesAfter` (notifications, shell, ui, rồi `<Pascal>PackageModule` của từng module). Các đăng ký trong `lib/` của chính app chạy giữa hai danh sách. Thứ tự này quyết định đúng sai (RULE-13) và `test/di_smoke_test.dart` chứng minh nó.

Thêm một module bằng tay:

1. Thêm một path dependency vào `apps/<id>/pubspec.yaml`.
2. Import `di/module.module.dart` của nó trong `injection.dart`.
3. Thêm một dòng `ExternalModule(<Pascal>PackageModule)` vào `_modulesAfter`.
4. `flutter pub get`, `dart run build_runner build --workspace`, rồi `cd apps/<id> && flutter test`.

Module generator làm các bước này giúp bạn (RULE-16). Để bỏ một module, làm ngược lại rồi xóa thư mục của nó, hoặc chạy `dart tools/sample_cleanup/remove_sample.dart <module> --apply` cho một sample có sẵn. Chỉ file này được import module (RULE-05).

## 5. Platform và runner

`mobile` commit `android/` và `ios/`. Mọi platform khác là runner được sinh ra: dòng `/<platform>/` của nó nằm trong `.gitignore` của app, và `composer runners` tạo thư mục (`flutter create` trong thư mục tạm, rồi một bộ patch cố định; trên Linux nó link `gcc_s` trước `flutter`, cách vòng lỗi engine của Flutter 3.50.3). Đừng bao giờ commit runner được sinh. `dart tools/workspace_setup/configure.dart` chạy `composer runners` ở bước cuối trên mỗi bản clone mới.

### Thêm một platform

1. Thêm `AppPlatform.<p>: PlatformFacts(...)` vào `platforms` trong `app_profile.dart`.
2. Thêm dòng `/<p>/` vào `.gitignore` của app.
3. `dart tools/composer/composer.dart runners --app <id> --platform <p>`.
4. Chứng minh: smoke test và boot test bên dưới (RULE-83).

Runner được sinh không có flavor native, nên đặt tên flavor bằng `--dart-define=APP_FLAVOR=<flavor>` (`--flavor` thắng khi có cả hai). Build không có flavor nào sẽ rơi vào `prod` và có thể dừng với `P02`.

### Chạy và boot một platform

Từ thư mục của app:

```bash
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # mobile 5320, admin 5310
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev                    # hoặc macos, windows
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/boot_test.dart \
  -d web-server --browser-name=chrome --headless --chrome-binary=<chrome> \
  --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

- Boot test chạy `main()` và chờ tối đa 60 giây để `debugBootStage()` báo `BootStage.shown`. Trang trắng hoặc màn hình lỗi boot làm nó fail.
- Boot web cần chromedriver cùng bản build với Chrome nó điều khiển, ở cổng 4444 (`chromedriver --port=4444 &`).
- Boot Linux cần màn hình và một Secret Service; không có thì `memoryFallback` giữ giá trị bảo mật trong bộ nhớ. CI chạy cả hai trường hợp — [`../operations/01_cicd.md`](../operations/01_cicd.md).
- Giữ cổng web cố định: IndexedDB và `localStorage` thuộc về một origin, và cổng là một phần của origin.
- Sau khi nâng cấp Flutter, sinh lại bằng `composer runners --app <id> --force`.

### Eject một runner

Để sở hữu file native (flavor, file Firebase, URL scheme, ký), xóa dòng `/<p>/` của platform khỏi `.gitignore`, rồi `git add apps/<id>/<p>` và commit. `composer runners` không chạm vào nó nữa. `apps/mobile` là mẫu cho runner Android và iOS được commit: Gradle flavor (`dev`, `staging`, `prod`), Xcode scheme và các cấu hình `Podfile` được chép từ đó, còn file env là `env.dev`, `env.stg`, `env.prod` (`env.prod` bị git bỏ qua). Runner được commit mà chưa đăng ký URL scheme hay push thì nên khai báo `deepLinks: false` và `push: false` cho đến khi có phần cài native.

### Gỡ một platform

1. Xóa dòng của nó khỏi `platforms` trong `app_profile.dart`.
2. Xóa dòng `/<p>/` khỏi `.gitignore` và thư mục `apps/<id>/<p>`.

Thư mục runner còn sót vẫn bị Flutter build rồi dừng với `P01`, nên hãy xóa nó.

## 6. Công thức

### Pin chứng chỉ

Pinning chạy trên Android, iOS và desktop; trên web trình duyệt giữ TLS. Mỗi flavor cần một quyết định (không có thì `P04`):

```dart
sslPinning: SslPinningPolicy({
  Flavor.dev: SslPinning.disabled('development: self-signed local server'),
  Flavor.prod: SslPinning.pinned('<leaf spki sha256 base64>', '<backup spki sha256 base64>'),
}),
```

Ít nhất hai pin (RULE-48); cách tính: [`08_networking.md` § 10](08_networking.md#10-bật-ssl-pinning). Pin áp dụng cho mọi host app gọi qua `dart:io`, không chỉ API của bạn, nên kiểm tra host ảnh và font trước.

### Cung cấp thêm ngôn ngữ, đổi palette hoặc giới hạn

Đặt `locale`, `theme` hoặc `network` trong `appProfile`. Một ngôn ngữ mới còn cần một ARB trong `platform_ui` và trong từng module ([`09_localization_theming.md`](09_localization_theming.md)).

### Hosting web

Bản build web là các file tĩnh. Phục vụ dưới một sub-path bằng `--base-href /admin/`. Router dùng URL hash; muốn URL dạng đường dẫn thì gọi `usePathUrlStrategy()` trong `ShellHooks.beforeDependencies` và cho server rewrite mọi đường dẫn về `index.html`. Phục vụ `.wasm` với `application/wasm`. Trang cần secure context (`https` hoặc `localhost`).

## 7. App thứ ba bằng một lệnh

```bash
dart tools/composer/composer.dart new reports --name "Codebase Reports" --platforms web,windows --modules auth,settings
```

Nó ghi `apps/<id>/` từ `tools/composer/app_template/` (pubspec, `main.dart`, profile, hooks, `injection.dart`, smoke test, boot test, `env.dev`, `.gitignore`) và thêm vào workspace gốc. Nó không sinh runner. Sau đó, từ thư mục gốc repo:

```bash
flutter pub get
dart run build_runner build --workspace
cd apps/reports && flutter test
dart tools/composer/composer.dart runners --app reports
```

Rồi chạy boot test cho từng platform. Từ đây bạn chỉ sửa `app_profile.dart` và `injection.dart`; không có gì dưới `platform/`, `modules/` hay app khác thay đổi.

## 8. Những gì bị khóa

Breakpoint, component theme, page transition, interceptor `Dio` và chính sách retry mặc định, trang 404, channel và icon push, giới hạn logger thuộc về các package dùng chung và đổi cho mọi app. `getIt` giữ đăng ký đầu tiên của một type, nên app không thể thay một type của shell bằng cách đăng ký sau.

---

## Kiểm tra

```bash
dart tools/arch_check/check.dart                       # R10 (chỉ injection.dart import module), R17, R22
cd apps/<id> && flutter test                           # smoke test (mọi platform đã khai báo trừ web x flavor)
dart tools/composer/composer.dart runners --app <id>   # lần chạy thứ hai báo "up to date"
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| Boot dừng: `P01`, platform chưa khai báo | `platforms` thiếu nó; thường là thư mục runner còn sót sau khi gỡ | Khai báo nó, hoặc xóa thư mục, hoặc chạy trên platform đã khai báo |
| Boot dừng: `P02` | Build không nêu flavor, hoặc nêu flavor profile không có | Truyền `--flavor <f>` (runner đã commit) hoặc `--dart-define=APP_FLAVOR=<f>` |
| Boot dừng: `P03` | Một key env bắt buộc để trống | Truyền `--dart-define-from-file=env.<flavor>` |
| Boot dừng: `P04` | Một flavor chưa có quyết định `sslPinning` | `SslPinning.pinned(...)` hoặc `SslPinning.disabled('<lý do>')` |
| Boot dừng: `P05` | Có khai báo `window` mà không đặt hook `configureWindow` | Thêm hook, hoặc bỏ `window` |
| Boot kết thúc ở màn hình có nút **Retry** (`B01`) | Chính quá trình boot ném lỗi: DI, một initializer hay một hook | Đọc lỗi, sửa nguyên nhân, bấm Retry |
| `composer runners` cảnh báo `web database assets missing` | Không tải được `sqlite3.wasm` | Chạy lại khi có mạng ([`07_database.md`](07_database.md)) |
| Chạy Linux bị treo trước khung hình đầu | Keyring bị khóa và chờ một prompt | Trả lời prompt; trong CI thì mở khóa keyring hoặc trỏ session bus vào hư không |
| `flutter drive` trên web: không tạo được session | Chromedriver không cùng bản build với Chrome nó điều khiển | Dùng cặp khớp nhau và truyền `--chrome-binary` |
| Smoke test: một type chưa được đăng ký | Thứ tự trong `injection.dart` hoặc thiếu module | Sửa `_modulesBefore` / `_modulesAfter` (RULE-13) |

## Liên quan

- Rule: RULE-80, RULE-82, RULE-83, RULE-16, RULE-48, RULE-63, RULE-67 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md) — boot và hook, và lý do
- [`05_di.md`](05_di.md) — đăng ký một type và ghép một package
- [`../reference/03_tooling.md`](../reference/03_tooling.md) — `composer` và các tool khác
- [`../operations/01_cicd.md`](../operations/01_cicd.md) — job `platforms` và `platforms_full.yml`
- Skill: `.claude/skills/configure_app`
