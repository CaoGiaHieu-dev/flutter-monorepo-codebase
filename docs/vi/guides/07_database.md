<!-- translated-from: docs/en/guides/07_database.md@161e838 -->
# Hướng dẫn: Relational Database (Drift + SQLite)

## Mục tiêu

Bạn cho một module database quan hệ riêng: bảng, một DAO, một data source trả model, và migration có version. Xoá module là xoá luôn database của nó. Ví dụ xuyên suốt là module `cache` thật (`modules/cache`); hãy thay bằng tên module của bạn.

## Điều kiện cần

- Một module có lớp data — [`02_new_domain_data.md`](02_new_domain_data.md).
- Vì sao không có `AppDatabase` dùng chung, `platform_infra` export gì, migration runner replay ra sao và file hỏng được cách ly thế nào — [`../architecture/02_core.md`](../architecture/02_core.md). Các luật: RULE-46, RULE-47.

> [!NOTE]
> Chuỗi `CacheEntries` → `CacheEntriesDao` → `CacheEntryLocalDataSource` → `CacheEntryRepositoryImpl` → `ICacheEntryRepository` là module sample `cache`. Nó được nối tới tận repository contract, nhưng không màn hình hay use case nào dùng nó: nó là mẫu tham chiếu chạy được cho hình dạng bên dưới và là fixture của các test database. `apps/mobile` ghép nó còn `apps/admin` thì không, nên chỉ mobile mở file SQLite lúc boot. Hãy sao chép hình dạng, hoặc gỡ bằng `dart tools/sample_cleanup/remove_sample.dart cache --apply` (không có `--apply` chỉ xem trước).

---

## 1. Quyết định: key-value storage hay database

| Bạn cần | Dùng | Vì sao |
|:--|:--|:--|
| Token, cờ, theme mode, locale | Key-value storage ([`06_storage.md`](06_storage.md)) | Một giá trị mỗi key, mã hoá, reactive |
| Danh sách dòng bạn truy vấn, lọc hoặc sắp | Database | SQL, index, sắp xếp |
| Quan hệ giữa các bản ghi | Database | Foreign key (migration strategy dùng chung bật `PRAGMA foreign_keys`) |
| Dữ liệu đổi hình dạng qua các bản phát hành | Database | Migration có version |
| Thứ nhỏ đọc ở mọi frame | Key-value storage | Cache trong bộ nhớ, không có round trip bất đồng bộ |

Nếu bạn định dùng `WHERE`, `ORDER BY` hay `JOIN`, bạn cần database.

## 2. Khai báo dependency

`pubspec.yaml` của module cần những gì [`modules/cache/pubspec.yaml`](../../../modules/cache/pubspec.yaml) khai báo: `platform_core`, `platform_infra`, `drift`, `injectable`, và trong `dev_dependencies:` có `drift_dev`, `build_runner`, `injectable_generator`. Ghi entry bên thứ ba không kèm version và chạy `dart tools/dependency_sync.dart` (RULE-74).

Đừng thêm `sqlite3` hay `path_provider`: chúng là của `platform_infra`. Và không bao giờ import chúng, `package:drift/native.dart` hay `dart:ffi` từ `lib/` của bạn. Khi đó module làm hỏng mọi bản build web của app ghép nó, trong khi `flutter analyze` vẫn sạch. `arch_check` R22 từ chối điều này (RULE-82). Import cấu hình được của `platform_infra` là nơi duy nhất chạm tới chúng (bước 12).

## 3. Định nghĩa bảng

Subclass `Table` đứng độc lập; nó không tham chiếu database nào. Từ [`cache_entries_table.dart`](../../../modules/cache/lib/src/data/database/tables/cache_entries_table.dart):

```dart
class CacheEntries extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
```

## 4. Định nghĩa DAO như một `part of` database của bạn

Từ [`cache_entries_dao.dart`](../../../modules/cache/lib/src/data/database/dao/cache_entries_dao.dart):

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

`part of` là yêu cầu của Drift, và là lý do DAO không thể nằm ở package khác.

## 5. Đặt tên file database trong `utils/` của bạn

Hằng số nằm trong `utils/` của owner (RULE-09). Từ [`cache_constants.dart`](../../../modules/cache/lib/src/data/utils/cache_constants.dart):

```dart
class CacheConstants {
  CacheConstants._();

  static const String DATABASE_FILE_NAME = 'cache.sqlite';
}
```

> [!CAUTION]
> Đặt tên file theo module sở hữu, không theo app. Nhiều database cùng nằm trong thư mục riêng của app, và một `app_database.sqlite` chung chung sẽ va chạm. Đổi tên sau khi phát hành làm các dòng hiện có không truy cập được.

## 6. Khai báo class database

Từ [`cache_database.dart`](../../../modules/cache/lib/src/data/database/cache_database.dart):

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

Bảng là `import` thường vì nó đứng độc lập; DAO là một `part`. Ba điều cần chép đúng:

- **Migration được truyền vào**, không bao giờ tra cứu bên trong class. Database không dính lời gọi service locator và dựng được trong test.
- **`migration` uỷ quyền cho `driftMigrationStrategy`.** Tự viết `MigrationStrategy` nghĩa là suy lại các thiết lập `PRAGMA`, và module quên `foreign_keys = ON` sẽ âm thầm mất tính toàn vẹn tham chiếu.
- **`forTesting` nhận executor.** Test truyền `NativeDatabase.memory()` từ `test/`, nên class không bao giờ import `drift/native` và biên dịch được cho web (R22).

## 7. Đăng ký database trong DI module của bạn

Từ [`cache_data_di_module.dart`](../../../modules/cache/lib/src/data/di/cache_data_di_module.dart):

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

`getAllOrEmpty` là chốt chặn: `getAll<T>()` trần ném lỗi khi chưa đăng ký gì, nên bản build không có migration nào sẽ sập trong `configureDependencies()` ([`05_di.md`](05_di.md)). Truyền cho nó `IDatabaseMigration<YourDatabase>`, đúng type mà các step đăng ký.

> [!WARNING]
> `@preResolve` mở database, và do đó chạy migration, ngay lúc injectable tới đăng ký đó. Step chưa đăng ký tới lúc ấy bị bỏ qua mà không báo lỗi: `schemaVersion` nhích còn schema thì không.
>
> - Step trong module sở hữu được gom miễn là phần mở giữ `@Order(1)` (RULE-47). Injectable đăng ký các entry của một module theo `@Order` tăng dần, và migration có order mặc định 0, nên nó đến trước phần mở.
> - Step từ module khác phải đến từ module đứng trước trong `_modulesAfter` ở `apps/<id>/lib/di/injection.dart`. `@Order` chỉ sắp trong một module.
>
> Sao chép mẫu này cho database của bạn? Hãy đặt `@Order(1)` lên phần `@preResolve` mở của bạn nữa.

## 8. Dùng nó qua `IDatabaseHandle`

Từ [`cache_entry_local_data_source.dart`](../../../modules/cache/lib/src/data/data_sources/local/cache_entry_local_data_source.dart):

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

Nhận handle thay vì database nghĩa là class chỉ nhận accessor nó xin. `IDatabaseHandle` còn có `transaction`, nên một lần ghi nhiều câu lệnh là nguyên tử: `await _handle.transaction(() async { ... })`. Đây là thu hẹp bề mặt API, không phải cô lập được cưỡng chế. Sự cô lập thật là một database cho mỗi module (RULE-46).

## 9. Trả model, không bao giờ trả Drift row

Interface nói bằng model riêng của bạn; class row của Drift không bao giờ xuất hiện trong signature (RULE-41). Việc chuyển đổi xảy ra tại ranh giới, trong [`cache_entry_model.dart`](../../../modules/cache/lib/src/data/models/cache_entry_model.dart):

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

Nó cố ý không phải `json_serializable`: dòng đến từ SQLite, không phải payload API.

## 10. Sinh code

```bash
dart run build_runner build --workspace
```

`build_runner` ghi `<name>_database.g.dart` (database, DAO mixin, class row và companion) và `module.module.dart` của module. Module không có barrel nào để sinh lại.

## 11. Thêm schema migration

Bạn không bao giờ sửa database của module khác. Bạn cài đặt một contract và đăng ký nó. Từ [`i_database_migration.dart`](../../../platform/infra/lib/src/database/migration/i_database_migration.dart):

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

Một thay đổi schema là ba chỉnh sửa làm cùng nhau. Thiếu một cái thì upgrade âm thầm không làm gì, hoặc bản cài mới và bản đã nâng cấp khác nhau:

1. **Thêm cột vào class bảng.** Cột thêm vào bảng đã có phải là `nullable()` hoặc có `withDefault(...)`: SQLite không thêm được cột `NOT NULL` không mặc định vào các dòng đã có. Ví dụ `DateTimeColumn get expiresAt => dateTime().nullable()();`.
2. **Tăng `schemaVersion`** trong class database (`[this.schemaVersion = 2]`). Nó phải bằng `version` cao nhất của các step: Drift chỉ gọi `onUpgrade` khi version đã lưu thấp hơn, nên không tăng thì không step nào chạy và truy vấn fail với *"no such column"*.
3. **Đăng ký step**, có type theo database của nó, rồi chạy `build_runner`:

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

GetIt khoá một đăng ký theo type chính xác, nên `CacheDatabase` chỉ gom `IDatabaseMigration<CacheDatabase>`. Quy tắc của contract:

- `version` là version mà step tạo ra. Version 1 là `Migrator.createAll()` và không migrate được; runner từ chối `version < 2` và trùng lặp.
- Toàn bộ upgrade là một transaction. Step ném lỗi sẽ rollback các step trước, file giữ version cũ, và lần chạy sau thử lại. Viết step an toàn khi chạy lại từ schema cũ.

## 12. Test database, và web

`CacheDatabase.forTesting(NativeDatabase.memory())` cho database trong bộ nhớ không isolate, không file. Chính test import `package:drift/native.dart`; `test/` là nơi duy nhất một module web-capable được phép. Các test hiện có:

| Ở đâu | File | Phủ |
|:--|:--|:--|
| `platform/infra/test/database/` | `migration_test.dart` | Kiểm tra runner, replay, downgrade, step lỗi rollback, `foreign_keys` và WAL trên file thật |
| `platform/infra/test/database/` | `drift_database_opener_test.dart`, `database_handle_test.dart` | Phục hồi file hỏng, `transaction` commit và rollback |
| `modules/cache/test/data/` | `cache_database_test.dart` | Nâng cấp trên file thật: file version 1 viết tay mở lại thành version 2 replay step và giữ các dòng |
| `modules/cache/test/data/` | `cache_entry_repository_test.dart` | Repository trên database trong bộ nhớ thật; data source ném lỗi thành `Failure` |

Hai thói quen đáng chép: test trực tiếp predicate phát hiện file hỏng, và test pragma trên file thật, vì database trong bộ nhớ báo `journal_mode = memory`.

**Web.** Không gì trong module của bạn đổi. `platform_infra` chọn kết nối qua một import cấu hình được trong [`database_connection_factory.dart`](../../../platform/infra/lib/src/database/database_connection_factory.dart): native mở file trên isolate nền, web mở bản wasm của SQLite do drift cung cấp trong một worker. Hai asset phải nằm cạnh `index.html` của app: `sqlite3.wasm` và `drift_worker.js`. `dart tools/composer/composer.dart runners` ghi cả hai vào web runner được sinh khi app link `platform_infra`. `drift_worker.js` được biên dịch từ [`drift_worker.dart`](../../../platform/infra/web/drift_worker.dart); `sqlite3.wasm` được tải một lần, đối chiếu với hash mà package `sqlite3` đã resolve đi kèm, và cache lại. Offline mà không có bản cache, lần chạy cảnh báo và bản build web không có database: hãy chạy `runners` khi online, hoặc đặt file bằng tay. Web không có cách ly file: database ở đó không phải file di chuyển được, nên opener ném lại lỗi gốc cho tới khi dữ liệu của site được xoá. Web boot test chỉ chạy Chromium headless.

---

## Kiểm tra

```bash
dart run build_runner build --workspace   # <name>_database.g.dart, DAO mixin, module.module.dart
flutter analyze                           # No issues found!
cd modules/cache && flutter test          # các test tham chiếu
cd platform/infra && flutter test
cd apps/mobile && flutter test test/di_smoke_test.dart   # phần mở @preResolve thành công trong đồ thị thật
```

Chạy test của module bạn theo cách tương tự. Migration mới cần một test mở schema cũ, chạy step và đọc lại cột mới.

Checklist review:

- [ ] Bảng, DAO, class database và data source đều nằm trong module sở hữu
- [ ] Tên file database là hằng số trong `utils/` của module đó, đặt theo module
- [ ] `migration` uỷ quyền cho `driftMigrationStrategy`
- [ ] Migration được truyền vào database, không bao giờ tra cứu bên trong
- [ ] Phần mở gom step bằng `getAllOrEmpty<IDatabaseMigration<YourDatabase>>()`
- [ ] Phần `@preResolve` mở có `@Order(1)`; step từ module khác nằm ở module đứng trước trong `_modulesAfter`
- [ ] Data source nhận `IDatabaseHandle<TDb>`, không phải database
- [ ] Signature trả model; không có class Drift row trong API công khai
- [ ] Step mới có `version >= 2`, đăng ký `as: IDatabaseMigration<YourDatabase>`, và `schemaVersion` được tăng
- [ ] `downgrade` được cài đặt, hoặc ném lỗi mô tả khi không đảo ngược được

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `no such column` sau khi nâng cấp | `schemaVersion` chưa tăng, hoặc step chưa bao giờ được gom | Tăng nó và đăng ký step có type theo database của bạn (bước 11) |
| Step có đó nhưng không bao giờ chạy | Phần mở thiếu `@Order(1)`, step đăng ký là `IDatabaseMigration` không type, hoặc module của nó nằm sau trong `_modulesAfter` | Thêm `@Order(1)` (bước 7); đăng ký `as: IDatabaseMigration<YourDatabase>` (bước 11) |
| Boot sập trong `configureDependencies()` | `getAll<T>()` ném lỗi khi chưa đăng ký gì | Gom bằng `getAllOrEmpty<...>()` (bước 7) |
| `UnsupportedError: Cannot downgrade the schema…` lúc khởi động | Bản cũ hơn được cài đè lên schema mới hơn | Phát hành step downgrade trước, hoặc cài lại bản mới hơn |
| Quan hệ không được cưỡng chế | `MigrationStrategy` viết tay bỏ `foreign_keys = ON` | Uỷ quyền cho `driftMigrationStrategy` (bước 6) |
| File bị chuyển thành `<name>.corrupt` | Opener thấy database hỏng và đã cách ly nó | Các byte được giữ để phục hồi ([`../architecture/02_core.md`](../architecture/02_core.md)) |
| `arch_check` R22: *imports package:drift/native.dart…* | Một file `lib/` import library chỉ chạy native | Chuyển import sang `test/`, hoặc nhận executor như `forTesting` (bước 6) |
| Bản web boot được, rồi database không mở được | Thiếu `sqlite3.wasm` hoặc `drift_worker.js`, hoặc server gửi wasm không kèm `application/wasm` | Chạy `composer runners --app <id> --platform web`; phục vụ `.wasm` là `application/wasm` (bước 12) |

## Liên quan

- Luật: RULE-41 (trả model, không phải row), RULE-46 (mỗi module sở hữu database của nó), RULE-47 (migration có type theo database của chúng), RULE-82 (không library chỉ chạy native trong `lib/` web-capable, R22) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — thiết kế phía sau cơ chế
- [`06_storage.md`](06_storage.md) — key-value storage và khi nào ưu tiên nó
- [`02_new_domain_data.md`](02_new_domain_data.md) — các lớp repository và model nằm trên DAO
- [`05_di.md`](05_di.md) — `@preResolve`, thứ tự module, `getAll` so với `getAllOrEmpty`
