# Domain layer

The domain is a module's business core: what the module *does*, with no idea how data is fetched or shown. It lives in `modules/<id>/lib/src/domain/`. The working example is `modules/auth/lib/src/domain/`.

---

## 1. What goes here

| Folder | Holds | Example |
|:--|:--|:--|
| `entities/` | immutable business objects (Freezed) | `UserEntity` |
| `repositories/` | repository **interfaces** (`I` prefix, RULE-78) | `IAuthRepository` |
| `usecases/` | one action each, a `BaseUseCase<R, Params>` | `LoginUseCase` |
| `params/` | the input of a use case | `LoginParams` |

The data layer implements the interfaces ([04_data.md](04_data.md)); the feature calls the use cases ([05_features.md](05_features.md)). Neither the feature nor the data layer is visible from here.

---

## 2. Pure Dart

Domain code is pure Dart (RULE-03, `arch_check` R2). A file under `lib/src/domain/` may import:

- other files of its own domain;
- `package:platform_core/domain.dart` — never `platform_core.dart`, which pulls in Flutter;
- `dart:` libraries the Dart VM has (`dart:async`, `dart:core`, …);
- hosted packages that are not tied to Flutter, a transport or a persistence engine — `freezed_annotation`, `injectable`.

It may not import Flutter, Dio, Retrofit, Drift, SharedPreferences, another module or its own `data/` or `feature/`.

Why: the business rules then test with `package:test`, with no device and no widget tree, and they survive a change of HTTP client or database. When a domain needs something that looks like UI (a colour, an icon), model it as an enum or a primitive and let the feature decide how to draw it.

---

## 3. The shared vocabulary

`package:platform_core/domain.dart` exports what every domain uses:

| Type | What it is |
|:--|:--|
| `Result<T>` | the return type of every use case and repository method: `Success`, `Failure`, `None`, `Cancel` |
| `AppFailure` | the error inside a `Failure`: `network`, `server`, `auth`, `storage`, `validation`, `parse`, `cache`, `service` |
| `BaseUseCase<R, Params>` | `FutureOr<Result<R>> call(Params params)` |
| `NoParams` | the `Params` of a use case that takes none |
| `BaseEntity<T>` | the server envelope: `statusCode`, `data`, `message`, `isSuccess` |
| `PaginatedEntity<T>` | a page of items plus `MetaPaginate` |

`Result<T>` makes failure part of the type. The caller must handle it, and nothing throws to the UI (RULE-42):

```dart
final result = await loginUseCase(params);
final user = result.dataOrNull;        // null on failure
final failure = result.errorOrNull;    // null on success
await result.whenAsync(
  success: (user) => ...,
  failure: (error) => ...,
  none: () => ...,
  cancel: () => ...,
);
```

`mapData`, `flatMap` and `getOrElse` transform a result without unwrapping it.

---

## 4. A use case, in full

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

A use case is an `@injectable` factory: it holds no state. It depends on the repository interface, never on the implementation.

---

## 5. Naming

| Item | File | Class |
|:--|:--|:--|
| Entity | `user_entity.dart` | `UserEntity` |
| Repository interface | `i_auth_repository.dart` | `IAuthRepository` |
| Use case | `login_usecase.dart` | `LoginUseCase` |
| Params | `login_params.dart` | `LoginParams` |

Entities use Freezed with a private constructor (`const UserEntity._();`) so they can carry getters. Full naming table: [`../reference/02_naming.md`](../reference/02_naming.md).

---

## 6. Adding to the domain

1. Add the entity under `entities/`, then run `dart run build_runner build --workspace`.
2. Add the method to the repository interface, returning `Future<Result<T>>`.
3. Add a use case that calls it.
4. Implement the method in the data layer ([04_data.md](04_data.md)).
5. Test the use case under `modules/<id>/test/domain/` with a fake repository, as `modules/auth/test/domain/login_usecase_test.dart` does.

Step by step: [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md).

---

## Related

- [04_data.md](04_data.md) — how the interfaces are implemented
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-03, RULE-42, RULE-78
