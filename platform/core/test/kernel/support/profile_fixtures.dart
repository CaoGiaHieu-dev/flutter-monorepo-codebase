import 'package:platform_core/platform_core.dart';

const PlatformFacts androidFacts = PlatformFacts(
  splash: SplashMode.dart,
  orientation: OrientationPolicy.phonesPortrait,
  deepLinks: true,
  push: true,
);

const PlatformFacts iosFacts = PlatformFacts(
  splash: SplashMode.native,
  orientation: OrientationPolicy.phonesPortrait,
  deepLinks: true,
  push: true,
);

const PlatformFacts linuxFacts = PlatformFacts(
  splash: SplashMode.native,
  orientation: OrientationPolicy.free,
  deepLinks: true,
  push: false,
);

const PlatformFacts webFacts = PlatformFacts(
  splash: SplashMode.native,
  orientation: OrientationPolicy.phonesPortrait,
  deepLinks: true,
  push: false,
);

/// A phone app, like `apps/mobile`: android + ios, three flavors, an explicit
/// pin decision on each flavor. Sections other than the facts are left at
/// their defaults unless given.
AppProfile mobileProfile({
  Map<AppPlatform, PlatformFacts> platforms = const {
    AppPlatform.android: androidFacts,
    AppPlatform.ios: iosFacts,
  },
  Set<Flavor> flavors = const {Flavor.dev, Flavor.staging, Flavor.prod},
  List<EnvRule> env = const <EnvRule>[],
  SslPinningPolicy sslPinning = const SslPinningPolicy({
    Flavor.dev: SslPinning.disabled('development flavor'),
    Flavor.staging: SslPinning.disabled('template placeholder'),
    Flavor.prod: SslPinning.disabled('template placeholder'),
  }),
  DisplayProfile display = const DisplayProfile(),
  RouterProfile router = const RouterProfile(),
  LocaleProfile locale = const LocaleProfile(),
  ThemeProfile theme = const ThemeProfile(),
  NetworkProfile network = const NetworkProfile(),
}) => AppProfile(
  id: 'mobile',
  name: 'Codebase',
  flavors: flavors,
  platforms: platforms,
  env: env,
  sslPinning: sslPinning,
  display: display,
  router: router,
  locale: locale,
  theme: theme,
  network: network,
);
