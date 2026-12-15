import 'package:platform_core/platform_core.dart';
import 'package:test/test.dart';

import 'support/profile_fixtures.dart';

void main() {
  tearDown(() async => getIt.reset());

  group('platformSwitchKey', () {
    test('without a registered profile it names the key generically', () {
      expect(
        platformSwitchKey('push'),
        "PlatformFacts.push of <platform> in the app's profile",
      );
    });

    test('names the platform, the setting and the profile of the app', () {
      registerAppProfile(mobileProfile(), platform: AppPlatform.ios);

      expect(
        platformSwitchKey('deepLinks'),
        'PlatformFacts.deepLinks of ios in apps/mobile/lib/app/app_profile.dart',
      );
    });
  });
}
