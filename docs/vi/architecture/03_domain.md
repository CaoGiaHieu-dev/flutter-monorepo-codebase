<!-- translated-from: docs/en/architecture/03_domain.md@c3e750c -->
# Tầng Domain

Domain là lõi nghiệp vụ của một module: module *làm* gì, mà không cần biết dữ liệu được lấy hay hiển thị ra sao. Nó nằm trong `modules/<id>/lib/src/domain/`. Ví dụ thực tế là `modules/auth/lib/src/domain/`.

---

## 1. Những gì đặt ở đây

| Thư mục | Chứa | Ví dụ |
|:--|:--|:--|
| `entities/` | đối tượng nghiệp vụ bất biến (Freezed) | `UserEntity` |
| `repositories/` | **interface** repository (tiền tố `I`, RULE-78) | `IAuthRepository` |
| `usecases/` | mỗi file một hành động, một `BaseUseCase<R, Params>` | `LoginUseCase` |
| `params/` | đầu vào của một use case | `LoginParams` |

Tầng data hiện thực các interface ([04_data.md](04_data.md)); tầng feature gọi các use case ([05_features.md](05_features.md)). Từ đây không thấy được feature hay data.

---

## 2. Dart thuần

Code domain là Dart thuần (RULE-03, `arch_check` R2). Một file dưới `lib/src/domain/` được import:

- các file khác trong domain của chính nó;
- `package:platform_core/domain.dart` — không bao giờ `platform_core.dart`, vốn kéo theo Flutter;
- các thư viện `dart:` mà Dart VM có (`dart:async`, `dart:core`, …);
- các package hosted không gắn với Flutter, transport hay engine lưu trữ — `freezed_annotation`, `injectable`.

Nó không được import Flutter, Dio, Retrofit, Drift, SharedPreferences, module khác, hay `data/` và `feature/` của chính nó.

Lý do: luật nghiệp vụ khi đó test được bằng `package:test`, không cần thiết bị hay cây widget, và vẫn đứng vững khi đổi HTTP client hay database. Khi domain cần thứ trông giống UI (màu, icon), hãy mô hình nó bằng enum hoặc kiểu nguyên thuỷ và để feature quyết định vẽ ra sao.

---

## 3. Bộ từ vựng chung

`package:platform_core/domain.dart` export những gì mọi domain dùng:

| Kiểu | Là gì |
|:--|:--|
| `Result<T>` | kiểu trả về của mọi use case và phương thức repository: `Success`, `Failure`, `None`, `Cancel` |
| `AppFailure` | lỗi bên trong một `Failure`: `network`, `server`, `auth`, `storage`, `validation`, `parse`, `cache`, `service` |
| `BaseUseCase<R, Params>` | `FutureOr<Result<R>> call(Params params)` |
| `NoParams` | `Params` của use case không nhận tham số |
| `BaseEntity<T>` | phong bì từ server: `statusCode`, `data`, `message`, `isSuccess` |
| `PaginatedEntity<T>` | một trang các mục kèm `MetaPaginate` |

`Result<T>` biến thất bại thành một phần của kiểu. Nơi gọi buộc phải xử lý nó, và không gì ném lỗi lên UI (RULE-42):

```dart
final result = await loginUseCase(params);
final user = result.dataOrNull;        // null khi thất bại
final failure = result.errorOrNull;    // null khi thành công
await result.whenAsync(
  success: (user) => ...,
  failure: (error) => ...,
  none: () => ...,
  cancel: () => ...,
);
```

`mapData`, `flatMap` và `getOrElse` biến đổi một result mà không cần mở nó ra.

---

## 4. Một use case đầy đủ

```dart
// modules/auth/lib/src/domain/usecases/login_usecase.dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/domain.dart';

import '../entities/user_entity.dart';
import '../params/login_params.dart';
import '../repositories/i_auth_repository.dart';

@injectable
class LoginUseCase extends BaseUseCase<UserEntity, LoginParams> {
  LoginUseCase(this._repository);

  final IAuthRepository _repository;

  @override
  Future<Result<UserEntity>> call(LoginParams params) =>
      _repository.login(params);
}
```

Use case là một factory `@injectable`: nó không giữ state. Nó phụ thuộc vào interface repository, không bao giờ vào bản hiện thực.

---

## 5. Đặt tên

| Thành phần | File | Class |
|:--|:--|:--|
| Entity | `user_entity.dart` | `UserEntity` |
| Interface repository | `i_auth_repository.dart` | `IAuthRepository` |
| Use case | `login_usecase.dart` | `LoginUseCase` |
| Params | `login_params.dart` | `LoginParams` |

Entity dùng Freezed với constructor private (`const UserEntity._();`) để có thể mang getter. Bảng đặt tên đầy đủ: [`../reference/02_naming.md`](../reference/02_naming.md).

---

## 6. Thêm vào domain

1. Thêm entity vào `entities/`, rồi chạy `dart run build_runner build --workspace`.
2. Thêm phương thức vào interface repository, trả về `Future<Result<T>>`.
3. Thêm một use case gọi nó.
4. Hiện thực phương thức đó ở tầng data ([04_data.md](04_data.md)).
5. Test use case dưới `modules/<id>/test/domain/` với một repository giả, như `modules/auth/test/domain/login_usecase_test.dart`.

Từng bước: [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md).

---

## Liên quan

- [04_data.md](04_data.md) — các interface được hiện thực ra sao
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-03, RULE-42, RULE-78
