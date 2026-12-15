---
name: implement_package_storage
description: Use when a value must survive app restarts as a key-value entry — "save a setting", "persist the login token", "remember a flag across launches", "add a storage key". Declares the key in the owning module's utils/, a StorageValue<T> inside the owning singleton hydrated at startup by @PostConstruct(preResolve), and a published interface when another module needs the value (platform_core if product-neutral, the owner's lib/src/api/ if module-owned).
---

# Skill: Implement a module-owned storage value

Use this skill to persist a key-value entry: "save a setting", "persist a token", "remember a flag across launches".

> There is no shared key list. `platform_infra` ships the mechanism only (`StorageManager`, `StorageValue<T>`,
> `StorageType`); **you** declare the value in the class that owns it (RULE-44), registered as a singleton
> (RULE-45).

**Guide:** [`06_storage.md`](../../../docs/en/guides/06_storage.md).
**Rules** ([registry](../../../docs/en/reference/01_rules.md)): RULE-06, RULE-09, RULE-44, RULE-45, RULE-74, RULE-80.
Cite them; do not restate them.

## Decide the owner first

The owner is the module whose logic reads and writes the value. Never put a key in `platform_core`, and never let
another module import the owner's key class.

| Value | Owner | Keys file |
| :--- | :--- | :--- |
| Auth token | `auth` → `AuthLocalDataSource` | `modules/auth/lib/src/data/utils/auth_constants.dart` (with the endpoints) |
| Theme mode | the shell → `ThemeStorageImpl` | `platform/shell/lib/src/adapters/utils/theme_storage_keys.dart` |
| Locale | the shell → `LanguageStorageImpl` | `platform/shell/lib/src/adapters/utils/language_storage_keys.dart` |
| Onboarding-seen boot flag | the shell → `AppBootStorage` | `platform/shell/lib/src/adapters/utils/app_boot_storage_keys.dart` |

**Key-value only.** Rows, relations or SQL belong in a Drift database:
[`implement_package_database`](../implement_package_database/SKILL.md).

## Steps

The examples add a `bioLocked` flag to a hypothetical `profile` module's data layer.

### Step 1: Depend on `platform_infra`

The module declares it (R5 fails an undeclared import) with `injectable` for the registration. Leave versions off
(RULE-74; `dart tools/dependency_sync.dart` fills an empty entry), then `flutter pub get`:

```yaml
dependencies:
  platform_infra:
    path: ../../platform/infra
  injectable:

dev_dependencies:
  build_runner:
  injectable_generator:
```

### Step 2: Declare the key in the module's `utils/`

`modules/<id>/lib/src/data/utils/profile_storage_keys.dart`: `UPPER_SNAKE_CASE`, private constructor (RULE-09):

```dart
/// Physical storage keys owned exclusively by the `profile` module.
class ProfileStorageKeys {
  ProfileStorageKeys._();

  static const String BIO_LOCKED = 'bioLocked';
}
```

A key must not start with `_internal_` and must not be `firstTimeOpenApp` (the backends refuse them).

### Step 3: Declare the `StorageValue<T>` inside the owner, hydrate it, register a singleton

```dart
import 'package:injectable/injectable.dart';
import 'package:platform_infra/platform_infra.dart';

import '../../utils/profile_storage_keys.dart';

@lazySingleton
class ProfileLocalDataSource {
  ProfileLocalDataSource(this._storageManager);

  final StorageManager _storageManager;

  late final _bioLocked = StorageValue<bool>(
    _storageManager.getStorage(StorageType.pref),
    ProfileStorageKeys.BIO_LOCKED,
  );

  /// Fills the in-memory cache from disk before anything reads it.
  @PostConstruct(preResolve: true)
  Future<void> initialize() => _bioLocked.readFromStorage();

  bool get isBioLocked => _bioLocked.value ?? false;

  Future<void> setBioLocked(bool locked) => _bioLocked.save(locked);

  Future<void> clearBioLock() => _bioLocked.remove();
}
```

`AuthLocalDataSource` (`modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart`) is the real
one, with a single `secure` value (the token). Storage types: `StorageType.pref` (SharedPreferences: settings,
flags) and `StorageType.secure` (the platform's secure store: tokens, PII). Both seal every value with AES-256-CBC.

**No secure store on the platform** (a Linux session with no Secret Service): the app decides in its profile,
`PlatformFacts.secureStorage` (`SecureStoragePolicy.required` stops the boot with B01 and deletes nothing;
`memoryFallback` keeps this run's secure values in memory and logs one warning, so a secure value written in such
a run is gone at the next start). An owner must not assume a write survived a restart there. On the web the store
is `localStorage`, readable by any script in the origin. Details: [`06_storage.md`](../../../docs/en/guides/06_storage.md).

- `String`, `num`, `bool`, `Map<String, dynamic>` and typed lists read back without a `reviver`. An enum or custom
  type needs `reviver: (key, value) { … }`, called **once** per decode, never with `null`, free of side effects
  (`ThemeStorageImpl` revives a `ThemeMode` from its name).
- **Singleton, never `@injectable`** (RULE-45): a factory builds an instance with an empty cache. With a second
  value, hydrate both: `await Future.wait([_a.readFromStorage(), _b.readFromStorage()])`.

### Step 4: Read and write

| Member | Behaviour |
| :--- | :--- |
| `value` (get) | the in-memory cache, synchronous; `null` before hydration |
| `value = x` | updates the cache and listeners at once, **starts** the disk write without waiting |
| `save(x)` | the same, returning a `Future<void>` that completes when the value is on disk |
| `remove()` | clears the cache and notifies at once; the `Future<void>` completes when the key is deleted |
| `readFromStorage()` | hydrates from disk; `await` it in `@PostConstruct` |
| `addListener(cb)` / `listen(cb)` | `ChangeNotifier` / broadcast `Stream<T?>` |

Writes are serialised and a failed write is logged, never thrown. Where the caller must know the value is
persisted, return and await `save` / `remove` (`AuthLocalDataSource.saveUserToken` does).

### Step 5: Codegen

```bash
dart run build_runner build --workspace
```

The registration, including the awaited `initialize()`, lands in the module's `lib/di/module.module.dart`; until it
is regenerated the first injection fails at boot.

## Crossing a module boundary

**Never** hand another module your `StorageValue` or your keys class (RULE-44). Publish a narrow interface,
implement it in the owner, and let the consumer depend on the interface only:

- **Product-neutral** (every app has it, no module owns it): an interface in `platform_core`
  (`platform/core/lib/src/contracts/`). `IThemeStorage` / `ILanguageStorage` are implemented by the shell adapters
  and read by `platform_ui`'s `ThemeProvider` / `LanguageProvider`, which never see a key or a backend.
- **Belongs to a module:** an interface in that module's `lib/src/api/`, exported by `lib/<id>.dart`, so
  `platform_core` never learns about a removable module (RULE-04, RULE-08). The consumer depends on the module and
  resolves it with `getItOrNull` ([`create_api_package`](../create_api_package/SKILL.md)).

The theme is the live example (`platform/shell/lib/src/adapters/theme_storage_impl.dart`; the interface is
`platform/core/lib/src/contracts/i_theme_storage.dart`):

```dart
abstract class IThemeStorage {
  ThemeMode getThemeMode();
  void saveThemeMode(ThemeMode mode);
}

@Singleton(as: IThemeStorage)
class ThemeStorageImpl implements IThemeStorage {
  // `_themeMode` is a StorageValue<ThemeMode> with a reviver,
  // hydrated in @PostConstruct(preResolve: true)

  @override
  ThemeMode getThemeMode() => _themeMode.value ?? _defaultMode;

  @override
  void saveThemeMode(ThemeMode mode) => _themeMode.save(mode);
}
```

Registering `as: IThemeStorage` makes it resolvable only as that interface; a second interface on the same
instance needs a `@module` binding ([`implement_dependency_injection`](../implement_dependency_injection/SKILL.md)).

## Checklist

- [ ] Key lives in the owning module's `utils/`
- [ ] `StorageValue` is private and declared inside the class that owns the data
- [ ] `secure` for tokens and PII, `pref` for settings and flags; nothing relies on a secure write surviving a run under `memoryFallback`
- [ ] `reviver` for enums and custom types
- [ ] Added to the `@PostConstruct(preResolve: true)` hydration
- [ ] Owner registered as a singleton, never `@injectable`
- [ ] A write the caller must be sure of returns and awaits `save` / `remove`
- [ ] Cross-module access goes through an interface, never the raw `StorageValue`

## Verify

```bash
dart run build_runner build --workspace                  # the owner's registration with its awaited initialize()
flutter analyze                                          # 0 issues (RULE-70)
dart tools/arch_check/check.dart                         # R5 platform_infra declared
cd modules/<id> && flutter test                          # the owner over in-memory storage (setup: platform/infra/test/storage/storage_test.dart)
cd apps/mobile && flutter test test/di_smoke_test.dart   # the owner resolves and hydrates
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev   # RULE-77
```
