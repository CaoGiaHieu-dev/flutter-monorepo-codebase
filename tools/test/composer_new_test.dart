import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../composer/src/new_app.dart';
import 'support/tool_harness.dart';

/// `composer new`: a whole app by command, from the real `app_template/`.
///
/// It writes the app and adds it to the root workspace, refuses a bad request
/// before writing anything, and generates no runner. That the app it writes
/// analyzes, builds its DI graph and boots is proven by hand (`new`, then the
/// app's own tests), not here: that needs a resolved workspace.
void main() {
  late CompiledTool composer;

  setUpAll(() async {
    composer = await CompiledTool.compile('tools/composer/composer.dart');
  });
  tearDownAll(() => composer.dispose());

  /// A workspace with the real template, two modules and a catalog.
  TempWorkspace workspace() {
    final files = <String, String>{
      'pubspec.yaml':
          'name: workspace\n'
          'environment:\n'
          '  sdk: ">=3.14.3 <4.0.0"\n'
          '  flutter: ">=3.50.3"\n'
          'workspace:\n'
          '  - apps/admin\n'
          '  - apps/mobile\n'
          '  - modules/auth\n',
      'pubspec_dependencies.yaml':
          'dependencies:\n'
          '  injectable: "^3.0.0"\n'
          '  flutter_secure_storage: "11.2.0"\n'
          '  shared_preferences: "^2.5.6"\n'
          'dev_dependencies:\n'
          '  flutter_lints: "^6.0.0"\n'
          '  build_runner: "^2.16.2"\n'
          '  injectable_generator: "^3.1.4"\n',
      'apps/admin/pubspec.yaml': 'name: admin_app\n',
      'modules/auth/pubspec.yaml': 'name: auth\n',
      'modules/splash/pubspec.yaml': 'name: splash\n',
    };
    final template = Directory(p.join(repoRoot, kAppTemplateDir));
    for (final file in template.listSync(recursive: true).whereType<File>()) {
      files[p.join(
        kAppTemplateDir,
        p.relative(file.path, from: template.path),
      )] = file
          .readAsStringSync();
    }
    return TempWorkspace.create(files);
  }

  Future<ToolRun> run(TempWorkspace ws, List<String> args) =>
      composer.run(['new', ...args], workingDirectory: ws.root);

  test('writes the app and adds it to the workspace, in order', () async {
    final ws = workspace();

    final result = await run(ws, [
      'kiosk',
      '--platforms',
      'linux,web',
      '--modules',
      'auth',
    ]);

    expect(result, exitsWith(0));
    expect(
      ws.read('pubspec.yaml'),
      contains('  - apps/admin\n  - apps/kiosk\n  - apps/mobile\n'),
    );
    final pubspec = ws.read('apps/kiosk/pubspec.yaml');
    expect(pubspec, contains('name: kiosk_app'));
    expect(pubspec, contains('  auth:\n    path: ../../modules/auth\n'));
    expect(
      pubspec,
      contains('  platform_infra:\n    path: ../../platform/infra\n'),
    );
    expect(pubspec, contains('injectable: "^3.0.0"'));
    expect(pubspec, contains('sdk: ">=3.14.3 <4.0.0"'));

    final injection = ws.read('apps/kiosk/lib/di/injection.dart');
    expect(injection, contains("import 'package:auth/di/module.module.dart';"));
    expect(
      injection,
      contains(
        '  ExternalModule(PlatformUiPackageModule),\n'
        '  ExternalModule(AuthPackageModule),\n',
      ),
    );

    final profile = ws.read('apps/kiosk/lib/app/app_profile.dart');
    expect(profile, contains("id: 'kiosk'"));
    expect(profile, contains("name: 'Kiosk'"));
    expect(profile, contains('AppPlatform.linux: PlatformFacts('));
    expect(profile, contains('SecureStoragePolicy.memoryFallback'));

    // The tests import the app's own package, sorted among the others.
    final smoke = ws.read('apps/kiosk/test/di_smoke_test.dart');
    expect(smoke, contains("import 'package:kiosk_app/di/injection.dart';"));
    final imports = smoke
        .split('\n')
        .takeWhile((l) => l.startsWith('import '))
        .toList();
    expect(imports, [...imports]..sort());

    // No runner: the .gitignore lists the platforms composer generates.
    expect(ws.read('apps/kiosk/.gitignore'), contains('/linux/\n/web/\n'));
    expect(ws.exists('apps/kiosk/linux'), isFalse);
    expect(result.output, contains('composer.dart runners --app kiosk'));
  });

  test('refuses a bad request and writes nothing', () async {
    final ws = workspace();

    for (final args in [
      ['admin', '--platforms', 'web'],
      ['kiosk', '--platforms', 'tv'],
      ['kiosk', '--platforms', 'web', '--modules', 'nope'],
      ['Kiosk', '--platforms', 'web'],
    ]) {
      final result = await run(ws, args);
      expect(result, exitsWith(1), reason: args.join(' '));
    }
    expect(ws.exists('apps/kiosk'), isFalse);
    expect(ws.read('pubspec.yaml'), isNot(contains('kiosk')));

    expect(await run(ws, ['kiosk']), exitsWith(64));
    expect(
      await run(ws, ['kiosk', '--platforms', 'web', '--x']),
      exitsWith(64),
    );
  });

  group('platformFactsOf', () {
    test('a phone keeps the defaults, the rest has no push or URL scheme', () {
      expect(platformFactsOf('android', splashModule: true), 'PlatformFacts()');
      final web = platformFactsOf('web', splashModule: true);
      expect(web, contains('deepLinks: false'));
      expect(web, contains('push: false'));
      expect(web, isNot(contains('secureStorage')));
    });

    test('without a splash module the first frame waits for the boot', () {
      expect(
        platformFactsOf('ios', splashModule: false),
        contains('splash: SplashMode.native'),
      );
    });
  });

  test('moduleClassOf names the micro-package module', () {
    expect(moduleClassOf('platform_infra'), 'PlatformInfraPackageModule');
    expect(moduleClassOf('auth'), 'AuthPackageModule');
  });
}
