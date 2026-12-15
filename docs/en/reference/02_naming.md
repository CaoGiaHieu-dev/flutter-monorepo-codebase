# Naming Conventions

**This file answers:** what do I call this file, class, folder or package?

Every example is a real path — open it to see the convention applied (RULE-78).

---

## 1. Files and classes

| Component | File suffix | Class suffix | Example |
|---|---|---|---|
| Screen | `_page.dart` | `Page` | `modules/auth/lib/src/feature/pages/login_page.dart` |
| Sub-widget | `_widget.dart` / `_card.dart` | `Widget` / `Card` | `platform/ui/lib/src/ui_kit/feedback/loading_widget.dart` |
| Controller (Provider) | `_provider.dart` | `Provider` | `modules/auth/lib/src/feature/provider/auth_provider.dart` |
| Controller (BLoC) | `_bloc.dart` | `Bloc` | `modules/home/lib/src/feature/bloc/home_profile_bloc.dart` |
| BLoC events | `_event.dart` | `Event` | `modules/home/lib/src/feature/bloc/home_profile_event.dart` |
| Use case | `_usecase.dart` | `UseCase` | `modules/auth/lib/src/domain/usecases/login_usecase.dart` |
| Entity | `_entity.dart` | `Entity` | `modules/auth/lib/src/domain/entities/user_entity.dart` |
| Use-case parameters | `_params.dart` | `Params` | `modules/auth/lib/src/domain/params/login_params.dart` |
| Repository interface | `i_<name>_repository.dart` | prefix `I` | `modules/auth/lib/src/domain/repositories/i_auth_repository.dart` |
| Repository impl | `_repository_impl.dart` | `RepositoryImpl` | `modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart` |
| Model / DTO | `_model.dart` | `Model` | `modules/auth/lib/src/data/models/user_model.dart` |
| Request DTO | `_request.dart` | `Request` | `platform/core/lib/src/data/models/base_request.dart` |
| Data source | `_data_source.dart` | `DataSource` | `modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart` |
| Navigator interface | `<name>_navigator.dart` | `Navigator` | `modules/auth/lib/src/api/navigators/auth_navigator.dart` |
| Navigator impl | `_navigator_impl.dart` | `NavigatorImpl` | `modules/auth/lib/src/feature/routing/auth_navigator_impl.dart` |
| Action handler interface | `i_<name>_action_handler.dart` | prefix `I` | `modules/auth/lib/src/api/actions/i_auth_action_handler.dart` |
| Action handler impl | `_action_handler_impl.dart` | `ActionHandlerImpl` | `modules/auth/lib/src/feature/handlers/auth_action_handler_impl.dart` |
| Sign-in / post-sign-in location | `_sign_in_location.dart` / `_post_sign_in_location.dart` | `SignInLocation` / `PostSignInLocation` | `modules/auth/lib/src/feature/routing/auth_sign_in_location.dart` |
| Session stream / gateway | `_status_stream_impl.dart` / `_session_gateway_impl.dart` | `StatusStreamImpl` / `SessionGatewayImpl` | `modules/auth/lib/src/data/session/auth_session_gateway_impl.dart` |
| App tree wrapper / splash | `_tree_wrapper.dart` / `_screen_impl.dart` | `TreeWrapper` / `ScreenImpl` | `modules/splash/lib/src/feature/app/splash_screen_impl.dart` |
| Feature localization | `_localization_impl.dart` | `LocalizationImpl` | `modules/auth/lib/src/feature/localization/auth_localization_impl.dart` |
| `BuildContext` l10n accessor | `l10n_<module>_extension.dart` | `Context<Module>Extension` | `modules/auth/lib/src/feature/extensions/l10n_auth_extension.dart` |
| Dialog / bottom sheet | `_dialog.dart` / `_bottom_sheet.dart` | `Dialog` / `BottomSheet` | `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart` |
| Typed routes (`GoRouteData`) | `_route_module.dart` | `Route` | `modules/home/lib/src/feature/routing/home_route_module.dart` |
| Stack route contribution | `_feature_route_module.dart` | `FeatureRouteModule` | `modules/auth/lib/src/feature/routing/auth_feature_route_module.dart` |
| Nav destination | `_nav_destination.dart` | `NavDestination` | `modules/home/lib/src/feature/routing/home_nav_destination.dart` |
| Route paths | `<module>_path.dart` | `Path` | `modules/home/lib/src/feature/utils/home_path.dart` |
| Storage keys | `<owner>_storage_keys.dart` | `StorageKeys` | `platform/shell/lib/src/adapters/utils/theme_storage_keys.dart` |
| API endpoints (+ keys) | `<owner>_api_constants.dart` or `<owner>_constants.dart` | `ApiConstants` | `modules/auth/lib/src/data/utils/auth_constants.dart` |
| Drift database / table / DAO | `_database.dart` / `_table.dart` / `_dao.dart` | `Database` / plural noun / `Dao` | `modules/cache/lib/src/data/database/cache_database.dart` |

---

## 2. The `I` prefix

`I` marks an **interface and nothing else** (`arch_check` R15: a concrete class named `I[A-Z]…` fails). `IAuthRepository`, `IThemeStorage`, `IFeatureRouteModule` are interfaces; implementations end in `Impl`.

Navigator interfaces are the one deliberate exception: `AuthNavigator`, `HomeNavigator` — no `I`. Their implementations carry `Impl`.

---

## 3. Constants

`UPPER_SNAKE_CASE`, in a class with a private constructor, in the owning package's `utils/` (RULE-09):

```dart
// modules/home/lib/src/feature/utils/home_path.dart
class HomePath {
  HomePath._();
  static const String HOME = '/home';
}
```

---

## 4. Directories

A module is one package; its layers are folders under `lib/src/`:

| Directory | Note |
|---|---|
| `lib/src/api/navigators/`, `lib/src/api/actions/` | contracts other modules use, exported by `lib/<id>.dart` |
| `lib/src/domain/{entities,params,repositories,usecases}/` | pure Dart |
| `lib/src/data/data_sources/{remote,local}/` | **plural** `data_sources`, never `datasources/` (RULE-40) |
| `lib/src/data/{models,repositories_impl,database,session}/` | data side |
| `lib/src/feature/provider/` or `lib/src/feature/bloc/` | **singular** |
| `lib/src/feature/{pages,widgets,routing,handlers,app,localization,extensions}/` | UI side |
| `utils/` (in any layer) | constants the layer owns |
| `di/` | `lib/di/module.dart` (+ generated `module.module.dart`); a layer's `@module` classes in `lib/src/<layer>/di/` |
| `gen/` | generated l10n — never hand-edited |
| `test/{domain,data,feature}/` | tests, mirroring the layers |

---

## 5. Packages

| Kind | Package name | Path |
|---|---|---|
| Platform | `platform_<group>` | `platform/<group>` — `platform_core`, `platform_infra`, `platform_notifications`, `platform_ui`, `platform_shell` |
| Module | `<id>` | `modules/<id>` — `auth`, `home`, `cache`, … |
| App | `<id>_app` | `apps/<id>` — `mobile_app`, `admin_app` |
| Tools | `core_tools` | `tools` |

---

## 6. Barrel files and public API

- A **platform package** has one generated barrel, `lib/<package>.dart` (`platform/ui/lib/platform_ui.dart`). `platform_core` also has `lib/domain.dart`, the pure-Dart entry for module domains. Regenerate after adding, renaming or deleting a `lib/` file: `dart tools/barrel_generator/generate.dart platform/<group>/lib` (RULE-75).
- A **module** has a hand-written `lib/<id>.dart` that exports only `src/api/` (`modules/auth/lib/auth.dart`). It is the only library another module may import. A module with nothing to share has none.
- Inside a package, files import the concrete file, never a barrel.

---

## 7. Generated files

| Pattern | Produced by |
|---|---|
| `*.g.dart` | `json_serializable`, `retrofit`, `drift`, `go_router_builder` |
| `*.freezed.dart` | `freezed` |
| `*.module.dart` | `injectable` (per-package module) |
| `*.config.dart` | `injectable` (app-level assembly) |
| `gen/` | `flutter gen-l10n` |

Never edit them by hand (RULE-76). Change the source and re-run:

```bash
dart run build_runner build --workspace   # everything but gen-l10n
flutter gen-l10n                          # in a package with an l10n.yaml
```

---

**Next:** [`03_tooling.md`](03_tooling.md) · [`01_rules.md`](01_rules.md)
