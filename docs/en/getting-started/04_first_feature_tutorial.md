# 04 · Tutorial: Your First Feature in 30 Minutes

## Goal

You build a small `notes` module, end to end. It has a screen that lists notes. A use case feeds the screen, a repository feeds the use case, and a fake data source feeds the repository. Home gets a button that opens the screen.

Then you run the CI gates, build the app, and remove the module again. You touch each layer of one module once: `src/domain`, `src/data`, `src/feature` and `src/api`. Every step says what to run and what you should see.

It takes about 30 minutes. Most of that is the generator and `build_runner` working.

## Prerequisites

- **Setup is done.** [`01_setup.md`](01_setup.md) is finished, or at least `dart tools/workspace_setup/configure.dart --stub-firebase` has run to the end.
- **The tree is clean.** `git status` prints nothing. The last step uses git to undo everything.
- **Commands run from the repository root.** A step that needs another directory says `cd`.

---

## 1. Generate the module

```bash
dart tools/module_generator/generate.dart notes --apps mobile
```

The defaults are what this tutorial wants: Provider for screen logic and a stack route. (`--sm bloc` picks BLoC, `--route tab` a navigation tab, `--no-ui` leaves out the feature layer; all options: [`../reference/03_tooling.md`](../reference/03_tooling.md).) `--apps mobile` keeps the module out of `apps/admin`.

It writes one package, `modules/notes`, adds it to the root workspace, to `apps/mobile/pubspec.yaml` and to `apps/mobile/lib/di/injection.dart`, then runs `pub get`, `gen-l10n` and `build_runner`. Give it a minute or two. It ends with `Done. Next: cd modules/notes && flutter test`. See what changed:

```bash
git status --short
```

```text
 M apps/mobile/lib/di/injection.dart
 M apps/mobile/pubspec.yaml
 M pubspec.yaml
?? modules/notes/
```

The module is one package, with the layers as folders:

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

Run the tests the generator wrote:

```bash
cd modules/notes && flutter test && cd -
```

Expect `All tests passed!`.

## 2. Write the domain: entity, contract, use case

The domain is pure Dart: no Flutter, no Dio, and the only workspace import is `package:platform_core/domain.dart` (RULE-03, `arch_check` R2). The generated `pubspec.yaml` lists only what the generated files import (RULE-06), so declare Freezed and JSON before you write the entity. In the module's `pubspec.yaml`, add under the existing sections (the versions come from the catalog, RULE-74):

```yaml
# modules/notes/pubspec.yaml — add under each existing section
dependencies:
  freezed_annotation: "^3.1.0"
  json_annotation: "^4.12.0"

dev_dependencies:
  freezed: "^4.0.3"
  json_serializable: "^6.15.2"
```

Create the entity:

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

Replace the generated repository contract. Every method returns a `Result`:

```dart
// modules/notes/lib/src/domain/repositories/i_notes_repository.dart
import 'package:platform_core/domain.dart';

import '../entities/note_entity.dart';

/// Implemented by `NotesRepositoryImpl` in `src/data/`.
abstract class INotesRepository {
  Future<Result<List<NoteEntity>>> getNotes();
}
```

Create the use case. It is an `@injectable` factory and does one thing (RULE-49):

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

## 3. Write the data layer: model, fake data source, repository

The model parses JSON and maps itself to the entity. Inside a module, files import each other relatively:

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

The data source is a fake that serves two notes from memory. It returns models, never entities (RULE-41). The folder is `data_sources/`, never `datasources/` (RULE-40):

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

Replace the generated repository. `execute()` turns any thrown error into a `Failure`, and `mapper` turns models into entities (RULE-42):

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

## 4. Inject the use case into the provider

Replace the generated provider. The use case arrives through the constructor, never through `getIt` (RULE-11). The provider stays an `@injectable` factory, because it belongs to one screen (RULE-10):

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

`executeOperation` shows loading, runs the use case and stores its data. The route (`notes_route_module.dart`) still creates the provider with `getIt<NotesProvider>()`; that call now builds the whole chain: provider, use case, repository, data source.

## 5. Show the list on the page

Every visible string comes from the module's ARB files (RULE-34), with `lowerCamelCase` keys (RULE-35). Replace both files, `en.arb` and `vi.arb` in the module's `assets/language/` folder:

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

Replace the generated page. Every size goes through `context` or a design token (RULE-30, RULE-33):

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

The page does not create its provider: the route already does, and wrapping it again here would make a second instance (RULE-21).

## 6. Generate code

The pubspec, the ARB files and the provider's constructor all changed, so regenerate:

```bash
flutter pub get
(cd modules/notes && flutter gen-l10n)
dart run build_runner build --workspace
```

`build_runner` writes the Freezed, JSON and DI files. There is no barrel to regenerate: `lib/notes.dart` is hand-written and exports only the navigator. The two generated tests still build `NotesProvider()` with no arguments, so they do not compile yet; the next step replaces them.

## 7. Update the tests and add your own

Give the tests a fake repository. Fakes are hand-written; the repo uses no mocking library (RULE-61).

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

Replace the provider test:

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

Replace the page test. The page must sit under `ResponsiveInit`, because every size in it goes through `context` (RULE-62):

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

Add a test of your own for the repository, in the `test/data/` folder (RULE-60):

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

Run the analyzer and the suite:

```bash
flutter analyze modules/notes
cd modules/notes && flutter test && cd -
```

Expect `No issues found!` and `All tests passed!` (three page tests, one provider test, two repository tests).

## 8. Let Home open the notes screen

`home` may not reach into `notes` (RULE-04). It uses the navigator that the generator already put in the notes public API: `NotesNavigator` in `lib/src/api/navigators/notes_navigator.dart`, exported by `lib/notes.dart`, and implemented by `NotesNavigatorImpl` in the feature (RULE-22). The generated implementation navigates with `go`, which replaces the stack. Change it to `push` so the back arrow returns to Home:

```dart
// modules/notes/lib/src/feature/routing/notes_navigator_impl.dart
  @override
  void toNotes(BuildContext context) =>
      const NotesRoute().push<void>(context);
```

**Call it from Home.** Home depends on `notes` as a path dependency. In `modules/home/pubspec.yaml`, add under `dependencies:`:

```yaml
# modules/home/pubspec.yaml — under dependencies:
  notes:
    path: ../notes
```

Add an `openNotes` key to Home's two ARB files, `modules/home/assets/language/en.arb` and `vi.arb` (a comma after the previous key, since ARB is strict JSON):

```json
"openNotes": "Open notes"
```

```json
"openNotes": "Mở ghi chú"
```

Then, in `modules/home/lib/src/feature/pages/home_page.dart`, add `import 'package:notes/notes.dart';` after the `material_ui` import, and a button right after the "Refresh profile" `TextButton`:

```dart
TextButton(
  // getItOrNull: an app composed without `notes` registers no NotesNavigator,
  // and the tap then does nothing instead of crashing.
  onPressed: () => getItOrNull<NotesNavigator>()?.toNotes(context),
  child: Text(context.l10nHome.openNotes),
),
```

`getItOrNull` keeps Home working in an app without the notes module (RULE-12, `arch_check` R8). The `context` comes straight from the widget (RULE-23). `arch_check` R3 allows the import because it names `package:notes/notes.dart` and sits in `src/feature`. Regenerate what the edits touched:

```bash
(cd modules/home && flutter gen-l10n)
flutter pub get
dart run build_runner build --workspace
```

## 9. See it on a device (optional)

```bash
cd apps/mobile && flutter run --flavor dev --dart-define-from-file=env.dev
```

In the sample app, Home sits behind the `auth` module's sign-in. The committed `env.dev` leaves `BASE_URL` empty, so sign-in cannot succeed until you point it at a backend ([`01_setup.md`](01_setup.md) shows what you will see and the two ways forward). That is fine here: the widget tests of step 7 prove the page, and the APK build below proves the app compiles with it. With a backend, tap **Open notes** on Home: the two notes appear, and the back arrow returns to Home.

---

## Verify

Run the CI gates that apply to this change, in CI's order ([`../operations/01_cicd.md`](../operations/01_cicd.md)):

```bash
dart tools/arch_check/check.dart                          # All architecture rules hold
flutter analyze                                           # No issues found!
cd modules/notes && flutter test && cd -                  # All tests passed!
cd modules/home && flutter test && cd -                   # All tests passed!
cd apps/mobile && flutter test test/di_smoke_test.dart && cd -   # All tests passed!
dart tools/dependency_sync.dart --check                   # in perfect sync with the catalog
dart tools/unused_checker/check_unused_packages.dart      # No unused packages found
```

The DI smoke test boots the real DI graph of `apps/mobile` for every declared platform but the web, times every flavor. It is what proves your new registrations resolve (RULE-63).

Finish with a real build, because a clean analyze is not a build (RULE-77):

```bash
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev && cd -
```

Expect `Built build/app/outputs/flutter-apk/app-dev-debug.apk`. The first build takes several minutes.

## Clean up: remove the module

Home now depends on `notes`, so the remover refuses to take `notes` alone. Undo Home's edits first, then remove the module.

1. **Take Home's call out.** Undo the step 8 edits under `modules/home`: the `notes` dependency, the `openNotes` key in both ARB files, the import and the button. If you have not committed them, one command does it:

   ```bash
   git restore modules/home
   ```

2. **Remove the module.** `remove_sample` works for any module, not only the shipped samples. It deletes `modules/notes/`, its line in the root `workspace:` list, and its path dependency, import and `ExternalModule` line in every app. Run it dry first, then for real:

   ```bash
   dart tools/sample_cleanup/remove_sample.dart notes
   dart tools/sample_cleanup/remove_sample.dart notes --apply
   ```

3. **Rebuild what referred to it:**

   ```bash
   flutter pub get
   (cd modules/home && flutter gen-l10n)
   dart run build_runner build --workspace
   flutter analyze
   ```

`git status` is empty again, and `flutter analyze` prints `No issues found!`.

---

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| The generator exits with an error: the module already exists | An earlier attempt left `modules/notes/` behind | Remove it as in *Clean up*, or delete the directory and its lines in the three edited files, then start again |
| `Undefined name 'NotesLocalizations'` in a test | The test lacks the import of the generated extension file | `import 'package:notes/src/feature/extensions/l10n_notes_extension.dart';` |
| `The class 'NotesProvider' doesn't have an unnamed constructor with 0 arguments`, or the generated tests fail to compile | The generated tests still build `NotesProvider()` | Replace the two tests (step 7) |
| `context.l10nNotes.emptyNotes` does not exist | `gen-l10n` has not run since the ARB edit | `cd modules/notes && flutter gen-l10n` |
| `Undefined class '_$NoteEntity'` or `note_model.g.dart` not found | `build_runner` has not run since you added the entity and model | `dart run build_runner build --workspace` |
| `arch_check` R2 fails on a domain file | The domain imports Flutter, Dio or another workspace package | Import only `package:platform_core/domain.dart` and your own `src/domain` files |
| `arch_check` R3 fails in `home_page.dart` | The import is not `package:notes/notes.dart`, or it sits outside `src/feature` | Import only the public library, from the feature layer |
| `remove_sample` says `home` depends on `notes` | Home's edits from step 8 are still there | Undo them first (*Clean up*, step 1) |
| The DI smoke test fails with `… is not registered` | A registration is missing or the codegen is stale | Re-run `build_runner`; check the class carries its annotation ([`05_di.md`](../guides/05_di.md)) |

---

## What you learned, and where to go next

You used every piece a real module needs: the generator, a pure-Dart domain, a data layer that never throws, a provider fed by constructor injection, a page sized through `context`, a public API for cross-module navigation, and the gates.

| To go deeper on… | Read |
|:--|:--|
| The module's screens, routes and l10n | [`../guides/01_new_feature.md`](../guides/01_new_feature.md) |
| Entities, use cases, repositories, real data sources | [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md) |
| Provider vs BLoC | [`../guides/03_state_management.md`](../guides/03_state_management.md) |
| Routes and cross-module navigation | [`../guides/04_routing.md`](../guides/04_routing.md) |
| A real HTTP data source | [`../guides/08_networking.md`](../guides/08_networking.md) |
| Why the layers are split this way | [`../architecture/01_overview.md`](../architecture/01_overview.md) |
| Every rule cited above | [`../reference/01_rules.md`](../reference/01_rules.md) |
