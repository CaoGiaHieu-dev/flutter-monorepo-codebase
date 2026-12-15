import 'package:test/test.dart';

import 'support/tool_harness.dart';

/// `tools/sample_cleanup/remove_sample.dart`: removes modules from the
/// workspace and every app, refusing one another module still depends on.
void main() {
  late CompiledTool tool;

  setUpAll(() async {
    tool = await CompiledTool.compile(
      'tools/sample_cleanup/remove_sample.dart',
    );
  });
  tearDownAll(() => tool.dispose());

  /// `a` is used by `b`; `c` stands alone. The app composes all three.
  TempWorkspace workspace() => TempWorkspace.create({
    'pubspec.yaml':
        'name: ws\n'
        'workspace:\n'
        '  - apps/demo\n'
        '  - modules/a\n'
        '  - modules/b\n'
        '  - modules/c\n',
    'modules/a/pubspec.yaml': 'name: a\ndescription: "SAMPLE: a"\n',
    'modules/b/pubspec.yaml':
        'name: b\ndescription: "SAMPLE: b"\n'
        'dependencies:\n  a:\n    path: ../a\n',
    'modules/c/pubspec.yaml': 'name: c\ndescription: "SAMPLE: c"\n',
    'apps/demo/lib/app/app_profile.dart': '',
    'apps/demo/pubspec.yaml':
        'name: demo_app\n'
        'dependencies:\n'
        '  a:\n    path: ../../modules/a\n'
        '  b:\n    path: ../../modules/b\n'
        '  c:\n    path: ../../modules/c\n',
    'apps/demo/lib/di/injection.dart':
        "import 'package:a/di/module.module.dart';\n"
        "import 'package:c/di/module.module.dart';\n"
        "import 'package:injectable/injectable.dart';\n"
        '\n'
        'const _modulesAfter = [\n'
        '  ExternalModule(APackageModule),\n'
        '  ExternalModule(CPackageModule),\n'
        '];\n',
  });

  Future<ToolRun> run(TempWorkspace ws, List<String> args) =>
      tool.run(args, workingDirectory: ws.root);

  test('--list names each module and who depends on it', () async {
    final ws = workspace();
    final result = await run(ws, ['--list']);
    expect(result, exitsWith(0));
    expect(result.output, contains('SAMPLE: a'));
    expect(result.output, contains('used by: b'));
  });

  test('the dry run lists the edits and writes nothing', () async {
    final ws = workspace();
    final result = await run(ws, ['c']);
    expect(result, exitsWith(0));
    expect(result.output, contains('delete modules/c/'));
    expect(result.output, contains('apps/demo/lib/di/injection.dart'));
    expect(ws.exists('modules/c'), isTrue);
    expect(ws.read('pubspec.yaml'), contains('modules/c'));
  });

  test('--apply removes the module from the workspace and the app', () async {
    final ws = workspace();
    final result = await run(ws, ['c', '--apply']);
    expect(result, exitsWith(0));
    expect(ws.exists('modules/c'), isFalse);
    expect(ws.read('pubspec.yaml'), isNot(contains('modules/c')));
    expect(ws.read('apps/demo/pubspec.yaml'), isNot(contains('modules/c')));
    expect(ws.read('apps/demo/pubspec.yaml'), contains('modules/b'));
    final injection = ws.read('apps/demo/lib/di/injection.dart');
    expect(injection, isNot(contains('package:c/')));
    expect(injection, isNot(contains('CPackageModule')));
    expect(injection, contains('APackageModule'));
  });

  test('a module another still uses goes only with it', () async {
    final ws = workspace();
    final alone = await run(ws, ['a', '--apply']);
    expect(alone, exitsWith(1));
    expect(alone.output, contains('`b` depends on `a`'));
    expect(ws.exists('modules/a'), isTrue);

    final together = await run(ws, ['a', 'b', '--apply']);
    expect(together, exitsWith(0));
    expect(ws.exists('modules/a'), isFalse);
    expect(ws.exists('modules/b'), isFalse);
  });

  test('an unknown module is exit 1, an unknown flag exit 64', () async {
    final ws = workspace();
    expect(await run(ws, ['nope']), exitsWith(1));
    expect(await run(ws, ['c', '--aply']), exitsWith(64));
    expect(ws.exists('modules/c'), isTrue);
  });
}
