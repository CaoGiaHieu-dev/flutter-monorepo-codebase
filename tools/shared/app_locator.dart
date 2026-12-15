import 'dart:io';

import 'package:path/path.dart' as p;

import 'workspace.dart';

/// One app in the workspace: `apps/<id>/`, holding `lib/app/app_profile.dart`.
class WorkspaceApp {
  WorkspaceApp(this.id, this.dir);

  /// The app's folder name under `apps/` — what `--app` matches against.
  final String id;

  /// The app's directory, relative to the repository root, `/`-separated.
  final String dir;
}

/// Every app under [root], sorted by id.
///
/// Uses the same marker as every tool (`findAppDirs`), so the tools agree on
/// what an app is.
List<WorkspaceApp> discoverApps([String root = '.']) {
  final out = <WorkspaceApp>[
    for (final dir in findAppDirs(root))
      WorkspaceApp(
        p.basename(dir.path),
        p.split(p.relative(dir.path, from: root)).join('/'),
      ),
  ];
  out.sort((a, b) => a.id.compareTo(b.id));
  return out;
}

/// Picks the app a tool should act on, or exits with a message saying why it
/// cannot.
///
/// `--app <id>` selects one explicitly. Without it the workspace must hold
/// exactly one app: acting on an arbitrary one of several — generating
/// Firebase options or launcher icons for the wrong bundle ID — is worse
/// than refusing.
WorkspaceApp selectApp(List<String> args, {String root = '.'}) {
  final apps = discoverApps(root);
  if (apps.isEmpty) {
    stderr.writeln(
      '[ERROR] No app found: nothing in this workspace contains an '
      'apps/<id>/lib/app/app_profile.dart. Run this from the repository root.',
    );
    exit(1);
  }

  final flag = args.indexOf('--app');
  if (flag != -1) {
    if (flag + 1 >= args.length) {
      stderr.writeln('[ERROR] --app needs an id.');
      exit(64);
    }
    final id = args[flag + 1];
    for (final app in apps) {
      if (app.id == id) return app;
    }
    stderr.writeln('[ERROR] No app with id "$id". Known apps:');
    for (final app in apps) {
      stderr.writeln('  - ${app.id}  (${app.dir})');
    }
    exit(64);
  }

  if (apps.length == 1) return apps.single;

  stderr.writeln(
    '[ERROR] ${apps.length} apps found; say which one with --app <id>:',
  );
  for (final app in apps) {
    stderr.writeln('  - ${app.id}  (${app.dir})');
  }
  exit(64);
}
