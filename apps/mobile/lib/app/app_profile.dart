import 'package:platform_core/platform_core.dart';

/// Everything this app tells the shell: what it is, where it runs, and how
/// the shell behaves for it. `main.dart` hands it to `runShellApp`.
const AppProfile appProfile = AppProfile(
  id: 'mobile',
  name: 'Codebase',
  flavors: {Flavor.dev, Flavor.staging, Flavor.prod},
  // A platform missing here stops the boot (P01). Each value sets only what
  // differs from the defaults (push and deep links on, Dart splash, phones
  // locked to portrait, secure storage required).
  platforms: {
    AppPlatform.android: PlatformFacts(),
    // iOS keeps its native launch screen for the whole boot.
    AppPlatform.ios: PlatformFacts(splash: SplashMode.native),
    // Generated runners (`composer runners`): no push setup, no URL scheme;
    // on the web the address bar is the deep link.
    AppPlatform.web: PlatformFacts(deepLinks: false, push: false),
    // A Linux session may run no Secret Service.
    AppPlatform.linux: PlatformFacts(
      deepLinks: false,
      push: false,
      secureStorage: SecureStoragePolicy.memoryFallback,
    ),
  },
  env: [
    // Required in prod: the boot stops (P03) if the env file leaves it empty.
    EnvRule(
      key: 'BASE_URL',
      value: String.fromEnvironment('BASE_URL'),
      requiredIn: {Flavor.prod},
    ),
    // Optional: the per-flavor title; `name` above when empty.
    EnvRule(key: 'APP_NAME', value: String.fromEnvironment('APP_NAME')),
  ],
  // One decision per flavor: pin (`SslPinning.pinned(leaf, backup)`, SPKI sha256
  // base64, a backup pin included) or say why not.
  sslPinning: SslPinningPolicy({
    Flavor.dev: SslPinning.disabled(
      'development flavor: local servers use self-signed certificates',
    ),
    Flavor.staging: SslPinning.disabled(
      'TEMPLATE PLACEHOLDER: no SPKI pins provisioned yet',
    ),
    Flavor.prod: SslPinning.disabled(
      'TEMPLATE PLACEHOLDER: no SPKI pins provisioned yet',
    ),
  }),
  // Tuning, every section optional — type `display:` / `router:` /
  // `locale:` / `theme:` / `network:` and the IDE lists the fields, e.g.
  // network: NetworkProfile(connectTimeout: Duration(seconds: 10)),
);
