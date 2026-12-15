/// What the secure store does when the platform offers none.
enum SecureStoragePolicy {
  /// Stop the boot (B01) with nothing deleted — the template's default.
  required,

  /// Keep secure values in memory for this run only, write nothing secure
  /// to disk, and say so once (WARNING). Preferences sealed with a key the
  /// store cannot read stay untouched on disk while the run uses defaults
  /// kept in memory. A Linux session may run no Secret Service at all.
  memoryFallback,
}

/// Which splash the app shows while it boots.
enum SplashMode {
  /// A Dart splash built from the app's `IAppSplashScreen`.
  dart,

  /// The first frame is held back (`deferFirstFrame`) until boot ends: the
  /// native launch screen stays up on Android and iOS; on the web and the
  /// desktop nothing is painted until then.
  native,
}

/// How the app locks the screen orientation on one platform.
enum OrientationPolicy {
  /// Phone-sized displays (shortest side below the phone threshold) are locked
  /// to portrait, larger displays rotate freely.
  phonesPortrait,

  /// Never locked.
  free,

  /// Always portrait.
  portrait,

  /// Always landscape.
  landscape,
}

/// A width × height in logical pixels. Both sides are positive: a size with no
/// area is refused where it is written, as a compile error in a `const`.
final class SizeSpec {
  const SizeSpec(this.width, this.height)
    : assert(
        width > 0 && height > 0,
        'a size needs a positive width and height',
      );

  final double width;
  final double height;
}

/// The window a desktop platform opens with.
///
/// The shell only *delivers* these sizes to the app's window hook; it brings
/// no window-management plugin.
final class WindowFacts {
  const WindowFacts({required this.initial, this.min});

  /// The size the window opens at.
  final SizeSpec initial;

  /// The smallest size the window may be resized to, or `null` for no floor.
  final SizeSpec? min;
}

/// What one platform does for this app — a value in the `platforms:` map of
/// `lib/app/app_profile.dart`. Every field has the template's default: push
/// and deep links on, the Dart splash, phone-sized displays locked to
/// portrait, a secure store that is required. Set only what differs, e.g.
/// `PlatformFacts(deepLinks: false, push: false)` for the web.
final class PlatformFacts {
  const PlatformFacts({
    this.splash = SplashMode.dart,
    this.orientation = OrientationPolicy.phonesPortrait,
    this.deepLinks = true,
    this.push = true,
    this.window,
    this.secureStorage = SecureStoragePolicy.required,
  });

  /// The defaults: what a platform the app does not declare gets.
  const PlatformFacts.today() : this();

  final SplashMode splash;
  final OrientationPolicy orientation;

  /// Whether the app subscribes to incoming links on this platform.
  final bool deepLinks;

  /// Whether push notifications are initialised on this platform.
  final bool push;

  /// The window a desktop platform opens with, or `null` for none. The shell
  /// hands it to `ShellHooks.configureWindow`, which then is required.
  final WindowFacts? window;

  /// What the secure store does when this platform offers none.
  final SecureStoragePolicy secureStorage;
}
