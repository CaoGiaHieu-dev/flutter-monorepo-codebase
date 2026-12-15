<!-- translated-from: docs/en/guides/02_new_domain_data.md@161e838 -->
# Hướng dẫn: Thêm Domain và Data vào một module

## Mục tiêu

Bạn thêm một năng lực nghiệp vụ vào một module — ví dụ xuyên suốt là `payment`. Bạn viết domain (luật nghiệp vụ thuần) và lớp data (code nói chuyện với thế giới bên ngoài) bên trong `lib/src/domain/` và `lib/src/data/` của module. Xong bước cuối, một màn hình gọi được một use case, dựa trên một repository biến mọi lỗi thành `Result`. Không có `throw` nào lọt tới UI.

## Điều kiện cần

- Môi trường đã chạy được — [`../getting-started/01_setup.md`](../getting-started/01_setup.md). Tutorial dựng một lát cắt nhỏ giống thế này: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md).
- Hai lớp dùng để làm gì và được import gì — [`../architecture/03_domain.md`](../architecture/03_domain.md), [`../architecture/04_data.md`](../architecture/04_data.md).

---

## 1. Bắt đầu từ module

Một module chỉ có một package, nên không có gì riêng để sinh cho domain và data. Mọi module được sinh đều đã có sẵn hai thư mục, mỗi thư mục một stub:

```bash
dart tools/module_generator/generate.dart payment          # module có màn hình
dart tools/module_generator/generate.dart payment --no-ui  # chỉ domain + data
```

- `lib/src/domain/repositories/i_payment_repository.dart` — `IPaymentRepository` với `ping()` làm chỗ giữ chỗ;
- `lib/src/data/repositories_impl/payment_repository_impl.dart` — `PaymentRepositoryImpl extends BaseRepository`, đăng ký `@LazySingleton(as: IPaymentRepository)`.

Thay `ping()` bằng các thao tác thật (bước 5 và 9). Mọi thư mục khác tạo cùng file đầu tiên của nó: `entities/`, `params/`, `usecases/` ở domain; `models/` và `data_sources/{remote,local}/` ở lớp data; `utils/` cho hằng số mà lớp đó sở hữu (RULE-09).

## 2. Lên thứ tự xây dựng

Mỗi bước chỉ phụ thuộc các bước phía trên:

| # | Lớp | Gì | Ở đâu, dưới `modules/<name>/lib/src/` |
| :-- | :-- | :-- | :-- |
| 1 | Domain | Entity | `domain/entities/` |
| 2 | Domain | Params | `domain/params/` |
| 3 | Domain | Repository interface | `domain/repositories/` |
| 4 | Domain | UseCase | `domain/usecases/` |
| 5 | Data | Model | `data/models/` |
| 6 | Data | DataSource | `data/data_sources/{remote,local}/` |
| 7 | Data | RepositoryImpl | `data/repositories_impl/` |

> [!CAUTION]
> Domain là Dart thuần (RULE-03). Một file dưới `lib/src/domain/` chỉ import file domain của chính nó, `package:platform_core/domain.dart`, các library `dart:` mà VM có, và package không gắn Flutter như `freezed_annotation` và `injectable`. Không Flutter, không `dio`, không `drift`. `arch_check` R2 cưỡng chế điều này. Lớp data không bao giờ import lớp feature, và lớp feature không bao giờ import lớp data (R3).

## 3. Viết entity

Freezed và bất biến, có constructor riêng `const Class._()` để sau này thêm method (RULE-49). Code thật từ [`modules/auth/lib/src/domain/entities/user_entity.dart`](../../../modules/auth/lib/src/domain/entities/user_entity.dart):

```dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_entity.freezed.dart';

@freezed
abstract class UserEntity with _$UserEntity {
  const UserEntity._();

  const factory UserEntity({required String id, String? email, String? name}) =
      _UserEntity;
}
```

Entity chỉ mang field nghiệp vụ — không `statusCode`, không `message`, không JSON. Parse payload là việc của lớp data.

## 4. Viết params

Cũng là Freezed. Code thật từ [`login_params.dart`](../../../modules/auth/lib/src/domain/params/login_params.dart). Dùng `NoParams` từ `platform_core` khi use case không nhận đầu vào.

```dart
@freezed
abstract class LoginParams with _$LoginParams {
  const factory LoginParams({required String email, required String password}) =
      _LoginParams;
}
```

## 5. Khai báo repository interface

File là `i_<name>_repository.dart` và class có tiền tố `I` (RULE-78). Mọi method trả `Result<T>`:

```dart
// modules/payment/lib/src/domain/repositories/i_payment_repository.dart
import 'package:platform_core/domain.dart';

import '../entities/payment_entity.dart';
import '../params/charge_params.dart';

abstract class IPaymentRepository {
  Future<Result<PaymentEntity>> charge(ChargeParams params);
}
```

Interface nằm ở domain còn phần cài đặt nằm ở lớp data. Nhờ vậy domain không dính Dio, Firebase hay Drift.

## 6. Viết use case

`@injectable`, kế thừa `BaseUseCase<Return, Params>`, trả `Result<T>`, một thao tác. Code thật từ [`login_usecase.dart`](../../../modules/auth/lib/src/domain/usecases/login_usecase.dart):

```dart
@injectable
class LoginUseCase extends BaseUseCase<UserEntity, LoginParams> {
  LoginUseCase(this._repository);

  final IAuthRepository _repository;

  @override
  Future<Result<UserEntity>> call(LoginParams params) =>
      _repository.login(params);
}
```

Dependency đến qua constructor. Không bao giờ gọi `getIt<T>()` trong use case (RULE-11).

## 7. Viết model

Freezed và `json_serializable`, `implements BaseModel<Entity>`, kèm mapper `toEntity()`. Code thật từ [`user_model.dart`](../../../modules/auth/lib/src/data/models/user_model.dart):

```dart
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

Model có hình dạng của payload. `toEntity()` là nơi nó thu hẹp lại: `token` bị bỏ, vì credential không phải một phần của việc người dùng là ai. Khi server đặt tên field khác, thêm `@JsonKey(name: '…')` chỉ trong model.

## 8. Viết data source

Thư mục là `data_sources/remote/` (Retrofit) và `data_sources/local/` (storage hoặc database) — không bao giờ `datasources/` (RULE-40).

Data source trả Model, không bao giờ Entity, và không bao giờ lộ type được sinh (một Drift row, một Retrofit envelope) trong signature (RULE-41). Sample `cache` minh hoạ:

```dart
abstract class ICacheEntryLocalDataSource {
  Future<void> save(String key, String value);

  Future<CacheEntryModel?> getEntry(String key);
}
```

Data source để exception nổi lên. Chỉ repository mới bắt. Data source lưu một setting key-value theo [`06_storage.md`](06_storage.md); cái dùng SQL theo [`07_database.md`](07_database.md); client Retrofit được dựng trong một `@module` ([`05_di.md`](05_di.md)) và được mô tả ở [`08_networking.md`](08_networking.md).

## 9. Cài đặt repository

Kế thừa `BaseRepository` và bọc mọi lời gọi trong `execute()` (async) hoặc `executeSync()`. Code thật từ [`cache_entry_repository_impl.dart`](../../../modules/cache/lib/src/data/repositories_impl/cache_entry_repository_impl.dart):

```dart
@LazySingleton(as: ICacheEntryRepository)
class CacheEntryRepositoryImpl extends BaseRepository
    implements ICacheEntryRepository {
  CacheEntryRepositoryImpl(this._local);

  final ICacheEntryLocalDataSource _local;

  @override
  Future<Result<CacheEntryEntity?>> getByKey(String key) {
    return execute<CacheEntryModel?, CacheEntryEntity?>(
      () => _local.getEntry(key),
      mapper: (model) => model?.toEntity(),
    );
  }
}
```

Data source trả model, và `mapper` biến chúng thành entity tại ranh giới này. Không gì phía trên lớp này thấy model. `execute` còn nhận `successCondition` và `onSuccess`: [`auth_repository_impl.dart`](../../../modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart) dùng chúng để biến một response 200 có body lỗi thành `Failure` trước khi map.

`execute` và `executeSync` bắt mọi thứ rồi đưa qua `ErrorHandler.handleError(e)` ([`base_repository.dart`](../../../platform/core/lib/src/data/base_repository.dart)). Không bao giờ gọi `AppFailure.fromException()` và không bao giờ để `throw` rời lớp data (RULE-42, RULE-43).

> [!WARNING]
> `ErrorHandler` biết `AppException`, `SocketException`, `HttpException`, `FormatException` và những gì một `ErrorClassifier` đã đăng ký nhận (`DioFailureClassifier` cho Dio). `FirebaseException` rơi vào failure không xác định, và bản release hiện *"Unknown error occurred"*. Nếu module của bạn dùng Firebase, hãy đăng ký một `ErrorClassifier` từ DI module của nó bằng `ErrorHandler.registerClassifier`.

## 10. Khai báo dependency và sinh lại

Module có một `pubspec.yaml`. Generator đã ghi bộ khởi đầu; thêm phần còn lại khi code của bạn bắt đầu import:

- `platform_core` — luôn luôn (domain import `domain.dart`, data import `platform_core.dart`);
- `freezed_annotation` (và `freezed` trong `dev_dependencies:`) cùng entity đầu tiên; `json_annotation` và `json_serializable` cùng model đầu tiên;
- `platform_infra` cho storage, database hoặc Dio; `drift` / `retrofit` khi data source cần.

Ghi entry của bên thứ ba với giá trị rỗng và để `dart tools/dependency_sync.dart` điền version từ catalog (RULE-74). Package trong workspace là dependency `path:`. `arch_check` R5 fail với import chưa khai báo, và `check_unused_packages` fail với khai báo không ai import (RULE-06).

Rồi sinh lại:

```bash
flutter pub get
dart run build_runner build --workspace
flutter analyze
```

## 11. Dùng nó từ màn hình

Trong một module, lớp feature chạm tới domain qua use case, không bao giờ qua `src/data/` (R3). Inject use case ở constructor của controller. Injectable resolve nó từ các đăng ký của chính module:

```dart
// modules/payment/lib/src/feature/provider/payment_provider.dart
@injectable
class PaymentProvider extends BaseProvider<PaymentEntity> {
  PaymentProvider(this._chargeUseCase);

  final ChargeUseCase _chargeUseCase;

  Future<void> charge(ChargeParams params) => executeOperation(
    OperationConfig(operation: () => _chargeUseCase(params)),
  );
}
```

Route vẫn tạo controller bằng `getIt<PaymentProvider>()` ([`03_state_management.md`](03_state_management.md)). Sau khi đổi constructor, cập nhật các test được sinh: dựng controller từ use case trên một fake viết tay của `IPaymentRepository` (RULE-61), như [`auth_provider_test.dart`](../../../modules/auth/test/feature/auth_provider_test.dart) làm, và test repository bằng một data source giả.

Module khác cần năng lực này thì phụ thuộc `payment` và dùng contract được export từ `lib/payment.dart` ([`10_cross_feature.md`](10_cross_feature.md)). Nó không import được `src/domain/` của bạn.

---

## Kiểm tra

```bash
flutter analyze                                       # No issues found!
dart tools/arch_check/check.dart                      # R2 domain thuần, R3 hướng lớp, R5 dependency khai báo
dart tools/unused_checker/check_unused_packages.dart  # không có package thừa
cd modules/payment && flutter test                    # test domain, data và feature
cd apps/mobile && flutter test test/di_smoke_test.dart   # chuỗi provider <- use case <- repository dựng được
```

Smoke test dựng mọi lazy singleton và mọi factory `@injectable` từ đồ thị thật của app, nên một dependency mà không module nào đã ghép cung cấp sẽ fail ở đó, kèm tên type.

Checklist review:

- [ ] Domain không import Flutter, Dio, Drift hay Retrofit
- [ ] Entity là Freezed với `const Class._()`
- [ ] Repository interface ở domain, phần cài đặt ở lớp data
- [ ] UseCase là `@injectable`, trả `Result<T>`, dependency qua constructor
- [ ] Model có `toEntity()` và `implements BaseModel<E>`
- [ ] DataSource trả model, không lộ type được sinh, thư mục là `data_sources/`
- [ ] RepositoryImpl kế thừa `BaseRepository` và dùng `execute()` / `executeSync()`
- [ ] Không `AppFailure.fromException()`, không `throw` rời lớp data
- [ ] Mọi dependency đều khai báo đúng mục

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `arch_check` R2 fail | Một file domain import Flutter, Dio, một library `platform_*` khác `domain.dart`, hoặc lớp data | Chuyển code đó sang lớp data hoặc feature (bước 2) |
| `arch_check` R3 fail | Lớp feature import `src/data/` hoặc ngược lại | Đi qua use case và repository interface (bước 11) |
| `arch_check` R5 fail, hoặc `check_unused_packages` báo một mục | Dependency được import mà chưa khai báo, hoặc khai báo mà không dùng | Khai báo dưới `dependencies:`, hoặc bỏ đi (bước 10) |
| Lỗi `401` hay lỗi mạng làm sập màn hình | Có gì đó throw vượt qua repository | Bọc lời gọi trong `execute()` (bước 9) |
| Bản release hiện *"Unknown error occurred"* với lỗi Firebase | `ErrorHandler` không có nhánh Firebase | Đăng ký một `ErrorClassifier` (bước 9) |
| `IPaymentRepository is not registered` lúc boot | Module chưa được ghép vào app, hoặc codegen cũ | Kiểm tra `apps/<id>/lib/di/injection.dart` và pubspec của app, rồi `build_runner` ([`05_di.md`](05_di.md)) |

## Liên quan

- Luật: RULE-03 (domain thuần), RULE-06 (dependency khai báo), RULE-40 (`data_sources/`), RULE-41 (model, không phải entity), RULE-42 (`execute()`), RULE-43 (`ErrorHandler`), RULE-49 (entity và use case), RULE-61 (fake viết tay), RULE-78 (tiền tố `I`) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`01_new_feature.md`](01_new_feature.md) — phía màn hình của một module
- [`06_storage.md`](06_storage.md) · [`07_database.md`](07_database.md) · [`08_networking.md`](08_networking.md)
- [`../architecture/03_domain.md`](../architecture/03_domain.md) · [`../architecture/04_data.md`](../architecture/04_data.md)
