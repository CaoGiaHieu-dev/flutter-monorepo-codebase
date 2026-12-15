import '../flavor.dart';
import 'app_platform.dart';
import 'display_profile.dart';
import 'env_rule.dart';
import 'locale_profile.dart';
import 'network_profile.dart';
import 'platform_facts.dart';
import 'profile_problem.dart';
import 'router_profile.dart';
import 'ssl_pinning.dart';
import 'theme_profile.dart';

/// Everything an app tells the shell about itself: one `const` in the app's
/// `lib/app/app_profile.dart`, handed to `runShellApp`. Type `AppProfile(`
/// and the IDE lists every field; each section's own fields document their
/// defaults. An app that sets no section behaves as the template.
final class AppProfile {
  const AppProfile({
    required this.id,
    required this.name,
    required this.flavors,
    required this.platforms,
    required this.sslPinning,
    this.env = const <EnvRule>[],
    this.display = const DisplayProfile(),
    this.router = const RouterProfile(),
    this.locale = const LocaleProfile(),
    this.theme = const ThemeProfile(),
    this.network = const NetworkProfile(),
  });

  /// The app's folder under `apps/` (`mobile`, `admin`).
  final String id;

  /// The display name; the `APP_NAME` define overrides it per flavor.
  final String name;

  /// The flavors the app is built for.
  final Set<Flavor> flavors;

  /// The platforms the app runs on, each with what it enables. A platform
  /// missing here stops the boot (`P01`).
  final Map<AppPlatform, PlatformFacts> platforms;

  /// The certificate pinning decision of each flavor.
  final SslPinningPolicy sslPinning;

  /// The `--dart-define` keys the app reads, and where each is required.
  final List<EnvRule> env;

  /// The design artboard, scale policy and OS font-size cap.
  final DisplayProfile display;

  /// Where the router starts and where it falls back to.
  final RouterProfile router;

  /// The languages the app offers, its fallback and its first-launch language.
  final LocaleProfile locale;

  /// The theme mode the app opens in and its palette overrides.
  final ThemeProfile theme;

  /// The timeouts, extra headers and redirect policy of the default HTTP
  /// client.
  final NetworkProfile network;

  /// What [platform] enables for this app, or `null` when it is not declared.
  PlatformFacts? platformFor(AppPlatform platform) => platforms[platform];

  /// The problems with starting this app on [platform] in [flavor] — pure and
  /// pre-DI, so the shell can stop before any dependency is built.
  ///
  /// - `P01` — [platform] is not declared in [platforms];
  /// - `P02` — [flavor] is not declared;
  /// - `P03` — a required environment key is empty in [flavor] (skipped when
  ///   [checkEnv] is false, as a test that boots without `--dart-define`s);
  /// - `P04` — [flavor] has no SSL pinning decision on a platform that can
  ///   pin TLS;
  /// - `P05` — the platform declares a `window` and [hasWindowHook] is false:
  ///   a declared window is never a silent no-op.
  ///
  /// A problem whose subject is undeclared is not repeated as a second one:
  /// with `P01` the platform's own facts are not inspected, with `P02` the
  /// flavor's environment keys and pin decision are not.
  List<ProfileProblem> validate({
    required AppPlatform platform,
    required Flavor flavor,
    bool checkEnv = true,
    bool hasWindowHook = false,
  }) {
    final file = 'apps/$id/lib/app/app_profile.dart';
    final problems = <ProfileProblem>[];

    final platformFacts = platformFor(platform);
    if (platformFacts == null) {
      problems.add(
        ProfileProblem(
          code: 'P01',
          description:
              'Boot stopped: `$id` is running on ${platform.name}, which its '
              'profile does not declare (declared: '
              '${_names(platforms.keys)}).',
          action:
              'Add `AppPlatform.${platform.name}: PlatformFacts()` to '
              '`platforms:` in $file (a runner it lacks: `dart '
              'tools/composer/composer.dart runners --app $id`); '
              'or run on a declared platform; or pass '
              '--dart-define=ALLOW_UNDECLARED_PLATFORM=true for a quick '
              'look.',
        ),
      );
    }

    final flavorDeclared = flavors.contains(flavor);
    if (!flavorDeclared) {
      problems.add(
        ProfileProblem(
          code: 'P02',
          description:
              'Boot stopped: `$id` is built as flavor `${flavor.name}`, which '
              'its profile does not declare (declared: '
              '${_names(flavors)}).',
          action:
              'Add `Flavor.${flavor.name}` to `flavors:` in $file; or build '
              'a declared flavor with `--flavor <name>` '
              '(on the web or a generated runner, which have no '
              '`--flavor`: `--dart-define=APP_FLAVOR=<name>`).',
        ),
      );
    }

    if (flavorDeclared && checkEnv) {
      for (final rule in env) {
        if (rule.requiredIn.contains(flavor) && rule.value.isEmpty) {
          problems.add(
            ProfileProblem(
              code: 'P03',
              description:
                  'Boot stopped: `${rule.key}` is required in flavor '
                  '`${flavor.name}` (its `EnvRule` in $file) but this build '
                  'defines it empty.',
              action:
                  'Define it: add `${rule.key}=<value>` to the env file passed '
                  'with --dart-define-from-file, or pass '
                  '--dart-define=${rule.key}=<value>.',
            ),
          );
        }
      }
    }

    if (platformFacts != null) {
      if (flavorDeclared &&
          platform.canPinTls &&
          sslPinning.decisionFor(flavor) == null) {
        problems.add(
          ProfileProblem(
            code: 'P04',
            description:
                'Boot stopped: flavor `${flavor.name}` has no SSL pinning '
                'decision in $file, and ${platform.name} can pin TLS '
                'certificates.',
            action:
                'Decide it in `sslPinning:` in $file — '
                '`Flavor.${flavor.name}: SslPinning.pinned(leaf, backup)` or '
                '`SslPinning.disabled(\'<reason>\')`.',
          ),
        );
      }

      if (platformFacts.window != null && !hasWindowHook) {
        problems.add(
          ProfileProblem(
            code: 'P05',
            description:
                'Boot stopped: ${platform.name} declares a `window` in '
                '$file, but the app has no window hook to apply it.',
            action:
                'Pass a window hook in `ShellHooks` (the shell hands it the '
                'declared sizes and brings no window plugin), or remove '
                'its `window:` in $file.',
          ),
        );
      }
    }

    return problems;
  }
}

/// [values] by declaration order, comma-separated; `none` for no value.
String _names(Iterable<Enum> values) {
  final sorted = values.toList()..sort((a, b) => a.index.compareTo(b.index));
  return sorted.isEmpty ? 'none' : sorted.map((v) => v.name).join(', ');
}
