---
name: implement_package_database
description: Use when a module needs relational or offline storage — "add a table", "store a list of X locally", "add a Drift/SQLite database", "query rows or relations offline", "add a schema migration". Gives the module its own Drift database (tables, DAO as part of it, typed migration registration, @Order(1) @preResolve open, IDatabaseHandle, data source returning Models) and its upgrade test, modelled on modules/cache.
---

# Skill: Implement a module-owned database

Use this skill to add a table, store a list locally, query rows offline, or add a schema migration.

> There is no shared `AppDatabase`. Each module declares its own database (RULE-46) on top of `platform_infra`'s
> mechanism (`IDatabaseHandle<TDb>`, `IDatabaseMigration<TDb>`, `DriftDatabaseOpener`, `driftMigrationStrategy`).
> Migrations register typed to the database and the open carries `@Order(1)` (RULE-47); data sources return Models
> (RULE-41).

Reference implementation: `modules/cache` (sample code with no runtime consumer): copy its shape.
**Guide:** [`07_database.md`](../../../docs/en/guides/07_database.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-09, RULE-41, RULE-46, RULE-47, RULE-74,
RULE-82 (R22). Cite them; do not restate them.

## Database or key-value storage?

| Need | Use |
| :--- | :--- |
| A token, a flag, the theme, the locale (one value per key) | [`implement_package_storage`](../implement_package_storage/SKILL.md) |
| Lists, relations, `WHERE` / `ORDER BY` / `JOIN`, schema migrations | **your own Drift database** (this skill) |

SQL cannot join across modules: compose two repositories in a use case instead.

## Steps

Paths are inside `modules/<id>/lib/src/data/` (the module exists first:
[`create_feature_module`](../create_feature_module/SKILL.md), [`implement_domain_data_flow`](../implement_domain_data_flow/SKILL.md)).

### Step 0: Declare the dependencies

Third-party entries without a version (RULE-74; `dart tools/dependency_sync.dart` fills them). As
`modules/cache/pubspec.yaml` does:

```yaml
dependencies:
  platform_infra:
    path: ../../platform/infra
  drift:
  injectable:

dev_dependencies:
  build_runner:
  drift_dev:                  # generates `<name>_database.g.dart`
  injectable_generator:
  flutter_test:
    sdk: flutter
```

`sqlite3` and `path_provider` are `platform_infra`'s own dependencies. Never import them, `package:drift/native.dart`
or `dart:ffi` from your `lib/`: every web build of an app that links the module would fail while `flutter analyze`
stays clean; R22 refuses it. `platform_infra`'s configurable import (`database_connection_factory.dart`) is the one
place they are reached.

### Step 1: Define the table

`database/tables/cache_entries_table.dart`, a standalone file:

```dart
import 'package:drift/drift.dart';

class CacheEntries extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
```

### Step 2: Define the DAO as a `part of` your database

`database/dao/cache_entries_dao.dart`:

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

It must be `part of` **your** database library, never someone else's.

### Step 3: Name the file in your own `utils/`

`utils/cache_constants.dart`:

```dart
class CacheConstants {
  CacheConstants._();

  /// SQLite file of this module's database, named after its owner.
  static const String DATABASE_FILE_NAME = 'cache.sqlite';
}
```

Changing the name later points the module at a different file and strands the rows already on devices.

### Step 4: Declare the database

`database/cache_database.dart`:

```dart
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:platform_infra/platform_infra.dart';

import '../utils/cache_constants.dart';
import 'tables/cache_entries_table.dart';

part 'cache_database.g.dart';
part 'dao/cache_entries_dao.dart';

@DriftDatabase(tables: [CacheEntries], daos: [CacheEntriesDao])
class CacheDatabase extends _$CacheDatabase {
  CacheDatabase._(super.e, this._migrations, [this.schemaVersion = 1]);

  /// Schema steps contributed for this database, collected by the DI module.
  final Iterable<IDatabaseMigration> _migrations;

  /// Bump it together with a new [IDatabaseMigration] whose `version` is the new number.
  @override
  final int schemaVersion;

  /// Opens on a background isolate natively, in drift's wasm worker on the web,
  /// with corruption recovery.
  static Future<CacheDatabase> open({
    Iterable<IDatabaseMigration> migrations = const <IDatabaseMigration>[],
  }) {
    return DriftDatabaseOpener.open(
      (executor) => CacheDatabase._(executor, migrations),
      fileName: CacheConstants.DATABASE_FILE_NAME,
    );
  }

  /// A database over [executor], for tests: the test passes
  /// `NativeDatabase.memory()`, so this library never imports `drift/native`.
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

- Migrations are **passed in**, never looked up inside the database.
- `migration` delegates to `driftMigrationStrategy` (per-connection `PRAGMA`s, replays contributed steps). Do not
  hand-roll a `MigrationStrategy`.
- `DriftDatabaseOpener.open` verifies the connection and quarantines, never deletes, a corrupt file (on the web the
  original error stands until the site's data is cleared).

### Step 5: Register it in a DI module

`src/data/di/cache_data_di_module.dart` (`lib/di/module.dart` keeps only the `@InjectableInit.microPackage()`
marker):

```dart
@module
abstract class DataCacheDiModule {
  /// Opens [CacheDatabase] while the module initialises, which runs the collected
  /// migrations, so every step must be registered by then. The collection is typed
  /// to [CacheDatabase], so another module's steps never reach it.
  @Order(1)
  @preResolve
  @lazySingleton
  Future<CacheDatabase> cacheDatabase() => CacheDatabase.open(
    migrations: getAllOrEmpty<IDatabaseMigration<CacheDatabase>>(),
  );

  /// Data sources take this handle, so each gets only the DAO it asks for.
  @lazySingleton
  IDatabaseHandle<CacheDatabase> cacheDatabaseHandle(CacheDatabase database) =>
      DatabaseHandle<CacheDatabase>(database);
}
```

- `@Order(1)` registers a step declared in this module (default order 0) before the open. A step from **another**
  module must come earlier in the app's `injection.dart` list.
- `getAllOrEmpty` (from `platform_core`) is mandatory: a bare `getAll` throws when no step is registered, and a
  database must open with none.
- Collect exactly `IDatabaseMigration<YourDatabase>`, never the untyped interface.
- An app composing the module also composes `platform_infra` (it does by default), and its smoke test needs the
  `path_provider` double that `apps/mobile/test/di_smoke_test.dart` carries, because the open runs during DI.

### Step 6: Consume it through `IDatabaseHandle` and return a Model

`data_sources/local/cache_entry_local_data_source.dart`:

```dart
abstract class ICacheEntryLocalDataSource {
  Future<void> save(String key, String value);

  Future<CacheEntryModel?> getEntry(String key);
}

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

The data source takes the handle (only the accessor it asks for, plus `transaction`), not the database, and
converts the Drift row at the boundary with `CacheEntryModel.fromRow` (`models/cache_entry_model.dart`): the
generated row class never appears in a public signature. The model is Freezed, `implements BaseModel<Entity>`, and
not `json_serializable`. The repository wraps the data source in `execute()`:
[`implement_domain_data_flow`](../implement_domain_data_flow/SKILL.md).

### Step 7: Codegen

```bash
dart run build_runner build --workspace
```

## Change the schema later

A schema change is **three edits together**; miss one and the upgrade silently does nothing:

1. Edit the table. A column added to an existing table must be `nullable()` or have `withDefault(...)`.
2. Bump the schema version (the private constructor's default, `[this.schemaVersion = 1]`) to the new number.
3. Contribute one `IDatabaseMigration<YourDatabase>` whose `version` is that number, registered **typed**:

```dart
@LazySingleton(as: IDatabaseMigration<CacheDatabase>)
class AddExpiresAtToCacheEntries implements IDatabaseMigration<CacheDatabase> {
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

- An untyped `@LazySingleton(as: IDatabaseMigration)` is **never collected** (GetIt keys by exact type): the
  version moves and the schema does not.
- `version` is the version the step *produces*, `>= 2`; duplicates are rejected at startup. Upgrades replay
  ascending, downgrades descending.
- The whole upgrade runs in **one transaction**: a step that throws rolls the earlier ones back and the next launch
  retries. Keep every step safe to run again from the old schema.
- A downgrade with no registered step for the version being left **throws** `UnsupportedError`. Implement
  `downgrade` when the change is reversible; throw a descriptive error when it is not.

## Tests

Put them in `modules/<id>/test/data/`, following `modules/cache/test/data/` (`cache_database_test.dart`: an old file
upgrading through its step and keeping its rows; `cache_entry_repository_test.dart`: a real in-memory round trip
and a throwing data source becoming a `Failure`). `CacheDatabase.forTesting(NativeDatabase.memory())` is an
in-memory database; the test imports `package:drift/native.dart` itself (`test/` may).

**Test an upgrade.** Write the **old** schema by hand (never derive it from the current table class), stamp
`PRAGMA user_version = 1`, and reopen with the step and the new schema version:

```dart
test('v1 -> v2 adds expires_at and keeps the rows', () async {
  final dir = await Directory.systemTemp.createTemp('cache_upgrade');
  addTearDown(() => dir.delete(recursive: true));

  final database = CacheDatabase.forTesting(
    NativeDatabase(
      File('${dir.path}${Platform.pathSeparator}cache.sqlite'),
      setup: (raw) {
        raw.execute(
          'CREATE TABLE cache_entries '
          '(key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL)',
        );
        raw.execute("INSERT INTO cache_entries VALUES ('k', 'v', 0)");
        raw.execute('PRAGMA user_version = 1');
      },
    ),
    [AddExpiresAtToCacheEntries()],
    2, // without it the database stays at 1 and the step never runs
  );
  addTearDown(database.close);

  final columns = await database.customSelect('PRAGMA table_info(cache_entries)').get();
  expect(columns.map((row) => row.data['name']), contains('expires_at'));
  expect((await database.cacheEntriesDao.getEntry('k'))?.value, 'v');
});
```

## The web

Nothing in the module changes. A web app that links `platform_infra` needs `sqlite3.wasm` and `drift_worker.js`
next to its `index.html`; `dart tools/composer/composer.dart runners --app <id>` writes both into the generated web
runner (the worker compiled from `platform/infra/web/drift_worker.dart`). Only Chromium is exercised (the web boot
test). Details: [`07_database.md`](../../../docs/en/guides/07_database.md).

## Checklist

- [ ] Tables, DAO, database class and data source all live in the **owning module**
- [ ] DAO is `part of` **your** database library
- [ ] The file name is a constant in the module's `utils/`
- [ ] `migration` delegates to `driftMigrationStrategy`; migrations are passed into the database
- [ ] The open is `@Order(1) @preResolve @lazySingleton` and collects `getAllOrEmpty<IDatabaseMigration<YourDatabase>>()`
- [ ] Data sources take `IDatabaseHandle<TDb>` and return a **Model**, never a Drift row
- [ ] Schema change = column + `schemaVersion` bump + typed migration + an upgrade test
- [ ] No `drift/native`, `sqlite3`, `path_provider` or `dart:ffi` import in `lib/` (R22)

## Verify

```bash
dart run build_runner build --workspace                  # <name>_database.g.dart, the DAO mixin, module.module.dart
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart
cd modules/<id> && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # the @preResolve open succeeds in the real graph
cd apps/mobile && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # and the web with flutter drive (RULE-83)
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
