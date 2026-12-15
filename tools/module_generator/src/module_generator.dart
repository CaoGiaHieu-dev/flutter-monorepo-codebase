import 'dart:io';

import 'package:mustache_template/mustache.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../../shared/toolchain.dart';

const String kUsage = '''
Usage: dart tools/module_generator/generate.dart <name> [options]

  --sm provider|bloc|none   screen logic (default provider)
  --route stack|tab|none    a stack route, a navigation tab, or no route
                            (default stack)
  --no-ui                   domain + data only: no feature layer, no route
  --apps <id,id>            the apps that compose it (default: every app)
  --no-build                write and wire only; skip pub get, gen-l10n and
                            build_runner''';

const String kTemplateDir = 'tools/module_generator/templates';

enum StateManagement { provider, bloc, none }

enum RouteKind { stack, tab, none }

/// What `generate.dart` was asked for.
class ModuleRequest {
  const ModuleRequest({
    required this.name,
    this.sm = StateManagement.provider,
    this.route = RouteKind.stack,
    this.hasUi = true,
    this.apps,
    this.build = true,
  });

  final String name;
  final StateManagement sm;
  final RouteKind route;
  final bool hasUi;

  /// The apps to compose it into; null for every app.
  final List<String>? apps;

  /// Whether to run pub get, gen-l10n and build_runner after writing.
  final bool build;
}

ModuleRequest parseModuleArgs(List<String> args) {
  String? name;
  var sm = StateManagement.provider;
  var route = RouteKind.stack;
  var hasUi = true;
  var build = true;
  List<String>? apps;
  String value(int i) {
    if (i + 1 >= args.length || args[i + 1].startsWith('-')) {
      throw FormatException('`${args[i]}` needs a value.');
    }
    return args[i + 1];
  }

  T pick<T extends Enum>(List<T> values, String text, String flag) =>
      values.firstWhere(
        (v) => v.name == text,
        orElse: () => throw FormatException(
          '`$flag $text`: one of ${values.map((v) => v.name).join(', ')}.',
        ),
      );

  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--sm':
        sm = pick(StateManagement.values, value(i), '--sm');
        i++;
      case '--route':
        route = pick(RouteKind.values, value(i), '--route');
        i++;
      case '--apps':
        apps = [
          for (final a in value(i).split(','))
            if (a.trim().isNotEmpty) a.trim(),
        ];
        i++;
      case '--no-ui':
        hasUi = false;
      case '--no-build':
        build = false;
      default:
        if (args[i].startsWith('-')) {
          throw FormatException('Unknown argument `${args[i]}`.');
        }
        if (name != null) {
          throw FormatException(
            'One module name, please: got `$name` and '
            '`${args[i]}`.',
          );
        }
        name = args[i];
    }
  }
  if (name == null) throw const FormatException('A module name is needed.');
  return ModuleRequest(
    name: name,
    sm: hasUi ? sm : StateManagement.none,
    route: hasUi ? route : RouteKind.none,
    hasUi: hasUi,
    apps: apps,
    build: build,
  );
}

/// Problems that stop the generator before it writes anything.
List<String> checkModuleRequest(String root, ModuleRequest request) {
  final name = request.name;
  return [
    if (!RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$').hasMatch(name))
      'The module name `$name` must be lower_snake_case.',
    if (name == 'app' || name.startsWith('platform'))
      '`$name` would clash with a platform package or AppLocalizations.',
    if (Directory(p.join(root, 'modules', name)).existsSync())
      'modules/$name exists already.',
    if (_catalog(root).containsKey(name))
      '`$name` is a package of the version catalog: pick another name.',
    for (final app in request.apps ?? const <String>[])
      if (!File(p.join(root, 'apps', app, 'pubspec.yaml')).existsSync())
        'No app `$app` under apps/.',
  ];
}

String pascalOf(String snake) =>
    snake.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join();

/// Template (under [kTemplateDir]) -> output path in the module, for
/// [request].
Map<String, String> moduleFiles(ModuleRequest request) {
  final n = request.name;
  const f = 'lib/src/feature';
  return {
    'common/pubspec.yaml': 'pubspec.yaml',
    'common/di_module.dart': 'lib/di/module.dart',
    'domain/repository.dart':
        'lib/src/domain/repositories/i_${n}_repository.dart',
    'data/repository_impl.dart':
        'lib/src/data/repositories_impl/${n}_repository_impl.dart',
    if (request.hasUi) ...{
      'feature/localization/l10n.yaml': 'l10n.yaml',
      'feature/localization/en.arb': 'assets/language/en.arb',
      'feature/localization/vi.arb': 'assets/language/vi.arb',
      'feature/localization/localization.dart':
          '$f/localization/${n}_localization_impl.dart',
      'feature/localization/localization_extension.dart':
          '$f/extensions/l10n_${n}_extension.dart',
      'feature/${request.sm == StateManagement.none ? 'default' : request.sm.name}/page.dart':
          '$f/pages/${n}_page.dart',
      'feature/test/page_test.dart': 'test/feature/${n}_page_test.dart',
    },
    if (request.sm == StateManagement.provider) ...{
      'feature/provider/provider.dart': '$f/provider/${n}_provider.dart',
      'feature/test/provider_test.dart': 'test/feature/${n}_provider_test.dart',
    },
    if (request.sm == StateManagement.bloc) ...{
      'feature/bloc/bloc.dart': '$f/bloc/${n}_bloc.dart',
      'feature/bloc/event.dart': '$f/bloc/${n}_event.dart',
      'feature/bloc/state.dart': '$f/bloc/${n}_state.dart',
      'feature/test/bloc_test.dart': 'test/feature/${n}_bloc_test.dart',
    },
    if (request.route != RouteKind.none) ...{
      'feature/routing/path.dart': '$f/utils/${n}_path.dart',
      'feature/routing/route_module.dart': '$f/routing/${n}_route_module.dart',
      'api/navigator.dart': 'lib/src/api/navigators/${n}_navigator.dart',
      'feature/routing/navigator_impl.dart':
          '$f/routing/${n}_navigator_impl.dart',
      if (request.route == RouteKind.stack)
        'feature/routing/feature_route_module.dart':
            '$f/routing/${n}_feature_route_module.dart'
      else
        'feature/routing/nav_destination.dart':
            '$f/routing/${n}_nav_destination.dart',
    },
  };
}

/// Every file of the new module, path relative to `modules/<name>/` ->
/// content.
Map<String, String> renderModule(String root, ModuleRequest request) {
  final n = request.name;
  final env = _rootEnvironment(root);
  final values = <String, Object>{
    'moduleName': n,
    'snakeName': n,
    'snakeNameInput': n,
    'pascalName': pascalOf(n),
    'pascalNameInput': pascalOf(n),
    'camelNameInput': pascalOf(n)[0].toLowerCase() + pascalOf(n).substring(1),
    'screamingNameInput': n.toUpperCase(),
    'navOrder': nextNavOrder(root),
    'sdkConstraint': env.sdk,
    'flutterConstraint': env.flutter,
    'v': _catalog(root),
    'hasUi': request.hasUi,
    'hasRoute': request.route != RouteKind.none,
    'isProvider': request.sm == StateManagement.provider,
    'isBloc': request.sm == StateManagement.bloc,
    'isNone': request.sm == StateManagement.none,
  };
  final out = <String, String>{};
  moduleFiles(request).forEach((template, path) {
    final source = File(
      p.join(root, kTemplateDir, '$template.mustache'),
    ).readAsStringSync();
    final text = Template(
      source,
      htmlEscapeValues: false,
      lenient: true,
    ).renderString(values);
    out[path] = path.endsWith('.dart') ? sortLeadingImports(text) : text;
  });
  out['lib/$n.dart'] = [
    '/// The public API of the `$n` module: the only library another module',
    '/// may import. Everything under `src/` is private to this module.',
    'library;',
    if (request.route != RouteKind.none) ...[
      '',
      "export 'src/api/navigators/${n}_navigator.dart';",
    ],
    '',
  ].join('\n');
  return out;
}

/// [dart] with its leading `package:` imports de-duplicated and sorted, as
/// the `directives_ordering` lint wants: templates name the same barrel
/// from several conditional branches.
String sortLeadingImports(String dart) {
  final lines = dart.split('\n');
  var end = 0;
  while (end < lines.length && lines[end].startsWith("import 'package:")) {
    end++;
  }
  if (end <= 1) return dart;
  final sorted = lines.sublist(0, end).toSet().toList()..sort();
  return [...sorted, ...lines.sublist(end)].join('\n');
}

/// Writes the module and adds it to the root `workspace:` list. Returns the
/// paths written.
List<String> writeModule(String root, ModuleRequest request) {
  final dir = p.join(root, 'modules', request.name);
  final files = renderModule(root, request);
  files.forEach((rel, content) {
    final file = File(p.join(dir, rel));
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  });
  _insertSorted(
    File(p.join(root, 'pubspec.yaml')),
    '  - modules/${request.name}',
    (line) => line.startsWith('  - modules/'),
  );
  return files.keys.toList();
}

/// Composes the module into each requested app (default: every app):
/// a path dependency in its pubspec and the module's DI module at the end of
/// `_modulesAfter` in `lib/di/injection.dart`. Returns the app ids wired.
List<String> wireModule(String root, ModuleRequest request) {
  final n = request.name;
  final apps =
      request.apps ??
            [
              for (final d in Directory(p.join(root, 'apps')).listSync())
                if (File(p.join(d.path, 'lib/di/injection.dart')).existsSync())
                  p.basename(d.path),
            ]
        ..sort();
  for (final app in apps) {
    final pubspec = File(p.join(root, 'apps', app, 'pubspec.yaml'));
    final lines = pubspec.readAsLinesSync();
    var at = lines.lastIndexWhere((l) => l.contains('path: ../../modules/'));
    if (at < 0) {
      at = lines.lastIndexWhere((l) => l.contains('path: ../../platform/'));
    }
    lines.insertAll(at + 1, ['  $n:', '    path: ../../modules/$n']);
    pubspec.writeAsStringSync('${lines.join('\n')}\n');

    final injection = File(p.join(root, 'apps', app, 'lib/di/injection.dart'));
    var text = injection.readAsStringSync();
    text = sortLeadingImports(
      "import 'package:$n/di/module.module.dart';\n$text",
    );
    final after = text.indexOf('const _modulesAfter = [');
    final close = text.indexOf('\n];', after);
    text =
        '${text.substring(0, close)}\n'
        '  ExternalModule(${pascalOf(n)}PackageModule),'
        '${text.substring(close)}';
    injection.writeAsStringSync(text);
  }
  return apps;
}

/// pub get, gen-l10n in the module, build_runner — what makes the module
/// compile. False when a step fails.
Future<bool> buildModule(ModuleRequest request) async {
  Future<bool> run(String exe, List<String> args, {String? cwd}) async {
    stdout.writeln(
      '\$ $exe ${args.join(' ')}${cwd == null ? '' : '  (in $cwd)'}',
    );
    final process = await Process.start(
      exe,
      args,
      workingDirectory: cwd,
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    );
    return await process.exitCode == 0;
  }

  return await run(flutterExecutable, [...flutterArgs, 'pub', 'get']) &&
      (!request.hasUi ||
          await run(flutterExecutable, [
            ...flutterArgs,
            'gen-l10n',
          ], cwd: 'modules/${request.name}')) &&
      await run(dartExecutable, [
        ...dartArgs,
        'run',
        'build_runner',
        'build',
        '--workspace',
      ]);
}

List<String> nextSteps(ModuleRequest request) => [
  '  flutter pub get',
  if (request.hasUi) '  (cd modules/${request.name} && flutter gen-l10n)',
  '  dart run build_runner build --workspace',
  '  cd modules/${request.name} && flutter test',
];

/// The `order` for a new navigation tab: 10 above the highest any existing
/// `INavDestinationModule` returns (10 when there is none), so generated
/// tabs never tie.
int nextNavOrder(String root) {
  final orderPattern = RegExp(r'int\s+get\s+order\s*=>\s*(-?\d+)\s*;');
  int? highest;
  final modules = Directory(p.join(root, 'modules'));
  if (!modules.existsSync()) return 10;
  for (final file in modules.listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    final text = file.readAsStringSync();
    if (!text.contains('INavDestinationModule')) continue;
    for (final m in orderPattern.allMatches(text)) {
      final v = int.parse(m.group(1)!);
      if (highest == null || v > highest) highest = v;
    }
  }
  return highest == null ? 10 : highest + 10;
}

void _insertSorted(File file, String entry, bool Function(String) inGroup) {
  final lines = file.readAsLinesSync();
  final group = [
    for (var i = 0; i < lines.length; i++)
      if (inGroup(lines[i])) i,
  ];
  var at = group.isEmpty
      ? lines.indexWhere((l) => l.startsWith('workspace:')) + 1
      : group.last + 1;
  for (final i in group) {
    if (lines[i].compareTo(entry) > 0) {
      at = i;
      break;
    }
  }
  lines.insert(at, entry);
  file.writeAsStringSync('${lines.join('\n')}\n');
}

/// Name -> quoted version constraint, from `pubspec_dependencies.yaml`.
Map<String, String> _catalog(String root) {
  final file = File(p.join(root, 'pubspec_dependencies.yaml'));
  if (!file.existsSync()) return const {};
  final doc = loadYaml(file.readAsStringSync());
  if (doc is! YamlMap) return const {};
  return {
    for (final section in const ['dependencies', 'dev_dependencies'])
      if (doc[section] case final YamlMap map)
        for (final e in map.entries)
          if (e.key is String && e.value is String)
            e.key as String: '"${e.value}"',
  };
}

({String sdk, String flutter}) _rootEnvironment(String root) {
  final doc = loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync());
  final env = doc is YamlMap ? doc['environment'] : null;
  return (
    sdk: env is YamlMap ? '${env['sdk']}' : '>=3.14.3 <4.0.0',
    flutter: env is YamlMap ? '${env['flutter']}' : '>=3.50.3',
  );
}
