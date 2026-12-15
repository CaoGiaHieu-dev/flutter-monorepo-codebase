import 'dart:io';

import 'package:path/path.dart' as p;

import '../shared/workspace.dart';

/// Removes modules: the `modules/<id>/` package, its line in the root
/// `workspace:`, and its path dependency, DI import and `ExternalModule`
/// entry in every app (`pubspec.yaml`, `lib/di/injection.dart`).
///
/// A module another module still depends on cannot go alone — removing it
/// would break that module's build. Name them together, or rewire the
/// dependent first. Dry run by default; `--apply` writes.
const String kUsage = '''
Usage: dart tools/sample_cleanup/remove_sample.dart <module>... [--apply]
       dart tools/sample_cleanup/remove_sample.dart --list

  --list    every module, its description and the modules depending on it
  --apply   write; without it nothing changes (a dry run)''';

void main(List<String> args) {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    stdout.writeln(kUsage);
    return;
  }
  final unknown = [
    for (final a in args)
      if (a.startsWith('-') && a != '--apply' && a != '--list') a,
  ];
  if (unknown.isNotEmpty) {
    stderr.writeln('[ERROR] Unknown flag(s): ${unknown.join(', ')}\n\n$kUsage');
    exitCode = 64;
    return;
  }
  const root = '.';
  final modules = readModules(root);
  if (args.contains('--list')) {
    for (final m in modules.values) {
      final users = dependentsOf(m.id, modules);
      stdout.writeln('${m.id.padRight(12)} ${m.description}');
      if (users.isNotEmpty) {
        stdout.writeln('${' ' * 13}used by: ${users.join(', ')}');
      }
    }
    return;
  }

  final names = [
    for (final a in args)
      if (!a.startsWith('-')) a,
  ];
  final problems = checkRemoval(names, modules);
  if (problems.isNotEmpty) {
    problems.forEach((m) => stderr.writeln('[ERROR] $m'));
    exitCode = 1;
    return;
  }
  final apply = args.contains('--apply');
  final edits = planRemoval(root, names);
  stdout.writeln(apply ? 'Removing ${names.join(', ')}:' : 'Dry run:');
  for (final name in names) {
    stdout.writeln('  delete modules/$name/');
  }
  for (final edit in edits.entries) {
    stdout.writeln('  edit ${edit.key}');
  }
  if (!apply) {
    stdout.writeln('Nothing written. Run again with --apply.');
    return;
  }
  edits.forEach((path, content) => File(path).writeAsStringSync(content));
  for (final name in names) {
    Directory(p.join(root, 'modules', name)).deleteSync(recursive: true);
  }
  stdout.writeln('''
Done. Then, from the repository root:
  flutter pub get
  dart run build_runner build --workspace
  dart tools/arch_check/check.dart && flutter analyze
  cd apps/<id> && flutter test   # the DI smoke test of each app''');
}

/// One module on disk.
class ModuleInfo {
  const ModuleInfo(this.id, this.description, this.dependencies);

  final String id;
  final String description;

  /// The other modules its pubspec declares.
  final Set<String> dependencies;
}

/// Every `modules/<id>/` with a pubspec, by id.
Map<String, ModuleInfo> readModules(String root) {
  final dir = Directory(p.join(root, 'modules'));
  if (!dir.existsSync()) return const {};
  final ids = {
    for (final d in dir.listSync().whereType<Directory>())
      if (File(p.join(d.path, 'pubspec.yaml')).existsSync()) p.basename(d.path),
  };
  final out = <String, ModuleInfo>{};
  for (final id in ids.toList()..sort()) {
    final text = File(p.join(root, 'modules', id, 'pubspec.yaml'))
        .readAsStringSync();
    final description = RegExp(
      r'''^description:\s*["']?(.*?)["']?\s*$''',
      multiLine: true,
    ).firstMatch(text)?.group(1);
    out[id] = ModuleInfo(id, description ?? '', {
      for (final other in ids)
        if (other != id && RegExp('^  $other:', multiLine: true).hasMatch(text))
          other,
    });
  }
  return out;
}

/// The modules whose pubspec declares [id].
List<String> dependentsOf(String id, Map<String, ModuleInfo> modules) => [
  for (final m in modules.values)
    if (m.dependencies.contains(id)) m.id,
];

/// Why [names] cannot be removed together; empty when they can.
List<String> checkRemoval(List<String> names, Map<String, ModuleInfo> modules) {
  if (names.isEmpty) return ['Name at least one module (--list shows them).'];
  return [
    for (final name in names)
      if (!modules.containsKey(name))
        'No module `$name`. Known: ${modules.keys.join(', ')}.'
      else
        for (final user in dependentsOf(name, modules))
          if (!names.contains(user))
            '`$user` depends on `$name`: remove them together '
                '(`$name $user`), or drop the dependency from '
                'modules/$user first.',
  ];
}

/// File path -> new content, for every shared file the removal edits.
Map<String, String> planRemoval(String root, List<String> names) {
  final out = <String, String>{};
  void edit(String path, String Function(String) change) {
    final file = File(path);
    if (!file.existsSync()) return;
    final before = file.readAsStringSync();
    final after = change(before);
    if (after != before) out[path] = after;
  }

  String dropLines(String text, bool Function(String line) drop) =>
      text.split('\n').where((l) => !drop(l)).join('\n');

  edit(p.join(root, 'pubspec.yaml'), (text) {
    return dropLines(text, (l) => names.any((n) => l == '  - modules/$n'));
  });
  for (final app in findAppDirs(root)) {
    edit(p.join(app.path, 'pubspec.yaml'), (text) {
      final lines = text.split('\n');
      for (final n in names) {
        final i = lines.indexOf('  $n:');
        if (i >= 0 &&
            i + 1 < lines.length &&
            lines[i + 1].trim() == 'path: ../../modules/$n') {
          lines.removeRange(i, i + 2);
        }
      }
      return lines.join('\n');
    });
    edit(p.join(app.path, 'lib', 'di', 'injection.dart'), (text) {
      return dropLines(
        text,
        (l) => names.any(
          (n) =>
              l == "import 'package:$n/di/module.module.dart';" ||
              l.trim() == 'ExternalModule(${_pascal(n)}PackageModule),',
        ),
      );
    });
  }
  return out;
}

String _pascal(String snake) =>
    snake.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join();
