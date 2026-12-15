import 'dart:io';

import 'src/module_generator.dart';

/// Generates a module: one package at `modules/<name>/` with its public API
/// in `lib/<name>.dart` and its layers under `lib/src/{api,domain,data,
/// feature}`, added to the root workspace and composed into the apps.
///
///   dart tools/module_generator/generate.dart <name>
///       [--sm provider|bloc|none]   screen logic (default provider)
///       [--route stack|tab|none]    how the screen is reached (default stack)
///       [--no-ui]                   domain + data only, no feature layer
///       [--apps <id,id>]            the apps that compose it (default: all)
///       [--no-build]                skip pub get, gen-l10n and build_runner
Future<void> main(List<String> args) async {
  if (args.contains('--help') || args.contains('-h')) {
    stdout.writeln(kUsage);
    exit(0);
  }
  // Every path below is relative to the repository root.
  Directory.current = File(Platform.script.toFilePath()).parent.parent.parent;

  final ModuleRequest request;
  try {
    request = parseModuleArgs(args);
  } on FormatException catch (e) {
    stderr.writeln('[ERROR] ${e.message}\n\n$kUsage');
    exit(64);
  }

  final problems = checkModuleRequest(Directory.current.path, request);
  if (problems.isNotEmpty) {
    problems.forEach((p) => stderr.writeln('[ERROR] $p'));
    exit(1);
  }

  final written = writeModule(Directory.current.path, request);
  stdout.writeln('Created modules/${request.name} (${written.length} files).');
  final apps = wireModule(Directory.current.path, request);
  stdout.writeln(
    apps.isEmpty
        ? 'Composed into no app.'
        : 'Composed into ${apps.map((a) => 'apps/$a').join(', ')} '
              '(pubspec.yaml + lib/di/injection.dart).',
  );

  if (!request.build) {
    stdout.writeln(nextSteps(request).join('\n'));
    return;
  }
  final ok = await buildModule(request);
  if (!ok) {
    stderr.writeln(
      '[ERROR] A step failed; the module is written. Run the rest by hand:',
    );
    stderr.writeln(nextSteps(request).join('\n'));
    exit(1);
  }
  stdout.writeln('Done. Next: cd modules/${request.name} && flutter test');
}
