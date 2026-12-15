import 'package:test/test.dart';

import '../composer/src/matrix.dart';
import 'support/tool_harness.dart';

/// `composer matrix pr|full`: the rows CI boots, read from each app's
/// `lib/app/app_profile.dart` and `.gitignore`.
void main() {
  TempWorkspace workspace() => TempWorkspace.create({
    'apps/phone/pubspec.yaml': 'name: phone_app\n',
    'apps/phone/.gitignore': '/web/\n',
    'apps/phone/lib/firebase/firebase_module.dart': '',
    'apps/phone/lib/app/app_profile.dart':
        'platforms: {\n'
        '  AppPlatform.android: PlatformFacts(),\n'
        '  AppPlatform.web: _generated,\n'
        '},\n',
    'apps/desk/pubspec.yaml': 'name: desk_app\n',
    'apps/desk/.gitignore': '/windows/\n/linux/\n',
    'apps/desk/lib/app/app_profile.dart':
        'platforms: {AppPlatform.windows: x, AppPlatform.linux: y}\n',
  });

  test('declaredPlatforms reads the AppPlatform keys', () {
    expect(
      declaredPlatforms('{AppPlatform.ios: a, AppPlatform.web : b}'),
      ['ios', 'web'],
    );
  });

  test('pr: one row per app declaring web or Linux', () {
    final ws = workspace();
    expect(ciMatrix(ws.root, full: false), [
      {'app': 'desk', 'web': false, 'linux': true},
      {'app': 'phone', 'web': true, 'linux': false},
    ]);
  });

  test('full: native flavors for a committed phone runner, firebase boot '
      'for an app with lib/firebase/', () {
    final ws = workspace();
    final rows = ciMatrix(ws.root, full: true);
    expect(rows, contains(containsPair('platform', 'android')));
    final android = rows.firstWhere((r) => r['platform'] == 'android');
    expect(android['flavor'], '--flavor dev');
    expect(android['boot'], 'firebase');
    final windows = rows.firstWhere((r) => r['platform'] == 'windows');
    expect(windows['flavor'], '--dart-define=APP_FLAVOR=dev');
    expect(windows['boot'], 'test');
    expect(rows.where((r) => r['platform'] == 'linux'), isEmpty);
  });
}
