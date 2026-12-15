# Data layer

The data layer implements the repository interfaces the domain declares. It talks to the network, storage and database, and turns what they return into domain entities. It lives in `modules/<id>/lib/src/data/`. Examples: `modules/auth/lib/src/data/` (network + secure storage) and `modules/cache/lib/src/data/` (a Drift database).

---

## 1. What goes here

| Folder | Holds |
|:--|:--|
| `models/` | transport shapes (Freezed + JSON, or Drift rows) that map to entities with `toEntity()` |
| `data_sources/remote/` | Retrofit APIs over the shared `Dio` |
| `data_sources/local/` | storage or database access |
| `repositories_impl/` | `<Name>RepositoryImpl extends BaseRepository implements I<Name>Repository` |
| `database/` | the module's own Drift database, tables and DAOs, when it has one |
| `di/` | `@module` classes for types injectable cannot annotate (a Retrofit API) |
| `utils/` | endpoint paths, storage keys, constants |

The folder is `data_sources/`, never `datasources/` (RULE-40, `arch_check` R14). The data layer imports its own domain and platform packages; it never imports its own feature (RULE-04).

---

## 2. `BaseRepository.execute` — no `try`/`catch` in repositories

Every repository extends `BaseRepository` from `platform_core`. Its `execute` runs a request, catches any exception, and returns a `Result`:

```dart
// platform/core/lib/src/data/base_repository.dart (signature)
Future<Result<T>> execute<R, T>(
  Future<R> Function() request, {
  T Function(R data)? mapper,
  FutureOr<void> Function(R response)? onSuccess,
  FutureOr<void> Function(R response)? onFailure,
  bool Function(R response)? successCondition,
});
```

- `request` — the data source call.
- `mapper` — model to entity.
- `successCondition` — reject a response the server sent with a 2xx but that is not a success.
- An exception becomes `Result.failure(ErrorHandler.handleError(e))` (RULE-43). The UI never sees a throw (RULE-42).

`executeSync` does the same for synchronous work. Auth's repository uses `execute` for login, refresh and logout:

```dart
// modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart
@LazySingleton(as: IAuthRepository)
class AuthRepositoryImpl extends BaseRepository implements IAuthRepository {
  AuthRepositoryImpl(this._remote, this._local);

  final AuthRemoteDataSource _remote;
  final AuthLocalDataSource _local;

  @override
  Future<Result<void>> logout() => execute<void, void>(_local.clearUserToken);
  // login and refreshToken: see the file
}
```

---

## 3. Models

A model is the shape on the wire or on disk. It implements `BaseModel<Entity>` and maps itself to the domain:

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

The `token` stays in the data layer; the entity never carries it.

---

## 4. Data sources

Four rules keep them simple:

1. **Return models, never entities.** Mapping is the repository's job.
2. **Do not leak the transport.** No `Response`, `DioException` or Drift row type crosses into the repository's public API.
3. **Let exceptions bubble.** `execute` catches them; a data source that catches and returns `null` hides the reason.
4. **Storage keys belong to the module.** Declare them in the module's `utils/` and hold the value in one singleton, hydrated at startup (RULE-44, RULE-45):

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

A remote data source is a Retrofit interface over the app's `Dio`, registered from a `@module` class (`modules/auth/lib/src/data/di/auth_data_di_module.dart`). Per-request options such as "no auth header" go in `@Extra` ([`../guides/08_networking.md`](../guides/08_networking.md)).

---

## 5. Writing a new repository

1. Declare the interface in the domain ([03_domain.md](03_domain.md)).
2. Add the model and the data source.
3. Implement the repository with `execute`, annotated `@LazySingleton(as: I<Name>Repository)`.
4. Run `dart run build_runner build --workspace`.
5. Test it under `modules/<id>/test/data/` with fake data sources, as `modules/auth/test/data/auth_data_test.dart` does.

Step by step: [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md). A database: [`../guides/07_database.md`](../guides/07_database.md).

---

## Related

- [02_core.md](02_core.md#3-platform_infra--network-storage-database) — the network, storage and database mechanisms
- [`../reference/01_rules.md`](../reference/01_rules.md) — RULE-40, RULE-42, RULE-43, RULE-44, RULE-45
