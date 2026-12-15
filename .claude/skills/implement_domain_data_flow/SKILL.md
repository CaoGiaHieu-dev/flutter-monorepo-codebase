---
name: implement_domain_data_flow
description: Use when wiring a new business flow end to end — "integrate a new API endpoint", "load X from the server and show it", "add a use case / repository / model". Builds it domain first (entity, repository interface, use case in src/domain) then data (model, Retrofit data source, RepositoryImpl with execute() in src/data), replaces the generated ping() stubs, declares the dependencies, and hands the use case to a Provider or BLoC consumer with its tests.
---

# Skill: Implement a domain and data flow

Use this skill to put a new business operation behind a use case: "load products from the server and show them",
"integrate a new endpoint", "add a use case / repository / model".

**Guide:** [`02_new_domain_data.md`](../../../docs/en/guides/02_new_domain_data.md),
[`08_networking.md`](../../../docs/en/guides/08_networking.md) (Retrofit, interceptors).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-03, RULE-06, RULE-09, RULE-40,
RULE-41, RULE-42, RULE-43, RULE-49, RULE-61, RULE-74, RULE-77. Cite them; do not restate them.

The examples use a `product` module; substitute yours. Domain and data are folders of **one package**,
`modules/<id>/lib/src/domain/` and `…/data/`.

## Order of work

**Domain first** (entity, repository interface, use case), **then data** (model, data source, RepositoryImpl),
then the consumer. Inside a module the feature never imports `src/data`, and data never imports `src/feature` (R3).

### Step 0: Generate the module

```bash
dart tools/module_generator/generate.dart product --no-ui     # domain + data only
```

(Drop `--no-ui` for a screen too: [`create_feature_module`](../create_feature_module/SKILL.md).) The generator
leaves **one stub each**: `I<Product>Repository` (`src/domain/repositories/i_product_repository.dart`) with a
placeholder `ping()`, and `ProductRepositoryImpl extends BaseRepository`
(`src/data/repositories/product_repository_impl.dart`). **Replace `ping()`**; never add a second interface or
implementation.

### Step 1: Entity (domain)

`src/domain/entities/product_entity.dart`. Freezed with `const Class._()` (RULE-49). The first entity needs
`freezed_annotation:` under `dependencies:` and `freezed:` under `dev_dependencies:` in the module's `pubspec.yaml`
(an empty value; Step 8 fills it).

```dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'product_entity.freezed.dart';

@freezed
abstract class ProductEntity with _$ProductEntity {
  const ProductEntity._();

  const factory ProductEntity({
    required int id,
    required String name,
    required double price,
  }) = _ProductEntity;
}
```

The domain is pure Dart (RULE-03, R2): it imports its own domain files, `package:platform_core/domain.dart`
(`Result`, `AppFailure`, `BaseUseCase`, `BaseEntity`, `NoParams`, `PaginatedEntity`) and non-Flutter, non-transport
packages. No Flutter, Dio, Retrofit, `platform_infra`. A use case with input takes a Freezed class from
`src/domain/params/`.

### Step 2: Repository interface (domain)

Edit `src/domain/repositories/i_product_repository.dart`: drop `ping()`, declare the real operations. Every
method returns `Result<T>`:

```dart
import 'package:platform_core/domain.dart';

import '../entities/product_entity.dart';

abstract class IProductRepository {
  Future<Result<List<ProductEntity>>> getProducts();
}
```

### Step 3: Use case (domain)

`src/domain/usecases/get_products_usecase.dart`. `@injectable`, one operation, returns `Result<T>`:

```dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/domain.dart';

import '../entities/product_entity.dart';
import '../repositories/i_product_repository.dart';

@injectable
class GetProductsUseCase extends BaseUseCase<List<ProductEntity>, NoParams> {
  GetProductsUseCase(this._repository);

  final IProductRepository _repository;

  @override
  Future<Result<List<ProductEntity>>> call(NoParams params) =>
      _repository.getProducts();
}
```

### Step 4: Model (data)

`src/data/models/product_model.dart`. Freezed + `json_serializable`, `implements BaseModel<Entity>` with
`toEntity()` (RULE-41). Add `json_annotation:` under `dependencies:` and `json_serializable:` under
`dev_dependencies:`.

```dart
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:platform_core/platform_core.dart';

import '../../domain/entities/product_entity.dart';

part 'product_model.freezed.dart';
part 'product_model.g.dart';

@freezed
abstract class ProductModel with _$ProductModel implements BaseModel<ProductEntity> {
  const ProductModel._();

  const factory ProductModel({
    @JsonKey(name: 'id') required int id,
    @JsonKey(name: 'name') required String name,
    @JsonKey(name: 'price') required double price,
  }) = _ProductModel;

  factory ProductModel.fromJson(Map<String, dynamic> json) =>
      _$ProductModelFromJson(json);

  @override
  ProductEntity toEntity() => ProductEntity(id: id, name: name, price: price);
}
```

A database-backed source wraps the Drift row instead of JSON (`CacheEntryModel.fromRow` in
`modules/cache/lib/src/data/models/cache_entry_model.dart`):
[`implement_package_database`](../implement_package_database/SKILL.md).

### Step 5: Endpoint constants (data)

Endpoints live in the module's `src/data/utils/` (RULE-09), shape of `AuthApiConstants` in
`modules/auth/lib/src/data/utils/auth_constants.dart`:

```dart
class ProductApiConstants {
  ProductApiConstants._();

  static const String PRODUCTS = '/products';
}
```

### Step 6: Retrofit data source and its registration (data)

Add `dio:` and `retrofit:` under `dependencies:` and `retrofit_generator:` under `dev_dependencies:`, and
`platform_infra:` with `path: ../../platform/infra` when you use its types. A data source returns Models in the
`BaseEntity<T>` envelope and exposes no other generated type. The directory is `data_sources/remote/` (RULE-40).
Modelled on `modules/auth/lib/src/data/data_sources/remote/auth_remote_data_source.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:platform_core/domain.dart';
import 'package:retrofit/retrofit.dart';

import '../../models/product_model.dart';
import '../../utils/product_api_constants.dart';

part 'product_remote_data_source.g.dart';

@RestApi()
abstract class ProductRemoteDataSource {
  factory ProductRemoteDataSource(Dio dio, {String? baseUrl}) =
      _ProductRemoteDataSource;

  @GET(ProductApiConstants.PRODUCTS)
  Future<BaseEntity<List<ProductModel>>> getProducts();
}
```

A Retrofit class is a factory constructor, not an `@injectable` class: register it through a `@module` in
`src/data/di/product_data_di_module.dart` (`lib/di/module.dart` keeps only the `@InjectableInit.microPackage()`
marker):

```dart
@module
abstract class ProductDataDiModule {
  @lazySingleton
  ProductRemoteDataSource productRemoteDataSource(Dio dio) =>
      ProductRemoteDataSource(dio);
}
```

The `Dio` is `platform_infra`'s client with the interceptor chain.

### Step 7: RepositoryImpl (data)

Edit `src/data/repositories/product_repository_impl.dart`: inject the data source, drop `ping()`, wrap every call in
`execute()` (async) or `executeSync()` (RULE-42). `R` is what the request returns (the envelope), `T` the entity.
`successCondition` turns a 200 with an error body into a `Failure`; `mapper` unwraps it. Same shape as
`_authenticate` in `modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart`:

```dart
@LazySingleton(as: IProductRepository)
class ProductRepositoryImpl extends BaseRepository implements IProductRepository {
  ProductRepositoryImpl(this._remote);

  final ProductRemoteDataSource _remote;

  @override
  Future<Result<List<ProductEntity>>> getProducts() {
    return execute<BaseEntity<List<ProductModel>>, List<ProductEntity>>(
      _remote.getProducts,
      successCondition: (response) =>
          response.isSuccess && response.data != null,
      mapper: (response) => response.data!.map((m) => m.toEntity()).toList(),
    );
  }
}
```

Errors are classified by `ErrorHandler.handleError(e)` (RULE-43). `ErrorHandler` has no Firebase branch: a flow on
Firebase registers an `ErrorClassifier` first ([guide 02](../../../docs/en/guides/02_new_domain_data.md)).

### Step 8: Dependencies and codegen

Write every third-party entry with an empty value (`dio:`); versions live only in the catalog (RULE-74), so
`dart tools/dependency_sync.dart` fills them in and runs `pub get`. Add a dependency **as your code starts importing
it**: R5 fails an import that is not declared, `check_unused_packages` a declaration nothing imports.

```bash
dart tools/dependency_sync.dart
dart run build_runner build --workspace
```

### Step 9: Consume it

The screen's controller, in the same module's `src/feature/`, takes the use case through its constructor and never
imports `src/data` (R3). `executeOperation` unwraps the `Result` for Provider, `emitResult` for a BLoC:
[`implement_provider_ui`](../implement_provider_ui/SKILL.md), [`implement_bloc_ui`](../implement_bloc_ui/SKILL.md).
Rerun `build_runner`: the controller's constructor, and so its DI registration, changed.

### Step 10: Tests

Tests live in `modules/<id>/test/` (`domain/`, `data/`, `feature/`) and import the module's files as
`package:product/src/…`.

- **Controller:** the generated tests build it with no argument and stop compiling. Rebuild it from the use case
  over a **hand-written fake** of `IProductRepository` (RULE-61), as `modules/auth/test/feature/auth_provider_test.dart`
  does. Update the page test's generated `findsNWidgets(2)` title count.
- **Repository:** a fake data source: one test maps models to entities, one where the data source throws and the
  repository returns a `Failure` (`modules/auth/test/data/auth_data_test.dart`).

## Verify

```bash
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R2 pure domain, R3 layers, R5 declared deps
dart tools/unused_checker/check_unused_packages.dart     # no declared-but-unused dependency
cd modules/<id> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # use case, repository and data source resolve
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
