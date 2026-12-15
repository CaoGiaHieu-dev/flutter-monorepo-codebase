<!-- translated-from: docs/en/guides/10_cross_feature.md@63804d7 -->
# Hướng dẫn: Giao tiếp giữa các module

## Mục tiêu

Module A cần thứ gì đó từ module B. Bạn chọn đúng một trong sáu mô hình được phép (RULE-25) và nối sao cho xóa module nào thì app vẫn chạy.

## Quy tắc trong một đoạn

Module khác chỉ được chạm tới qua thư viện công khai `lib/<id>.dart` của nó, và chỉ từ tầng feature (RULE-04, `arch_check` R3). Thư viện đó export những gì có trong `lib/src/api/`: navigator, action handler, builder. Module A thêm module B làm path dependency, import `package:<b>/<b>.dart`, và resolve contract bằng `getItOrNull` kèm fallback (RULE-12, R8), nên app sống sót khi B bị gỡ. Contract không thuộc về một module và trung lập với sản phẩm nằm trong `platform_core` (`platform/core/lib/src/contracts/`, RULE-08).

## Điều kiện cần

- Vì sao contract có hình dạng này, và các anti-pattern cần từ chối: [`../architecture/05_features.md`](../architecture/05_features.md).
- Hai module cần nối — [`01_new_feature.md`](01_new_feature.md).

---

## 1. Chọn một mô hình

| Tôi cần… | Dùng | Mô hình |
|:--|:--|:--|
| Chạy cùng một nghiệp vụ như module khác | Use case của module kia, do `lib/<id>.dart` của nó export | 1 |
| Đọc hoặc ghi storage, gọi API, ghi log | Một service platform (`StorageManager`, `Dio`, …) từ `platform_infra` | 2 |
| Phản ứng liên tục với state của module khác (đăng nhập, đăng xuất) | Một stream trung lập: trong `platform_core` khi trung lập với sản phẩm (session), không thì trong `lib/src/api/` của chủ sở hữu | 3 |
| Lưu một tùy chọn thuần UI (theme, locale) | Một interface storage của `platform_core`, không qua domain | 4 |
| Nhúng widget chỉ module khác dựng được | Một interface builder trong `lib/src/api/` của chủ sở hữu | 5 |
| Kích hoạt một hành động UI một lần mà module khác sở hữu (logout) | Một action handler trong `lib/src/api/` của chủ sở hữu | 6 |
| Chỉ điều hướng tới màn hình của module khác | Một navigator trong `lib/src/api/` của chủ sở hữu — [`04_routing.md`](04_routing.md) | — |

Ưu tiên mô hình 1 hoặc 2: chúng rẻ nhất.

## 2. Chia sẻ một nghiệp vụ qua use case (mô hình 1)

Dùng khi hai module thực hiện cùng một nghiệp vụ. Chủ sở hữu export use case (cùng entity và params nó cần) từ `lib/<id>.dart`; bên dùng phụ thuộc chủ sở hữu và inject nó. Giữ thứ export nhỏ gọn: đó là contract công khai của module.

## 3. Dùng một service platform (mô hình 2)

Inject `StorageManager`, `Dio`, `IDatabaseHandle<TDb>` và các thứ tương tự từ `platform_infra`. Không có gì riêng của module nên không có liên kết nào để phá — [`06_storage.md`](06_storage.md), [`08_networking.md`](08_networking.md), [`07_database.md`](07_database.md).

## 4. Chia sẻ state liên tục qua stream trung lập (mô hình 3)

Dùng khi module A phải phản ứng liên tục với state do module B sở hữu, và hai bên có thể dùng thư viện state khác nhau. Trong sample, `auth` dùng Provider còn `home` dùng BLoC; không bên nào được biết công cụ của bên kia (RULE-54).

### Khai báo một interface trung lập

`ISessionStatusStream` (`platform/core/lib/src/contracts/session/i_session_status_stream.dart`) mang một value type do `platform_core` sở hữu, `SessionPrincipal`, không bao giờ là entity domain (RULE-08):

```dart
abstract class ISessionStatusStream {
  /// Phát ở mỗi lần session đổi; `null` nghĩa là đã đăng xuất.
  Stream<SessionPrincipal?> get sessionStatusStream;

  /// Principal hiện tại, hoặc `null`. Broadcast stream không phát lại giá
  /// trị cuối, nên đọc cái này trước, rồi mới lắng nghe.
  SessionPrincipal? get currentUser;
}
```

### Cài đặt trong module sở hữu

`modules/auth/lib/src/feature/session/auth_status_stream_impl.dart`: một `@singleton` sở hữu `StreamController<SessionPrincipal?>` dạng broadcast. `updateAuthStatus(UserEntity?)` là nơi duy nhất entity được thu hẹp thành `SessionPrincipal`; `@disposeMethod` đóng controller.

### Bind interface vào cùng instance đó

GetIt resolve đúng type đã đăng ký, nên mỗi interface một implementation phục vụ được bind trong một `@module` (RULE-14), ở đây là `modules/auth/lib/src/feature/di/auth_di_module.dart`:

```dart
@module
abstract class AuthDiModule {
  @singleton
  ISessionStatusStream bindISessionStatusStream(AuthStatusStreamImpl impl) =>
      impl;
}
```

Chủ sở hữu inject `AuthStatusStreamImpl` và ghi qua nó; mọi bên khác đọc interface chỉ-đọc.

### Dùng nó từ module khác

`modules/home/lib/src/feature/bloc/home_profile_bloc.dart` nhận stream như một `@factoryParam` tùy chọn, và route cấp cho nó (`modules/home/lib/src/feature/routing/home_route_module.dart`):

```dart
create: (_) => getIt<HomeProfileBloc>(
  param1: getItOrNull<ISessionStatusStream>(),
),
```

App ghép không có `auth` thì không đăng ký stream, và Home hiện trạng thái đã đăng xuất. Tham số constructor bắt buộc vẫn compile, nhưng khi đó DI không dựng nổi bloc trong bản build không có auth. Constructor vẫn nhận dependency; chỉ việc tra cứu tùy chọn dời lên route. Luôn hủy subscription trong `close()` / `dispose()`.

## 5. Lưu tùy chọn UI mà không qua domain (mô hình 4)

Dùng cho tùy chọn không bao giờ rời thiết bị, như theme mode hay locale. Domain không import được `ThemeMode` của Flutter (RULE-03), nên chuỗi này bỏ qua nó: `ThemeProvider` → `IThemeStorage` (`platform/core/lib/src/contracts/i_theme_storage.dart`) → `ThemeStorageImpl` (`platform/shell/lib/src/adapters/theme_storage_impl.dart`) → `StorageValue`. Cách viết một cái như vậy: [`06_storage.md`](06_storage.md).

## 6. Nhúng widget do module khác dựng (mô hình 5)

Dùng khi module A phải render widget mà chỉ module B biết dựng nội dung. UI chung thì thuộc `platform_ui`, không ở đây. Khai báo builder trong `lib/src/api/builders/` của chủ sở hữu, export từ `lib/<id>.dart`, cài trong feature của chủ sở hữu bằng `@Injectable(as: IProfileCardBuilder)`, và resolve phòng thủ (minh họa: template không có module `profile`):

```dart
final builder = getItOrNull<IProfileCardBuilder>();
return builder?.build(context, userId: id) ?? const SizedBox.shrink();
```

## 7. Kích hoạt hành động UI của module khác (mô hình 6)

Dùng cho hành động một lần, gắn với UI mà module khác sở hữu; logout là ca điển hình. Contract là `modules/auth/lib/src/api/actions/i_auth_action_handler.dart`, do `modules/auth/lib/auth.dart` export:

```dart
abstract class IAuthActionHandler {
  /// Đăng xuất; app shell tự điều hướng tới màn đăng nhập.
  Future<void> logout(BuildContext context);
}
```

Phần cài đặt là `modules/auth/lib/src/feature/handlers/auth_action_handler_impl.dart`: một class `@Injectable(as: IAuthActionHandler)` đặt tên `*ActionHandlerImpl` (RULE-78) gọi `context.read<AuthProvider>().logout()`. `settings` resolve `getItOrNull<IAuthActionHandler>()` và chỉ hiện dòng đăng xuất khi nó khác null (`modules/settings/lib/src/feature/pages/settings_page.dart`). Nó không bao giờ biết logout là một lời gọi Provider.

## 8. Cho mọi lần tra cứu sống sót khi chủ sở hữu bị gỡ

Mọi bên dùng một contract chỉ được cài dưới `modules/` phải chịu được việc nó vắng mặt (RULE-12):

| Tình huống | Dùng | Không dùng |
|:--|:--|:--|
| Không hoặc nhiều implementation | `getAllOrEmpty<T>()` | `getIt.getAll<T>()` |
| Một implementation tùy chọn | `getItOrNull<T>()` kèm fallback | `getIt<T>()` |

`getIt<T>()` ném lỗi khi chưa đăng ký gì, nên tra cứu trần type của module khác là quả bom chờ ngày module đó bị xóa. Chính shell làm điều này: `platform/shell/lib/src/shell/navigation/app_router.dart` dựng route từ `getAllOrEmpty<IFeatureRouteModule>()` và lùi về widget nhánh trần khi chưa đăng ký `IDashboardRouteModule`. Một `SizedBox` rỗng ở đó sẽ mở app lên màn hình trắng.

`apps/<id>/lib/di/injection.dart` gọi tên các package module là tham chiếu cứng duy nhất có chủ ý của composition root. Không file app nào khác import module (R10), và `platform/shell` không thể (R1).

---

## Kiểm tra

```bash
dart tools/arch_check/check.dart                          # R3 (import module), R8 (tra cứu tùy chọn), R10 (import của app)
cd apps/mobile && flutter test test/di_smoke_test.dart    # contract resolve được từ graph thật
dart tools/sample_cleanup/remove_sample.dart <module>     # chạy thử: gỡ xong phần còn lại có nhất quán không?
```

Để chứng minh việc gỡ hoạt động, bỏ module sở hữu (`remove_sample <module> --apply`, hoặc trong một nhánh nháp xóa dòng của nó khỏi `injection.dart` và mục pubspec), rồi `flutter pub get`, `build_runner`, `flutter analyze` và smoke test. Bên dùng vẫn phải compile và boot.

Checklist review:

- [ ] Module khác chỉ được import dưới dạng `package:<id>/<id>.dart`, và chỉ từ `src/feature`
- [ ] Contract nằm trong `lib/src/api/` của chủ sở hữu và được `lib/<id>.dart` export, hoặc, nếu trung lập với sản phẩm, trong `platform_core`; nó không gọi tên entity domain
- [ ] State chia sẻ là stream trung lập, không bao giờ là Bloc hay `ChangeNotifier`
- [ ] Mọi bên dùng resolve bằng `getItOrNull` / `getAllOrEmpty` và có fallback
- [ ] Subscription được hủy trong `close()` / `dispose()`
- [ ] Action handler là `*ActionHandlerImpl`; điều hướng dùng navigator, không dùng handler

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `arch_check` R3 fail ở một import module | Import `package:<b>/src/...`, hoặc từ `src/data` hay `src/domain` | Import `package:<b>/<b>.dart` từ `src/feature`, và export thứ cần từ `lib/<b>.dart` |
| `arch_check` R8 fail | Contract của module được resolve bằng `getIt` / `getAll` | Dùng `getItOrNull` / `getAllOrEmpty` kèm fallback |
| App crash lúc boot sau khi gỡ một module | `getIt<T>()` trần hoặc tham số constructor bắt buộc cần type đã gỡ | Resolve tùy chọn, ở route, như factory param (bước 4) |
| Bên dùng không thấy state cho tới lần đổi kế tiếp | Nó subscribe broadcast stream sau sự kiện cuối | Đọc `currentUser` trước, rồi mới lắng nghe |
| Mọi bên dùng giờ phụ thuộc domain của auth | Contract của `platform_core` gọi tên một entity domain | Cho contract value type riêng, như `SessionPrincipal` |
| Màn hình đã dispose vẫn phản ứng | Subscription chưa bao giờ được hủy | Hủy nó trong `close()` / `dispose()` |

## Liên quan

- Rule: RULE-04, RULE-08, RULE-12, RULE-14, RULE-22, RULE-25, RULE-54 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/05_features.md`](../architecture/05_features.md) — vì sao contract có hình dạng này
- [`04_routing.md`](04_routing.md) — navigator và contract route
- [`05_di.md`](05_di.md) — scope đăng ký, binding `@module`, thứ tự
- [`12_module_isolation.md`](12_module_isolation.md) — giữ một module gỡ được
- Skill: `.claude/skills/create_api_package`, `.claude/skills/implement_action_handler`
