import 'package:platform_core/platform_core.dart';

/// Everything this app tells the shell: what it is, where it runs, and how
/// the shell behaves for it. `main.dart` hands it to `runShellApp`.
const AppProfile appProfile = AppProfile(
  id: 'admin',
  name: 'Codebase Admin',
  flavors: {Flavor.dev, Flavor.staging, Flavor.prod},
  // A platform missing here stops the boot (P01). All four use generated
  // runners (`composer runners`): no push, no URL scheme. No splash module is
  // composed, so the first frame is held until the boot ends (native splash).
  platforms: {
    AppPlatform.web: _generated,
    AppPlatform.windows: _generated,
    AppPlatform.macos: _generated,
    // A Linux session may run no Secret Service.
    AppPlatform.linux: PlatformFacts(
      splash: SplashMode.native,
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

const PlatformFacts _generated = PlatformFacts(
  splash: SplashMode.native,
  deepLinks: false,
  push: false,
);
