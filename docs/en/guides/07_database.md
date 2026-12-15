# Guide: Relational Database (Drift + SQLite)

## Goal

You give a module its own relational database: tables, a DAO, a data source that returns models, and versioned migrations. Deleting the module deletes its database with it. The worked example is the real `cache` module (`modules/cache`); substitute your module name.

## Prerequisites

- A module with a data layer — [`02_new_domain_data.md`](02_new_domain_data.md).
- Why there is no shared `AppDatabase`, what `platform_infra` exports, how the migration runner replays and how a corrupt file is quarantined — [`../architecture/02_core.md`](../architecture/02_core.md). The rules: RULE-46, RULE-47.

> [!NOTE]
> The chain `CacheEntries` → `CacheEntriesDao` → `CacheEntryLocalDataSource` → `CacheEntryRepositoryImpl` → `ICacheEntryRepository` is the `cache` sample module. It is wired up to the repository contract, but no screen or use case consumes it: it is a working reference for the shape below and the fixture of the database tests. `apps/mobile` composes it and `apps/admin` does not, so only mobile opens the SQLite file at boot. Copy the shape, or remove it with `dart tools/sample_cleanup/remove_sample.dart cache --apply` (without `--apply` it previews).

---

## 1. Decide: key-value storage or a database

| You need | Use | Why |
|:--|:--|:--|
| A token, a flag, a theme mode, a locale | Key-value storage ([`06_storage.md`](06_storage.md)) | One value per key, encrypted, reactive |
| A list of rows you query, filter or sort | A database | SQL, indexes, ordering |
| Relations between records | A database | Foreign keys (the shared migration strategy turns `PRAGMA foreign_keys` on) |
| Data whose shape changes over releases | A database | Versioned migrations |
| Something small read on every frame | Key-value storage | In-memory cache, no async round trip |

If you would reach for `WHERE`, `ORDER BY` or `JOIN`, you want a database.

## 2. Declare the dependencies

The module's `pubspec.yaml` needs what [`modules/cache/pubspec.yaml`](../../../modules/cache/pubspec.yaml) declares: `platform_core`, `platform_infra`, `drift`, `injectable`, and in `dev_dependencies:` `drift_dev`, `build_runner`, `injectable_generator`. Write third-party entries with no version and run `dart tools/dependency_sync.dart` (RULE-74).

Do not add `sqlite3` or `path_provider`: they are `platform_infra`'s. And never import them, `package:drift/native.dart` or `dart:ffi` from your `lib/`. The module would then break every web build of an app that links it, while `flutter analyze` stays clean. `arch_check` R22 refuses it (RULE-82). `platform_infra`'s configurable import is the one place they are reached (step 12).

## 3. Define the table

A `Table` subclass is standalone; it references no database. From [`cache_entries_table.dart`](../../../modules/cache/lib/src/data/database/tables/cache_entries_table.dart):

```dart
class CacheEntries extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
```

## 4. Define the DAO as a `part of` your database

From [`cache_entries_dao.dart`](../../../modules/cache/lib/src/data/database/dao/cache_entries_dao.dart):

```dart
part of '../cache_database.dart';

@DriftAccessor(tables: [CacheEntries])
class CacheEntriesDao extends DatabaseAccessor<CacheDatabase>
    with _$CacheEntriesDaoMixin {
  CacheEntriesDao(super.attachedDatabase);

  Future<void> upsert(String key, String value) {
    return into(cacheEntries).insertOnConflictUpdate(
      CacheEntriesCompanion.insert(
        key: key,
        value: value,
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<CacheEntry?> getEntry(String key) {
    return (select(
      cacheEntries,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
  }
}
```

The `part of` is Drift's requirement, and the reason a DAO cannot live in another package.

## 5. Name the database file in your own `utils/`

Constants live in the owner's `utils/` (RULE-09). From [`cache_constants.dart`](../../../modules/cache/lib/src/data/utils/cache_constants.dart):

```dart
class CacheConstants {
  CacheConstants._();

  static const String DATABASE_FILE_NAME = 'cache.sqlite';
}
```

> [!CAUTION]
> Name the file after its owning module, not after the app. Several databases live in the app's private directory, and a generic `app_database.sqlite` would collide. Changing the name after release makes existing rows unreachable.

## 6. Declare the database class

From [`cache_database.dart`](../../../modules/cache/lib/src/data/database/cache_database.dart):

```dart
part 'cache_database.g.dart';
part 'dao/cache_entries_dao.dart';

@DriftDatabase(tables: [CacheEntries], daos: [CacheEntriesDao])
class CacheDatabase extends _$CacheDatabase {
  CacheDatabase._(super.e, this._migrations, [this.schemaVersion = 1]);

  final Iterable<IDatabaseMigration> _migrations;

  @override
  final int schemaVersion;

  static Future<CacheDatabase> open({
    Iterable<IDatabaseMigration> migrations = const <IDatabaseMigration>[],
  }) {
    return DriftDatabaseOpener.open(
      (executor) => CacheDatabase._(executor, migrations),
      fileName: CacheConstants.DATABASE_FILE_NAME,
    );
  }

  @visibleForTesting
  factory CacheDatabase.forTesting(
    QueryExecutor executor, [
    Iterable<IDatabaseMigration> migrations = const <IDatabaseMigration>[],
    int schemaVersion = 1,
  ]) {
    return CacheDatabase._(executor, migrations, schemaVersion);
  }

  @override
  MigrationStrategy get migration =>
      driftMigrationStrategy(database: this, migrations: _migrations);
}
```

The table is an ordinary `import` because it is standalone; the DAO is a `part`. Three things to copy exactly:

- **Migrations are passed in**, never looked up inside the class. The database stays free of service-locator calls and can be built in tests.
- **`migration` delegates to `driftMigrationStrategy`.** Writing your own `MigrationStrategy` means re-deriving the `PRAGMA` settings, and a module that forgets `foreign_keys = ON` silently loses referential integrity.
- **`forTesting` takes the executor.** The test passes `NativeDatabase.memory()` from `test/`, so the class never imports `drift/native` and compiles for the web (R22).

## 7. Register the database in your DI module

From [`cache_data_di_module.dart`](../../../modules/cache/lib/src/data/di/cache_data_di_module.dart):

```dart
@module
abstract class DataCacheDiModule {
  @Order(1)
  @preResolve
  @lazySingleton
  Future<CacheDatabase> cacheDatabase() => CacheDatabase.open(
    migrations: getAllOrEmpty<IDatabaseMigration<CacheDatabase>>(),
  );

  @lazySingleton
  IDatabaseHandle<CacheDatabase> cacheDatabaseHandle(CacheDatabase database) =>
      DatabaseHandle<CacheDatabase>(database);
}
```

`getAllOrEmpty` is the guard: a bare `getAll<T>()` throws when nothing is registered, so a build with no migration would crash during `configureDependencies()` ([`05_di.md`](05_di.md)). Pass it `IDatabaseMigration<YourDatabase>`, the exact type the steps register as.

> [!WARNING]
> `@preResolve` opens the database, and so runs migrations, at the moment injectable reaches that registration. A step that is not registered by then is skipped without an error: `schemaVersion` moves and the schema does not.
>
> - A step in the owning module is collected as long as the open keeps `@Order(1)` (RULE-47). Injectable registers a module's entries in ascending `@Order`, and a migration has the default order 0, so it lands before the open.
> - A step from another module must come from a module that is earlier in `_modulesAfter` in `apps/<id>/lib/di/injection.dart`. `@Order` sorts only within one module.
>
> Copying this pattern for your own database? Put `@Order(1)` on your `@preResolve` open too.

## 8. Consume it through `IDatabaseHandle`

From [`cache_entry_local_data_source.dart`](../../../modules/cache/lib/src/data/data_sources/local/cache_entry_local_data_source.dart):

```dart
@LazySingleton(as: ICacheEntryLocalDataSource)
class CacheEntryLocalDataSource implements ICacheEntryLocalDataSource {
  CacheEntryLocalDataSource(IDatabaseHandle<CacheDatabase> handle)
    : _dao = handle.accessor(CacheEntriesDao.new);

  final CacheEntriesDao _dao;

  @override
  Future<void> save(String key, String value) => _dao.upsert(key, value);

  @override
  Future<CacheEntryModel?> getEntry(String key) async {
    final row = await _dao.getEntry(key);
    return row == null ? null : CacheEntryModel.fromRow(row);
  }
}
```

Taking the handle rather than the database means the class gets only the accessor it asks for. `IDatabaseHandle` also exposes `transaction`, so a multi-statement write is atomic: `await _handle.transaction(() async { ... })`. This narrows the API surface; it is not enforced isolation. The real isolation is one database per module (RULE-46).

## 9. Return a model, never a Drift row

The interface speaks in your own model; the Drift row class never appears in a signature (RULE-41). The conversion happens at the boundary, in [`cache_entry_model.dart`](../../../modules/cache/lib/src/data/models/cache_entry_model.dart):

```dart
@freezed
abstract class CacheEntryModel
    with _$CacheEntryModel
    implements BaseModel<CacheEntryEntity> {
  const CacheEntryModel._();

  const factory CacheEntryModel({
    required String key,
    required String value,
    required DateTime updatedAt,
  }) = _CacheEntryModel;

  factory CacheEntryModel.fromRow(CacheEntry row) =>
      CacheEntryModel(key: row.key, value: row.value, updatedAt: row.updatedAt);

  @override
  CacheEntryEntity toEntity() =>
      CacheEntryEntity(key: key, value: value, updatedAt: updatedAt);
}
```

It is deliberately not `json_serializable`: rows come from SQLite, not an API payload.

## 10. Generate the code

```bash
dart run build_runner build --workspace
```

`build_runner` writes `<name>_database.g.dart` (the database, the DAO mixin, the row and companion classes) and the module's `module.module.dart`. A module has no barrel to regenerate.

## 11. Add a schema migration

You never edit another module's database. You implement one contract and register it. From [`i_database_migration.dart`](../../../platform/infra/lib/src/database/migration/i_database_migration.dart):

```dart
abstract class IDatabaseMigration<TDb extends GeneratedDatabase> {
  /// Schema version produced by [upgrade]; must be >= 2 and unique.
  int get version;

  /// Moves the schema from `version - 1` to [version].
  Future<void> upgrade(Migrator m);

  /// Reverses [upgrade]; throw a descriptive error when it is not reversible.
  Future<void> downgrade(Migrator m);
}
```

A schema change is three edits made together. Miss one and the upgrade silently does nothing, or a fresh install and an upgraded one differ:

1. **Add the column to the table class.** A column added to an existing table must be `nullable()` or have a `withDefault(...)`: SQLite cannot add a `NOT NULL` column without a default to existing rows. For example `DateTimeColumn get expiresAt => dateTime().nullable()();`.
2. **Bump `schemaVersion`** in the database class (`[this.schemaVersion = 2]`). It must equal the highest step `version`: Drift calls `onUpgrade` only when the stored version is below it, so without the bump no step runs and queries fail with *"no such column"*.
3. **Register the step**, typed to its database, then run `build_runner`:

```dart
@LazySingleton(as: IDatabaseMigration<CacheDatabase>)
class AddExpiresAtToCacheEntries
    implements IDatabaseMigration<CacheDatabase> {
  @override
  int get version => 2;

  @override
  Future<void> upgrade(Migrator m) {
    final db = m.database as CacheDatabase;
    return m.addColumn(db.cacheEntries, db.cacheEntries.expiresAt);
  }

  @override
  Future<void> downgrade(Migrator m) {
    final db = m.database as CacheDatabase;
    return m.alterTable(TableMigration(db.cacheEntries));
  }
}
```

GetIt keys a registration by its exact type, so `CacheDatabase` collects only `IDatabaseMigration<CacheDatabase>`. Rules of the contract:

- `version` is the version the step produces. Version 1 is `Migrator.createAll()` and is not migratable; the runner rejects `version < 2` and duplicates.
- The whole upgrade is one transaction. A step that throws rolls back the earlier ones, the file keeps its old version, and the next launch retries. Write steps that are safe to run again from the old schema.

## 12. Test the database, and the web

`CacheDatabase.forTesting(NativeDatabase.memory())` gives an in-memory database with no isolate and no file. The test imports `package:drift/native.dart` itself; `test/` is the one place a web-capable module may. The existing tests:

| Where | File | Covers |
|:--|:--|:--|
| `platform/infra/test/database/` | `migration_test.dart` | Runner validation, replay, downgrade, a failing step rolling back, `foreign_keys` and WAL on a real file |
| `platform/infra/test/database/` | `drift_database_opener_test.dart`, `database_handle_test.dart` | Corruption recovery, `transaction` commit and rollback |
| `modules/cache/test/data/` | `cache_database_test.dart` | A real-file upgrade: a hand-written version-1 file reopened as version 2 replays its step and keeps its rows |
| `modules/cache/test/data/` | `cache_entry_repository_test.dart` | The repository over a real in-memory database; a throwing data source becomes a `Failure` |

Two habits worth copying: test the corruption predicate directly, and test pragmas on a real file, because an in-memory database reports `journal_mode = memory`.

**The web.** Nothing in your module changes. `platform_infra` picks the connection through a configurable import in [`database_connection_factory.dart`](../../../platform/infra/lib/src/database/database_connection_factory.dart): native opens the file on background isolates, the web opens drift's wasm build of SQLite in a worker. Two assets must sit next to the app's `index.html`: `sqlite3.wasm` and `drift_worker.js`. `dart tools/composer/composer.dart runners` writes both into a generated web runner when the app links `platform_infra`. `drift_worker.js` is compiled from [`drift_worker.dart`](../../../platform/infra/web/drift_worker.dart); `sqlite3.wasm` is downloaded once, checked against the hash the resolved `sqlite3` package ships, and cached. Offline with no cached copy, the run warns and the web build has no database: run `runners` online, or place the file by hand. There is no quarantine on the web: a database there is not a file that can be moved aside, so the opener rethrows the original error until the site's data is cleared. The web boot test runs headless Chromium only.

---

## Verify

```bash
dart run build_runner build --workspace   # <name>_database.g.dart, the DAO mixin, module.module.dart
flutter analyze                           # No issues found!
cd modules/cache && flutter test          # the reference tests
cd platform/infra && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # the @preResolve open succeeds in the real graph
```

Run your own module's tests the same way. A new migration needs a test that opens the old schema, runs the step and reads the new column back.

Review checklist:

- [ ] Tables, DAO, database class and data source all live in the owning module
- [ ] The database file name is a constant in that module's `utils/`, named after the module
- [ ] `migration` delegates to `driftMigrationStrategy`
- [ ] Migrations are passed into the database, never looked up inside it
- [ ] The open collects steps with `getAllOrEmpty<IDatabaseMigration<YourDatabase>>()`
- [ ] The `@preResolve` open carries `@Order(1)`; a step from another module sits in an earlier module of `_modulesAfter`
- [ ] Data sources take `IDatabaseHandle<TDb>`, not the database
- [ ] Signatures return a model; no Drift row class in a public API
- [ ] A new step has `version >= 2`, is registered `as: IDatabaseMigration<YourDatabase>`, and `schemaVersion` is bumped
- [ ] `downgrade` is implemented, or throws a descriptive error

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `no such column` after an upgrade | `schemaVersion` was not bumped, or the step was never collected | Bump it and register the step typed to your database (step 11) |
| The step exists but never runs | The open lacks `@Order(1)`, the step is registered as an untyped `IDatabaseMigration`, or its module is later in `_modulesAfter` | Add `@Order(1)` (step 7); register `as: IDatabaseMigration<YourDatabase>` (step 11) |
| Boot crashes in `configureDependencies()` | `getAll<T>()` throws when nothing is registered | Collect with `getAllOrEmpty<...>()` (step 7) |
| `UnsupportedError: Cannot downgrade the schema…` at startup | An older build was installed over a newer schema | Ship the downgrade step first, or reinstall the newer build |
| Relations are not enforced | A hand-written `MigrationStrategy` skipped `foreign_keys = ON` | Delegate to `driftMigrationStrategy` (step 6) |
| The file was moved to `<name>.corrupt` | The opener found a corrupt database and quarantined it | The bytes are kept for recovery ([`../architecture/02_core.md`](../architecture/02_core.md)) |
| `arch_check` R22: *imports package:drift/native.dart…* | A `lib/` file imports a native-only library | Move the import to `test/`, or take an executor as `forTesting` does (step 6) |
| The web build boots, then the database fails to open | `sqlite3.wasm` or `drift_worker.js` is missing, or the server sends the wasm without `application/wasm` | Run `composer runners --app <id> --platform web`; serve `.wasm` as `application/wasm` (step 12) |

## Related

- Rules: RULE-41 (return models, never rows), RULE-46 (each module owns its database), RULE-47 (migrations typed to their database), RULE-82 (no native-only library in a web-capable `lib/`, R22) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — the design behind the mechanism
- [`06_storage.md`](06_storage.md) — key-value storage, and when to prefer it
- [`02_new_domain_data.md`](02_new_domain_data.md) — the repository and model layers above the DAO
- [`05_di.md`](05_di.md) — `@preResolve`, module ordering, `getAll` versus `getAllOrEmpty`
