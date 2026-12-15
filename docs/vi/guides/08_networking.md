<!-- translated-from: docs/en/guides/08_networking.md@63804d7 -->
# Hướng dẫn: Networking

## Mục tiêu

Bạn gọi một endpoint HTTP mới từ một module. Bạn khai báo service bằng Retrofit, đăng ký nó, và bóc response thành `Result`. Bạn cũng học cách cho một request bỏ qua auth, refresh hoặc retry, thêm client thứ hai, cắm token refresh và bật certificate pinning.

## Điều kiện cần

- Một module có tầng data — [`02_new_domain_data.md`](02_new_domain_data.md).
- Bên trong client xảy ra gì (thứ tự interceptor, luồng refresh, khi nào pinning được cài): [`../architecture/02_core.md`](../architecture/02_core.md).
- Base URL của endpoint trong file env của flavor (`BASE_URL` trong `apps/mobile/env.dev`, …) — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).

---

## 1. Thêm dependency mạng

Khai báo trong `pubspec.yaml` của module, như `modules/auth/pubspec.yaml`. Viết các mục bên thứ ba không có version: version chỉ nằm trong `pubspec_dependencies.yaml` (RULE-74), và `dart tools/dependency_sync.dart` điền vào.

```yaml
dependencies:
  platform_infra:
    path: ../../platform/infra
  dio:
  retrofit:
  injectable:

dev_dependencies:
  build_runner:
  injectable_generator:
  retrofit_generator:
```

`platform_infra` phụ thuộc `dio` nhưng không phụ thuộc `retrofit`: annotation và generator của Retrofit thuộc về module khai báo service. Thêm `json_annotation` / `json_serializable` khi model cũng được sinh.

## 2. Đặt endpoint trong module sở hữu

```dart
// modules/auth/lib/src/data/utils/auth_constants.dart
class AuthApiConstants {
  AuthApiConstants._();

  static const String LOGIN = '/user/login';
  static const String REFRESH_TOKEN = '/user/refresh-token';
}
```

Hằng số endpoint nằm cùng module sở hữu chúng, trong `utils/` (RULE-09), không bao giờ trong package dùng chung.

## 3. Khai báo service Retrofit

```dart
// modules/auth/lib/src/data/data_sources/remote/auth_remote_data_source.dart
@RestApi()
abstract class AuthRemoteDataSource {
  factory AuthRemoteDataSource(Dio dio, {String? baseUrl}) =
      _AuthRemoteDataSource;

  /// Một call công khai: không gửi bearer, và 401 nghĩa là sai thông tin
  /// đăng nhập chứ không phải phiên hết hạn, nên không được khởi động refresh.
  @POST(AuthApiConstants.LOGIN)
  @Extra({
    NetworkConstants.EXTRA_NEED_AUTHENTICATION: false,
    NetworkConstants.EXTRA_CAN_REFRESH_TOKEN: false,
  })
  Future<BaseEntity<UserModel>> login(@Body() Map<String, dynamic> loginData);
}
```

Service trả về envelope `BaseEntity<T>`; repository biến nó thành `Result<T>` bằng `execute()` (RULE-42). Khai báo `part '<file>.g.dart';` trong file. `@Extra` đặt các cờ theo request của bước 6.

## 4. Đăng ký service qua `@module`

Class Retrofit là factory constructor, không phải class `@injectable`, nên đăng ký nó trong một `@module` nằm trong `lib/src/data/di/` của module:

```dart
// modules/auth/lib/src/data/di/auth_data_di_module.dart
@module
abstract class AuthDataDiModule {
  @lazySingleton
  AuthRemoteDataSource authRemoteDataSource(Dio dio) =>
      AuthRemoteDataSource(dio);
}
```

`Dio` nó nhận là client mặc định của `platform_infra` (`NetworkModule`, `platform/infra/lib/src/network/di/network_module.dart`), đã mang cả chuỗi interceptor. Với client có tên (bước 7), annotate tham số: `@Named('public_api') Dio dio`.

Thiếu `@lazySingleton` thì repository lỗi lúc boot với "is not registered". `flutter analyze` không thấy điều đó; DI smoke test của app thì thấy (RULE-63, [`05_di.md`](05_di.md)).

## 5. Sinh code

```bash
dart run build_runner build --workspace
```

`build_runner` ghi `.g.dart` của Retrofit và `module.module.dart` của package. `lib/<id>.dart` của module viết tay, nên không có barrel nào để sinh lại.

## 6. Cho một request bỏ qua auth, refresh hoặc retry

Bốn cờ nằm trong `RequestOptions.extra` (`platform/infra/lib/src/network/utils/network_constants.dart`). Ba cờ mặc định `true` khi vắng mặt; `EXTRA_IDEMPOTENT` mặc định `false`.

| Cờ | Đặt trên | Tác dụng |
|:--|:--|:--|
| `EXTRA_NEED_AUTHENTICATION: false` | request không được mang token | không gắn bearer |
| `EXTRA_CAN_REFRESH_TOKEN: false` | login, refresh, mọi call mà `401` không có nghĩa "phiên hết hạn" | `401` không bao giờ khởi động refresh token |
| `EXTRA_CAN_RETRY: false` | call phải fail nhanh | không hiện hộp thoại retry khi timeout |
| `EXTRA_IDEMPOTENT: true` | `POST` / `PATCH` mà server khử trùng | có thể gửi lại sau timeout gửi hoặc nhận |

Request lỗi khi kết nối được gửi lại với mọi method. Request timeout sau khi đã gửi có thể đã được xử lý, nên `POST` hoặc `PATCH` không được gửi lại trừ khi đánh dấu idempotent.

`AuthInterceptor` chỉ gửi `Authorization: Bearer <token>` tới host của API: host của `BASE_URL` hoặc một trong `NetworkProfile.authorizedHosts` ([`13_app_composition.md`](13_app_composition.md)). Request tới CDN hay URL ký sẵn đi mà không có token. Header `language` mang mã viết hoa của ngôn ngữ app đã chọn (`EN`, `VI`), không phải `Accept-Language`.

## 7. Thêm client thứ hai với luật riêng

`platform_infra` đăng ký một client, `Dio` mặc định. `ApiClient.createClient()` nhận `baseUrl`, `interceptors` thêm (gắn sau các interceptor mặc định), `useDefaultInterceptors` (`false` bỏ cả chuỗi mặc định) và `options`. Timeout, header thêm, chính sách redirect và `authorizedHosts` của client mặc định lấy từ `NetworkProfile` của app. Header làm hỏng các interceptor auth (`authorization`, `cookie`, `content-type`, …) khiến `ApiClient` ném lỗi khi được tạo, và smoke test bắt được.

Đăng ký client thứ hai dưới một cái tên để nó không thay thế client mặc định:

```dart
@module
abstract class CatalogDataDiModule {
  @Named('public_api')
  @lazySingleton
  Dio publicDio(ApiClient apiClient) => apiClient.createClient(
    useDefaultInterceptors: false,
    interceptors: [LoggingInterceptor(tag: 'PublicAPI')],
  );
}
```

Tham số `Dio` không tên vẫn nhận client mặc định. Một tên chỉ đăng ký được một lần trong mỗi container: nếu hai module cần cùng một client, chuyển nó vào `network_module.dart`.

## 8. Bóc envelope của response

`BaseEntity<T>` (`platform/core/lib/src/domain/entities/base_entity.dart`) bọc một response chuẩn của server: `statusCode` (mặc định 200), `data`, `message`. `isSuccess` là mọi mã 2xx. `PaginatedEntity<T>` mang một trang cùng `MetaPaginate`; endpoint phân trang trả `BaseEntity<PaginatedEntity<T>>`. `BaseRequest<T>` là request phân trang (`page`, `pageSize`). Repository bóc chúng bằng `execute()`; response 200 mà envelope báo lỗi trở thành failure mang mã `ErrorCodes.RESPONSE_REJECTED` — [`02_new_domain_data.md`](02_new_domain_data.md).

### Hiển thị lỗi cho người dùng

`AppFailure.message` là chẩn đoán tiếng Anh cho log; nó không bao giờ lên màn hình (RULE-34). Mỗi failure mang một `code` ổn định (giá trị `ErrorCodes`, hoặc mã HTTP). UI ánh xạ code sang câu đã dịch:

```dart
// modules/home/lib/src/feature/pages/home_page.dart
error: (failure) => Text(context.l10n.failureMessage(failure.code)),
```

| Chuyện gì xảy ra | `failureMessage` đọc |
|:--|:--|
| timeout | `connectionTimedOut` |
| không có kết nối | `noInternetConnection` |
| chứng chỉ bị từ chối, lỗi truyền tải khác, request bị hủy | `networkError` |
| `5xx` | `serverUnavailable` |
| còn lại (`401`, `403`, `4xx`, 200 bị từ chối, body không parse được) | `somethingWentWrong` |

`DioFailureClassifier` (`platform/infra/lib/src/network/error/dio_failure_classifier.dart`) biến `DioException` thành `AppFailure` (RULE-43); các code nằm trong `ErrorCodes` (`platform/core/lib/src/kernel/utils/error_codes.dart`): không bao giờ so với literal. Feature nào nói được cụ thể hơn (sai mật khẩu) thì tự phân loại failure và dùng key ARB riêng.

### Hợp đồng đăng nhập của sample

Module `auth` mẫu đăng nhập với một backend REST mà repo này không kèm theo. `AuthRemoteDataSource` gọi `POST /user/login` với `{"email", "password"}` và `POST /user/refresh-token` với bearer token đã lưu. Cả hai mong đợi:

```json
{
  "statusCode": 200,
  "message": "ok",
  "data": { "id": "u_123", "email": "ada@example.com", "name": "Ada", "token": "<access token>" }
}
```

`data.id` là bắt buộc; `data.token` bắt buộc khi đăng nhập (thiếu nó thì đăng nhập bị từ chối và không lưu gì) và tùy chọn khi gia hạn. Đặt `BASE_URL` trong `apps/mobile/env.dev` tới một server trả lời như vậy; `env.dev` được commit nên đừng bao giờ để credential ở đó. Android emulator tới máy host qua `10.0.2.2`, và `http://` thường bị chặn trên Android trừ khi bạn cho phép. Để đăng nhập với API khác, giữ `IAuthRepository`, `LoginParams` và `UserEntity` rồi đổi những gì nằm sau chúng (`AuthApiConstants`, `UserModel`, hoặc data source). `modules/auth/test/data/auth_data_test.dart` test repository và gateway với fake, nên không cần server.

## 9. Cắm token refresh

Bạn không tự nối refresh interceptor. `NetworkConfigImpl` cài nó ngay khi có module đăng ký `ISessionGateway` (`platform/core/lib/src/contracts/session/i_session_gateway.dart`; sample là `AuthSessionGatewayImpl`). Chưa đăng ký thì `401` đến tay người gọi nguyên vẹn.

Để dùng backend riêng, cài `ISessionGateway` (`readToken()`, `refreshToken()`, `clearSession()`) và đăng ký `@LazySingleton(as: ISessionGateway)`. `refreshToken()` phải trả lời theo một trong ba cách:

| `refreshToken()` | Ý nghĩa | Điều xảy ra |
|:--|:--|:--|
| một token | đã gia hạn | request lỗi và mọi request đang chờ được gửi lại |
| `null` | server từ chối (401/403, 4xx bất kỳ, hoặc 200 mà envelope báo lỗi) | `onRefreshFailed` một lần, mọi request đang chờ bị từ chối |
| ném lỗi | không có phản hồi (mất mạng, pin bị từ chối, 5xx, bị hủy) | mọi request bị từ chối, giữ phiên |

Rồi đánh dấu các call login và refresh `EXTRA_CAN_REFRESH_TOKEN: false` (bước 6), nếu không `401` ở đó sẽ chờ refresh đang chờ chính nó.

## 10. Bật SSL pinning

> [!WARNING]
> Pinning là quyết định theo flavor của app, và template giao nó ở trạng thái "tắt". `apps/mobile` và `apps/admin` khai báo `SslPinning.disabled('TEMPLATE PLACEHOLDER …')` cho staging và prod, ghi `WARNING` mỗi lần khởi động trên platform có thể pin. Cho đến khi bạn thay bằng pin, các build đó chấp nhận mọi chứng chỉ thiết bị tin cậy (RULE-48).

Lấy hash SPKI SHA-256 của từng key:

```sh
openssl s_client -servername <host> -connect <host>:443 </dev/null \
  | openssl x509 -pubkey -noout \
  | openssl pkey -pubin -outform der \
  | openssl dgst -sha256 -binary \
  | openssl enc -base64
```

Pin ít nhất hai key khác nhau, leaf cộng một key dự phòng, để việc xoay chứng chỉ không khóa các client đã cài. Quyết định nằm trong `apps/<id>/lib/app/app_profile.dart` (RULE-80); không sửa gì trong `platform/`:

```dart
sslPinning: SslPinningPolicy({
  Flavor.dev: SslPinning.disabled('development flavor: self-signed local server'),
  Flavor.prod: SslPinning.pinned('<leaf spki sha256 base64>', '<backup spki sha256 base64>'),
}),
```

`SslPinning.pinned(leaf, backup, [more])` nhận các pin làm tham số; `SslPinning.disabled('<lý do>')` cần một lý do. Platform có thể pin (mọi platform trừ web) mà flavor chưa có quyết định thì boot dừng với `P04`. Hash không phải base64 của 32 byte thì dừng với `InvalidPinException`. Chưa có hash? Khai báo hai placeholder hợp lệ trên flavor không phải production rồi gửi một request: `CertificatePinningException` liệt kê hash của mọi chứng chỉ server đã trình ra, leaf trước.

Hành vi cần biết:

- **Pin phủ mọi host mà isolate chính gọi qua `dart:io`**, không chỉ API của bạn: CDN ảnh, host font hay endpoint bên thứ ba có chứng chỉ không khớp pin nào cũng hỏng handshake. Kiểm tra các host đó trước khi khai báo pin, hoặc khai báo `disabled` kèm lý do. Isolate khác, và SDK có networking riêng (các SDK Firebase), không bị pin.
- Build debug của flavor `dev` bỏ qua kiểm tra cho server local. Flavor thiếu hoặc không biết được coi là `prod`.
- Mỗi request và mỗi bước redirect đều được kiểm tra lại: URL `http://` tới host đã pin bị từ chối (`InsecureConnectionException`). Header `Authorization` và cookie bị bỏ khi redirect sang origin khác.
- Trên Windows, macOS và Linux `dart:io` chỉ lộ chứng chỉ leaf, nên pin key leaf và làm key dự phòng là một key leaf thứ hai, không phải key CA.
- Web không pin được: trình duyệt giữ TLS, không cài gì và một dòng `INFO` nói rõ điều đó.
- Host đã pin mà không tới được sẽ bị dò thêm ba lần (khoảng 1,2 giây) trước khi request lỗi `NETWORK_UNKNOWN`.

Khi nào pinning được cài và build nào bỏ qua nó: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## Kiểm tra

```bash
dart run build_runner build --workspace                   # .g.dart của Retrofit + module.module.dart
flutter analyze                                           # No issues found!
cd platform/infra && flutter test                         # test các interceptor
cd platform/core && flutter test test/common/ssl_pinning_enforcement_test.dart   # client pinning, so khớp pin
cd apps/mobile && flutter test test/di_smoke_test.dart    # data source của bạn resolve được
```

Test repository với fake data source, như `modules/auth/test/data/`, không bao giờ với server thật. Build debug log mọi request qua `LoggingInterceptor` với credential đã che; quyết định pinning được log dưới tag `Security`.

Checklist review:

- [ ] Hằng số endpoint nằm trong `utils/` của module sở hữu
- [ ] Service Retrofit khai báo kèm `part`, đăng ký trong `@module`, đã chạy `build_runner`
- [ ] Login, refresh và mọi call mà `401` không có nghĩa "phiên hết hạn" đặt `EXTRA_CAN_REFRESH_TOKEN = false`
- [ ] Failure hiển thị cho người dùng đi qua `failureMessage(failure.code)`, không bao giờ `failure.message`
- [ ] `sslPinning` đã quyết định cho staging và prod: ít nhất hai pin, hoặc `disabled` kèm lý do
- [ ] Mọi host app gọi qua `dart:io` đều được các key đã pin phủ
- [ ] Không credential nào bị log nguyên văn

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `… is not registered` cho data source lúc boot | Class Retrofit chưa đăng ký trong `@module`, hoặc codegen cũ | Đăng ký (bước 4), rồi `build_runner` (bước 5) |
| Mọi request lỗi kết nối cùng lúc | `BASE_URL` trống trong file env của flavor | Đặt `BASE_URL` trong `apps/mobile/env.<flavor>` |
| App treo sau `401` ở login hoặc refresh | Call thiếu `EXTRA_CAN_REFRESH_TOKEN: false` | Thêm `@Extra` (bước 3 và 6) |
| `401` lên tới UI dù backend hỗ trợ refresh | Chưa đăng ký `ISessionGateway` nào | Cài và đăng ký một cái (bước 9) |
| Người dùng bị đăng xuất sau một lần mạng chập chờn | `refreshToken()` trả `null` cho lỗi tạm thời | Ném lỗi khi "không có phản hồi"; chỉ trả `null` khi bị từ chối (bước 9) |
| UI hiện "Something went wrong" cho lỗi bạn mong cụ thể hơn | `failureMessage` chỉ ánh xạ các code chung | Phân loại failure trong feature và dùng key ARB riêng (bước 8) |
| Boot dừng với `P04` | Flavor chưa có quyết định `sslPinning` | Thêm `SslPinning.pinned(...)` hoặc `SslPinning.disabled('<lý do>')` (bước 10) |
| `CertificatePinningException: No valid SPKI pins found for host …` | Không key nào đã pin nằm trên chuỗi của server | Pin một trong các hash được liệt kê (leaf trước) và một key dự phòng |
| Như trên ở Windows, macOS hoặc Linux trong khi pin chạy trên Android | Desktop chỉ thấy leaf mà pin là key CA | Pin key leaf và một key leaf dự phòng |
| `InvalidPinException` lúc boot | Một hash không phải base64 của 32 byte | Sửa trong `app_profile.dart` |
| `NETWORK_UNKNOWN` kèm "Refusing to open a non-HTTPS connection" | URL `http://` trên flavor đã pin, hoặc redirect sang `http://` | Dùng `https://`, hoặc khai báo flavor `disabled` |
| Ảnh, font hoặc SDK lỗi TLS trên flavor đã pin | Pin áp dụng cho mọi host `dart:io` của isolate chính | Pin key phủ nó, phục vụ từ host đã pin, hoặc khai báo `disabled` |
| `POST` timeout mà không có hộp thoại retry | `POST` / `PATCH` đã timeout không được gửi lại | Đặt `EXTRA_IDEMPOTENT: true` nếu server khử trùng |
| Request tới CDN không mang `Authorization` | Token chỉ gửi tới host của `BASE_URL` và `authorizedHosts` | Thêm host vào `NetworkProfile.authorizedHosts` nếu đó là API của bạn |
| Hai module đăng ký cùng tên client và boot ném lỗi | Một tên chỉ đăng ký được một lần mỗi container | Chuyển vào `network_module.dart` (bước 7) |

## Liên quan

- Rule: RULE-09, RULE-34, RULE-41, RULE-42, RULE-43, RULE-48, RULE-63, RULE-66, RULE-74, RULE-80 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — bên trong client
- [`02_new_domain_data.md`](02_new_domain_data.md) — repository và ánh xạ `Result<T>`
- [`05_di.md`](05_di.md) — thứ tự đăng ký và bẫy eager singleton
- [`06_storage.md`](06_storage.md) — nơi token được lưu
