import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/app/app_hooks.dart';
import 'package:mobile_app/app/app_profile.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_shell/platform_shell.dart';

/// Booting this app on a platform its profile does not declare would be a
/// permanently blank window with no error (on Linux, before this app declared
/// it, `Firebase.initializeApp` never returned). The boot stops before dependency injection instead and says
/// what to do — and `ALLOW_UNDECLARED_PLATFORM` is the one way past it.
void main() {
  tearDown(() async {
    debugAppPlatformOverride = null;
    await getIt.reset();
  });

  testWidgets('stops before DI on windows with the message naming the fix', (
    tester,
  ) async {
    debugAppPlatformOverride = AppPlatform.windows;
    var diCalls = 0;

    runShellApp(
      profile: appProfile,
      hooks: appHooks,
      configureDependencies: () async => diCalls++,
    );
    await tester.runAsync(() async {
      for (var i = 0; i < 200; i++) {
        if (find.byType(BootErrorApp).evaluate().isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pump();

    expect(find.byType(BootErrorApp), findsOneWidget);
    expect(diCalls, 0, reason: 'configureDependencies must not run');
    expect(
      find.textContaining(
        '`mobile` is running on windows, which its profile does not declare '
        '(declared: android, ios, web, linux)',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('apps/mobile/lib/app/app_profile.dart'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'dart tools/composer/composer.dart runners --app mobile',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('ALLOW_UNDECLARED_PLATFORM=true'),
      findsOneWidget,
    );
    expect(getIt.isRegistered<AppProfile>(), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('ALLOW_UNDECLARED_PLATFORM lets the profile register, with the '
      'template defaults for that platform', () {
    expect(
      () => registerAppProfile(appProfile, platform: AppPlatform.windows),
      throwsStateError,
    );

    registerAppProfile(
      appProfile,
      platform: AppPlatform.windows,
      allowUndeclaredPlatform: true,
    );

    final facts = getIt<PlatformFacts>();
    expect(facts.splash, SplashMode.dart);
    expect(facts.push, isTrue);
    expect(facts.deepLinks, isTrue);
  });
}
