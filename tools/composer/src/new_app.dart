import 'dart:io';

import 'package:mustache_template/mustache.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'runners.dart';

/// `composer new`: writes a whole app from `app_template/` — pubspec, profile,
/// hooks, entry point, DI list, smoke and boot tests — and adds it to the root
/// workspace. It generates no runner (`composer runners` does).

const String kAppTemplateDir = 'tools/composer/app_template';

/// Platform packages every new app composes, in DI order. `platform_core` and
/// `platform_infra` run before the app's own `lib/`, the rest after it.
const List<String> kPlatformBefore = ['platform_core', 'platform_infra'];
const List<String> kPlatformAfter = ['platform_shell', 'platform_ui'];

const Set<String> _phones = {'android', 'ios'};

class NewAppRequest {
  const NewAppRequest({
    required this.id,
    required this.name,
    required this.platforms,
    required this.modules,
  });

  final String id;
  final String name;

  /// Platform names, canonical order.
  final List<String> platforms;

  /// Module ids, in the order given.
  final List<String> modules;
}

/// Reads `new <id> [--name <text>] --platforms <a,b> [--modules <x,y>]`.
///
/// Throws a [FormatException] saying what is wrong; nothing here touches the
/// disk.
NewAppRequest parseNewArgs(List<String> args) {
  String? id;
  String? name;
  String? platforms;
  String? modules;
  String value(int i, String flag) {
    if (i + 1 >= args.length || args[i + 1].startsWith('-')) {
      throw FormatException('`$flag` needs a value.');
    }
    return args[i + 1];
  }

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    switch (arg) {
      case '--name':
        name = value(i, arg);
        i++;
      case '--platforms':
        platforms = value(i, arg);
        i++;
      case '--modules':
        modules = value(i, arg);
        i++;
      default:
        if (arg.startsWith('-')) {
          throw FormatException('Unknown argument `$arg` for `new`.');
        }
        if (id != null) {
          throw FormatException(
            'One app id, please: got `$id` and `$arg`. Platforms and modules '
            'are comma-separated lists: --platforms web,windows',
          );
        }
        id = arg;
    }
  }

  if (id == null) {
    throw const FormatException(
      '`new` needs an app id: dart tools/composer/composer.dart new <id> '
      '--platforms <a,b> [--modules <x,y>] [--name "<Display Name>"]',
    );
  }
  if (platforms == null) {
    throw FormatException(
      '`new` needs `--platforms`: one or more of '
      '${kPlatformNames.join(', ')}, comma-separated: --platforms web,windows',
    );
  }
  List<String> list(String text) => [
    for (final part in text.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  return NewAppRequest(
    id: id,
    name: name ?? _titleCase(id),
    platforms: list(platforms),
    modules: modules == null ? const [] : list(modules),
  );
}

/// `reports_hub` -> `Reports Hub`.
String _titleCase(String id) => id
    .split('_')
    .where((s) => s.isNotEmpty)
    .map((s) => s[0].toUpperCase() + s.substring(1))
    .join(' ');

/// `platform_infra` -> `PlatformInfraPackageModule`.
String moduleClassOf(String package) =>
    '${package.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join()}PackageModule';

/// The `PlatformFacts(...)` of [platform] in a new app: a phone gets the
/// defaults; anything else has no push and no URL scheme until its runner is
/// committed, Linux keeps secrets in memory when no Secret Service runs, and
/// without a `splash` module the first frame waits for the boot.
String platformFactsOf(String platform, {required bool splashModule}) {
  final args = [
    if (!splashModule) 'splash: SplashMode.native',
    if (!_phones.contains(platform)) ...['deepLinks: false', 'push: false'],
    if (platform == 'linux')
      'secureStorage: SecureStoragePolicy.memoryFallback',
  ];
  if (args.isEmpty) return 'PlatformFacts()';
  return 'PlatformFacts(\n${args.map((a) => '      $a,\n').join()}    )';
}

/// Every file of the new app, path relative to `apps/<id>/` -> content.
Map<String, String> renderNewApp(String root, NewAppRequest request) {
  final env = _rootEnvironment(root);
  final versions = _catalogVersions(root);
  final packages = [...kPlatformBefore, ...kPlatformAfter, ...request.modules];
  final values = {
    'id': request.id,
    'name': request.name,
    'pubspecName': '${request.id}_app',
    'sdk': env.sdk,
    'flutter': env.flutter,
    'v': versions,
    'deps': [
      for (final pkg in packages)
        {
          'pkg': pkg,
          'path': pkg.startsWith('platform_')
              ? 'platform/${pkg.substring('platform_'.length)}'
              : 'modules/$pkg',
        },
    ],
    'imports': [
      for (final pkg in [
        ...packages.where((p) => p != 'platform_core'),
        'platform_core',
        'injectable',
      ]..sort())
        pkg == 'platform_core'
            ? "import 'package:platform_core/platform_core.dart';"
            : pkg == 'injectable'
            ? "import 'package:injectable/injectable.dart';"
            : "import 'package:$pkg/di/module.module.dart';",
    ],
    'after': [
      for (final pkg in [...kPlatformAfter, ...request.modules])
        moduleClassOf(pkg),
    ],
    'platforms': [
      for (final platform in request.platforms)
        {
          'name': platform,
          'facts': platformFactsOf(
            platform,
            splashModule: request.modules.contains('splash'),
          ),
        },
    ],
    'generated': [
      for (final p in request.platforms)
        if (p != 'android' && p != 'ios') p,
    ],
  };
  final dir = Directory(p.join(root, kAppTemplateDir));
  final out = <String, String>{};
  for (final file in dir.listSync(recursive: true).whereType<File>()) {
    final rel = p.relative(file.path, from: dir.path).replaceAll(r'\', '/');
    if (!rel.endsWith('.mustache')) continue;
    final template = Template(
      file.readAsStringSync(),
      htmlEscapeValues: false,
      lenient: true,
    );
    out[rel.substring(0, rel.length - '.mustache'.length)] = _sortImports(
      template.renderString(values),
    );
  }
  return out;
}

/// [dart] with its leading block of `package:` imports sorted, as the
/// `directives_ordering` lint wants (the app's own package name moves).
String _sortImports(String dart) {
  final lines = dart.split('\n');
  final end = lines.indexWhere((l) => !l.startsWith("import 'package:"));
  if (end <= 1) return dart;
  return [...lines.sublist(0, end)..sort(), ...lines.sublist(end)].join('\n');
}

/// Problems that stop `new` before it writes anything.
List<String> checkNewApp(String root, NewAppRequest request) => [
  if (!RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(request.id))
    'The app id `${request.id}` must be lower_snake_case.',
  if (Directory(p.join(root, 'apps', request.id)).existsSync())
    'apps/${request.id} exists already.',
  for (final platform in request.platforms)
    if (!kPlatformNames.contains(platform))
      'Unknown platform `$platform` — one of ${kPlatformNames.join(', ')}.',
  if (request.platforms.isEmpty) '`--platforms` names no platform.',
  for (final module in request.modules)
    if (!File(p.join(root, 'modules', module, 'pubspec.yaml')).existsSync())
      'No module `$module` under modules/.',
];

/// Writes the app and adds `apps/<id>` to the root `workspace:` list.
void writeNewApp(String root, NewAppRequest request) {
  final appDir = p.join(root, 'apps', request.id);
  renderNewApp(root, request).forEach((rel, content) {
    final file = File(p.join(appDir, rel));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  });
  final pubspec = File(p.join(root, 'pubspec.yaml'));
  final lines = pubspec.readAsLinesSync();
  final at = lines.indexWhere(
    (l) =>
        l.startsWith('  - apps/') && l.substring(9).compareTo(request.id) > 0,
  );
  final entry = '  - apps/${request.id}';
  if (at >= 0) {
    lines.insert(at, entry);
  } else {
    lines.insert(lines.indexWhere((l) => l.startsWith('  - ')), entry);
  }
  pubspec.writeAsStringSync('${lines.join('\n')}\n');
}

/// What to run once the app is written.
List<String> nextSteps(NewAppRequest request) => [
  'Created apps/${request.id} (${request.name}) — '
      '${request.platforms.join(', ')}'
      '${request.modules.isEmpty ? '' : '; modules ${request.modules.join(', ')}'}.',
  'What it is lives in apps/${request.id}/lib/app/app_profile.dart; what it '
      'composes in lib/di/injection.dart.',
  '',
  'Next, from the repository root:',
  '  flutter pub get',
  '  dart run build_runner build --workspace',
  '  cd apps/${request.id} && flutter test test/di_smoke_test.dart',
  '  dart tools/composer/composer.dart runners --app ${request.id}',
  'Then the boot test on each platform (RULE-83), from apps/${request.id}:',
  for (final platform in request.platforms)
    if (platform != 'web')
      '  flutter test integration_test/boot_test.dart -d ${_bootDevice(platform)} '
          '--dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev',
  if (request.platforms.contains('web'))
    '  flutter drive --driver=test_driver/integration_test.dart '
        '--target=integration_test/boot_test.dart -d web-server --headless '
        '--dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev',
  if (request.modules.contains('cache'))
    'It composes `cache` (a Drift database): copy the path_provider double '
        'from apps/mobile/test/di_smoke_test.dart into its smoke test.',
];

/// Name -> quoted version, from the catalog; empty when there is none.
Map<String, String> _catalogVersions(String? root) {
  if (root == null) return const {};
  final file = File(p.join(root, 'pubspec_dependencies.yaml'));
  if (!file.existsSync()) return const {};
  try {
    final doc = loadYaml(file.readAsStringSync());
    if (doc is! YamlMap) return const {};
    final out = <String, String>{};
    for (final section in const ['dependencies', 'dev_dependencies']) {
      final map = doc[section];
      if (map is! YamlMap) continue;
      for (final entry in map.entries) {
        if (entry.key is String && entry.value is String) {
          out[entry.key as String] = '"${entry.value}"';
        }
      }
    }
    return out;
  } on YamlException {
    return const {};
  }
}

/// The root `pubspec.yaml`'s `environment:`, which every workspace member
/// copies.
({String sdk, String flutter}) _rootEnvironment(String? root) {
  const fallback = (sdk: '>=3.14.3 <4.0.0', flutter: '>=3.50.3');
  if (root == null) return fallback;
  try {
    final doc = loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync());
    final env = doc is YamlMap ? doc['environment'] : null;
    if (env is YamlMap && env['sdk'] is String && env['flutter'] is String) {
      return (sdk: env['sdk'] as String, flutter: env['flutter'] as String);
    }
  } on Object {
    // Falls back below.
  }
  return fallback;
}

String _bootDevice(String platform) => switch (platform) {
  'android' => '<emulator id>',
  'ios' => '<simulator id>',
  _ => platform,
};
