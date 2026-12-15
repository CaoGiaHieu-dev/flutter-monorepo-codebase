import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../unused_checker/output_formatter.dart';
import 'src/matrix.dart';
import 'src/new_app.dart';
import 'src/runners.dart';

/// Creates apps and their generated runners. What an app *is* lives in its
/// own `lib/app/app_profile.dart` and what it composes in
/// `lib/di/injection.dart` — both plain Dart, edited by hand.
///
/// `new` writes a whole app from `app_template/` and adds it to the root
/// workspace; it generates no runner.
///
/// `runners` generates the runner of every platform an app's `.gitignore`
/// lists (`/web/`, `/linux/`, …) with `flutter create` in a temporary
/// directory (`src/runners.dart`), copies only the platform folder into the
/// app, runs `flutter pub get` there when needed, and applies a fixed patch
/// set that rewrites no file whose bytes would not change.
///
/// `matrix pr|full` prints the rows CI boots (`src/matrix.dart`).
Future<void> main(List<String> args) async {
  if (args.isEmpty || args.contains('--help') || args.contains('-h')) {
    _printHelp(args.isEmpty ? stderr : stdout);
    exit(args.isEmpty ? 64 : 0);
  }
  final root = p.posix.normalize(Directory.current.path.replaceAll(r'\', '/'));

  switch (args.first) {
    case 'new':
      final NewAppRequest request;
      try {
        request = parseNewArgs(args.sublist(1));
      } on FormatException catch (e) {
        OutputFormatter.printError(e.message);
        exit(64);
      }
      final problems = checkNewApp(root, request);
      if (problems.isNotEmpty) {
        problems.forEach(OutputFormatter.printError);
        exit(1);
      }
      writeNewApp(root, request);
      nextSteps(request).forEach(stdout.writeln);
    case 'runners':
      final RunnersRequest request;
      try {
        request = parseRunnersArgs(args.sublist(1));
      } on FormatException catch (e) {
        OutputFormatter.printError(e.message);
        exit(64);
      }
      OutputFormatter.printHeader(
        'Composer — runners',
        subtitle:
            'flutter create + patch set; git ignores the result (RULE-83)',
      );
      final code = await generateRunners(
        root: root,
        apps: readRunnerApps(root),
        request: request,
        run: runProcess,
        fetch: fetchUrl,
        out: stdout.writeln,
        warn: OutputFormatter.printWarning,
        err: OutputFormatter.printError,
      );
      if (code == 0) {
        OutputFormatter.printSuccess('Every generated runner is in place.');
      }
      exit(code);
    case 'matrix':
      final kind = args.length == 2 ? args[1] : null;
      if (kind != 'pr' && kind != 'full') {
        OutputFormatter.printError('`matrix` needs `pr` or `full`.');
        exit(64);
      }
      stdout.writeln(jsonEncode(ciMatrix(root, full: kind == 'full')));
    default:
      OutputFormatter.printError('Unknown command `${args.first}`.');
      _printHelp(stderr);
      exit(64);
  }
}

void _printHelp(IOSink sink) => sink.writeln('''
Usage: dart tools/composer/composer.dart <command> [arguments]

  new <id> --platforms <a,b> [--modules <x,y>] [--name "<Display Name>"]
            Create apps/<id> (profile, hooks, DI list, smoke and boot tests)
            and add it to the root workspace. Generates no runner.
  runners [--app <id>] [--platform <a,b>] [--org <domain>] [--force] [--offline]
            Generate the runner of every platform the app's .gitignore lists
            (`/web/`, `/linux/`, …): flutter create + a fixed patch set.
            --force regenerates existing runners (after a Flutter upgrade).
  matrix pr|full
            The rows CI boots, as one line of JSON: `pr` one row per app
            declaring web or Linux, `full` one per (app, android / ios /
            windows / macos).

Platforms: ${kPlatformNames.join(', ')}.''');
