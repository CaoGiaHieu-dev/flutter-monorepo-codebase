# Guide: Key-Value Storage

## Goal

You persist a value — a token, a flag, a preference — so it survives app restarts and no other package can read or overwrite it. You add the value end to end, choose its backend, and expose it across a package boundary when another package needs it.

## Prerequisites

- A package that will own the value: a module's data layer, or the shell for UI preferences.
- How storage works in `platform_infra`: it ships a mechanism and no keys, encrypts every value, and never wipes the store on a platform error — [`../architecture/02_core.md`](../architecture/02_core.md). The rules behind it: RULE-44 (no shared keys), RULE-45 (singleton owner).
- Need rows, queries or relations rather than one value per key? Use a database — [`07_database.md`](07_database.md).

---

## 1. Choose a backend

```dart
// platform/infra/lib/src/storage/contracts/storage_type.dart
enum StorageType {
  /// SharedPreferences storage (plain text with software-level encryption).
  pref,

  /// Hardware-backed secure storage.
  secure,
}
```

| Use `StorageType.secure` for | Use `StorageType.pref` for |
|:--|:--|
| Auth tokens, refresh tokens | Theme mode, locale |
| Cached user profile or personal data | "Has seen onboarding" flags |
| Anything an attacker with the device would want | Non-sensitive UI preferences |

`secure` is backed by the platform's secure store and is slower. `pref` is backed by SharedPreferences. Both seal every value with AES-256-CBC before writing, so `pref` is not plain text on disk. The sealing gives confidentiality only: a modified value is not detected, so do not use storage to prove who wrote a value. You never touch a backend directly. You ask `StorageManager.getStorage(type)` and wrap the result in a `StorageValue`.

What `secure` is on each platform:

| Platform | `secure` is |
|:--|:--|
| Android | the KeyStore |
| iOS | the Keychain, readable after the first unlock |
| macOS | the login keychain |
| Windows | `flutter_secure_storage`'s Windows store (needs Visual Studio 2022 with the C++ desktop workload and ATL to build) |
| Linux | a Secret Service (gnome-keyring, KWallet) through libsecret; a session may run none |
| Web | the browser's `localStorage`, sealed with the browser's crypto API; needs `https` or `localhost`, and script running in the page's origin can read it |

When a platform offers no secure store at all, the app decides what happens, per platform, in its `AppProfile`: `PlatformFacts(secureStorage: ...)` in `apps/<id>/lib/app/app_profile.dart` (RULE-80). `SecureStoragePolicy.required` is the default: the boot stops with `B01` and nothing is deleted. `memoryFallback` keeps this run's secure values in memory, writes nothing secure to disk, and logs one warning. A sign-in then lasts until the app quits. `apps/mobile` sets `memoryFallback` for Linux only; a locked Keychain on a phone is a reason to stop, never to start empty. A Linux session with a locked keyring blocks on a prompt the first time; unlock it at login.

## 2. Depend on `platform_infra`

The owning package declares `platform_infra` and `injectable` in `dependencies:`, as [`modules/auth/pubspec.yaml`](../../../modules/auth/pubspec.yaml) does. Versions live only in the catalog `pubspec_dependencies.yaml` (RULE-74). Run `flutter pub get` afterwards.

## 3. Declare the key in the owning package's `utils/`

Never in `platform_core` or `platform_infra` (RULE-09, RULE-44). The worked example is the auth token, from [`auth_constants.dart`](../../../modules/auth/lib/src/data/utils/auth_constants.dart):

```dart
/// Physical storage keys owned by the auth module — no other package reads them.
class AuthStorageKeys {
  AuthStorageKeys._();

  static const String TOKEN = 'token';
}
```

The same file holds the module's endpoints (`AuthApiConstants`). Conventions: a private constructor, `UPPER_SNAKE_CASE`, one keys class per owner. The shell's own owners follow them in `platform/shell/lib/src/adapters/utils/`. A key is a physical name already on users' devices: renaming one orphans what is stored under it.

## 4. Declare the `StorageValue` inside the owner

Inject `StorageManager`, pick the backend and point at your key. From [`auth_local_data_source.dart`](../../../modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart):

```dart
@lazySingleton
class AuthLocalDataSource {
  AuthLocalDataSource(this._storageManager);

  final StorageManager _storageManager;

  late final _token = StorageValue<String>(
    _storageManager.getStorage(StorageType.secure),
    AuthStorageKeys.TOKEN,
  );

  @PostConstruct(preResolve: true)
  Future<void> initialize() => _token.readFromStorage();
}
```

The field is private and `late final`: nobody outside the class reaches the raw `StorageValue`, only the methods you expose. An owner with several values hydrates them together: `await Future.wait([_a.readFromStorage(), _b.readFromStorage()])`.

> [!CAUTION]
> Register the owner as `@singleton` or `@lazySingleton`, never `@injectable` (RULE-45). A factory builds a new instance with an empty cache at every injection point, so synchronous getters return `null` although the value is on disk. `@PostConstruct(preResolve: true)` makes DI await the disk read before the graph is handed to the app.

## 5. Generate the registration

```bash
dart run build_runner build --workspace
```

The registration, including the `await` of `initialize()`, lands in the package's generated `lib/di/module.module.dart`. Until you regenerate, the owner is not registered, and the first injection fails at boot with *"… is not registered"*, which `flutter analyze` cannot see.

## 6. Read and write the value

| Member | Behaviour |
|:--|:--|
| `value` (get) | Reads the in-memory cache, synchronously. `null` before hydration |
| `value = x` (set) | Updates the cache and notifies at once, and starts the disk write without waiting (`null` removes the key) |
| `save(x)` | The same, returning a `Future` that completes when the value is on disk |
| `remove()` | Clears the cache and notifies; the `Future` completes when the key is deleted |
| `readFromStorage()` | Hydrates the cache from disk. `await` it in `@PostConstruct` |
| `addListener(cb)` / `listen(cb)` | `ChangeNotifier` for Provider, or a broadcast `Stream` for BLoC |

```dart
_token.value = 'abc123';          // cache and listeners now, disk fire-and-forget
await _token.save('abc123');      // the same, and wait until it is on disk
final t = _token.value;           // instant, from memory
await _token.remove();            // clear, and wait until deleted
```

A read right after a write returns the new value. Writes are serialized, so the last value set is the one left on disk. A failed write is logged and never thrown. Use `save` and `remove` where the caller must know the value is persisted, and the setter where the cache is what matters.

## 7. Store an enum or a custom type

`StorageValue<T>` reads `num`, `String`, `bool`, `Map<String, dynamic>` and lists of those back directly. An enum is stored by `name` and needs a `reviver`. Any other type is stored through `toJson()` and needs a `reviver`; without one the constructor throws `ArgumentError`. From [`theme_storage_impl.dart`](../../../platform/shell/lib/src/adapters/theme_storage_impl.dart):

```dart
late final _themeMode = StorageValue<ThemeMode>(
  _storageManager.getStorage(StorageType.pref),
  ThemeStorageKeys.THEME_MODE,
  reviver: (key, value) {
    if (value == null) return _defaultMode;
    return ThemeMode.values.byName(value.toString());
  },
);
```

A `reviver` is called once per decode, and every read of `value` decodes again, so keep it free of side effects. Keep a bool with a default private and expose it through a getter and a method, as [`app_boot_storage.dart`](../../../platform/shell/lib/src/adapters/app_boot_storage.dart) does with `viewedOnboard` and `markOnboardViewed()`.

## 8. Share the value across a package boundary

A package must not depend on another package just to read its stored value, and the `StorageValue` stays private to its owner (RULE-44). Publish an interface and implement it where the data lives:

- A product-neutral value (every app has it, no module owns it) gets its interface in `platform_core`. `IThemeStorage` and `ILanguageStorage` are implemented by the shell adapters and read by `platform_ui`.
- A value that belongs to a module gets its interface in that module's `lib/src/api/`, exported by `lib/<id>.dart`.

The theme is the live example. The contract ([`i_theme_storage.dart`](../../../platform/core/lib/src/contracts/i_theme_storage.dart)) leaks no storage types:

```dart
abstract class IThemeStorage {
  ThemeMode getThemeMode();
  void saveThemeMode(ThemeMode mode);
}
```

The owner implements it with `@Singleton(as: IThemeStorage)`. Consumers such as `ThemeProvider` depend on `IThemeStorage` only and cannot see the key, the backend or the `StorageValue`.

> [!WARNING]
> Registering an implementation `as: IThemeStorage` makes it resolvable only as `IThemeStorage`. If a second interface must resolve to the same instance, bind it in a `@module` (RULE-14, [`05_di.md`](05_di.md)).

## 9. Pick a key that is not reserved

The backends refuse the keys the storage layer uses for itself: `firstTimeOpenApp` and anything starting with `_internal_`. `StorageValue`'s constructor calls `isValidKey` and throws `ArgumentError('Access to reserved key "..." is forbidden.')`, so a bad key fails loudly at construction.

---

## Verify

```bash
dart run build_runner build --workspace                  # the owner's registration
flutter analyze                                          # No issues found!
cd platform/infra && flutter test                        # the mechanism's own tests
cd apps/mobile && flutter test test/di_smoke_test.dart   # the owner resolves and hydrates
```

On a device, write the value, kill the app and start it again: the value must read back synchronously on the first frame. `grep -rn "_storageManager.getStorage" modules platform` lists every owner, so you can check no second package declares your key.

Review checklist:

- [ ] Key class lives in the owning package's `utils/`, private constructor, `UPPER_SNAKE_CASE`
- [ ] `StorageValue` field is private and `late final` inside the owner
- [ ] Backend chosen deliberately: `secure` for anything sensitive
- [ ] Owner is a singleton, not `@injectable`, and awaits `readFromStorage()` in `@PostConstruct(preResolve: true)`
- [ ] A `reviver` for an enum or custom type
- [ ] Cross-package access goes through an interface, never a direct dependency
- [ ] A write the caller must be sure of uses `save` / `remove` and awaits it
- [ ] The key does not start with `_internal_`

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| A getter returns `null` although the value is on disk | The owner is `@injectable`, or `readFromStorage()` is not awaited in `@PostConstruct(preResolve: true)` | Make it a singleton and hydrate it (step 4) |
| `ArgumentError: Access to reserved key "…" is forbidden.` | The key is reserved | Rename the key (step 9) |
| `ArgumentError` when building a `StorageValue` of a custom type | No `reviver` | Add one (step 7) |
| A value set just before the app was killed is missing | The setter starts the write and the process ended first | `await save` / `remove` where the value must survive (step 6) |
| `… is not registered` at boot for the owner | Codegen has not run since the annotation was added | `dart run build_runner build --workspace` (step 5) |
| Another package imports your data package to read the value | No boundary contract | Declare an interface and implement it in the owner (step 8) |
| Settings reset for one Linux run; the log says *Secure storage is unavailable* | No Secret Service in that session, and the policy is `memoryFallback` | Nothing was lost: start and unlock a Secret Service and the values come back next run |
| Boot stops with `B01` on a desktop or CI machine | No secure store and the policy is `required` | Provide the store, or set `secureStorage: SecureStoragePolicy.memoryFallback` for that platform |

## Related

- Rules: RULE-09 (keys in `utils/`), RULE-14 (second interface via `@module`), RULE-44 (no shared keys), RULE-45 (singleton owner, hydrated), RULE-74 (versions only in the catalog), RULE-80 (per-app decisions in `apps/<id>/`) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`../architecture/02_core.md`](../architecture/02_core.md) — encryption, failure handling, current owners
- [`05_di.md`](05_di.md) — singleton versus factory, `@PostConstruct`
- [`07_database.md`](07_database.md) — when a table beats a key-value pair
- [`13_app_composition.md`](13_app_composition.md) — the per-platform `PlatformFacts`
