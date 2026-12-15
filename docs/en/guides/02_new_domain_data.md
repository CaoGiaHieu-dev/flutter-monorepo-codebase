# Guide: Add Domain and Data to a Module

## Goal

You add a business capability to a module — the worked example is `payment`. You write the domain (pure business rules) and the data layer (the code that talks to the outside world) inside the module's `lib/src/domain/` and `lib/src/data/`. At the end a screen can call a use case, backed by a repository that turns every failure into a `Result`. No `throw` reaches the UI.

## Prerequisites

- A working setup — [`../getting-started/01_setup.md`](../getting-started/01_setup.md). The tutorial builds a small slice like this one: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md).
- What the two layers are for and what they may import — [`../architecture/03_domain.md`](../architecture/03_domain.md), [`../architecture/04_data.md`](../architecture/04_data.md).

---

## 1. Start from the module

A module has one package, so there is nothing separate to generate for domain and data. Every generated module already has both folders, each with one stub:

```bash
dart tools/module_generator/generate.dart payment          # a module with a screen
dart tools/module_generator/generate.dart payment --no-ui  # domain + data only
```

- `lib/src/domain/repositories/i_payment_repository.dart` — `IPaymentRepository` with a placeholder `ping()`;
- `lib/src/data/repositories_impl/payment_repository_impl.dart` — `PaymentRepositoryImpl extends BaseRepository`, registered `@LazySingleton(as: IPaymentRepository)`.

Replace `ping()` with the real operations (steps 5 and 9). Create every other folder with its first file: `entities/`, `params/`, `usecases/` in the domain; `models/` and `data_sources/{remote,local}/` in the data layer; `utils/` for constants the layer owns (RULE-09).

## 2. Plan the build order

Each step depends only on the ones above it:

| # | Layer | What | Where, under `modules/<name>/lib/src/` |
| :-- | :-- | :-- | :-- |
| 1 | Domain | Entity | `domain/entities/` |
| 2 | Domain | Params | `domain/params/` |
| 3 | Domain | Repository interface | `domain/repositories/` |
| 4 | Domain | UseCase | `domain/usecases/` |
| 5 | Data | Model | `data/models/` |
| 6 | Data | DataSource | `data/data_sources/{remote,local}/` |
| 7 | Data | RepositoryImpl | `data/repositories_impl/` |

> [!CAUTION]
> The domain is pure Dart (RULE-03). A file under `lib/src/domain/` imports only its own domain files, `package:platform_core/domain.dart`, `dart:` libraries the VM has, and non-Flutter packages such as `freezed_annotation` and `injectable`. No Flutter, no `dio`, no `drift`. `arch_check` R2 enforces it. The data layer never imports the feature layer, and the feature layer never imports the data layer (R3).

## 3. Write the entity

Freezed and immutable, with the private `const Class._()` constructor so you can add methods later (RULE-49). Real code from [`modules/auth/lib/src/domain/entities/user_entity.dart`](../../../modules/auth/lib/src/domain/entities/user_entity.dart):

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

An entity carries business fields only — no `statusCode`, no `message`, no JSON. Parsing a payload is the data layer's job.

## 4. Write the params

Also Freezed. Real code from [`login_params.dart`](../../../modules/auth/lib/src/domain/params/login_params.dart). Use `NoParams` from `platform_core` when a use case takes no input.

```dart
@freezed
abstract class LoginParams with _$LoginParams {
  const factory LoginParams({required String email, required String password}) =
      _LoginParams;
}
```

## 5. Declare the repository interface

The file is `i_<name>_repository.dart` and the class has the `I` prefix (RULE-78). Every method returns `Result<T>`:

```dart
// modules/payment/lib/src/domain/repositories/i_payment_repository.dart
import 'package:platform_core/domain.dart';

import '../entities/payment_entity.dart';
import '../params/charge_params.dart';

abstract class IPaymentRepository {
  Future<Result<PaymentEntity>> charge(ChargeParams params);
}
```

The interface lives in the domain and the implementation in the data layer. That keeps the domain free of Dio, Firebase and Drift.

## 6. Write the use case

`@injectable`, extends `BaseUseCase<Return, Params>`, returns `Result<T>`, one operation. Real code from [`login_usecase.dart`](../../../modules/auth/lib/src/domain/usecases/login_usecase.dart):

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

Dependencies come through the constructor. Never call `getIt<T>()` inside a use case (RULE-11).

## 7. Write the model

Freezed and `json_serializable`, `implements BaseModel<Entity>`, with a `toEntity()` mapper. Real code from [`user_model.dart`](../../../modules/auth/lib/src/data/models/user_model.dart):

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

The model has the shape of the payload. `toEntity()` is where it narrows: the `token` is dropped, because a credential is not part of who the user is. When the server spells a field differently, add `@JsonKey(name: '…')` in the model only.

## 8. Write the data source

The folders are `data_sources/remote/` (Retrofit) and `data_sources/local/` (storage or database) — never `datasources/` (RULE-40).

A data source returns a Model, never an Entity, and never exposes a generated type (a Drift row, a Retrofit envelope) in its signatures (RULE-41). The `cache` sample shows it:

```dart
abstract class ICacheEntryLocalDataSource {
  Future<void> save(String key, String value);

  Future<CacheEntryModel?> getEntry(String key);
}
```

A data source lets exceptions bubble up. Only the repository catches. A data source that persists a key-value setting follows [`06_storage.md`](06_storage.md); one that uses SQL follows [`07_database.md`](07_database.md); a Retrofit client is built in a `@module` ([`05_di.md`](05_di.md)) and described in [`08_networking.md`](08_networking.md).

## 9. Implement the repository

Extend `BaseRepository` and wrap every call in `execute()` (async) or `executeSync()`. Real code from [`cache_entry_repository_impl.dart`](../../../modules/cache/lib/src/data/repositories_impl/cache_entry_repository_impl.dart):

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

The data source returns models, and `mapper` turns them into entities at this boundary. Nothing above this layer sees a model. `execute` also takes `successCondition` and `onSuccess`: [`auth_repository_impl.dart`](../../../modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart) uses them to turn a 200 response with an error body into a `Failure` before it maps.

`execute` and `executeSync` catch everything and send it through `ErrorHandler.handleError(e)` ([`base_repository.dart`](../../../platform/core/lib/src/data/base_repository.dart)). Never call `AppFailure.fromException()` and never let a `throw` leave the data layer (RULE-42, RULE-43).

> [!WARNING]
> `ErrorHandler` knows `AppException`, `SocketException`, `HttpException`, `FormatException` and whatever a registered `ErrorClassifier` claims (`DioFailureClassifier` for Dio). A `FirebaseException` falls to the unknown failure, and a release build shows *"Unknown error occurred"*. If your module uses Firebase, register an `ErrorClassifier` from its DI module with `ErrorHandler.registerClassifier`.

## 10. Declare the dependencies and regenerate

The module has one `pubspec.yaml`. The generator wrote the starting set; add the rest as your code starts importing it:

- `platform_core` — always (domain imports `domain.dart`, data imports `platform_core.dart`);
- `freezed_annotation` (and `freezed` in `dev_dependencies:`) with the first entity; `json_annotation` and `json_serializable` with the first model;
- `platform_infra` for storage, a database or Dio; `drift` / `retrofit` as the data source needs.

Write a third-party entry with an empty value and let `dart tools/dependency_sync.dart` fill in the catalog version (RULE-74). A workspace package is a `path:` dependency. `arch_check` R5 fails on an import that is not declared, and `check_unused_packages` fails on a declaration nothing imports (RULE-06).

Then regenerate:

```bash
flutter pub get
dart run build_runner build --workspace
flutter analyze
```

## 11. Use it from the screen

Inside a module the feature layer reaches the domain through the use case, never through `src/data/` (R3). Inject the use case in the controller's constructor. Injectable resolves it from the module's own registrations:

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

The route keeps creating the controller with `getIt<PaymentProvider>()` ([`03_state_management.md`](03_state_management.md)). After you change the constructor, update the generated tests: build the controller from the use case over a hand-written fake of `IPaymentRepository` (RULE-61), as [`auth_provider_test.dart`](../../../modules/auth/test/feature/auth_provider_test.dart) does, and test the repository with a fake data source.

Another module that needs this capability depends on `payment` and uses a contract exported from `lib/payment.dart` ([`10_cross_feature.md`](10_cross_feature.md)). It cannot import your `src/domain/`.

---

## Verify

```bash
flutter analyze                                       # No issues found!
dart tools/arch_check/check.dart                      # R2 pure domain, R3 layer direction, R5 declared deps
dart tools/unused_checker/check_unused_packages.dart  # no unused packages
cd modules/payment && flutter test                    # domain, data and feature tests
cd apps/mobile && flutter test test/di_smoke_test.dart   # the chain provider <- use case <- repository builds
```

The smoke test builds every lazy singleton and every `@injectable` factory from the app's real graph, so a dependency no composed module provides fails there, by type.

Review checklist:

- [ ] The domain imports no Flutter, Dio, Drift or Retrofit
- [ ] Entity is Freezed with `const Class._()`
- [ ] Repository interface in the domain, implementation in the data layer
- [ ] UseCase is `@injectable`, returns `Result<T>`, dependencies by constructor
- [ ] Model has `toEntity()` and `implements BaseModel<E>`
- [ ] DataSource returns models, exposes no generated type, folder is `data_sources/`
- [ ] RepositoryImpl extends `BaseRepository` and uses `execute()` / `executeSync()`
- [ ] No `AppFailure.fromException()`, no `throw` leaving the data layer
- [ ] Every dependency declared in the right section

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `arch_check` R2 fails | A domain file imports Flutter, Dio, a `platform_*` library other than `domain.dart`, or the data layer | Move that code to the data or feature layer (step 2) |
| `arch_check` R3 fails | The feature layer imports `src/data/` or the reverse | Go through a use case and a repository interface (step 11) |
| `arch_check` R5 fails, or `check_unused_packages` reports an entry | A dependency is imported but not declared, or declared but unused | Declare it under `dependencies:`, or drop it (step 10) |
| A `401` or a network error crashes the screen | Something threw past the repository | Wrap the call in `execute()` (step 9) |
| A release build shows *"Unknown error occurred"* for Firebase errors | `ErrorHandler` has no Firebase branch | Register an `ErrorClassifier` (step 9) |
| `IPaymentRepository is not registered` at boot | The module is not composed into the app, or codegen is stale | Check `apps/<id>/lib/di/injection.dart` and the app pubspec, then `build_runner` ([`05_di.md`](05_di.md)) |

## Related

- Rules: RULE-03 (pure domain), RULE-06 (declared dependencies), RULE-40 (`data_sources/`), RULE-41 (models, not entities), RULE-42 (`execute()`), RULE-43 (`ErrorHandler`), RULE-49 (entities and use cases), RULE-61 (hand-written fakes), RULE-78 (the `I` prefix) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`01_new_feature.md`](01_new_feature.md) — the screen side of a module
- [`06_storage.md`](06_storage.md) · [`07_database.md`](07_database.md) · [`08_networking.md`](08_networking.md)
- [`../architecture/03_domain.md`](../architecture/03_domain.md) · [`../architecture/04_data.md`](../architecture/04_data.md)
