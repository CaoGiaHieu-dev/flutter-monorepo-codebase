import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../shared/contract_scan.dart';
import '../unused_checker/monorepo_helper.dart';
import '../unused_checker/output_formatter.dart';
import 'dart_source.dart';
import 'native_imports.dart';
import 'platform_forks.dart';
import 'source_rules.dart';

/// Mechanical enforcement of the architecture rules in the rule registry,
/// `docs/en/reference/01_rules.md` (RULE-NN ids).
///
/// A rule nobody can break by accident is a rule; a rule you have to remember
/// is a suggestion. Every check here maps to a numbered rule and prints
/// `file:line` so a violation is one click away.
///
/// Exit code 0 = clean, 1 = at least one blocking violation.

/// The one file in an app that is allowed to name the modules it composes,
/// relative to the app. Compared as an exact path; injectable generates
/// `injection.config.dart` beside it, which [isGeneratedSource] skips.
const _compositionRoot = 'lib/di/injection.dart';

/// The layers of a module, by folder: `modules/<m>/lib/src/<layer>/`.
const _moduleLayers = {'api', 'domain', 'data', 'feature'};

/// The platform packages, by folder `platform/<group>`, and R11: which
/// groups each may depend on (`dependencies:`). `core` is the leaf; `shell`
/// composes everything and nothing may reach it.
const _allowedGroupEdges = <String, Set<String>>{
  'core': {},
  'infra': {'core'},
  'notifications': {'core', 'infra'},
  'ui': {'core', 'infra'},
  'shell': {'core', 'infra', 'notifications', 'ui'},
};

/// Where a workspace package sits, from its folder: `platform/<group>` ->
/// `platform`, `modules/<m>` -> `module`, `apps/<id>` -> `app`, else `other`.
/// Filled in by [main] before any rule runs, by package name.
final Map<String, ({String kind, String? group})> _where = {};

({String kind, String? group}) _placeOf(MonorepoPackage pkg, String root) {
  final segments = p.posix.split(
    p.posix.relative(pkg.rootPath.replaceAll(r'\', '/'), from: root),
  );
  if (segments.length == 2) {
    switch (segments.first) {
      case 'platform':
        return (kind: 'platform', group: segments[1]);
      case 'modules':
        return (kind: 'module', group: segments[1]);
      case 'apps':
        return (kind: 'app', group: segments[1]);
    }
  }
  return (kind: 'other', group: null);
}

bool _isModule(String? package) => _where[package]?.kind == 'module';

/// The layer of a file inside a module (`feature` for
/// `modules/auth/lib/src/feature/x.dart`), `public` for the module's own
/// `lib/<id>.dart` and `lib/di/`, or null outside `lib/`.
String? _moduleLayerOf(String file, String packageRoot) {
  final rel = p.posix.relative(file, from: packageRoot);
  final segments = p.posix.split(rel);
  if (segments.first != 'lib') return null;
  if (segments.length >= 4 &&
      segments[1] == 'src' &&
      _moduleLayers.contains(segments[2])) {
    return segments[2];
  }
  return 'public';
}

/// The domain files of a package: `lib/src/domain/**`, plus `lib/domain.dart`
/// (`platform_core`'s pure-Dart entry point).
bool _isDomainFile(String file, String packageRoot) {
  final rel = p.posix.relative(file, from: packageRoot);
  return rel.startsWith('lib/src/domain/') || rel == 'lib/domain.dart';
}

/// The repo-relative path a directive of [file] reaches inside its own
/// package (a relative import, or `package:<self>/…`), or null when it
/// reaches another package or a `dart:` library.
String? _ownTarget(DirectiveUri ref, String file, MonorepoPackage pkg) {
  final uri = ref.uri;
  if (uri.startsWith('dart:')) return null;
  if (uri.startsWith('package:')) {
    final prefix = 'package:${pkg.name}/';
    if (!uri.startsWith(prefix)) return null;
    return p.posix.join(pkg.rootPath, 'lib', uri.substring(prefix.length));
  }
  return p.posix.normalize(p.posix.join(p.posix.dirname(file), uri));
}

/// Transport and persistence libraries: a layer that must stay free of them
/// (the domain, the kernel) may not declare or import any.
const _transportPackages = <String>{
  'dio',
  'retrofit',
  'drift',
  'go_router',
  'http',
};

/// Anything that drags a Flutter binding in, by name. A package not listed
/// here is still caught when its own dependencies reach Flutter
/// ([_FlutterClosure]).
const _flutterBound = <String>{
  'flutter',
  'flutter_test',
  'flutter_driver',
  'integration_test',
  'flutter_localizations',
  'flutter_web_plugins',
  'material_ui',
  'cupertino_ui',
  'go_router',
  'provider',
  'flutter_bloc',
};

/// `dart:` libraries that exist only on the Flutter engine or in a browser, so
/// a pure-Dart package (the domain, the kernel) that imports one cannot run on
/// a Dart VM. `dart:io` is deliberately not here: the kernel and the data
/// layer use it, and whether a domain may is not decided.
const _engineOnlyDartLibraries = <String>{
  'ui',
  'html',
  'js',
  'js_interop',
  'js_interop_unsafe',
  'js_util',
  'web_ui',
  'web_gl',
  'web_audio',
  'web_sql',
  'indexed_db',
  'svg',
};

/// Why a pure-Dart package may not import `dart:<library>`, or null when it
/// may.
String? _dartLibraryProblem(String? library) =>
    library != null && _engineOnlyDartLibraries.contains(library)
    ? 'a Flutter-engine or browser-only Dart library'
    : null;

/// Why a pure-Dart package (the domain, the kernel) may not use [dep] — null
/// when it may. [flutter] is asked about packages that are not named in
/// [_flutterBound] or [_transportPackages]: a Flutter plugin, or a package
/// that depends on the Flutter SDK, is as unusable on a Dart VM as the SDK.
String? _pureDartProblem(String dep, _FlutterClosure flutter) {
  if (_transportPackages.contains(dep)) {
    return 'a transport or persistence package';
  }
  if (_flutterBound.contains(dep)) return 'Flutter or a Flutter-bound package';
  final culprit = flutter.culprit(dep);
  if (culprit != null) {
    return culprit == dep
        ? 'a Flutter plugin'
        : 'it depends on the Flutter-bound `$culprit`';
  }
  return null;
}

/// Which packages drag Flutter in, by what they declare rather than by name.
///
/// A package is Flutter-bound when it depends on the Flutter SDK
/// (`flutter: sdk: flutter`, `flutter_localizations`, …) or is a Flutter
/// plugin (a top-level `flutter: plugin:` section), or when any package it
/// depends on is. Workspace packages are read from their own pubspec; hosted
/// ones from `.dart_tool/package_config.json`, which `pub get` writes. Without
/// that file only the workspace and the named lists are known — the gate runs
/// after `pub get` in CI, where the file is always there.
class _FlutterClosure {
  _FlutterClosure(String root, this._workspace)
    : _hosted = _readPackageConfig(root);

  final Map<String, MonorepoPackage> _workspace;
  final Map<String, String> _hosted;
  final Map<String, String?> _memo = {};

  /// Package name -> the directory pub resolved it to.
  static Map<String, String> _readPackageConfig(String root) {
    final file = File(p.join(root, '.dart_tool', 'package_config.json'));
    if (!file.existsSync()) return const {};
    try {
      final json = jsonDecode(file.readAsStringSync());
      final out = <String, String>{};
      for (final entry in (json as Map)['packages'] as List) {
        final name = (entry as Map)['name'] as String;
        final dir = file.uri.resolve('${entry['rootUri']}/');
        out[name] = p.posix.normalize(dir.toFilePath().replaceAll(r'\', '/'));
      }
      return out;
    } on Object {
      return const {};
    }
  }

  YamlMap? _pubspecOf(String name) {
    final member = _workspace[name];
    if (member != null) return member.pubspec;
    final dir = _hosted[name];
    if (dir == null) return null;
    final file = File(p.join(dir, 'pubspec.yaml'));
    if (!file.existsSync()) return null;
    try {
      final yaml = loadYaml(file.readAsStringSync());
      return yaml is YamlMap ? yaml : null;
    } on YamlException {
      return null;
    }
  }

  /// The Flutter-bound package reached from [name] (itself included), or null.
  String? culprit(String name) {
    if (_memo.containsKey(name)) return _memo[name];
    _memo[name] = null; // a dependency cycle ends here
    return _memo[name] = _resolve(name);
  }

  String? _resolve(String name) {
    if (_flutterBound.contains(name)) return name;
    final yaml = _pubspecOf(name);
    if (yaml == null) return null;
    final flutterSection = yaml['flutter'];
    if (flutterSection is YamlMap && flutterSection.containsKey('plugin')) {
      return name;
    }
    final deps = yaml['dependencies'];
    if (deps is! YamlMap) return null;
    for (final entry in deps.entries) {
      final dep = entry.key;
      if (dep is! String) continue;
      final spec = entry.value;
      if (spec is YamlMap && spec['sdk'] == 'flutter') return dep;
      final found = culprit(dep);
      if (found != null) return found;
    }
    return null;
  }
}

/// Packages every Dart package may import without declaring: they ship with
/// the SDK rather than through `pubspec.yaml` resolution.
const _sdkPackages = <String>{
  'flutter',
  'flutter_test',
  'flutter_localizations',
  'flutter_web_plugins',
  'flutter_driver',
  'integration_test',
};

class Violation {
  Violation(this.rule, this.location, this.message);

  /// Rule id, e.g. `R1`.
  final String rule;

  /// `path:line`, or just `path` when the whole file is the subject.
  final String location;
  final String message;
}

/// Public `static const` declaration (i.e. not `_privateName`).
final _publicStaticConst = RegExp(
  r'''^\s*static\s+const\s+(?:[\w<>,\s\?]+\s+)?([A-Za-z]\w*)\s*=''',
  multiLine: true,
);

/// Every file is lexed once and kept: the rules each read the same directives.
final Map<String, DartSource> _scanCache = <String, DartSource>{};

DartSource _scanFile(String file) => _scanCache.putIfAbsent(
  file,
  () => DartSource.scan(File(file).readAsStringSync()),
);

/// Every `.dart` file under `<packageRoot>/<dir>` (`test`, say), POSIX paths.
/// Empty when the folder does not exist.
List<String> _dartFilesUnder(String packageRoot, String dir) {
  final folder = Directory(p.posix.join(packageRoot, dir));
  if (!folder.existsSync()) return const [];
  return [
    for (final e in folder.listSync(recursive: true, followLinks: false))
      if (e is File && p.extension(e.path) == '.dart')
        p.posix.normalize(e.path.replaceAll(r'\', '/')),
  ];
}

/// Every `.dart` file of an app, wherever it sits (`lib/`, `test/`,
/// `integration_test/`, `test_driver/`, `tool/`), POSIX paths. Never walks the
/// directories no author writes in ([_unwalkedDirs]).
List<String> _appDartFiles(String appRoot) {
  final out = <String>[];
  void walk(Directory dir) {
    for (final e in dir.listSync(followLinks: false)) {
      final name = p.basename(e.path);
      if (e is Directory) {
        if (!_unwalkedDirs.contains(name)) walk(e);
      } else if (e is File && name.endsWith('.dart')) {
        out.add(p.posix.normalize(e.path.replaceAll(r'\', '/')));
      }
    }
  }

  walk(Directory(appRoot));
  return out;
}

/// Every type declared in the hand-written Dart under [dir].
Set<String> _typesDeclaredUnder(String dir) {
  final folder = Directory(dir);
  if (!folder.existsSync()) return const {};
  return {
    for (final e in folder.listSync(recursive: true))
      if (e is File &&
          e.path.endsWith('.dart') &&
          !hasGeneratedName(p.basename(e.path)))
        for (final m in typeDeclaration.allMatches(
          DartSource.scan(e.readAsStringSync()).code,
        ))
          m.group(1)!,
  };
}

void main(List<String> args) {
  if (args.contains('--help') || args.contains('-h')) {
    _printHelp();
    exit(0);
  }
  // It takes no arguments. A flag it does not know (`--fix`, a typo of
  // `--help`) must not look like a clean run.
  if (args.isNotEmpty) {
    stderr.writeln('Unknown argument(s): ${args.join(' ')}');
    stderr.writeln('Usage: dart tools/arch_check/check.dart [--help]');
    exit(64);
  }

  OutputFormatter.printHeader(
    'Architecture Check',
    subtitle: 'Mechanical enforcement of docs/en/reference/01_rules.md',
  );

  final stopwatch = Stopwatch()..start();
  final root = p.posix.normalize(Directory.current.path.replaceAll(r'\', '/'));
  final packages = MonorepoHelper.getPackages(root);

  if (packages.isEmpty) {
    OutputFormatter.printError(
      'No workspace packages found. Run this from the repository root.',
    );
    exit(1);
  }

  for (final pkg in packages.values) {
    _where[pkg.name] = _placeOf(pkg, root);
  }

  final blocking = <Violation>[];
  final warnings = <Violation>[];

  // R8 needs a repo-wide view before the per-package pass: which contracts
  // are implemented *only* inside a module, and therefore vanish when that
  // module is removed. The contracts: every type `platform_core` declares
  // under `lib/src/contracts/`, and every type a module's `lib/src/api/`
  // declares — `AuthNavigator` is as removable as a platform contract only
  // the auth module implements.
  final contractTypes = <String>{
    for (final pkg in packages.values)
      if (pkg.name == 'platform_core')
        ..._typesDeclaredUnder(p.posix.join(pkg.rootPath, 'lib/src/contracts'))
      else if (_isModule(pkg.name))
        ..._typesDeclaredUnder(p.posix.join(pkg.rootPath, 'lib/src/api')),
  };
  final removableContracts = ownersImplementing([
    for (final pkg in packages.values)
      ScanUnit(_isModule(pkg.name) ? pkg.name : null, pkg.rootPath),
  ], contractTypes);

  final flutter = _FlutterClosure(root, packages);

  for (final pkg in packages.values) {
    final place = _where[pkg.name]!;
    final layer = place.kind;
    final module = layer == 'module' ? pkg.name : null;
    final allLib = dartFilesUnderLib(pkg.rootPath);
    final files = [
      for (final f in allLib)
        if (!isGeneratedSource(f, packageRoot: pkg.rootPath)) f,
    ];
    final testFiles = [
      for (final dir in const ['test', 'integration_test'])
        for (final f in _dartFilesUnder(pkg.rootPath, dir))
          if (!isGeneratedSource(f, packageRoot: pkg.rootPath)) f,
    ];
    final pubspecRel = p.posix.relative(
      p.posix.join(pkg.rootPath, 'pubspec.yaml'),
      from: root,
    );
    String at(String file, DirectiveUri ref) =>
        '${p.posix.relative(file, from: root)}:${ref.line}';

    // --- R1: platform never reaches a module ------------------------------
    // By import (lib/, test/), by `dependencies:` and by
    // `dev_dependencies:`: a dev dependency on a module makes the platform
    // package as unextractable, and the module as unremovable, as a real one.
    if (layer == 'platform') {
      for (final dep in [...pkg.dependencies, ...pkg.devDependencies]) {
        if (!_isModule(dep)) continue;
        blocking.add(
          Violation(
            'R1',
            pubspecRel,
            'platform package `${pkg.name}` depends on module `$dep`. '
                'Platform must not depend on a module (RULE-01).',
          ),
        );
      }
      for (final file in [...files, ...testFiles]) {
        for (final ref in _scanFile(file).importedUris) {
          if (!_isModule(ref.package)) continue;
          blocking.add(
            Violation(
              'R1',
              at(file, ref),
              'platform package `${pkg.name}` imports module '
                  '`${ref.package}`. Platform must not reach a module: '
                  'declare a contract in platform_core and let the module '
                  'register it.',
            ),
          );
        }
      }

      // --- R11: platform group direction, by pubspec ----------------------
      final allowed = _allowedGroupEdges[place.group];
      if (allowed == null) {
        blocking.add(
          Violation(
            'R11',
            pubspecRel,
            '`${pkg.name}` sits in platform/${place.group}, which is not a '
                'platform group: one of ${_allowedGroupEdges.keys.join(', ')}.',
          ),
        );
      } else {
        for (final dep in pkg.dependencies) {
          final target = _where[dep];
          if (target == null || target.kind != 'platform' || dep == pkg.name) {
            continue;
          }
          if (allowed.contains(target.group)) continue;
          blocking.add(
            Violation(
              'R11',
              pubspecRel,
              '`${pkg.name}` (platform/${place.group}) depends on `$dep` '
                  '(platform/${target.group}). ${place.group} may depend on '
                  '${allowed.isEmpty ? 'no other platform package' : allowed.join(', ')}.',
            ),
          );
        }
      }
    }

    // --- R2: the domain is pure Dart --------------------------------------
    // `lib/src/domain/**` (and `platform_core`'s `lib/domain.dart`) may reach
    // its own domain files, `dart:` libraries the VM has, `platform_core`'s
    // pure entry `package:platform_core/domain.dart`, and hosted packages
    // that are neither Flutter-bound nor transport or persistence.
    for (final file in files) {
      if (!_isDomainFile(file, pkg.rootPath)) continue;
      for (final ref in _scanFile(file).importedUris) {
        final String? problem;
        final own = _ownTarget(ref, file, pkg);
        if (ref.dartLibrary != null) {
          problem = _dartLibraryProblem(ref.dartLibrary);
        } else if (own != null) {
          problem = _isDomainFile(own, pkg.rootPath)
              ? null
              : 'a file of this package outside its domain';
        } else if (ref.uri == 'package:platform_core/domain.dart') {
          problem = null;
        } else if (_where.containsKey(ref.package)) {
          problem =
              'a workspace package other than '
              '`package:platform_core/domain.dart`';
        } else {
          problem = _pureDartProblem(ref.package!, flutter);
        }
        if (problem == null) continue;
        blocking.add(
          Violation(
            'R2',
            at(file, ref),
            'domain file imports `${ref.uri}` ($problem). The domain is pure '
                'Dart — it runs on a Dart VM, tests included (RULE-03).',
          ),
        );
      }
    }

    // --- R3: module layers and module boundaries --------------------------
    // Inside a module, `Feature -> Domain <- Data`: a feature never imports
    // the data layer, data never imports the feature, and `src/api/` (the
    // public contracts) imports none of the three. Across modules, only the
    // other module's public `package:<m>/<m>.dart`, and only from the feature.
    if (module != null) {
      for (final file in files) {
        final from = _moduleLayerOf(file, pkg.rootPath);
        for (final ref in _scanFile(file).importedUris) {
          final own = _ownTarget(ref, file, pkg);
          String? problem;
          if (own != null) {
            final to = _moduleLayerOf(own, pkg.rootPath);
            problem = switch ((from, to)) {
              ('feature', 'data') =>
                'the feature imports the data layer: depend on the domain '
                    '(use cases, repository interfaces) instead',
              ('data', 'feature') =>
                'the data layer imports the feature: data implements domain '
                    'contracts and never reaches the UI',
              ('api', 'domain' || 'data' || 'feature') =>
                'the public API imports `src/$to/`: an API holds contracts '
                    'other modules use, and leaks nothing of its module',
              _ => null,
            };
          } else if (_isModule(ref.package)) {
            final other = ref.package!;
            if (ref.uri != 'package:$other/$other.dart') {
              problem =
                  'module `$other` is reached past its public API: '
                  'import `package:$other/$other.dart` only';
            } else if (from != 'feature') {
              problem =
                  'only the feature layer may use another module\'s '
                  'API (`src/$from/` imports `$other`)';
            }
          }
          if (problem == null) continue;
          blocking.add(Violation('R3', at(file, ref), '$problem (RULE-04).'));
        }
      }
    }

    // --- R5: used but not declared ------------------------------------------
    for (final file in files) {
      for (final ref in _scanFile(file).importedUris) {
        final target = ref.package;
        if (target == null) continue;
        final selfOrSdk = target == pkg.name || _sdkPackages.contains(target);
        if (selfOrSdk || pkg.dependencies.contains(target)) continue;
        blocking.add(
          Violation(
            'R5',
            at(file, ref),
            '`${pkg.name}` imports `$target` but does not declare it in '
                '`dependencies:`. Pub Workspaces hide this locally; it '
                'breaks when the package is extracted.',
          ),
        );
      }
    }

    // --- R4: shared constants belong in utils/ ----------------------------
    for (final file in files) {
      // Design-token exception: platform_ui keeps its tokens in styles/,
      // which names the intent better than a generic utils/ bucket.
      final below = p.posix.relative(file, from: pkg.rootPath);
      if (below.contains('/utils/') || below.contains('/styles/')) continue;

      final content = File(file).readAsStringSync();
      final rel = p.posix.relative(file, from: root);
      for (final m in _publicStaticConst.allMatches(content)) {
        final line = '\n'.allMatches(content.substring(0, m.start)).length + 1;
        blocking.add(
          Violation(
            'R4',
            '$rel:$line',
            'public constant `${m.group(1)}` declared outside `utils/`. '
                'Move it so the package owns its constants in one place '
                '(private `_name` constants may stay where they are used).',
          ),
        );
      }
    }

    // --- R7: responsive sizing goes through BuildContext -------------------
    // `16.w` and `context.w(16)` return the same number, but only the second
    // registers an InheritedWidget dependency, so only the second rebuilds
    // when the metrics change (rotation, split-screen, desktop resize). The
    // bare form is therefore a silent staleness bug, not a style preference.
    // Every hand-written Dart file under lib/ is read — a file that never
    // imports core_responsive can still declare or reach a `num` extension of
    // the same name.
    for (final file in files) {
      final scanned = _scanFile(file);
      final rel = p.posix.relative(file, from: root);
      // A number, or a parenthesised sum, followed by a sizing extension.
      for (final f in bareSizingExtensionsIn(scanned)) {
        blocking.add(
          Violation(
            'R7',
            '$rel:${f.line}',
            'bare `.${f.text}` sizing extension — use '
                '`context.${f.text}(value)` so the widget rebuilds when '
                'screen metrics change. If no BuildContext is reachable, '
                'read the value from one before the first `await` and pass '
                'it in.',
          ),
        );
      }
      // The extension that would make the bare form compile.
      for (final f in sizingExtensionDeclarationsIn(scanned)) {
        blocking.add(
          Violation(
            'R7',
            '$rel:${f.line}',
            'an extension on `num` declares `${f.text}`: it makes a bare '
                '`16.${f.text}` type-check while reading a value that never '
                'notifies anyone. Scaling goes through '
                '`context.${f.text}(value)`; rename or delete it.',
          ),
        );
      }
    }

    // --- R8: removable contracts resolve optionally ------------------------
    // `getAll<T>()` throws when `T` is unregistered and `getIt<T>()` throws
    // when nothing implements it. For a contract whose only implementers
    // live in a module, that is a crash the moment the module is removed —
    // and modules are removable by design (RULE-05). The failure is
    // invisible to `flutter analyze` because the lookup type-checks fine; it
    // surfaces at runtime, on whichever screen happens to call it.
    for (final file in files) {
      final scanned = _scanFile(file);
      final rel = p.posix.relative(file, from: root);
      for (final lookup in throwingLookupsIn(scanned)) {
        final type = lookup.text;
        final owners = removableContracts[type];
        if (owners == null) continue;
        // The owning module may resolve its own contract eagerly: if one
        // of its packages is in the build, so is the registration.
        if (module != null && owners.contains(module)) continue;

        blocking.add(
          Violation(
            'R8',
            '$rel:${lookup.line}',
            '`$type` is implemented only in modules/${owners.join(', modules/')}, '
                'which is removable — a throwing lookup here crashes any '
                'build without it. Use `getItOrNull<$type>()` (or '
                '`getAllOrEmpty`) and handle the null case.',
          ),
        );
      }

      // The same crash, hidden in the generated wiring: a class outside every
      // module that DI builds with a module-owned contract as a required
      // parameter. Injectable resolves it with a throwing `get`, so the whole
      // graph fails to build once the module is gone. Nullable parameters and
      // `@factoryParam` ones are optional, and are not reported.
      if (module == null) {
        for (final param in injectedParametersIn(scanned)) {
          final owners = removableContracts[param.type];
          if (owners == null) continue;
          blocking.add(
            Violation(
              'R8',
              '$rel:${param.line}',
              'an injectable class takes `${param.type}` as a required '
                  'constructor parameter, but it is implemented only in '
                  'modules/${owners.join(', modules/')}, which is removable — '
                  'DI cannot build this class without it. Make the parameter '
                  'nullable (`${param.type}?`) and have the route pass '
                  '`getItOrNull<${param.type}>()` as a `@factoryParam`, or '
                  'resolve the contract at the call site with '
                  '`getItOrNull`.',
            ),
          );
        }
      }
    }

    // --- R10: the app shell composes modules, it does not import them ------
    // Removability is the property the whole composition design exists to
    // protect, and exactly one file is allowed to break it: the composition
    // root, which must name what it composes.
    //
    // Everywhere else in an app, a module import is fatal in a way no
    // `getItOrNull` guard can soften — an unresolved import fails at compile
    // time, before any lookup runs. `network_config_impl.dart` imported
    // `data_auth` and `domain_auth` for exactly this reason and made the auth
    // module unremovable while every document claimed otherwise.
    //
    // The whole app is held to the same line, not only lib/ and test/: a test,
    // an integration test, a driver or a tool that names a module is a build
    // that stops compiling when the module is removed, and a removed module is
    // exactly what the smoke test exists to prove boots. Only the composition
    // root `lib/di/injection.dart` may name a module.
    if (layer == 'app') {
      final compositionRoot = p.posix.join(pkg.rootPath, _compositionRoot);
      for (final file in _appDartFiles(pkg.rootPath)) {
        if (isGeneratedSource(file, packageRoot: pkg.rootPath)) continue;
        if (p.posix.normalize(file) == compositionRoot) continue;
        final rel = p.posix.relative(file, from: root);
        for (final ref in _scanFile(file).importedUris) {
          final target = ref.package;
          if (!_isModule(target)) continue;
          blocking.add(
            Violation(
              'R10',
              '$rel:${ref.line}',
              'the app imports `$target`. Only `$_compositionRoot` may name '
                  'a module; everywhere else declare a contract in '
                  '`platform_core` and resolve it with '
                  '`getItOrNull`. A type import cannot be guarded — it fails '
                  'the build the moment that module is removed.',
            ),
          );
        }
      }
    }

    // --- R6: a file named like generated output carries the header ---------
    // A hand-written `size_ext.g.dart` is not generated: it is read by every
    // other rule as the hand-written code it is (isGeneratedSource wants the
    // generator's header), and reported here.
    for (final file in allLib) {
      final name = p.posix.basename(file);
      final isConventional =
          name.endsWith('.g.dart') ||
          name.endsWith('.freezed.dart') ||
          name.endsWith('.config.dart') ||
          name.endsWith('.module.dart');
      if (!isConventional ||
          isGeneratedSource(file, packageRoot: pkg.rootPath)) {
        continue;
      }
      blocking.add(
        Violation(
          'R6',
          p.posix.relative(file, from: root),
          'named like generated output but carries no generator header, so it '
              'is hand-written (or hand-edited) code under a name that hides '
              'it. Regenerate it with `dart run build_runner build '
              '--workspace`, or give it an ordinary name.',
        ),
      );
    }
  }

  // --- R12-R15: repository-wide source hygiene ----------------------------
  // These look at files rather than at the package graph, so they run once
  // over the working tree instead of once per package.
  blocking.addAll(_hygieneViolations(root));

  // --- R21: ARB files agree (RULE-34, RULE-35) ----------------------------
  blocking.addAll(_arbViolations(root, packages));

  stopwatch.stop();
  _report(packages.length, blocking, warnings, stopwatch.elapsed);
  exit(blocking.isEmpty ? 0 : 1);
}

/// Directories never walked by the repository-wide rules: VCS and tool
/// state, build output, and the native dependency trees Flutter and
/// CocoaPods fetch. None of it is authored in this repository.
const _unwalkedDirs = <String>{
  '.git',
  '.dart_tool',
  '.fvm',
  '.idea',
  '.symlinks',
  '.pub-cache',
  'build',
  'coverage',
  'ephemeral',
  'node_modules',
  'Pods',
};

/// Every file in the working tree that git does not ignore, as repo-relative
/// POSIX paths — tracked files plus new files about to be added.
///
/// Walked from disk rather than read from `git ls-files`, so a module
/// checked out as a submodule is scanned too (`ls-files` stops at the
/// gitlink) and a fixture outside any git checkout still works. When git is
/// available, whatever it reports as ignored (`firebase_options_*.dart`,
/// local env files, …) is dropped afterwards.
List<String> _workingTreeFiles(String root) {
  final out = <String>[];
  void walk(Directory dir) {
    for (final e in dir.listSync(followLinks: false)) {
      final name = p.basename(e.path);
      if (e is Directory) {
        if (_unwalkedDirs.contains(name)) continue;
        walk(e);
      } else if (e is File) {
        out.add(
          p.posix.relative(e.path.replaceAll(r'\', '/'), from: root),
        );
      }
    }
  }

  walk(Directory(root));
  final ignored = _gitIgnored(root);
  if (ignored.isEmpty) return out..sort();
  bool isIgnored(String rel) {
    if (ignored.contains(rel)) return true;
    // `--directory` reports a wholly ignored folder once, as `dir/`.
    var dir = p.posix.dirname(rel);
    while (dir != '.' && dir != '/') {
      if (ignored.contains('$dir/')) return true;
      dir = p.posix.dirname(dir);
    }
    return false;
  }

  return out.where((f) => !isIgnored(f)).toList()..sort();
}

/// Paths git ignores under [root] (folders as `dir/`), or an empty set when
/// [root] is not the top of a git checkout or git is not installed.
Set<String> _gitIgnored(String root) {
  try {
    final top = Process.runSync('git', [
      'rev-parse',
      '--show-toplevel',
    ], workingDirectory: root);
    if (top.exitCode != 0) return const {};
    final topPath = p.posix.normalize(
      '${top.stdout}'.trim().replaceAll(r'\', '/'),
    );
    // A fixture in a temp dir nested inside some other checkout must not
    // inherit that checkout's ignore rules.
    if (topPath != root) return const {};
    final r = Process.runSync('git', [
      'ls-files',
      '-z',
      '--others',
      '--ignored',
      '--exclude-standard',
      '--directory',
    ], workingDirectory: root);
    if (r.exitCode != 0) return const {};
    return '${r.stdout}'.split('\x00').where((s) => s.isNotEmpty).toSet();
  } on ProcessException {
    return const {};
  }
}

/// An analyzer suppression the analyzer honours: `// ignore: rule`, the same
/// after any run of slashes (`/// ignore: rule` and `//// ignore: rule` both
/// silence the next line — probed with `dart analyze`), or
/// `// ignore_for_file: rule`. `/// ignore_for_file:` is **not** honoured, so it
/// is not matched. Case matters (`// IGNORE:` does nothing), and the marker must
/// open the comment: `// why // ignore: x` is prose. Matched against the text of
/// a real line comment only (see [DartSource]), so the same words inside a
/// string literal do not count either.
final _suppression = RegExp(r'^(?://+\s*(ignore)|//\s*(ignore_for_file))\s*:');

/// A class declaration whose name has the interface prefix `I[A-Z]`, with
/// its modifiers and any same-line annotations in front of it.
final _interfaceNamedClass = RegExp(
  r'^[ \t]*(?:@[\w.]+(?:\([^)\n]*\))?\s+)*'
  r'((?:(?:abstract|sealed|base|final|interface|mixin)\s+)*)'
  r'class\s+(I[A-Z]\w*)',
  multiLine: true,
);

/// R12-R15, over every non-ignored file in the working tree.
/// R21: the translations of a package agree.
///
/// A package with `assets/language/*.arb` has `en.arb` as its template; every
/// other `*.arb` beside it must carry exactly its key set, and every key is
/// `lowerCamelCase` (RULE-34, RULE-35). `flutter gen-l10n` never fails on a
/// key missing from `vi.arb` — it writes `untranslated-messages.txt` and the
/// screen silently shows English — so without this the registry's "every
/// string is translated" holds only until the next ARB edit.
///
/// Keys are the top-level entries that do not start with `@` (`@key`
/// metadata and `@@locale`). Placeholders are not compared.
List<Violation> _arbViolations(
  String root,
  Map<String, MonorepoPackage> packages,
) {
  final out = <Violation>[];
  final lowerCamel = RegExp(r'^[a-z][a-zA-Z0-9]*$');

  Set<String>? keysOf(File file, String rel) {
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) throw const FormatException('not a JSON object');
      return {
        for (final key in decoded.keys)
          if (!(key as String).startsWith('@')) key,
      };
    } on FormatException catch (e) {
      out.add(
        Violation('R21', rel, 'not a valid ARB file (${e.message}).'),
      );
      return null;
    }
  }

  for (final pkg in packages.values) {
    final dir = Directory(p.posix.join(pkg.rootPath, 'assets', 'language'));
    if (!dir.existsSync()) continue;
    final arbs = <String, File>{
      for (final f in dir.listSync(followLinks: false).whereType<File>())
        if (f.path.endsWith('.arb')) p.basename(f.path): f,
    };
    if (arbs.isEmpty) continue;
    String rel(String name) => p.posix.relative(
      p.posix.join(dir.path.replaceAll(r'\', '/'), name),
      from: root,
    );

    final template = arbs['en.arb'];
    if (template == null) {
      out.add(
        Violation(
          'R21',
          rel('en.arb'),
          '${pkg.name} has ${(arbs.keys.toList()..sort()).join(', ')} but no '
              'en.arb — the English file is the template every other locale '
              'is compared with.',
        ),
      );
      continue;
    }
    final names = arbs.keys.toList()..sort();
    final keysByFile = <String, Set<String>>{};
    for (final name in names) {
      final keys = keysOf(arbs[name]!, rel(name));
      if (keys != null) keysByFile[name] = keys;
    }

    for (final entry in keysByFile.entries) {
      for (final key in (entry.value.toList()..sort())) {
        if (lowerCamel.hasMatch(key)) continue;
        out.add(
          Violation(
            'R21',
            rel(entry.key),
            'key `$key` is not lowerCamelCase (RULE-35) — gen-l10n turns it '
                'into a getter of that name.',
          ),
        );
      }
    }

    final base = keysByFile['en.arb'];
    if (base == null) continue;
    for (final entry in keysByFile.entries) {
      if (entry.key == 'en.arb') continue;
      final missing = (base.difference(entry.value).toList()..sort());
      final extra = (entry.value.difference(base).toList()..sort());
      if (missing.isNotEmpty) {
        out.add(
          Violation(
            'R21',
            rel(entry.key),
            'missing ${missing.length} key(s) that en.arb has: '
                '${missing.join(', ')} (RULE-34) — the screen would show '
                'English.',
          ),
        );
      }
      if (extra.isNotEmpty) {
        out.add(
          Violation(
            'R21',
            rel(entry.key),
            '${extra.length} key(s) en.arb does not have: ${extra.join(', ')} '
                '— add them to en.arb (the template) or remove them here.',
          ),
        );
      }
    }
  }
  return out;
}

List<Violation> _hygieneViolations(String root) {
  final out = <Violation>[];
  final files = _workingTreeFiles(root);
  // Directory -> the package that owns it, so a folder is resolved once.
  final packageRoots = <String, String>{};

  // R17's own list: an exception with no reason is not an exception.
  for (final problem in allowListProblems(kPlatformForkAllowList)) {
    out.add(Violation('R17', 'tools/arch_check/platform_forks.dart', problem));
  }
  // An entry whose file is gone (renamed, deleted) is as dead as one whose file
  // stopped forking. Only in the tree that owns the list: a fixture or a
  // partial checkout has none of these files and is not asked for them.
  if (File(p.join(root, 'tools/arch_check/platform_forks.dart')).existsSync()) {
    for (final rel in kPlatformForkAllowList.keys) {
      if (File(p.join(root, rel)).existsSync()) continue;
      out.add(
        Violation(
          'R17',
          rel,
          'allow-listed for platform forks, but the file does not exist. '
              'Remove or rename the entry in `kPlatformForkAllowList` in '
              'tools/arch_check/platform_forks.dart.',
        ),
      );
    }
  }

  // Hand-written Dart, for R22 once every file has been read.
  final handWritten = <String>[];

  for (final rel in files) {
    final segments = p.posix.split(rel);

    // --- R12: no PowerShell ------------------------------------------------
    // Windows' default execution policy refuses to run an unsigned .ps1, so
    // a script that works for its author fails for the next contributor.
    if (rel.toLowerCase().endsWith('.ps1')) {
      out.add(
        Violation(
          'R12',
          rel,
          'PowerShell script. The default Windows execution policy blocks '
              'it — write a cross-platform Dart script under tools/ instead '
              '(.sh/.bat only when Dart cannot do the job).',
        ),
      );
      continue;
    }

    // --- R13: no package-local analyzer configuration ----------------------
    // The root analysis_options.yaml is the one lint set (changing it is held
    // by review). A package-local file replaces it for that package and can
    // switch any rule off with no `// ignore` for R13's comment scan to see.
    if (p.posix.basename(rel) == 'analysis_options.yaml' &&
        segments.length > 1) {
      out.add(
        Violation(
          'R13',
          rel,
          'package-local analysis_options.yaml. Only the repository root '
              'holds one: a nested file silently replaces the shared lint set '
              'for its package. Delete it and fix what it was hiding.',
        ),
      );
      continue;
    }

    if (!rel.endsWith('.dart')) continue;
    // Generated Dart is nobody's to write: not its comments, not its class
    // names, and a generator is entitled to its `ignore_for_file`. Judged by
    // the same test as every other rule (isGeneratedSource: name or folder
    // *and* the generator's header), against the package-relative path.
    final abs = p.posix.join(root, rel);
    if (isGeneratedSource(
      abs,
      packageRoot: packageRoots.putIfAbsent(
        p.posix.dirname(abs),
        () => packageRootOf(abs, root),
      ),
    )) {
      continue;
    }
    handWritten.add(rel);

    final inProductTree =
        segments.first == 'modules' ||
        segments.first == 'platform' ||
        (segments.first == 'apps' &&
            segments.length > 2 &&
            segments[2] == 'lib');

    final String source;
    try {
      source = File(p.join(root, rel)).readAsStringSync();
    } on FileSystemException {
      continue; // not UTF-8, or vanished mid-run: not ours to judge
    }
    final scanned = DartSource.scan(source);

    // --- R13: no analyzer suppressions -----------------------------------
    for (final comment in scanned.lineComments) {
      final m = _suppression.firstMatch(comment.text);
      if (m == null) continue;
      out.add(
        Violation(
          'R13',
          '$rel:${comment.line}',
          '`${comment.text.trim().split(':').first}:` suppresses the analyzer. '
              'Fix the cause — for a deprecation, migrate to the replacement '
              'API — instead of silencing it.',
        ),
      );
    }

    // --- R17: platform forks are an app decision --------------------------
    if (isForkScanned(rel)) {
      final sites = forkSitesIn(scanned);
      final reason = kPlatformForkAllowList[rel];
      if (reason == null) {
        for (final site in sites) {
          out.add(
            Violation(
              'R17',
              '$rel:${site.line}',
              '`${site.text}` forks on the platform outside the allow-list. '
                  'What an app does on a platform is declared in its '
                  'profile (`PlatformFacts` in lib/app/app_profile.dart) (RULE-82); the only '
                  'place that asks the Flutter runtime is '
                  '`resolveAppPlatform()`. If this is an OS API that does not '
                  'exist everywhere, add the file to `kPlatformForkAllowList` '
                  'in tools/arch_check/platform_forks.dart with the reason.',
            ),
          );
        }
      } else if (sites.isEmpty) {
        out.add(
          Violation(
            'R17',
            rel,
            'allow-listed for platform forks ($reason), but the file no '
                'longer forks. Remove the entry from `kPlatformForkAllowList` '
                'in tools/arch_check/platform_forks.dart.',
          ),
        );
      }
    }

    // --- R18: Bloc event handlers are async (RULE-52) ---------------------
    if (isForkScanned(rel)) {
      for (final f in blocHandlerProblemsIn(scanned)) {
        out.add(
          Violation(
            'R18',
            '$rel:${f.line}',
            'an `on<Event>` handler that is not async: ${f.text}. Declare '
                'it `Future<void> ... async` and take `(event, emit)` — a '
                'sync handler returns before its awaited work finishes, and '
                'the late `emit` throws "emit was called after an event '
                'handler completed normally".',
          ),
        );
      }
    }

    // --- R19: runtime diagnostics go through DynamicLogger (RULE-65) -------
    if (isProductLib(rel)) {
      for (final f in diagnosticCallsIn(scanned)) {
        out.add(
          Violation(
            'R19',
            '$rel:${f.line}',
            '`${f.text}(` writes to the console. Runtime diagnostics go '
                'through `DynamicLogger.log` so they can be filtered and '
                'stay out of release logs (tests and tools are not scanned: '
                'tools write with `stdout.writeln`).',
          ),
        );
      }
    }

    // --- R20: no raw layout numbers in widgets (RULE-30, RULE-33) ----------
    if (isProductLib(rel) && !isConstantsHome(rel)) {
      for (final f in rawLayoutNumbersIn(scanned)) {
        out.add(
          Violation(
            'R20',
            '$rel:${f.line}',
            'raw number in `${f.text}`. Take layout and paint values from '
                '`context.w/h/sp/r` or a design token (`AppSpacing`, '
                '`AppRadius`); constants live under styles/ or utils/.',
          ),
        );
      }
    }

    // --- R15: the I prefix is reserved for interfaces --------------------
    if (inProductTree) {
      for (final m in _interfaceNamedClass.allMatches(scanned.code)) {
        final modifiers = m.group(1)!.split(RegExp(r'\s+'));
        final isInterface =
            modifiers.contains('abstract') ||
            modifiers.contains('interface') ||
            modifiers.contains('sealed');
        if (isInterface) continue;
        final name = m.group(2)!;
        out.add(
          Violation(
            'R15',
            '$rel:${scanned.lineOf(m.end - name.length)}',
            'concrete class `$name` carries the interface prefix `I`. '
                'Declare it `abstract` / `interface` / `sealed`, or drop the '
                'prefix — an implementation is `${name.substring(1)}Impl`.',
          ),
        );
      }
    }
  }

  // --- R22: native-only libraries stay behind a configurable import -------
  // (RULE-82) after R17, whose allow-list says which configurable imports
  // may name a native-only target (a URI no web build loads).
  for (final problem in nativeImportProblems(root, handWritten)) {
    out.add(
      Violation(
        'R22',
        '${problem.rel}:${problem.line}',
        problem.message.substring('${problem.rel}:${problem.line}: '.length),
      ),
    );
  }

  // --- R14: data_sources/, never datasources/ -----------------------------
  // Walked as directories so an empty `datasources/` is caught as well.
  for (final top in const ['modules', 'platform', 'apps']) {
    final dir = Directory(p.join(root, top));
    if (!dir.existsSync()) continue;
    void walk(Directory d) {
      for (final e in d.listSync(followLinks: false)) {
        if (e is! Directory) continue;
        final name = p.basename(e.path);
        if (_unwalkedDirs.contains(name)) continue;
        if (name.toLowerCase() == 'datasources') {
          out.add(
            Violation(
              'R14',
              p.posix.relative(e.path.replaceAll(r'\', '/'), from: root),
              'directory `$name/` — the convention is `data_sources/` '
                  '(data_sources/remote, data_sources/local).',
            ),
          );
        }
        walk(e);
      }
    }

    walk(dir);
  }
  return out;
}

void _report(
  int packageCount,
  List<Violation> blocking,
  List<Violation> warnings,
  Duration elapsed,
) {
  const ruleTitles = <String, String>{
    'R1': 'Platform never reaches a module',
    'R2': 'Domain is pure Dart',
    'R3': 'Module layers and module boundaries',
    'R4': 'Package constants live in utils/',
    'R5': 'Every import is declared',
    'R6': 'Generated files are not hand-edited',
    'R7': 'Responsive sizing goes through BuildContext',
    'R8': 'Removable contracts resolve optionally',
    'R10': 'The app shell composes modules, it does not import them',
    'R11': 'Platform group direction',
    'R12': 'No PowerShell scripts',
    'R13': 'No analyzer suppressions or package-local lint config',
    'R14': 'Data source folders are data_sources/',
    'R15': 'The I prefix is reserved for interfaces',
    'R17': 'Platform forks are an app decision',
    'R18': 'Bloc event handlers are async',
    'R19': 'Runtime diagnostics go through DynamicLogger',
    'R20': 'No raw numeric literals for layout and paint',
    'R21': 'Translations agree: same keys in every ARB, lowerCamelCase',
    'R22': 'Native-only libraries stay behind a configurable import',
  };

  if (warnings.isNotEmpty) {
    OutputFormatter.printWarning('${warnings.length} warning(s):');
    for (final w in warnings) {
      stdout.writeln('    ${w.location}');
      stdout.writeln('      ${w.message}');
    }
    stdout.writeln('');
  }

  if (blocking.isEmpty) {
    OutputFormatter.printSuccess(
      'All architecture rules hold across $packageCount packages.',
    );
    OutputFormatter.printTiming('Architecture check', elapsed);
    return;
  }

  final byRule = <String, List<Violation>>{};
  for (final v in blocking) {
    byRule.putIfAbsent(v.rule, () => []).add(v);
  }

  OutputFormatter.printError(
    '${blocking.length} violation(s) across ${byRule.length} rule(s):',
  );
  stdout.writeln('');

  final ids = byRule.keys.toList()..sort();
  for (final id in ids) {
    OutputFormatter.printSection(
      '$id — ${ruleTitles[id] ?? ''}',
      icon: '🚫',
    );
    for (final v in byRule[id]!) {
      stdout.writeln('    ${v.location}');
      stdout.writeln('      ${v.message}');
    }
    stdout.writeln('');
  }

  OutputFormatter.printInfo(
    'Rules and rationale: docs/en/reference/01_rules.md (the RULE-NN registry)',
  );
  OutputFormatter.printTiming('Architecture check', elapsed);
}

void _printHelp() {
  stdout.writeln('''
Architecture Check — enforces the layering rules in docs/en/reference/01_rules.md.

USAGE
  dart tools/arch_check/check.dart [--help]

Run from the repository root. Exits 0 when clean, 1 on any blocking violation,
so it can gate CI.

HOW EDGES ARE READ
  Imports come from a lexer, not a line regex: every `import` / `export`
  directive in hand-written Dart, with every URI it names — the first one and
  each `if (...) 'uri'` configuration of a conditional import — however it is
  spelled (`import'x';`, two directives on a line, a wrapped `show` clause).
  A directive-looking line inside a block comment or a string is not one.
  A package is judged by its folder: platform/<group> (core, infra,
  notifications, ui, shell), modules/<m> (one package per module:
  lib/<m>.dart is its public API, lib/src/{api,domain,data,feature} the rest),
  apps/<id>.

RULES CHECKED
  R1  Platform never reaches a module
      No package under platform/ may import (lib/, test/) or declare
      (`dependencies:`, `dev_dependencies:`) a package under modules/.

  R2  Domain is pure Dart
      A domain file — lib/src/domain/** of any package, and platform_core's
      lib/domain.dart — may import its own package's domain files,
      `package:platform_core/domain.dart`, and hosted packages that are not
      Flutter-bound (the Flutter SDK, a plugin, or anything depending on one,
      found through `.dart_tool/package_config.json`) nor transport or
      persistence (dio, retrofit, drift, http, …). No other workspace package,
      no engine- or browser-only `dart:` library (dart:ui, dart:html, …).

  R3  Module layers and module boundaries
      Inside a module: src/feature/ never imports src/data/, src/data/ never
      imports src/feature/, and src/api/ imports none of src/{domain,data,
      feature}. Across modules: only `package:<m>/<m>.dart` (the other
      module's public API), and only from src/feature/.

  R4  Package constants live in utils/
      A *public* `static const` must sit in a `utils/` directory (in practice
      lib/src/utils/). Files under a `styles/` directory are exempt — that is
      where platform_ui keeps its design tokens. Private `_name` constants may
      stay beside the code that uses them. A package with no shared constants
      needs no utils/ directory — this rule never asks for an empty folder.

  R5  Every import is declared
      Every `package:X` imported under lib/ must appear in that package's
      `dependencies:`. Pub Workspaces share one package_config.json, so an
      undeclared import still compiles locally and only breaks on extraction.

  R6  Generated files are not hand-edited
      A file named *.g.dart / *.freezed.dart / *.config.dart / *.module.dart
      must carry its generator header (`GENERATED CODE - DO NOT MODIFY BY
      HAND` or the like, in the leading comment). One without it is
      hand-written code under a name that hides it: it is reported here AND
      read by every other rule as the hand-written file it is.

  R7  Responsive sizing goes through BuildContext
      `16.w` and `context.w(16)` compute the same number, but only the
      second registers an InheritedWidget dependency, so only the second
      rebuilds when metrics change (rotation, split-screen, resize).
      Checked in every hand-written Dart file under lib/ of every package
      (comments and string literals blanked), not only in files that import
      core_responsive: an extension declared elsewhere type-checks too.
      The receiver is a number literal (`16.w`, `1.5.sp`, `.5.h`), or a
      parenthesised arithmetic group (`(4 + 4).h`, `(gap * 2).w`), with the
      dot on the same line or the next (`16\n  .w`). A call's result is not a
      receiver: `Color.fromARGB(...).r`, `c.withValues(alpha: .5).r` and
      `Size(a, b).h` are members of the result, not sizing. Also reported: a
      workspace `extension ... on num|int|double` that declares a member named
      w, h, r, sp, spMin, dg or dm — what would make the bare form compile.
      Limitation: a *variable* receiver (`final p = 8; p.w`, `Pad.md.w`) is
      not followed, since without types `.r` there may be `Color.r`.

  R8  Removable contracts resolve optionally
      A platform contract (declared under platform_core's lib/src/contracts/)
      or a module API type (declared under a module's lib/src/api/)
      implemented only under modules/ (any layer — a data
      package's gateway as much as a feature's navigator) disappears when
      that module is removed. `getIt<T>()` and `getAll<T>()` throw in
      that case, so such a type must be resolved with `getItOrNull<T>()` /
      `getAllOrEmpty<T>()` and a fallback. Packages of the implementing
      module may still resolve its contracts eagerly.
      Read on comment- and string-stripped source, so every spelling counts:
      getIt<T>(), getIt.get<T>(), getIt.getAll<T>(), getIt.getAsync<T>(),
      GetIt.I<T>(), GetIt.instance<T>(), a type argument split over lines, and
      an untyped `final T x = getIt();` (the declared type is the lookup).
      Also through any alias of a GetIt declared or initialised in the same
      file: a `final GetIt _getIt;` field (`_getIt.get<T>()`, `_getIt<T>()`,
      `this._getIt...`), an injected `GetIt locator` parameter, a local
      `final sl = GetIt.instance;`. An alias that crosses files (a `locator`
      inherited from a base class elsewhere) cannot be placed.
      Who implements a contract is read from code too, never from prose: a
      comment saying "implements IThemeStorage" makes nothing an implementer,
      and `implements c.IFoo` (an import prefix) or `@LazySingleton(as: c.IFoo)`
      counts like the plain spelling.
      Also: an `@injectable` / `@lazySingleton` / `@singleton` class outside
      every module whose constructor takes such a contract as a required
      parameter (non-nullable, not `@factoryParam`) is reported — injectable
      resolves it with a throwing get, so the graph stops building once the
      module is gone. Both field-formal (`this._x`) and typed parameters are
      read; a parameter the scan cannot type is left alone.
      Invisible to `flutter analyze`: the lookup type-checks, then crashes at
      runtime on whichever screen calls it.

  R10 The app shell composes modules, it does not import them
      In an app (a package under apps/), only lib/di/injection.dart
      — the composition root, matched as that exact path — may import a
      package living under modules/.
      Anywhere else in the app — lib/, test/, integration_test/, test_driver/,
      tool/, every .dart file under the app root bar generated output — a
      module import is an unguardable compile-time dependency: the build
      breaks the moment that module is removed. A hosted package with a
      module-like name is not a module package.

  R11 Platform group direction
      Every package under platform/ is one of five groups and may declare
      (under `dependencies:`) platform packages of these groups only:
        core            nothing — the leaf
        infra           core
        notifications   core, infra
        ui              core, infra
        shell           core, infra, notifications, ui
      dev_dependencies are not checked: they never ship.

  R12 No PowerShell scripts
      No *.ps1 file anywhere in the working tree. Windows' default execution
      policy refuses unsigned scripts, so one that runs for its author fails
      for the next contributor. Write a cross-platform Dart script instead
      (.sh/.bat only when Dart cannot do the job).

  R13 No analyzer suppressions in hand-written Dart
      No `// ignore: <rule>`, `/// ignore: <rule>` or `//// ignore: <rule>`
      (the analyzer honours `ignore:` after any run of slashes — probed with
      `dart analyze`), no `//ignore:x`, trailing `// ignore:` or
      `// ignore_for_file: <rule>` comment in any .dart file of the repository
      (tools/, test/ and apps/ included). Fix the cause; for a deprecation,
      migrate to the replacement API. Only real line comments that OPEN with
      the marker count: the analyzer does not honour `/// ignore_for_file:`,
      `/* ignore: x */`, `// IGNORE: x` or `// why // ignore: x`, and neither
      does this rule; the same words inside a string literal are text.
      And no analysis_options.yaml except the repository root's: a
      package-local file replaces the shared lint set for its package and can
      switch rules off where no comment scan can see it. (Editing the root
      file stays a review matter.)

  R14 Data source folders are data_sources/
      No directory named `datasources` (any letter case) under modules/,
      platform/ or apps/. The convention is data_sources/remote and data_sources/local.
      Checked on directories, so an empty one is reported too.

  R15 The I prefix is reserved for interfaces
      In hand-written Dart under modules/, platform/ and apps/*/lib, a class
      whose name matches I[A-Z]... must be declared `abstract`, `interface`
      or `sealed` (e.g. `abstract class IAuthRepository`, `abstract interface
      class IFoo`). A concrete class — plain, `base`, `final`, or a `mixin
      class` without `abstract` — is reported; name it `<Name>Impl`. A plain
      `mixin IFoo` is not a class declaration and is not checked.
      Limitations: a lexical scan, not a parser. Declarations are matched at
      the start of a line (after any same-line annotations), with comments
      and string literals blanked out first, so generator templates and
      examples in docs comments do not count. A two-letter acronym at the
      start of a concrete class (`IOClient`) is reported as well — rename it
      or make it abstract; longer acronyms are written as words in Dart
      (`IosConfig`), which does not match.

  R17 Platform forks are an app decision
      `Platform.isX`, `Platform.operatingSystem`, `kIsWeb`,
      `defaultTargetPlatform`, `TargetPlatform.` and `if (dart.library.…)`
      configurations (a configurable import or export) in hand-written Dart under
      platform/*/lib, modules/*/lib and apps/*/lib (comments and strings
      blanked) may appear only in the files of `kPlatformForkAllowList`
      (tools/arch_check/platform_forks.dart), each with a reason: the one
      policy fork `resolveAppPlatform()`, and OS-API availability sites. An
      entry with no reason, or for a file that no longer forks or exists, is
      itself a violation (RULE-82).

  R18 Bloc event handlers are async  (RULE-52)
      In hand-written Dart under platform/*/lib, modules/*/lib and apps/*/lib
      every `on<Event>(handler)` registration must hand over an async handler:
      an inline closure has to be `(event, emit) async ...`, and a tear-off
      (`on<E>(_onE)`) has to resolve — in the same file — to a method declared
      `Future<void> _onE(...) async`. A sync handler returns before its
      awaited work finishes and the late `emit` throws "emit was called after
      an event handler completed normally". A handler declared elsewhere (a
      part file, a mixin) cannot be placed and is not judged. `.on<T>(` on
      another object, and comments and strings, never match.

  R19 Runtime diagnostics go through DynamicLogger  (RULE-65)
      No `print(`, `debugPrint(` or `debugPrintStack(` call in lib/ of any
      platform/ or modules/ package or of an app (apps/<id>/lib; comments and
      strings blanked, so a doc example does not count; a method merely
      *named* print is not a call). Use `DynamicLogger.log`. Tests are not
      scanned, and tools/ have their own rule: they write with
      stdout.writeln / stderr.writeln.

  R20 No raw numeric literals for layout and paint  (RULE-30, RULE-33)
      In lib/ of every platform/ and modules/ package and of every app
      (apps/<id>/lib), outside any styles/ or utils/ folder and generated
      files, a number literal may not be the value of: SizedBox(width:|height:),
      SizedBox.square(dimension:), EdgeInsets.all/symmetric/only/fromLTRB (and
      the Directional forms), BorderRadius.circular(, Radius.circular(,
      Radius.elliptical(, Size(, Size.square(, Rect.fromLTWH(, fontSize:,
      blurRadius:, spreadRadius:, strokeWidth: or `.strokeWidth =`; nor the
      size/width/height/radius/thickness/offset arguments of the known
      widgets Container, AnimatedContainer, BoxConstraints (min/max
      width/height), Icon (size), IconButton (iconSize, splashRadius),
      Positioned / PositionedDirectional (top, left, right, bottom, start, end,
      width, height), BorderSide and Border.all (width), Divider and
      VerticalDivider (height, width, thickness, indent), CircleAvatar
      (radius), Image and SvgPicture (width, height), LinearProgressIndicator
      (minHeight). `Offset(x, y)` is flagged only for an argument above 1: a
      fraction (`Offset(0, 1)` for a slide, `Offset(.5, .5)`) is not a pixel
      distance. Take it from `context.w/h/sp/r` or a design token;
      `context.w(16)` is fine, `0` is fine, `16` is not. Constants belong in
      styles/ (tokens) or utils/. Blocking: the tree has none.
      A PARTIAL check, by design: a lexical scan of the constructors above, not
      a type check. A raw double reached through a variable
      (`final w = 100.0; Container(width: w)`) or a widget not listed (a data
      class with a `width` field is deliberately not one) is a review matter.

  R21 Translations agree  (RULE-34, RULE-35)
      In every package with assets/language/*.arb, en.arb is the template:
      every other .arb beside it carries exactly its key set (a key missing
      from vi.arb makes the screen show English, and gen-l10n only writes
      untranslated-messages.txt), an .arb without en.arb is reported, and every
      key is lowerCamelCase. Keys are the top-level entries not starting with
      `@` (metadata, `@@locale`). Placeholders are not compared. An ARB file
      that is not a JSON object is a violation.

  R22 Native-only libraries stay behind a configurable import  (RULE-82)
      In lib/ of a package under platform/ or modules/ that may link on the
      web (its pubspec has no `platforms:`, or `platforms:` lists web), no
      file imports or exports `dart:ffi`, `package:drift/native.dart`,
      `package:sqlite3/sqlite3.dart` or `package:path_provider/path_provider.dart`
      — every web build of an app that links the package fails while
      flutter analyze stays clean — unless the file is the native target of
      a configurable import in a file of the same package that is in
      `kPlatformForkAllowList`: a URI no web build loads, read from the
      conditions, not the position. `import 'native.dart' if
      (dart.library.js_interop) 'web.dart';` and `import 'web.dart' if
      (dart.library.io) 'native.dart';` both name native.dart. Every URI a
      web build may load is judged, a configuration's included (one under
      `dart.library.js_interop`, or under a test not known to fail on the
      web such as `dart.library.ui`). File-level only, no reachability;
      test/ is not read. A package that wraps a native-only SDK declares
      `platforms:` without web instead (composer V7 then refuses web for the
      apps that link it).

  R12, R13, R15, R17-R20 and R22 read every file in the working tree that git does not
  ignore (tracked files and new ones about to be added; modules checked out
  as submodules included). Outside a git checkout every file is read.

EXCLUDED FROM SCANNING
  Generated output, one definition for every rule: a file named *.g.dart,
  *.freezed.dart, *.config.dart, *.module.dart, *.gr.dart, *.mocks.dart or
  generated_plugin_registrant.dart, or sitting under a gen/ or generated/
  folder of its package, AND carrying the generator's header in its leading
  comment (`GENERATED CODE`, `generated by`, `dart format width`, ...). gen-l10n
  writes no header, so the output-dir named in a package's l10n.yaml counts
  too; firebase_options_*.dart (FlutterFire output, gitignored) is skipped by
  name. A hand-written lookalike is NOT skipped — it is scanned by every rule,
  and R6 reports it. Folders are read below the package, never the checkout's
  absolute path. Never walked: .git, .dart_tool, .fvm, .idea, .symlinks,
  .pub-cache, build, coverage, ephemeral, node_modules, Pods.
''');
}
