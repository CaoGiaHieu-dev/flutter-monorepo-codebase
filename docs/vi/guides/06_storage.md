<!-- translated-from: docs/en/guides/06_storage.md@161e838 -->
# Hướng dẫn: Key-Value Storage

## Mục tiêu

Bạn lưu một giá trị — token, cờ, preference — để nó sống sót qua các lần khởi động lại app và không package nào khác đọc hay ghi đè được. Bạn thêm giá trị từ đầu đến cuối, chọn backend, và mở nó qua ranh giới package khi package khác cần.

## Điều kiện cần

- Một package sẽ sở hữu giá trị: lớp data của một module, hoặc shell cho preference của UI.
- Storage trong `platform_infra` hoạt động thế nào: nó cung cấp cơ chế chứ không có key, mã hoá mọi giá trị, và không bao giờ xoá store khi platform báo lỗi — [`../architecture/02_core.md`](../architecture/02_core.md). Các luật phía sau: RULE-44 (không chia sẻ key), RULE-45 (owner là singleton).
- Cần dòng, truy vấn hay quan hệ thay vì một giá trị mỗi key? Dùng database — [`07_database.md`](07_database.md).

---

## 1. Chọn backend

```dart
// platform/infra/lib/src/storage/contracts/storage_type.dart
enum StorageType {
  /// SharedPreferences storage (plain text with software-level encryption).
  pref,

  /// Hardware-backed secure storage.
  secure,
}
```

| Dùng `StorageType.secure` cho | Dùng `StorageType.pref` cho |
|:--|:--|
| Auth token, refresh token | Theme mode, locale |
| Hồ sơ người dùng hoặc dữ liệu cá nhân được cache | Cờ "đã xem onboarding" |
| Mọi thứ kẻ có được thiết bị sẽ muốn | Preference UI không nhạy cảm |

`secure` dựa trên secure store của platform và chậm hơn. `pref` dựa trên SharedPreferences. Cả hai niêm phong mọi giá trị bằng AES-256-CBC trước khi ghi, nên `pref` không phải plain text trên đĩa. Việc niêm phong chỉ bảo đảm bí mật: giá trị bị sửa không bị phát hiện, nên đừng dùng storage để chứng minh ai đã ghi giá trị. Bạn không bao giờ chạm trực tiếp backend. Bạn gọi `StorageManager.getStorage(type)` và bọc kết quả vào `StorageValue`.

`secure` là gì trên từng platform:

| Platform | `secure` là |
|:--|:--|
| Android | KeyStore |
| iOS | Keychain, đọc được sau lần mở khoá đầu tiên |
| macOS | login keychain |
| Windows | store Windows của `flutter_secure_storage` (build cần Visual Studio 2022 với workload C++ desktop và ATL) |
| Linux | một Secret Service (gnome-keyring, KWallet) qua libsecret; một phiên có thể không chạy cái nào |
| Web | `localStorage` của trình duyệt, được niêm phong bằng crypto API của trình duyệt; cần `https` hoặc `localhost`, và script chạy trong origin của trang đọc được nó |

Khi platform không có secure store nào, app quyết định chuyện gì xảy ra, theo từng platform, trong `AppProfile`: `PlatformFacts(secureStorage: ...)` ở `apps/<id>/lib/app/app_profile.dart` (RULE-80). `SecureStoragePolicy.required` là mặc định: boot dừng với `B01` và không xoá gì. `memoryFallback` giữ giá trị secure của lần chạy này trong bộ nhớ, không ghi gì secure xuống đĩa và log một cảnh báo. Khi đó phiên đăng nhập kéo dài đến lúc app thoát. `apps/mobile` đặt `memoryFallback` chỉ cho Linux; Keychain bị khoá trên điện thoại là lý do để dừng, không bao giờ để khởi động rỗng. Phiên Linux có keyring bị khoá sẽ chặn ở một prompt lần đầu; hãy mở khoá lúc đăng nhập.

## 2. Phụ thuộc `platform_infra`

Package sở hữu khai báo `platform_infra` và `injectable` trong `dependencies:`, như [`modules/auth/pubspec.yaml`](../../../modules/auth/pubspec.yaml) làm. Version chỉ nằm ở catalog `pubspec_dependencies.yaml` (RULE-74). Chạy `flutter pub get` sau đó.

## 3. Khai báo key trong `utils/` của package sở hữu

Không bao giờ trong `platform_core` hay `platform_infra` (RULE-09, RULE-44). Ví dụ là auth token, lấy từ [`auth_constants.dart`](../../../modules/auth/lib/src/data/utils/auth_constants.dart):

```dart
/// Physical storage keys owned by the auth module — no other package reads them.
class AuthStorageKeys {
  AuthStorageKeys._();

  static const String TOKEN = 'token';
}
```

Cùng file chứa endpoint của module (`AuthApiConstants`). Quy ước: constructor private, `UPPER_SNAKE_CASE`, một class key cho mỗi owner. Các owner của shell theo cùng quy ước trong `platform/shell/lib/src/adapters/utils/`. Key là tên vật lý đã nằm trên thiết bị người dùng: đổi tên làm mồ côi dữ liệu đang lưu dưới nó.

## 4. Khai báo `StorageValue` bên trong owner

Inject `StorageManager`, chọn backend và trỏ vào key của bạn. Từ [`auth_local_data_source.dart`](../../../modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart):

```dart
@lazySingleton
class AuthLocalDataSource {
  AuthLocalDataSource(this._storageManager);

  final StorageManager _storageManager;

  late final _token = StorageValue<String>(
    _storageManager.getStorage(StorageType.secure),
    AuthStorageKeys.TOKEN,
  );

  @PostConstruct(preResolve: true)
  Future<void> initialize() => _token.readFromStorage();
}
```

Field là private và `late final`: không ai ngoài class chạm được `StorageValue` thô, chỉ các method bạn chọn mở ra. Owner có nhiều giá trị thì nạp chúng cùng lúc: `await Future.wait([_a.readFromStorage(), _b.readFromStorage()])`.

> [!CAUTION]
> Đăng ký owner là `@singleton` hoặc `@lazySingleton`, không bao giờ `@injectable` (RULE-45). Factory dựng instance mới với cache rỗng ở mỗi điểm inject, nên getter đồng bộ trả `null` dù giá trị đã nằm trên đĩa. `@PostConstruct(preResolve: true)` khiến DI await việc đọc đĩa trước khi đồ thị được giao cho app.

## 5. Sinh phần đăng ký

```bash
dart run build_runner build --workspace
```

Phần đăng ký, kể cả `await` của `initialize()`, nằm trong `lib/di/module.module.dart` được sinh của package. Cho tới khi sinh lại, owner chưa được đăng ký, và lần inject đầu tiên fail lúc boot với *"… is not registered"*, thứ mà `flutter analyze` không thấy.

## 6. Đọc và ghi giá trị

| Thành viên | Hành vi |
|:--|:--|
| `value` (get) | Đọc cache trong bộ nhớ, đồng bộ. `null` trước khi nạp |
| `value = x` (set) | Cập nhật cache và thông báo ngay, và bắt đầu ghi đĩa mà không chờ (`null` xoá key) |
| `save(x)` | Như trên, trả một `Future` hoàn tất khi giá trị đã nằm trên đĩa |
| `remove()` | Xoá cache và thông báo; `Future` hoàn tất khi key bị xoá |
| `readFromStorage()` | Nạp cache từ đĩa. `await` nó trong `@PostConstruct` |
| `addListener(cb)` / `listen(cb)` | `ChangeNotifier` cho Provider, hoặc `Stream` broadcast cho BLoC |

```dart
_token.value = 'abc123';          // cache and listeners now, disk fire-and-forget
await _token.save('abc123');      // the same, and wait until it is on disk
final t = _token.value;           // instant, from memory
await _token.remove();            // clear, and wait until deleted
```

Đọc ngay sau khi ghi trả giá trị mới. Các lần ghi được tuần tự hoá, nên giá trị đặt sau cùng là giá trị còn lại trên đĩa. Ghi thất bại được log và không bao giờ ném. Dùng `save` và `remove` khi bên gọi phải biết giá trị đã bền, và dùng setter khi cache là thứ quan trọng.

## 7. Lưu enum hoặc kiểu tuỳ biến

`StorageValue<T>` đọc lại trực tiếp `num`, `String`, `bool`, `Map<String, dynamic>` và danh sách của chúng. Enum được lưu theo `name` và cần `reviver`. Kiểu khác được lưu qua `toJson()` và cần `reviver`; thiếu nó constructor ném `ArgumentError`. Từ [`theme_storage_impl.dart`](../../../platform/shell/lib/src/adapters/theme_storage_impl.dart):

```dart
late final _themeMode = StorageValue<ThemeMode>(
  _storageManager.getStorage(StorageType.pref),
  ThemeStorageKeys.THEME_MODE,
  reviver: (key, value) {
    if (value == null) return _defaultMode;
    return ThemeMode.values.byName(value.toString());
  },
);
```

`reviver` được gọi một lần cho mỗi lần decode, và mỗi lần đọc `value` lại decode, nên giữ nó không có side effect. Bool có mặc định thì giữ private và mở qua một getter cùng một method, như [`app_boot_storage.dart`](../../../platform/shell/lib/src/adapters/app_boot_storage.dart) làm với `viewedOnboard` và `markOnboardViewed()`.

## 8. Chia sẻ giá trị qua ranh giới package

Package không được phụ thuộc package khác chỉ để đọc giá trị đã lưu của nó, và `StorageValue` luôn private với owner (RULE-44). Hãy công bố một interface và cài đặt nó ở nơi dữ liệu sống:

- Giá trị trung lập sản phẩm (app nào cũng có, không module nào sở hữu) có interface trong `platform_core`. `IThemeStorage` và `ILanguageStorage` do các adapter của shell cài đặt và `platform_ui` đọc.
- Giá trị thuộc về một module có interface trong `lib/src/api/` của module đó, được export bởi `lib/<id>.dart`.

Theme là ví dụ sống. Contract ([`i_theme_storage.dart`](../../../platform/core/lib/src/contracts/i_theme_storage.dart)) không để lộ type storage nào:

```dart
abstract class IThemeStorage {
  ThemeMode getThemeMode();
  void saveThemeMode(ThemeMode mode);
}
```

Owner cài đặt nó với `@Singleton(as: IThemeStorage)`. Bên dùng như `ThemeProvider` chỉ phụ thuộc `IThemeStorage` và không thấy key, backend hay `StorageValue`.

> [!WARNING]
> Đăng ký implementation `as: IThemeStorage` chỉ làm nó resolve được như `IThemeStorage`. Nếu interface thứ hai phải resolve ra cùng instance, bind nó trong một `@module` (RULE-14, [`05_di.md`](05_di.md)).

## 9. Chọn key không bị dành riêng

Các backend từ chối key mà tầng storage dùng cho chính nó: `firstTimeOpenApp` và mọi key bắt đầu bằng `_internal_`. Constructor của `StorageValue` gọi `isValidKey` và ném `ArgumentError('Access to reserved key "..." is forbidden.')`, nên key sai fail ồn ào ngay lúc dựng.

---

## Kiểm tra

```bash
dart run build_runner build --workspace                  # đăng ký của owner
flutter analyze                                          # No issues found!
cd platform/infra && flutter test                        # test của chính cơ chế
cd apps/mobile && flutter test test/di_smoke_test.dart   # owner resolve và nạp được
```

Trên thiết bị, ghi giá trị, tắt app rồi mở lại: giá trị phải đọc ra đồng bộ ngay ở frame đầu. `grep -rn "_storageManager.getStorage" modules platform` liệt kê mọi owner, để bạn kiểm tra không package thứ hai nào khai báo key của bạn.

Checklist review:

- [ ] Class key nằm trong `utils/` của package sở hữu, constructor private, `UPPER_SNAKE_CASE`
- [ ] Field `StorageValue` là private và `late final` bên trong owner
- [ ] Backend chọn có chủ ý: `secure` cho mọi thứ nhạy cảm
- [ ] Owner là singleton, không `@injectable`, và await `readFromStorage()` trong `@PostConstruct(preResolve: true)`
- [ ] Có `reviver` cho enum hoặc kiểu tuỳ biến
- [ ] Truy cập liên package đi qua interface, không bao giờ dependency trực tiếp
- [ ] Lần ghi mà bên gọi phải chắc chắn dùng `save` / `remove` và await nó
- [ ] Key không bắt đầu bằng `_internal_`

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| Getter trả `null` dù giá trị có trên đĩa | Owner là `@injectable`, hoặc `readFromStorage()` không được await trong `@PostConstruct(preResolve: true)` | Làm nó thành singleton và nạp nó (bước 4) |
| `ArgumentError: Access to reserved key "…" is forbidden.` | Key bị dành riêng | Đổi tên key (bước 9) |
| `ArgumentError` khi dựng `StorageValue` kiểu tuỳ biến | Thiếu `reviver` | Thêm một cái (bước 7) |
| Giá trị vừa đặt trước khi app bị kill bị mất | Setter bắt đầu ghi và tiến trình kết thúc trước | `await save` / `remove` ở nơi giá trị phải sống sót (bước 6) |
| `… is not registered` lúc boot cho owner | Codegen chưa chạy từ lúc thêm annotation | `dart run build_runner build --workspace` (bước 5) |
| Package khác import package data của bạn để đọc giá trị | Chưa có contract ở ranh giới | Khai báo interface và cài đặt trong owner (bước 8) |
| Setting bị reset trong một lần chạy Linux; log nói *Secure storage is unavailable* | Phiên đó không có Secret Service, và policy là `memoryFallback` | Không mất gì: khởi động và mở khoá một Secret Service, giá trị sẽ về ở lần chạy sau |
| Boot dừng với `B01` trên desktop hoặc máy CI | Không có secure store và policy là `required` | Cung cấp store, hoặc đặt `secureStorage: SecureStoragePolicy.memoryFallback` cho platform đó |

## Liên quan

- Luật: RULE-09 (key trong `utils/`), RULE-14 (interface thứ hai qua `@module`), RULE-44 (không chia sẻ key), RULE-45 (owner là singleton, được nạp), RULE-74 (version chỉ ở catalog), RULE-80 (quyết định theo app nằm trong `apps/<id>/`) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — mã hoá, xử lý lỗi, các owner hiện có
- [`05_di.md`](05_di.md) — singleton so với factory, `@PostConstruct`
- [`07_database.md`](07_database.md) — khi nào bảng thắng cặp key-value
- [`13_app_composition.md`](13_app_composition.md) — `PlatformFacts` theo platform
