import 'dart:io';

import 'package:path/path.dart' as p;

import 'runners.dart';

/// The image each platform of the full matrix boots on.
const Map<String, String> kCiRunnerImages = {
  'android': 'ubuntu-latest',
  'ios': 'macos-latest',
  'windows': 'windows-latest',
  'macos': 'macos-latest',
};

/// The platforms [profileSource] (an `app_profile.dart`) declares: every
/// `AppPlatform.<name>:` key, in the order written.
List<String> declaredPlatforms(String profileSource) => [
  for (final m in RegExp(r'AppPlatform\.(\w+)\s*:').allMatches(profileSource))
    if (kPlatformNames.contains(m.group(1))) m.group(1)!,
];

/// `matrix pr|full`: the rows CI fans out over.
///
/// - `pr`: one row per app that declares web or Linux:
///   `{"app": <id>, "web": bool, "linux": bool}`;
/// - `full`: one row per (app, declared android / ios / windows / macos):
///   the image (`os`), how the flavor is named (`--flavor dev` for a
///   committed Android or iOS runner, which has native flavors, else
///   `--dart-define=APP_FLAVOR=dev`) and `boot` — `firebase` for a phone
///   platform of an app with `lib/firebase/` (the leg boots only when real
///   Firebase files can be restored), else `test`.
List<Map<String, Object>> ciMatrix(String root, {required bool full}) {
  final rows = <Map<String, Object>>[];
  for (final app in readRunnerApps(root)) {
    final profile = File(p.join(app.dir, 'lib', 'app', 'app_profile.dart'));
    if (!profile.existsSync()) continue;
    final declared = declaredPlatforms(profile.readAsStringSync());
    if (!full) {
      if (!declared.contains('web') && !declared.contains('linux')) continue;
      rows.add({
        'app': app.id,
        'web': declared.contains('web'),
        'linux': declared.contains('linux'),
      });
      continue;
    }
    final firebase = Directory(p.join(app.dir, 'lib', 'firebase')).existsSync();
    for (final platform in kPlatformNames) {
      final os = kCiRunnerImages[platform];
      if (os == null || !declared.contains(platform)) continue;
      final phone = platform == 'android' || platform == 'ios';
      rows.add({
        'app': app.id,
        'platform': platform,
        'os': os,
        'flavor': phone && !app.generated.contains(platform)
            ? '--flavor dev'
            : '--dart-define=APP_FLAVOR=dev',
        'boot': phone && firebase ? 'firebase' : 'test',
      });
    }
  }
  return rows;
}
