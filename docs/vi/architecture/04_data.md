<!-- translated-from: docs/en/architecture/04_data.md@37796af -->
# Tầng Data

Tầng data hiện thực các interface repository mà domain khai báo. Nó nói chuyện với mạng, lưu trữ và database, rồi biến thứ chúng trả về thành entity của domain. Nó nằm trong `modules/<id>/lib/src/data/`. Ví dụ: `modules/auth/lib/src/data/` (mạng + lưu trữ bảo mật) và `modules/cache/lib/src/data/` (một database Drift).

---

## 1. Những gì đặt ở đây

| Thư mục | Chứa |
|:--|:--|
| `models/` | hình dạng dữ liệu khi truyền tải (Freezed + JSON, hoặc dòng Drift), ánh xạ sang entity bằng `toEntity()` |
| `data_sources/remote/` | API Retrofit trên `Dio` dùng chung |
| `data_sources/local/` | truy cập lưu trữ hoặc database |
| `repositories_impl/` | `<Name>RepositoryImpl extends BaseRepository implements I<Name>Repository` |
| `database/` | database Drift riêng của module, bảng và DAO, nếu có |
| `di/` | các class `@module` cho kiểu mà injectable không gắn annotation được (một API Retrofit) |
| `utils/` | đường dẫn endpoint, key lưu trữ, hằng số |

Thư mục tên là `data_sources/`, không bao giờ `datasources/` (RULE-40, `arch_check` R14). Tầng data import domain của chính nó và các package platform; không bao giờ import feature của chính nó (RULE-04).

---

## 2. `BaseRepository.execute` — repository không có `try`/`catch`

Mọi repository kế thừa `BaseRepository` từ `platform_core`. `execute` của nó chạy một request, bắt mọi exception và trả về một `Result`:

```dart
// platform/core/lib/src/data/base_repository.dart (chữ ký)
Future<Result<T>> execute<R, T>(
  Future<R> Function() request, {
  T Function(R data)? mapper,
  FutureOr<void> Function(R response)? onSuccess,
  FutureOr<void> Function(R response)? onFailure,
  bool Function(R response)? successCondition,
});
```

- `request` — lời gọi data source.
- `mapper` — model sang entity.
- `successCondition` — từ chối một response server trả 2xx nhưng không phải thành công.
- Một exception trở thành `Result.failure(ErrorHandler.handleError(e))` (RULE-43). UI không bao giờ thấy lỗi bị ném (RULE-42).

`executeSync` làm điều tương tự cho việc đồng bộ. Repository của auth dùng `execute` cho đăng nhập, refresh và đăng xuất:

```dart
// modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart
@LazySingleton(as: IAuthRepository)
class AuthRepositoryImpl extends BaseRepository implements IAuthRepository {
  AuthRepositoryImpl(this._remote, this._local);

  final AuthRemoteDataSource _remote;
  final AuthLocalDataSource _local;

  @override
  Future<Result<void>> logout() => execute<void, void>(_local.clearUserToken);
  // login và refreshToken: xem file
}
```

---

## 3. Model

Model là hình dạng dữ liệu trên đường truyền hoặc trên đĩa. Nó hiện thực `BaseModel<Entity>` và tự ánh xạ sang domain:

```dart
// modules/auth/lib/src/data/models/user_model.dart
@freezed
abstract class UserModel with _$UserModel implements BaseModel<UserEntity> {
  const UserModel._();

  const factory UserModel({
    required String id,
    String? email,
    String? name,
    String? token,
  }) = _UserModel;

  factory UserModel.fromJson(Map<String, dynamic> json) =>
      _$UserModelFromJson(json);

  @override
  UserEntity toEntity() => UserEntity(id: id, email: email, name: name);
}
```

`token` ở lại tầng data; entity không bao giờ mang nó.

---

## 4. Data source

Bốn luật giữ chúng đơn giản:

1. **Trả về model, không bao giờ entity.** Ánh xạ là việc của repository.
2. **Không để lộ transport.** Không `Response`, `DioException` hay kiểu dòng Drift nào lọt vào API công khai của repository.
3. **Để exception nổi lên.** `execute` bắt chúng; data source nào bắt lỗi rồi trả `null` là giấu mất nguyên nhân.
4. **Key lưu trữ thuộc về module.** Khai chúng trong `utils/` của module và giữ giá trị trong một singleton, được nạp lúc khởi động (RULE-44, RULE-45):

```dart
// modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart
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

Data source remote là một interface Retrofit trên `Dio` của app, đăng ký từ một class `@module` (`modules/auth/lib/src/data/di/auth_data_di_module.dart`). Tuỳ chọn cho từng request, như "không gửi header auth", đặt trong `@Extra` ([`../guides/08_networking.md`](../guides/08_networking.md)).

---

## 5. Viết một repository mới

1. Khai interface trong domain ([03_domain.md](03_domain.md)).
2. Thêm model và data source.
3. Hiện thực repository bằng `execute`, gắn `@LazySingleton(as: I<Name>Repository)`.
4. Chạy `dart run build_runner build --workspace`.
5. Test nó dưới `modules/<id>/test/data/` với data source giả, như `modules/auth/test/data/auth_data_test.dart`.

Từng bước: [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md). Database: [`../guides/07_database.md`](../guides/07_database.md).

---

## Liên quan

- [02_core.md](02_core.md#3-platform_infra--mạng-lưu-trữ-database) — cơ chế mạng, lưu trữ và database
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-40, RULE-42, RULE-43, RULE-44, RULE-45
