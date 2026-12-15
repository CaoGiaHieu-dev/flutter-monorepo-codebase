<!-- translated-from: docs/en/reference/02_naming.md@b90bd5c -->
# Quy ước đặt tên

**Tệp này trả lời:** đặt tên tệp, lớp, thư mục hay package này là gì?

Mỗi ví dụ là một đường dẫn có thật — mở ra để thấy quy ước được áp dụng (RULE-78).

---

## 1. Tệp và lớp

| Thành phần | Hậu tố tệp | Hậu tố lớp | Ví dụ |
|---|---|---|---|
| Màn hình | `_page.dart` | `Page` | `modules/auth/lib/src/feature/pages/login_page.dart` |
| Widget con | `_widget.dart` / `_card.dart` | `Widget` / `Card` | `platform/ui/lib/src/ui_kit/feedback/loading_widget.dart` |
| Controller (Provider) | `_provider.dart` | `Provider` | `modules/auth/lib/src/feature/provider/auth_provider.dart` |
| Controller (BLoC) | `_bloc.dart` | `Bloc` | `modules/home/lib/src/feature/bloc/home_profile_bloc.dart` |
| Event BLoC | `_event.dart` | `Event` | `modules/home/lib/src/feature/bloc/home_profile_event.dart` |
| Use case | `_usecase.dart` | `UseCase` | `modules/auth/lib/src/domain/usecases/login_usecase.dart` |
| Entity | `_entity.dart` | `Entity` | `modules/auth/lib/src/domain/entities/user_entity.dart` |
| Tham số use case | `_params.dart` | `Params` | `modules/auth/lib/src/domain/params/login_params.dart` |
| Interface repository | `i_<name>_repository.dart` | tiền tố `I` | `modules/auth/lib/src/domain/repositories/i_auth_repository.dart` |
| Hiện thực repository | `_repository_impl.dart` | `RepositoryImpl` | `modules/auth/lib/src/data/repositories_impl/auth_repository_impl.dart` |
| Model / DTO | `_model.dart` | `Model` | `modules/auth/lib/src/data/models/user_model.dart` |
| DTO request | `_request.dart` | `Request` | `platform/core/lib/src/data/models/base_request.dart` |
| Data source | `_data_source.dart` | `DataSource` | `modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart` |
| Interface navigator | `<name>_navigator.dart` | `Navigator` | `modules/auth/lib/src/api/navigators/auth_navigator.dart` |
| Hiện thực navigator | `_navigator_impl.dart` | `NavigatorImpl` | `modules/auth/lib/src/feature/routing/auth_navigator_impl.dart` |
| Interface action handler | `i_<name>_action_handler.dart` | tiền tố `I` | `modules/auth/lib/src/api/actions/i_auth_action_handler.dart` |
| Hiện thực action handler | `_action_handler_impl.dart` | `ActionHandlerImpl` | `modules/auth/lib/src/feature/handlers/auth_action_handler_impl.dart` |
| Vị trí đăng nhập / sau đăng nhập | `_sign_in_location.dart` / `_post_sign_in_location.dart` | `SignInLocation` / `PostSignInLocation` | `modules/auth/lib/src/feature/routing/auth_sign_in_location.dart` |
| Stream / gateway phiên | `_status_stream_impl.dart` / `_session_gateway_impl.dart` | `StatusStreamImpl` / `SessionGatewayImpl` | `modules/auth/lib/src/data/session/auth_session_gateway_impl.dart` |
| Tree wrapper / splash của app | `_tree_wrapper.dart` / `_screen_impl.dart` | `TreeWrapper` / `ScreenImpl` | `modules/splash/lib/src/feature/app/splash_screen_impl.dart` |
| Bản địa hoá feature | `_localization_impl.dart` | `LocalizationImpl` | `modules/auth/lib/src/feature/localization/auth_localization_impl.dart` |
| Accessor l10n trên `BuildContext` | `l10n_<module>_extension.dart` | `Context<Module>Extension` | `modules/auth/lib/src/feature/extensions/l10n_auth_extension.dart` |
| Dialog / bottom sheet | `_dialog.dart` / `_bottom_sheet.dart` | `Dialog` / `BottomSheet` | `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart` |
| Route có kiểu (`GoRouteData`) | `_route_module.dart` | `Route` | `modules/home/lib/src/feature/routing/home_route_module.dart` |
| Đóng góp route stack | `_feature_route_module.dart` | `FeatureRouteModule` | `modules/auth/lib/src/feature/routing/auth_feature_route_module.dart` |
| Đích điều hướng | `_nav_destination.dart` | `NavDestination` | `modules/home/lib/src/feature/routing/home_nav_destination.dart` |
| Path route | `<module>_path.dart` | `Path` | `modules/home/lib/src/feature/utils/home_path.dart` |
| Key storage | `<owner>_storage_keys.dart` | `StorageKeys` | `platform/shell/lib/src/adapters/utils/theme_storage_keys.dart` |
| Endpoint API (+ key) | `<owner>_api_constants.dart` hoặc `<owner>_constants.dart` | `ApiConstants` | `modules/auth/lib/src/data/utils/auth_constants.dart` |
| Database / bảng / DAO Drift | `_database.dart` / `_table.dart` / `_dao.dart` | `Database` / danh từ số nhiều / `Dao` | `modules/cache/lib/src/data/database/cache_database.dart` |

---

## 2. Tiền tố `I`

`I` đánh dấu **interface và không gì khác** (`arch_check` R15: lớp cụ thể tên `I[A-Z]…` sẽ thất bại). `IAuthRepository`, `IThemeStorage`, `IFeatureRouteModule` là interface; hiện thực kết thúc bằng `Impl`.

Interface navigator là ngoại lệ có chủ ý duy nhất: `AuthNavigator`, `HomeNavigator` — không `I`. Hiện thực của chúng mang `Impl`.

---

## 3. Hằng số

`UPPER_SNAKE_CASE`, trong lớp có constructor private, trong `utils/` của package sở hữu (RULE-09):

```dart
// modules/home/lib/src/feature/utils/home_path.dart
class HomePath {
  HomePath._();
  static const String HOME = '/home';
}
```

---

## 4. Thư mục

Một module là một package; các tầng của nó là thư mục dưới `lib/src/`:

| Thư mục | Ghi chú |
|---|---|
| `lib/src/api/navigators/`, `lib/src/api/actions/` | contract mà module khác dùng, export bởi `lib/<id>.dart` |
| `lib/src/domain/{entities,params,repositories,usecases}/` | Dart thuần |
| `lib/src/data/data_sources/{remote,local}/` | `data_sources` **số nhiều**, không bao giờ `datasources/` (RULE-40) |
| `lib/src/data/{models,repositories_impl,database,session}/` | phía data |
| `lib/src/feature/provider/` hoặc `lib/src/feature/bloc/` | **số ít** |
| `lib/src/feature/{pages,widgets,routing,handlers,app,localization,extensions}/` | phía UI |
| `utils/` (ở tầng bất kỳ) | hằng số tầng đó sở hữu |
| `di/` | `lib/di/module.dart` (+ `module.module.dart` được sinh); lớp `@module` của một tầng ở `lib/src/<layer>/di/` |
| `gen/` | l10n được sinh — không bao giờ sửa tay |
| `test/{domain,data,feature}/` | test, theo các tầng |

---

## 5. Package

| Loại | Tên package | Đường dẫn |
|---|---|---|
| Platform | `platform_<group>` | `platform/<group>` — `platform_core`, `platform_infra`, `platform_notifications`, `platform_ui`, `platform_shell` |
| Module | `<id>` | `modules/<id>` — `auth`, `home`, `cache`, … |
| App | `<id>_app` | `apps/<id>` — `mobile_app`, `admin_app` |
| Công cụ | `core_tools` | `tools` |

---

## 6. Barrel và API công khai

- **Package platform** có một barrel được sinh, `lib/<package>.dart` (`platform/ui/lib/platform_ui.dart`). `platform_core` có thêm `lib/domain.dart`, điểm vào Dart thuần cho domain của module. Sinh lại sau khi thêm, đổi tên hay xoá tệp `lib/`: `dart tools/barrel_generator/generate.dart platform/<group>/lib` (RULE-75).
- **Module** có `lib/<id>.dart` viết tay chỉ export `src/api/` (`modules/auth/lib/auth.dart`). Đó là thư viện duy nhất mà module khác được import. Module không có gì để chia sẻ thì không có tệp này.
- Trong một package, tệp import tệp cụ thể, không bao giờ barrel.

---

## 7. Tệp được sinh

| Mẫu | Sinh bởi |
|---|---|
| `*.g.dart` | `json_serializable`, `retrofit`, `drift`, `go_router_builder` |
| `*.freezed.dart` | `freezed` |
| `*.module.dart` | `injectable` (module theo package) |
| `*.config.dart` | `injectable` (ghép ở mức app) |
| `gen/` | `flutter gen-l10n` |

Không bao giờ sửa tay (RULE-76). Đổi mã nguồn rồi chạy lại:

```bash
dart run build_runner build --workspace   # everything but gen-l10n
flutter gen-l10n                          # in a package with an l10n.yaml
```

---

**Tiếp theo:** [`03_tooling.md`](03_tooling.md) · [`01_rules.md`](01_rules.md)
