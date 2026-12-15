import '../service_locator.dart';
import 'app_platform.dart';
import 'app_profile.dart';

/// Where the platform switch [name] (`push`, `deepLinks`) is set, for the log
/// line that says a feature is off: `PlatformFacts.push of windows in
/// apps/admin/lib/app/app_profile.dart`.
///
/// A feature a platform does not enable never goes quiet — it says once which
/// setting turned it off. The platform and the app come from what
/// `registerAppProfile` registered; without them (a class built by hand in a
/// test) the text names the setting generically.
String platformSwitchKey(String name) {
  final platform = getItOrNull<AppPlatform>();
  final profile = getItOrNull<AppProfile>();
  final key = 'PlatformFacts.$name of ${platform?.name ?? '<platform>'}';
  final file = profile == null
      ? "the app's profile"
      : 'apps/${profile.id}/lib/app/app_profile.dart';
  return '$key in $file';
}
