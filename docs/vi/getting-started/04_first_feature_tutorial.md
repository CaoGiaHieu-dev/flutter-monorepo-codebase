<!-- translated-from: docs/en/getting-started/04_first_feature_tutorial.md@63804d7 -->
# 04 · Hướng dẫn: Feature đầu tiên trong 30 phút

## Mục tiêu

Bạn xây một module `notes` nhỏ, từ đầu đến cuối. Nó có một màn hình liệt kê ghi chú. Một use case cấp dữ liệu cho màn hình, một repository cấp cho use case, và một data source giả cấp cho repository. Home có thêm một nút mở màn hình đó.

Sau đó bạn chạy các gate CI, build app, và gỡ module đi lần nữa. Bạn chạm vào từng tầng của một module một lần: `src/domain`, `src/data`, `src/feature` và `src/api`. Mỗi bước nói rõ chạy gì và bạn sẽ thấy gì.

Mất khoảng 30 phút. Phần lớn là thời gian generator và `build_runner` làm việc.

## Điều kiện cần

- **Đã cài đặt xong.** [`01_setup.md`](01_setup.md) đã hoàn tất, hoặc ít nhất `dart tools/workspace_setup/configure.dart --stub-firebase` đã chạy đến cuối.
- **Cây làm việc sạch.** `git status` không in gì. Bước cuối dùng git để hoàn tác mọi thứ.
- **Lệnh chạy từ thư mục gốc repo.** Bước nào cần thư mục khác thì có `cd`.

---

## 1. Sinh module

```bash
dart tools/module_generator/generate.dart notes --apps mobile
```

Mặc định đúng là thứ hướng dẫn này cần: Provider cho logic màn hình và một route stack. (`--sm bloc` chọn BLoC, `--route tab` chọn một tab điều hướng, `--no-ui` bỏ tầng feature; mọi tùy chọn: [`../reference/03_tooling.md`](../reference/03_tooling.md).) `--apps mobile` giữ module ngoài `apps/admin`.

Nó ghi ra một package, `modules/notes`, thêm vào workspace gốc, vào `apps/mobile/pubspec.yaml` và vào `apps/mobile/lib/di/injection.dart`, rồi chạy `pub get`, `gen-l10n` và `build_runner`. Chờ một hai phút. Nó kết thúc bằng `Done. Next: cd modules/notes && flutter test`. Xem điều gì đã đổi:

```bash
git status --short
```

```text
 M apps/mobile/lib/di/injection.dart
 M apps/mobile/pubspec.yaml
 M pubspec.yaml
?? modules/notes/
```

Module là một package, các tầng là các thư mục:

```text
modules/notes/
  lib/notes.dart                public API: exports src/api/** only
  lib/di/module.dart            @InjectableInit.microPackage()
  lib/src/api/navigators/       NotesNavigator: how other modules open the screen
  lib/src/domain/repositories/  INotesRepository (a ping() stub)
  lib/src/data/repositories_impl/  NotesRepositoryImpl (a ping() stub)
  lib/src/feature/              page, provider, route, navigator impl, l10n
  assets/language/{en,vi}.arb   l10n.yaml
  test/feature/                 a page test and a provider test
```

Chạy các test mà generator đã viết:

```bash
cd modules/notes && flutter test && cd -
```

Kỳ vọng `All tests passed!`.

## 2. Viết domain: entity, contract, use case

Domain là Dart thuần: không Flutter, không Dio, và import workspace duy nhất là `package:platform_core/domain.dart` (RULE-03, `arch_check` R2). `pubspec.yaml` được sinh chỉ liệt kê những gì các file được sinh import (RULE-06), nên hãy khai báo Freezed và JSON trước khi viết entity. Trong `pubspec.yaml` của module, thêm vào các mục đã có (version lấy từ catalog, RULE-74):

```yaml
# modules/notes/pubspec.yaml — add under each existing section
dependencies:
  freezed_annotation: "^3.1.0"
  json_annotation: "^4.12.0"

dev_dependencies:
  freezed: "^4.0.3"
  json_serializable: "^6.15.2"
```

Tạo entity:

```dart
// modules/notes/lib/src/domain/entities/note_entity.dart
import 'package:freezed_annotation/freezed_annotation.dart';

part 'note_entity.freezed.dart';

/// One note, as the business rules see it. No JSON here: parsing is the data
/// layer's job.
@freezed
abstract class NoteEntity with _$NoteEntity {
  const NoteEntity._();

  const factory NoteEntity({required String id, required String title}) =
      _NoteEntity;
}
```

Thay contract repository được sinh. Mọi method trả về một `Result`:

```dart
// modules/notes/lib/src/domain/repositories/i_notes_repository.dart
import 'package:platform_core/domain.dart';

import '../entities/note_entity.dart';

/// Implemented by `NotesRepositoryImpl` in `src/data/`.
abstract class INotesRepository {
  Future<Result<List<NoteEntity>>> getNotes();
}
```

Tạo use case. Nó là một factory `@injectable` và làm đúng một việc (RULE-49):

```dart
// modules/notes/lib/src/domain/usecases/get_notes_usecase.dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/domain.dart';

import '../entities/note_entity.dart';
import '../repositories/i_notes_repository.dart';

/// Returns every note.
@injectable
class GetNotesUseCase extends BaseUseCase<List<NoteEntity>, NoParams> {
  GetNotesUseCase(this._repository);

  final INotesRepository _repository;

  @override
  Future<Result<List<NoteEntity>>> call(NoParams params) {
    return _repository.getNotes();
  }
}
```

## 3. Viết tầng data: model, data source giả, repository

Model parse JSON và tự ánh xạ sang entity. Bên trong một module, các file import nhau theo đường dẫn tương đối:

```dart
// modules/notes/lib/src/data/models/note_model.dart
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:platform_core/platform_core.dart';

import '../../domain/entities/note_entity.dart';

part 'note_model.freezed.dart';
part 'note_model.g.dart';

@freezed
abstract class NoteModel with _$NoteModel implements BaseModel<NoteEntity> {
  const NoteModel._();

  const factory NoteModel({
    @JsonKey(name: 'id') required String id,
    @JsonKey(name: 'title') required String title,
  }) = _NoteModel;

  factory NoteModel.fromJson(Map<String, dynamic> json) =>
      _$NoteModelFromJson(json);

  @override
  NoteEntity toEntity() => NoteEntity(id: id, title: title);
}
```

Data source là một bản giả phục vụ hai ghi chú từ bộ nhớ. Nó trả về model, không bao giờ entity (RULE-41). Thư mục là `data_sources/`, không bao giờ `datasources/` (RULE-40):

```dart
// modules/notes/lib/src/data/data_sources/local/notes_local_data_source.dart
import 'package:injectable/injectable.dart';

import '../../models/note_model.dart';

abstract class INotesLocalDataSource {
  Future<List<NoteModel>> getNotes();
}

/// A fake: serves two notes from memory. Swap it for a Retrofit data source
/// (`data_sources/remote/`) or a Drift one later; the repository and
/// everything above it stay the same.
@LazySingleton(as: INotesLocalDataSource)
class NotesLocalDataSource implements INotesLocalDataSource {
  @override
  Future<List<NoteModel>> getNotes() async => const [
    NoteModel(id: '1', title: 'Read the architecture overview'),
    NoteModel(id: '2', title: 'Ship the first feature'),
  ];
}
```

Thay repository được sinh. `execute()` biến mọi lỗi bị ném thành một `Failure`, và `mapper` biến model thành entity (RULE-42):

```dart
// modules/notes/lib/src/data/repositories_impl/notes_repository_impl.dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';

import '../../domain/entities/note_entity.dart';
import '../../domain/repositories/i_notes_repository.dart';
import '../data_sources/local/notes_local_data_source.dart';
import '../models/note_model.dart';

@LazySingleton(as: INotesRepository)
class NotesRepositoryImpl extends BaseRepository implements INotesRepository {
  NotesRepositoryImpl(this._local);

  final INotesLocalDataSource _local;

  @override
  Future<Result<List<NoteEntity>>> getNotes() {
    return execute<List<NoteModel>, List<NoteEntity>>(
      _local.getNotes,
      mapper: (models) => [for (final model in models) model.toEntity()],
    );
  }
}
```

## 4. Inject use case vào provider

Thay provider được sinh. Use case đến qua constructor, không bao giờ qua `getIt` (RULE-11). Provider vẫn là một factory `@injectable`, vì nó thuộc về một màn hình (RULE-10):

```dart
// modules/notes/lib/src/feature/provider/notes_provider.dart
import 'package:injectable/injectable.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_ui/platform_ui.dart';

import '../../domain/entities/note_entity.dart';
import '../../domain/usecases/get_notes_usecase.dart';

@injectable
class NotesProvider extends BaseProvider<List<NoteEntity>> {
  NotesProvider(this._getNotes);

  final GetNotesUseCase _getNotes;

  /// Called once, right after construction: `BaseProvider` schedules it.
  @override
  Future<void> initialize() async {
    await super.initialize();
    await executeOperation(
      OperationConfig(operation: () => _getNotes(const NoParams())),
    );
  }
}
```

`executeOperation` hiện trạng thái loading, chạy use case và lưu dữ liệu của nó. Route (`notes_route_module.dart`) vẫn tạo provider bằng `getIt<NotesProvider>()`; lời gọi đó giờ dựng cả chuỗi: provider, use case, repository, data source.

## 5. Hiển thị danh sách trên trang

Mọi chuỗi nhìn thấy đều đến từ các file ARB của module (RULE-34), với key `lowerCamelCase` (RULE-35). Thay cả hai file, `en.arb` và `vi.arb` trong thư mục `assets/language/` của module:

```json
{
  "@@locale": "en",
  "title": "Notes",
  "emptyNotes": "No notes yet"
}
```

```json
{
  "@@locale": "vi",
  "title": "Ghi chú",
  "emptyNotes": "Chưa có ghi chú nào"
}
```

Thay trang được sinh. Mọi kích thước đi qua `context` hoặc một design token (RULE-30, RULE-33):

```dart
// modules/notes/lib/src/feature/pages/notes_page.dart
import 'package:material_ui/material_ui.dart';
import 'package:platform_ui/platform_ui.dart';

import '../../domain/entities/note_entity.dart';
import '../extensions/l10n_notes_extension.dart';
import '../provider/notes_provider.dart';

class NotesPage extends StatelessWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10nNotes.title)),
      body: BaseViewWidget<NotesProvider, List<NoteEntity>>(
        // A failed first load has no data yet: without this it would fall back
        // to the empty state. `message` is an English diagnostic and is never
        // shown (RULE-34).
        onErrorBuilder: (context, notes, message, child) =>
            Center(child: Text(context.l10n.somethingWentWrong)),
        emptyWidget: (context, child) => _empty(context),
        builder: (context, notes, child) {
          if (notes.isEmpty) return _empty(context);
          return AdaptiveContent(
            child: ListView.separated(
              padding: EdgeInsets.all(AppSpacing.lg(context)),
              itemCount: notes.length,
              separatorBuilder: (context, index) =>
                  SizedBox(height: AppSpacing.smH(context)),
              itemBuilder: (context, index) => ListTile(
                leading: Icon(Icons.note_outlined, size: context.r(24)),
                title: Text(
                  notes[index].title,
                  style: AppTextStyles.bodyMediumStyle(context),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: Text(
      context.l10nNotes.emptyNotes,
      style: AppTextStyles.bodyMediumStyle(context),
    ),
  );
}
```

Trang không tự tạo provider của nó: route đã làm việc đó, và bọc lại ở đây sẽ tạo ra một instance thứ hai (RULE-21).

## 6. Sinh code

Pubspec, các file ARB và constructor của provider đều đã đổi, nên hãy sinh lại:

```bash
flutter pub get
(cd modules/notes && flutter gen-l10n)
dart run build_runner build --workspace
```

`build_runner` ghi các file Freezed, JSON và DI. Không có barrel nào để sinh lại: `lib/notes.dart` viết tay và chỉ export navigator. Hai test được sinh vẫn dựng `NotesProvider()` không có tham số, nên chưa compile được; bước kế tiếp thay chúng.

## 7. Cập nhật test và thêm test của bạn

Cho các test một repository giả. Fake viết tay; repo không dùng thư viện mock (RULE-61).

```dart
// modules/notes/test/feature/fake_notes_repository.dart
import 'package:notes/src/domain/entities/note_entity.dart';
import 'package:notes/src/domain/repositories/i_notes_repository.dart';
import 'package:platform_core/domain.dart';

class FakeNotesRepository implements INotesRepository {
  FakeNotesRepository(this.result);

  Result<List<NoteEntity>> result;

  @override
  Future<Result<List<NoteEntity>>> getNotes() async => result;
}
```

Thay test của provider:

```dart
// modules/notes/test/feature/notes_provider_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/src/domain/entities/note_entity.dart';
import 'package:notes/src/domain/usecases/get_notes_usecase.dart';
import 'package:notes/src/feature/provider/notes_provider.dart';
import 'package:platform_core/domain.dart';

import 'fake_notes_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads the notes on construction', () async {
    final provider = NotesProvider(
      GetNotesUseCase(
        FakeNotesRepository(
          const Result.success([NoteEntity(id: '1', title: 'Hello')]),
        ),
      ),
    );
    addTearDown(provider.dispose);

    // BaseProvider schedules initialize() itself; this waits for it.
    await provider.ensureInitialized();

    expect(provider.isSuccess, isTrue);
    expect(provider.data, [const NoteEntity(id: '1', title: 'Hello')]);
  });
}
```

Thay test của trang. Trang phải nằm dưới `ResponsiveInit`, vì mọi kích thước trong nó đi qua `context` (RULE-62):

```dart
// modules/notes/test/feature/notes_page_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notes/src/domain/entities/note_entity.dart';
import 'package:notes/src/domain/usecases/get_notes_usecase.dart';
import 'package:notes/src/feature/extensions/l10n_notes_extension.dart';
import 'package:notes/src/feature/pages/notes_page.dart';
import 'package:notes/src/feature/provider/notes_provider.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_ui/platform_ui.dart';

import 'fake_notes_repository.dart';

/// Pumps [NotesPage] the way the route shows it: under `ResponsiveInit`, with
/// the app-wide and this module's localizations, its provider created above it.
Future<void> _pumpPage(
  WidgetTester tester, {
  Result<List<NoteEntity>> result = const Result.success([
    NoteEntity(id: '1', title: 'Hello'),
  ]),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: [ThemeSystemExtension.light]),
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        ...NotesLocalizations.localizationsDelegates,
      ],
      supportedLocales: NotesLocalizations.supportedLocales,
      builder: (context, child) => ResponsiveInit(child: child!),
      home: ChangeNotifierProvider(
        create: (_) =>
            NotesProvider(GetNotesUseCase(FakeNotesRepository(result))),
        child: const NotesPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows its localized title and one tile per note', (
    tester,
  ) async {
    await _pumpPage(tester);

    final l10n = NotesLocalizations.of(tester.element(find.byType(NotesPage)))!;
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text(l10n.title)),
      findsOneWidget,
    );
    expect(find.widgetWithText(ListTile, 'Hello'), findsOneWidget);
  });

  testWidgets('says so when there are no notes', (tester) async {
    await _pumpPage(tester, result: const Result.success([]));

    final l10n = NotesLocalizations.of(tester.element(find.byType(NotesPage)))!;
    expect(find.text(l10n.emptyNotes), findsOneWidget);
  });

  testWidgets('a failed load shows a translated sentence, not the diagnostic', (
    tester,
  ) async {
    await _pumpPage(
      tester,
      result: const Result.failure(
        ServerFailure(message: 'HTTP 500: upstream stack trace', code: 500),
      ),
    );

    final sentence = AppLocalizations.of(
      tester.element(find.byType(NotesPage)),
    )!.somethingWentWrong;
    expect(find.text(sentence), findsOneWidget);
    expect(find.text('HTTP 500: upstream stack trace'), findsNothing);
  });
}
```

Thêm một test của riêng bạn cho repository, trong thư mục `test/data/` (RULE-60):

```dart
// modules/notes/test/data/notes_repository_impl_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:notes/src/data/data_sources/local/notes_local_data_source.dart';
import 'package:notes/src/data/models/note_model.dart';
import 'package:notes/src/data/repositories_impl/notes_repository_impl.dart';
import 'package:notes/src/domain/entities/note_entity.dart';

class _ThrowingDataSource implements INotesLocalDataSource {
  @override
  Future<List<NoteModel>> getNotes() => throw const FormatException('bad');
}

void main() {
  test('maps every model to an entity', () async {
    final repository = NotesRepositoryImpl(NotesLocalDataSource());

    final result = await repository.getNotes();

    expect(result.isSuccess, isTrue);
    expect(result.dataOrNull?.first, isA<NoteEntity>());
    expect(result.dataOrNull, hasLength(2));
  });

  test('turns a thrown error into a Failure instead of throwing', () async {
    final repository = NotesRepositoryImpl(_ThrowingDataSource());

    final result = await repository.getNotes();

    expect(result.isFailure, isTrue);
  });
}
```

Chạy analyzer và cả bộ test:

```bash
flutter analyze modules/notes
cd modules/notes && flutter test && cd -
```

Kỳ vọng `No issues found!` và `All tests passed!` (ba test trang, một test provider, hai test repository).

## 8. Cho Home mở màn hình ghi chú

`home` không được chạm vào `notes` (RULE-04). Nó dùng navigator mà generator đã đặt sẵn trong API công khai của notes: `NotesNavigator` trong `lib/src/api/navigators/notes_navigator.dart`, do `lib/notes.dart` export, và `NotesNavigatorImpl` trong feature cài đặt (RULE-22). Bản cài đặt được sinh điều hướng bằng `go`, thay cả stack. Đổi nó thành `push` để mũi tên quay lại đưa về Home:

```dart
// modules/notes/lib/src/feature/routing/notes_navigator_impl.dart
  @override
  void toNotes(BuildContext context) =>
      const NotesRoute().push<void>(context);
```

**Gọi nó từ Home.** Home phụ thuộc `notes` như một path dependency. Trong `modules/home/pubspec.yaml`, thêm dưới `dependencies:`:

```yaml
# modules/home/pubspec.yaml — under dependencies:
  notes:
    path: ../notes
```

Thêm key `openNotes` vào hai file ARB của Home, `modules/home/assets/language/en.arb` và `vi.arb` (thêm dấu phẩy sau key trước đó, vì ARB là JSON nghiêm ngặt):

```json
"openNotes": "Open notes"
```

```json
"openNotes": "Mở ghi chú"
```

Rồi, trong `modules/home/lib/src/feature/pages/home_page.dart`, thêm `import 'package:notes/notes.dart';` sau import `material_ui`, và một nút ngay sau `TextButton` "Refresh profile":

```dart
TextButton(
  // getItOrNull: an app composed without `notes` registers no NotesNavigator,
  // and the tap then does nothing instead of crashing.
  onPressed: () => getItOrNull<NotesNavigator>()?.toNotes(context),
  child: Text(context.l10nHome.openNotes),
),
```

`getItOrNull` giữ cho Home chạy được trong app không có module notes (RULE-12, `arch_check` R8). `context` lấy thẳng từ widget (RULE-23). `arch_check` R3 cho phép import vì nó gọi `package:notes/notes.dart` và nằm trong `src/feature`. Sinh lại những gì các chỉnh sửa đã đụng tới:

```bash
(cd modules/home && flutter gen-l10n)
flutter pub get
dart run build_runner build --workspace
```

## 9. Xem trên thiết bị (tùy chọn)

```bash
cd apps/mobile && flutter run --flavor dev --dart-define-from-file=env.dev
```

Trong app mẫu, Home nằm sau đăng nhập của module `auth`. `env.dev` được commit để `BASE_URL` trống, nên đăng nhập không thể thành công cho tới khi bạn trỏ nó tới một backend ([`01_setup.md`](01_setup.md) cho thấy bạn sẽ thấy gì và hai lối đi tiếp). Ở đây không sao: test widget ở bước 7 chứng minh trang, và bản build APK bên dưới chứng minh app compile được cùng nó. Có backend thì bấm **Open notes** trên Home: hai ghi chú hiện ra, và mũi tên quay lại đưa về Home.

---

## Kiểm tra

Chạy các gate CI áp dụng cho thay đổi này, theo thứ tự của CI ([`../operations/01_cicd.md`](../operations/01_cicd.md)):

```bash
dart tools/arch_check/check.dart                          # All architecture rules hold
flutter analyze                                           # No issues found!
cd modules/notes && flutter test && cd -                  # All tests passed!
cd modules/home && flutter test && cd -                   # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart && cd -   # All tests passed!
dart tools/dependency_sync.dart --check                   # in perfect sync with the catalog
dart tools/unused_checker/check_unused_packages.dart      # No unused packages found
```

DI smoke test boot graph DI thật của `apps/mobile` cho mọi platform đã khai báo trừ web, nhân với mọi flavor. Nó là thứ chứng minh các đăng ký mới của bạn resolve được (RULE-63).

Kết thúc bằng một bản build thật, vì analyze sạch không phải là build (RULE-77):

```bash
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev && cd -
```

Kỳ vọng `Built build/app/outputs/flutter-apk/app-dev-debug.apk`. Lần build đầu mất vài phút.

## Dọn dẹp: gỡ module

Home giờ phụ thuộc `notes`, nên công cụ gỡ từ chối lấy riêng `notes`. Hoàn tác các chỉnh sửa của Home trước, rồi gỡ module.

1. **Bỏ lời gọi của Home.** Hoàn tác các chỉnh sửa ở bước 8 dưới `modules/home`: dependency `notes`, key `openNotes` trong cả hai file ARB, import và nút. Nếu bạn chưa commit chúng, một lệnh là xong:

   ```bash
   git restore modules/home
   ```

2. **Gỡ module.** `remove_sample` dùng được cho mọi module, không chỉ các sample có sẵn. Nó xóa `modules/notes/`, dòng của nó trong danh sách `workspace:` ở gốc, cùng path dependency, import và dòng `ExternalModule` của nó trong mọi app. Chạy thử trước, rồi chạy thật:

   ```bash
   dart tools/sample_cleanup/remove_sample.dart notes
   dart tools/sample_cleanup/remove_sample.dart notes --apply
   ```

3. **Dựng lại những gì tham chiếu tới nó:**

   ```bash
   flutter pub get
   (cd modules/home && flutter gen-l10n)
   dart run build_runner build --workspace
   flutter analyze
   ```

`git status` lại trống, và `flutter analyze` in `No issues found!`.

---

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| Generator thoát với lỗi: module đã tồn tại | Một lần thử trước để lại `modules/notes/` | Gỡ nó như ở phần *Dọn dẹp*, hoặc xóa thư mục và các dòng của nó trong ba file đã sửa, rồi bắt đầu lại |
| `Undefined name 'NotesLocalizations'` trong một test | Test thiếu import file extension được sinh | `import 'package:notes/src/feature/extensions/l10n_notes_extension.dart';` |
| `The class 'NotesProvider' doesn't have an unnamed constructor with 0 arguments`, hoặc các test được sinh không compile | Các test được sinh vẫn dựng `NotesProvider()` | Thay hai test (bước 7) |
| `context.l10nNotes.emptyNotes` không tồn tại | `gen-l10n` chưa chạy sau khi sửa ARB | `cd modules/notes && flutter gen-l10n` |
| `Undefined class '_$NoteEntity'` hoặc không thấy `note_model.g.dart` | `build_runner` chưa chạy sau khi bạn thêm entity và model | `dart run build_runner build --workspace` |
| `arch_check` R2 fail ở một file domain | Domain import Flutter, Dio hoặc package workspace khác | Chỉ import `package:platform_core/domain.dart` và các file `src/domain` của chính bạn |
| `arch_check` R3 fail trong `home_page.dart` | Import không phải `package:notes/notes.dart`, hoặc nằm ngoài `src/feature` | Chỉ import thư viện công khai, từ tầng feature |
| `remove_sample` báo `home` phụ thuộc `notes` | Các chỉnh sửa Home ở bước 8 vẫn còn | Hoàn tác chúng trước (*Dọn dẹp*, bước 1) |
| DI smoke test fail với `… is not registered` | Thiếu một đăng ký hoặc codegen đã cũ | Chạy lại `build_runner`; kiểm tra class có annotation ([`05_di.md`](../guides/05_di.md)) |

---

## Bạn đã học được gì, và đi tiếp đâu

Bạn đã dùng mọi mảnh một module thật cần: generator, một domain Dart thuần, một tầng data không bao giờ ném lỗi, một provider được nạp bằng constructor injection, một trang định cỡ qua `context`, một API công khai cho điều hướng giữa các module, và các gate.

| Để đi sâu về… | Đọc |
|:--|:--|
| Màn hình, route và l10n của module | [`../guides/01_new_feature.md`](../guides/01_new_feature.md) |
| Entity, use case, repository, data source thật | [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md) |
| Provider so với BLoC | [`../guides/03_state_management.md`](../guides/03_state_management.md) |
| Route và điều hướng giữa các module | [`../guides/04_routing.md`](../guides/04_routing.md) |
| Một data source HTTP thật | [`../guides/08_networking.md`](../guides/08_networking.md) |
| Vì sao các tầng được chia thế này | [`../architecture/01_overview.md`](../architecture/01_overview.md) |
| Mọi rule được trích ở trên | [`../reference/01_rules.md`](../reference/01_rules.md) |
