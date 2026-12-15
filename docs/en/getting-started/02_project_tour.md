# Project tour

What every folder is for, and where to go to change a given thing. Read [01_setup.md](01_setup.md) first if the project does not run yet.

---

## 1. Top-level layout

```text
.
├── apps/                      the apps — composition roots
│   ├── mobile/                Android, iOS, web, Linux; Firebase
│   └── admin/                 web, Windows, macOS, Linux
├── modules/                   one package per product area (sample code)
│   ├── auth/  cache/  dashboard/  home/
│   └── onboarding/  settings/  splash/
├── platform/                  the shared infrastructure, five packages
│   ├── core/  infra/  notifications/
│   └── ui/  shell/
├── tools/                     CLI gates and generators
├── docs/                      this documentation (en + vi)
├── pubspec.yaml               the workspace: lists all 12 packages
└── pubspec_dependencies.yaml  the version catalog — the only place versions live
```

The root has no `android/` or `ios/`: run an app from its folder (`cd apps/mobile && flutter run --flavor dev --dart-define-from-file=env.dev`).

---

## 2. The packages

| Package | Path | Owns |
|:--|:--|:--|
| `platform_core` | `platform/core` | `Result`, `AppFailure`, use case and repository bases, `getIt` helpers, `ErrorHandler`, the shell contracts, `AppProfile` types |
| `platform_infra` | `platform/infra` | HTTP client, encrypted key-value storage, Drift database opener |
| `platform_notifications` | `platform/notifications` | push and local notifications (Firebase) |
| `platform_ui` | `platform/ui` | responsive sizing, design system, widgets, global translations, Provider and BLoC bases |
| `platform_shell` | `platform/shell` | boot, router, app tree |
| `auth` | `modules/auth` | sign-in, session, login page (Provider) |
| `cache` | `modules/cache` | a Drift database example, no UI |
| `home` | `modules/home` | home tab (BLoC) |
| `settings` | `modules/settings` | settings tab: theme, language, sign-out |
| `onboarding` | `modules/onboarding` | first-launch screen |
| `splash` | `modules/splash` | the Dart splash |
| `dashboard` | `modules/dashboard` | bottom bar or side rail around the tabs |

The seven modules are **samples**: patterns to copy, or to remove with `dart tools/sample_cleanup/remove_sample.dart <module> --apply`. What each platform package contains: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## 3. Inside a module

```text
modules/auth/
├── lib/
│   ├── auth.dart              the public API: what other modules may import
│   ├── di/module.dart         @InjectableInit.microPackage()
│   └── src/
│       ├── api/               contracts for other modules (navigators, action handlers)
│       ├── domain/            pure Dart: entities, repository interfaces, use cases
│       ├── data/              models, data_sources/, repository implementations
│       └── feature/           pages, provider/ or bloc/, routing/, utils/
├── assets/language/           en.arb, vi.arb
├── l10n.yaml
├── test/{domain,data,feature}/
└── pubspec.yaml
```

The layers: [domain](../architecture/03_domain.md), [data](../architecture/04_data.md), [feature](../architecture/05_features.md).

---

## 4. Inside an app

An app is three files you edit and one entry point:

| File | What you change there |
|:--|:--|
| `apps/mobile/lib/app/app_profile.dart` | flavors, platforms, env keys, SSL pins, display, router, locale, theme, network |
| `apps/mobile/lib/app/app_hooks.dart` | error reporting, setup before DI, route guard, observers, desktop window |
| `apps/mobile/lib/di/injection.dart` | which packages the app composes, in order |
| `apps/mobile/lib/main.dart` | nothing: one call to `runShellApp` |

How these fit together: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).

---

## 5. "I want to change X — where do I go?"

| I want to… | Go to |
|:--|:--|
| add a screen or a module | `dart tools/module_generator/generate.dart <name>` — [`../guides/01_new_feature.md`](../guides/01_new_feature.md) |
| call a new endpoint | the module's `lib/src/data/` — [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md) |
| add a route or a tab | the module's `lib/src/feature/routing/` — [`../guides/04_routing.md`](../guides/04_routing.md) |
| add a translated string | the module's `assets/language/*.arb` — [`../guides/09_localization_theming.md`](../guides/09_localization_theming.md) |
| change colours, spacing, fonts | `platform/ui/lib/src/design_system/` — [`../guides/11_design_system.md`](../guides/11_design_system.md) |
| add a platform, flavor or pin to an app | `apps/<id>/lib/app/app_profile.dart` — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| compose or drop a module in one app | `apps/<id>/lib/di/injection.dart` and its `pubspec.yaml` — [`../guides/05_di.md`](../guides/05_di.md) |
| change a dependency version | `pubspec_dependencies.yaml`, then `dart tools/dependency_sync.dart` |
| check whether an import is allowed | [`../architecture/01_overview.md`](../architecture/01_overview.md) |

---

## Where to go next

- [03_daily_workflow.md](03_daily_workflow.md) — which command to run, and when
- [04_first_feature_tutorial.md](04_first_feature_tutorial.md) — a first module, end to end
