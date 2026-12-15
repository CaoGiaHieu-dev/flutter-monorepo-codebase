<!-- translated-from: docs/en/architecture/02_core.md@c3e750c -->
# Các package platform

`platform/` chứa hạ tầng mà mọi app dùng chung, trong năm package. Trang này nói mỗi package chứa gì và khi nào dùng package nào. Không package nào biết đến một module (RULE-01); chiều phụ thuộc giữa chúng nằm trong [01_overview.md](01_overview.md#bên-trong-platform-năm-nhóm-một-chiều) (RULE-02).

---

## 1. Tôi cần package nào?

| Tôi cần… | Package | Import |
|:--|:--|:--|
| `Result`, `AppFailure`, `BaseUseCase` trong một domain | `platform_core` | `package:platform_core/domain.dart` |
| helper `getIt`, `ErrorHandler`, `BaseRepository`, hợp đồng shell, `AppProfile` | `platform_core` | `package:platform_core/platform_core.dart` |
| HTTP (`Dio`, `NetworkConstants`), lưu trữ key-value, database Drift | `platform_infra` | `package:platform_infra/platform_infra.dart` |
| Thông báo đẩy và thông báo cục bộ | `platform_notifications` | `package:platform_notifications/platform_notifications.dart` |
| Kích thước, theme, widget, bản dịch toàn cục, lớp nền Provider và BLoC | `platform_ui` | `package:platform_ui/platform_ui.dart` |
| `runShellApp`, `ShellHooks`, router | `platform_shell` | `package:platform_shell/platform_shell.dart` (chỉ app) |

Mỗi package có một barrel, `lib/<package>.dart`, được sinh lại bằng `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` sau khi thêm, đổi tên hay xoá một file (RULE-75). Mỗi package đăng ký kiểu DI của nó qua `lib/di/module.dart` (RULE-15).

---

## 2. `platform_core` — nền của mọi thứ

`platform/core/lib/src/` có năm thư mục:

| Thư mục | Chứa |
|:--|:--|
| `domain/` | `Result<T>`, `AppFailure`, `BaseEntity`, `PaginatedEntity`, `BaseUseCase`, `NoParams` — Dart thuần, được `lib/domain.dart` export cho domain của module ([03_domain.md](03_domain.md)) |
| `kernel/` | `getIt`, `getItOrNull`, `getAllOrEmpty`; `ErrorHandler` và các kiểu exception; `Flavor`; các kiểu profile của app (`AppProfile`, `PlatformFacts`, `SslPinning`, `DisplayProfile`, …) |
| `contracts/` | các interface trung lập sản phẩm mà shell resolve từ module: routing, session, splash, tree wrapper, bản địa hoá, báo lỗi, analytics (RULE-08) |
| `common/` | `AppConfig`, `AppInitializer` (logger, ghim chứng chỉ), `GoRouteDataCustom`, helper, input formatter, mixin |
| `data/` | `BaseRepository`, `BaseModel`, `BaseRequest` ([04_data.md](04_data.md)) |

### Resolve từ DI

`getIt` là instance GetIt duy nhất. Dùng nó cho kiểu luôn được đăng ký. Với hợp đồng chỉ module hiện thực, dùng `getItOrNull<T>()` hoặc `getAllOrEmpty<T>()` và xử lý trường hợp rỗng: app build không có module đó vẫn phải boot được (RULE-12, `arch_check` R8).

```dart
// platform/shell/lib/src/shell/navigation/app_router.dart
for (final module in getAllOrEmpty<IFeatureRouteModule>()) ...module.routes,
```

### Lỗi

`ErrorHandler.handleError(e)` biến mọi exception thành một `AppFailure` (RULE-43). Failure nào nó không phân loại được cũng được chuyển cho `ErrorHandler.onUnclassifiedError`, và shell chuyển tiếp nó tới error reporter. Code data gọi nó qua `BaseRepository.execute`, nên repository hiếm khi cần `try`/`catch` riêng (RULE-42).

### Các kiểu profile của app

`AppProfile` và các phần của nó khai ở đây để mọi package đọc được từ DI (shell đăng ký chúng trước khi DI bắt đầu). Một app điền chúng tại `apps/<id>/lib/app/app_profile.dart`. Xem [06_app_shell.md](06_app_shell.md#profile-của-app).

---

## 3. `platform_infra` — mạng, lưu trữ, database

Chỉ có cơ chế: không key, không bảng, không endpoint. Module sở hữu dữ liệu tự khai những thứ đó.

### Mạng

`ApiClient` dựng `Dio` của app, đăng ký dạng lazy singleton. Các interceptor chạy theo thứ tự:

1. `AuthInterceptor` — thêm header `language` vào mọi request, và bearer token chỉ cho host của base URL hoặc một host trong `authorizedHosts` của profile.
2. `RefreshTokenInterceptor` — khi gặp `401`, refresh một lần cho mọi request đồng thời rồi phát lại chúng. Chỉ được gắn khi app cung cấp callback refresh.
3. `RetryInterceptor` — khi timeout hoặc lỗi kết nối, hỏi người dùng một lần cho mỗi đợt (hộp thoại thử lại) rồi phát lại.
4. `LoggingInterceptor` — chỉ ở bản debug; che token, cookie và các trường thông tin đăng nhập.

Một request tắt bớt bằng `@Extra({NetworkConstants.EXTRA_NEED_AUTHENTICATION: false, ...})`. Các giá trị client cần từ app đi qua interface `NetworkConfig`, do `platform_shell` hiện thực (`NetworkConfigImpl`): token và refresh lấy từ `ISessionGateway` khi có module đăng ký nó; không có thì request đi không kèm token và `401` về thẳng nơi gọi.

Ghim chứng chỉ không phải interceptor. `AppInitializer.initBeforeRunApp` cài nó làm `HttpOverrides` toàn cục trước DI, theo quyết định `SslPinning` của flavor trong profile của app (RULE-48). Cách gọi một endpoint: [`../guides/08_networking.md`](../guides/08_networking.md).

### Lưu trữ

`StorageManager` giữ hai backend, `StorageType.pref` (SharedPreferences) và `StorageType.secure` (Keychain / KeyStore), cả hai đều mã hoá. Một giá trị là một `StorageValue<T>`: bản sao trong bộ nhớ, lưu xuống mỗi khi đổi, và báo cho listener. Key thuộc về package sở hữu giá trị (RULE-44), do một singleton giữ (RULE-45). Platform không có kho bảo mật có thể lùi về bộ nhớ khi `PlatformFacts.secureStorage` của nó là `memoryFallback`. Hướng dẫn: [`../guides/06_storage.md`](../guides/06_storage.md).

### Database

Không có database dùng chung. Module cần bảng thì tự khai database Drift của nó và mở bằng `DriftDatabaseOpener.open`: trên isolate nền ở native, trong worker wasm trên web (`platform/infra/web/drift_worker.dart`). File không mở được vì hỏng sẽ bị dời sang chỗ khác và mở lại rỗng, không bao giờ bị xoá. Migration là các bước `IDatabaseMigration<TDb>` do `DatabaseMigrationRunner` phát lại (RULE-46, RULE-47). Ví dụ là `modules/cache/lib/src/data/database/cache_database.dart`. Hướng dẫn: [`../guides/07_database.md`](../guides/07_database.md).

---

## 4. `platform_notifications` — thông báo đẩy và cục bộ

`PushNotificationService` bọc Firebase Messaging và `flutter_local_notifications`. Package này là tuỳ chọn: chỉ app đã cấu hình Firebase mới lắp nó (`apps/mobile` có, `apps/admin` không), và platform nào có `PlatformFacts.push` là `false` thì bỏ qua nó lúc chạy. Module DI của nó bỏ qua các kiểu `firebase_core` không được đăng ký (RULE-15).

---

## 5. `platform_ui` — mọi thứ một màn hình dùng

| Thư mục dưới `platform/ui/lib/src/` | Chứa |
|:--|:--|
| `responsive/` | `context.w()`, `context.h()`, `context.sp()`, `context.r()`; lớp kích thước cửa sổ, `AdaptiveBuilder`, `AdaptiveSplitView`, tư thế gập |
| `design_system/` | token trong `styles/` (khoảng cách, bo góc, kiểu chữ, đổ bóng), `ThemeProvider`, `LanguageProvider`, bản dịch toàn cục, asset và font được sinh |
| `ui_kit/` | `CustomButton`, `CustomInputField`, hộp thoại và `AppOverlay` (hộp thoại, toast, loading), widget rỗng và đang tải, ảnh mạng có cache |
| `provider/` | `BaseProvider<T>`, `ViewState`, `executeOperation`, `BaseViewWidget`, `ProviderStateListener`, `LoadMoreMixin` |
| `bloc/` | `BaseBloc`, `BaseCubit`, `BlocViewState<T>`, `emitResult` |

Barrel export lại `provider` và `flutter_bloc`, nên module chỉ cần import `platform_ui`.

- **Kích thước.** Mọi kích thước đi qua `context.w/h/sp/r`; không có `16.w` trên số và không có `double` thô trong layout (RULE-30, `arch_check` R7 và R20). Artboard thiết kế và chính sách co giãn đến từ `DisplayProfile` của app.
- **Bản dịch.** Chuỗi toàn cục (`context.l10n`) nằm trong `platform/ui/assets/language/`. Mỗi module mang file ARB riêng (RULE-34). Hướng dẫn: [`../guides/09_localization_theming.md`](../guides/09_localization_theming.md).
- **Token và theme.** Hướng dẫn: [`../guides/11_design_system.md`](../guides/11_design_system.md).
- **Provider hay BLoC.** Cả hai lớp nền đều đưa một `Result` về loading, success hay error theo cùng một cách. Hướng dẫn: [`../guides/03_state_management.md`](../guides/03_state_management.md).

---

## 6. `platform_shell` — boot, router, cây app

Chỉ app import nó. Hai thư mục:

| Thư mục dưới `platform/shell/lib/src/` | Chứa |
|:--|:--|
| `shell/` | `runShellApp` và trình tự boot, `ShellHooks`, `BootStage`, `AppRouter`, `NavigatorWrapperWidget`, `AppMaterialWrapper`, `RootApp`, deep link |
| `adapters/` | các hiện thực phía platform của hợp đồng platform: `NetworkConfigImpl`, `ThemeStorageImpl`, `LanguageStorageImpl`, `AppBootStorage` (cờ lần mở đầu) |

Shell boot một app và resolve những gì: [06_app_shell.md](06_app_shell.md).

---

## Liên quan

- [01_overview.md](01_overview.md) — các package này nằm ở đâu
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-01, RULE-02, RULE-08, RULE-12, RULE-30
