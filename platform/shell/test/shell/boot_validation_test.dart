import 'package:flutter_test/flutter_test.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_shell/platform_shell.dart';

import 'support/boot_harness.dart';
import 'support/profile_fakes.dart';

/// `runShellApp(profile:)`: the app's declaration is checked before any
/// dependency is built, held to the graph afterwards, and chooses the splash.
/// The profile is required — there is no boot without one.
void main() {
  final harness = BootHarness();
  setUp(harness.setUp);
  tearDown(harness.tearDown);

  group('a platform the profile does not declare', () {
    testWidgets('stops at the boot-error screen and never starts DI', (
      tester,
    ) async {
      var diCalls = 0;
      var hookCalls = 0;
      // The test binding reports Android; this app declares only iOS.
      final profile = testProfile(
        platforms: {AppPlatform.ios: platformFacts()},
      );

      runShellApp(
        profile: profile,
        hooks: ShellHooks(
          beforeDependencies: (_) async => hookCalls++,
          afterBoot: (_) async => hookCalls++,
        ),
        configureDependencies: () async => diCalls++,
      );
      await pumpUntil(
        tester,
        () => find.byType(BootErrorApp).evaluate().isNotEmpty,
      );

      expect(find.byType(BootErrorApp), findsOneWidget);
      expect(find.textContaining('[P01]'), findsOneWidget);
      expect(
        find.textContaining('`test_app` is running on android'),
        findsOneWidget,
      );
      expect(find.textContaining('declared: ios'), findsOneWidget);
      // The action names both steps that add a platform: the profile entry
      // and the generated runner.
      expect(
        find.textContaining(
          'Add `AppPlatform.android: PlatformFacts()`',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'dart tools/composer/composer.dart runners --app test_app',
        ),
        findsOneWidget,
      );
      expect(diCalls, 0, reason: 'configureDependencies must not run');
      expect(hookCalls, 0, reason: 'no hook runs before the boot is valid');
      expect(getIt.isRegistered<AppProfile>(), isFalse);
    });

    testWidgets('follows the platform the test names', (tester) async {
      debugAppPlatformOverride = AppPlatform.linux;
      var diCalls = 0;

      runShellApp(
        profile: testProfile(),
        configureDependencies: () async => diCalls++,
      );
      await pumpUntil(
        tester,
        () => find.byType(BootErrorApp).evaluate().isNotEmpty,
      );

      expect(find.textContaining('is running on linux'), findsOneWidget);
      expect(find.textContaining('declared: android, ios'), findsOneWidget);
      expect(diCalls, 0);
    });
  });

  group('a profile that matches the app', () {
    testWidgets('is registered before DI; hooks run before and after it', (
      tester,
    ) async {
      final log = <String>[];
      AppProfile? seenInDi;
      PlatformFacts? factsSeenInDi;
      ShellHooks? hooksSeenInDi;
      final profile = testProfile();
      final hooks = ShellHooks(
        beforeDependencies: (runtime) async {
          log.add('beforeDependencies:${runtime.platform.name}');
          expect(runtime.profile, same(profile));
          expect(runtime.isDebug, isTrue);
          expect(getIt.isRegistered<AppProfile>(), isTrue);
          expect(getIt.isRegistered<ShellHooks>(), isTrue);
        },
        afterBoot: (runtime) async => log.add('afterBoot'),
      );

      runShellApp(
        profile: profile,
        hooks: hooks,
        configureDependencies: () async {
          log.add('configureDependencies');
          seenInDi = getItOrNull<AppProfile>();
          factsSeenInDi = getItOrNull<PlatformFacts>();
          hooksSeenInDi = getItOrNull<ShellHooks>();
          getIt.enableRegisteringMultipleInstancesOfOneType();
          registerRequiredShell();
          getIt
            ..registerSingleton<IFeatureRouteModule>(aRoute())
            ..registerSingleton<IAppSplashScreen>(FakeSplash());
        },
      );
      await pumpUntil(tester, () => log.contains('afterBoot'));

      expect(log, [
        'beforeDependencies:android',
        'configureDependencies',
        'afterBoot',
      ]);
      expect(seenInDi, same(profile));
      expect(hooksSeenInDi, same(hooks));
      expect(
        factsSeenInDi,
        same(profile.platformFor(AppPlatform.android)),
      );
      expect(find.byType(BootErrorApp), findsNothing);

      await settleAndTearDown(tester);
    });

    for (final (mode, builds) in [
      (SplashMode.dart, true),
      (SplashMode.native, false),
    ]) {
      testWidgets('splash: ${mode.name} ${builds ? 'builds' : 'skips'} the '
          'Dart splash', (tester) async {
        var splashBuilt = false;
        var booted = false;

        runShellApp(
          profile: testProfile(
            platforms: {AppPlatform.android: platformFacts(splash: mode)},
          ),
          hooks: ShellHooks(afterBoot: (_) async => booted = true),
          configureDependencies: () async {
            getIt.enableRegisteringMultipleInstancesOfOneType();
            registerRequiredShell();
            getIt
              ..registerSingleton<IFeatureRouteModule>(aRoute())
              ..registerSingleton<IAppSplashScreen>(
                FakeSplash(() => splashBuilt = true),
              );
          },
        );
        await pumpUntil(tester, () => booted);

        expect(booted, isTrue);
        expect(splashBuilt, builds);

        await settleAndTearDown(tester);
      });
    }
  });

  group('validateBoot', () {
    AppRuntime runtime({
      required AppPlatform platform,
      required Flavor flavor,
      bool isDebug = true,
      AppProfile? profile,
    }) => AppRuntime(
      profile: profile ?? testProfile(),
      flavor: flavor,
      platform: platform,
      isDebug: isDebug,
    );

    test('a declared platform and flavor is clean', () {
      expect(
        validateBoot(runtime(platform: AppPlatform.ios, flavor: Flavor.prod)),
        isEmpty,
      );
    });

    test('an undeclared platform is P01', () {
      final problems = validateBoot(
        runtime(platform: AppPlatform.web, flavor: Flavor.dev),
      );

      expect(problems.map((p) => p.code), ['P01']);
    });

    test('ALLOW_UNDECLARED_PLATFORM turns P01 into a warning only', () {
      final problems = validateBoot(
        runtime(platform: AppPlatform.web, flavor: Flavor.dev),
        allowUndeclaredPlatform: true,
      );

      expect(problems, isEmpty);
    });

    test('it does not excuse an undeclared flavor', () {
      final problems = validateBoot(
        runtime(
          platform: AppPlatform.web,
          flavor: Flavor.dev,
          profile: AppProfile(
            id: 'test_app',
            name: 'Test App',
            flavors: const {Flavor.prod},
            platforms: {AppPlatform.android: platformFacts()},
            sslPinning: const SslPinningPolicy.none(),
          ),
        ),
        allowUndeclaredPlatform: true,
      );

      expect(problems.map((p) => p.code), ['P02']);
    });

    group('required environment keys', () {
      final profile = AppProfile(
        id: 'test_app',
        name: 'Test App',
        flavors: const {Flavor.dev, Flavor.prod},
        platforms: {AppPlatform.android: platformFacts()},
        env: const [
          EnvRule(key: 'BASE_URL', value: '', requiredIn: {Flavor.prod}),
        ],
        sslPinning: const SslPinningPolicy({
          Flavor.dev: SslPinning.disabled('test'),
          Flavor.prod: SslPinning.disabled('test'),
        }),
      );

      test('stop a non-debug build', () {
        final problems = validateBoot(
          runtime(
            platform: AppPlatform.android,
            flavor: Flavor.prod,
            isDebug: false,
            profile: profile,
          ),
        );

        expect(problems.map((p) => p.code), ['P03']);
      });

      test('never stop a debug build', () {
        expect(
          validateBoot(
            runtime(
              platform: AppPlatform.android,
              flavor: Flavor.prod,
              profile: profile,
            ),
          ),
          isEmpty,
        );
      });
    });
  });

  group('showsBootDiagnostics', () {
    test('every debug or profile build, and every non-prod flavor', () {
      for (final flavor in Flavor.values) {
        expect(showsBootDiagnostics(flavor, isRelease: false), isTrue);
      }
      expect(showsBootDiagnostics(Flavor.dev, isRelease: true), isTrue);
      expect(showsBootDiagnostics(Flavor.staging, isRelease: true), isTrue);
    });

    test('a production release keeps its users out of the details', () {
      expect(showsBootDiagnostics(Flavor.prod, isRelease: true), isFalse);
    });
  });
}
