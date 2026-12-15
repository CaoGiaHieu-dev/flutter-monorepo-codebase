import 'package:auth/di/module.module.dart';
import 'package:cache/di/module.module.dart';
import 'package:dashboard/di/module.module.dart';
import 'package:home/di/module.module.dart';
import 'package:injectable/injectable.dart';
import 'package:onboarding/di/module.module.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_infra/di/module.module.dart';
import 'package:platform_notifications/di/module.module.dart';
import 'package:platform_shell/di/module.module.dart';
import 'package:platform_ui/di/module.module.dart';
import 'package:settings/di/module.module.dart';
import 'package:splash/di/module.module.dart';

import 'injection.config.dart';

// The packages this app composes, in the order their DI modules run. An
// eager `@Singleton` may only depend on a type an earlier module registers;
// test/di_smoke_test.dart boots this list and fails on a wrong order.
// Add a module: depend on it in pubspec.yaml, import its
// `di/module.module.dart` here and add it to `_modulesAfter`.

/// Registered before this app's own `lib/` code: mechanism only.
const _modulesBefore = [
  ExternalModule(PlatformCorePackageModule),
  ExternalModule(PlatformInfraPackageModule),
];

/// Registered after it, in this order.
const _modulesAfter = [
  ExternalModule(PlatformNotificationsPackageModule),
  ExternalModule(PlatformShellPackageModule),
  ExternalModule(PlatformUiPackageModule),
  ExternalModule(AuthPackageModule),
  ExternalModule(CachePackageModule),
  ExternalModule(HomePackageModule),
  ExternalModule(SettingsPackageModule),
  ExternalModule(OnboardingPackageModule),
  ExternalModule(SplashPackageModule),
  ExternalModule(DashboardPackageModule),
];

/// Builds the dependency graph for [environment] — by default the flavor
/// this build is. [locator] is `getIt` in a real boot; a test may pass a
/// `FactoryRecorder` (platform_shell) wrapped around it.
@InjectableInit(
  externalPackageModulesBefore: _modulesBefore,
  externalPackageModulesAfter: _modulesAfter,
)
Future<void> configureDependencies({
  String? environment,
  ServiceLocator? locator,
}) async {
  final target = locator ?? getIt;
  target.enableRegisteringMultipleInstancesOfOneType();
  registerProfileDefaults(locator: target);
  final env = environment ?? AppConfig.appFlavor.toValue();
  await target.init(environment: env);
}

/// Resets every registration (tests).
Future<void> resetDependencies() async {
  await getIt.reset();
}
