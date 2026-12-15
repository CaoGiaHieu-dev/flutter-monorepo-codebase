<!-- translated-from: docs/en/reference/01_rules.md@b90bd5c -->
# Quy tắc kiến trúc

**Tệp này trả lời:** điều gì được phép, điều gì bị cấm, vì sao, và cái gì thực thi nó.

Hướng dẫn từng bước nằm trong [`../guides/`](../guides/); bản thân việc phân tầng được giải thích ở [`../architecture/01_overview.md`](../architecture/01_overview.md).

> [!IMPORTANT]
> **Mọi quy tắc của repository được phát biểu tại đây, một lần, với id ổn định `RULE-NN`.** Các trang khác (`CLAUDE.md`, `.agents/AGENTS.md`, các guide, các skill trong `.claude/skills/`, checklist review, `tools/code_review/review_prompt.md`) trích id và liên kết về đây. Nếu trang khác mâu thuẫn với trang này, hãy sửa trang kia.

---

## Sổ đăng ký quy tắc

### Cách đọc sổ đăng ký

- **ID** — `RULE-NN`, không bao giờ đánh số lại hay dùng lại. Quy tắc đã ngừng vẫn giữ hàng của nó. Các nhóm: 01–09 phân tầng · 10–19 DI · 20–29 routing · 30–39 UI, l10n, a11y · 40–49 data, storage, network · 50–59 state · 60–69 test, log, lỗi · 70–79 công cụ và tài liệu · 80–89 app.
- **Thực thi bởi** — cái gì chặn vi phạm trước khi merge:

  | Giá trị | Ý nghĩa |
  |---|---|
  | `arch_check Rn` | quy tắc *n* của `dart tools/arch_check/check.dart` — CI Gate 1 |
  | `analyzer` | `flutter analyze`, 0 issue kể cả info — CI Gate 2 |
  | `test (<file>)` | một test thất bại khi có vi phạm — CI Gate 3 |
  | `CI gate N` | một bước của `.github/workflows/pr_quality_check.yml`: 1 arch_check + `tools/test` · 2 analyze · 3 test từng package · 4 đồng bộ catalog · 5 docs_check |
  | `CI barrel gate` | bước "Barrels match the generator" — barrel của platform khớp với những gì generator viết |
  | `CI unused-deps step` | `dart tools/unused_checker/check_unused_packages.dart`, bước cuối của job `quality` |
  | `CI build` / `CI platforms` | job debug APK / boot test trên web và Linux mỗi PR (`platforms_full.yml` cho phần còn lại) |
  | `boot` | `AppProfile.validate` (lỗi P01–P05) dừng app khi khởi động, và smoke test hỏi cùng câu đó qua `checkDeclaredStarts` |
  | `docs_check` | Gate 5 — đường dẫn trong tài liệu tồn tại, đối xứng en ↔ vi, trích dẫn RULE-ID |
  | `review` | không có gì tự động — reviewer giữ nó bằng [`04_review_checklist.md`](04_review_checklist.md) |

- **Kiểm tra** — một lệnh chạy từ thư mục gốc repository, hoặc `review`.
- **Chi tiết** — mục bên dưới giải thích quy tắc.

### 01–09 · Phân tầng và phụ thuộc

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-01 | Không package `platform/*` nào import (trong `lib/` hay `test/`) hoặc khai báo (`dependencies:`, `dev_dependencies:`) một package nằm dưới `modules/` | Platform là vòng trong cùng; một cạnh hướng ra ngoài khiến module không thể gỡ | arch_check R1 | `dart tools/arch_check/check.dart` | [§1](#1-hướng-phụ-thuộc) |
| RULE-02 | Platform gồm năm package, mỗi thư mục nhóm một package — `platform_core` (`platform/core`), `platform_infra`, `platform_notifications`, `platform_ui`, `platform_shell` — và `dependencies:` của chúng theo hướng nhóm ở §1 | Mỗi nhóm thay thế được độc lập | arch_check R11 | `dart tools/arch_check/check.dart` | [§1](#1-hướng-phụ-thuộc) |
| RULE-03 | Domain là Dart thuần: `lib/src/domain/**` của module (và `lib/domain.dart` của `platform_core`) chỉ import file domain của chính nó, `package:platform_core/domain.dart`, thư viện `dart:` mà VM có, và package hosted không gắn với Flutter cũng không phải transport / persistence (`dio`, `retrofit`, `drift`, `http`); test domain dùng `package:test` | Domain sống lâu hơn các lựa chọn framework | arch_check R2 (import dưới `lib/`), review (test) | `dart tools/arch_check/check.dart` | [§2](#2-module-và-khả-năng-gỡ-bỏ) |
| RULE-04 | Trong một module, hướng là `Feature → Domain ← Data`: `src/feature/` không import `src/data/`, `src/data/` không import `src/feature/`, `src/api/` không import `src/{domain,data,feature}`. Module khác chỉ được với tới qua `lib/<id>.dart` công khai của nó, và chỉ từ `src/feature/` | Module giữ được tính sở hữu độc lập và gỡ được | arch_check R3, arch_check R2 (phía domain) | `dart tools/arch_check/check.dart` | [§2](#2-module-và-khả-năng-gỡ-bỏ) |
| RULE-05 | Mọi module gỡ được: trong `apps/*` chỉ `lib/di/injection.dart` import module; không package platform nào import module | Một import kiểu thất bại lúc biên dịch, trước khi `getItOrNull` kịp giúp | arch_check R10, arch_check R1 | `dart tools/arch_check/check.dart` | [§2](#2-module-và-khả-năng-gỡ-bỏ) |
| RULE-06 | Mọi import `package:` dưới `lib/` được khai báo trong `dependencies:` của package đó (không chỉ `dev_dependencies`); phụ thuộc đã khai báo mà không ai import thì bị xoá | Một `package_config.json` dùng chung che giấu import chưa khai báo cho tới khi tách package | arch_check R5 (chưa khai báo), CI unused-deps step (không dùng) | `dart tools/arch_check/check.dart` · `dart tools/unused_checker/check_unused_packages.dart` | [§1](#1-hướng-phụ-thuộc) |
| RULE-07 | **Đã ngừng.** Package kernel Dart thuần đã gộp vào `platform_core`; điểm vào Dart thuần của nó, `lib/domain.dart`, do RULE-03 giữ | — | — (từng là arch_check R9, đã ngừng) | — | [§1](#1-hướng-phụ-thuộc) |
| RULE-08 | Contract của `platform_core` (`platform/core/lib/src/contracts/`) trung lập với sản phẩm: không kiểu nào của module, contract mang kiểu giá trị riêng (`SessionPrincipal`), trả về `Widget` thuần và ưu tiên `sealed class` của Dart 3 hơn Freezed | Một kiểu module trong hub khiến mọi bên dùng phụ thuộc vào module đó | arch_check R1 (platform không thể import module), review | `dart tools/arch_check/check.dart` | [§10](#10-giao-tiếp-giữa-các-module) |
| RULE-09 | Hằng số công khai của package nằm trong thư mục `utils/` (route `*_path.dart`, key `*_storage_keys.dart`, endpoint `*_api_constants.dart`, hoặc cả hai trong một `<owner>_constants.dart`) dạng `UPPER_SNAKE_CASE`; design token ở `styles/`; không có tệp hằng số dùng chung giữa các module | Mỗi hằng số có đúng một chủ | arch_check R4 (một `static const` công khai ngoài `utils/` / `styles/`), review | `dart tools/arch_check/check.dart` | [§3](#3-hằng-số-và-storage) |

### 10–19 · Dependency injection

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-10 | Controller của màn hình (Provider, Bloc, Cubit) là factory `@injectable`; chỉ controller toàn app — `ThemeProvider`, `LanguageProvider`, `DeeplinkProvider`, `AuthProvider` — là `@lazySingleton` | GetIt không bao giờ giải phóng singleton — lần vào sau dùng lại state cũ | review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-11 | Chỉ constructor injection — không `getIt<T>()` trong ViewModel, Bloc, Repository, UseCase hay widget; nơi tra cứu là `build` của route module (RULE-21) và code ghép nối của shell; widget có thể lấy contract tuỳ chọn (RULE-12) bằng `getItOrNull` / `getAllOrEmpty` | Phụ thuộc luôn hiển thị và thay được bằng fake | review | review | [guides/05_di](../guides/05_di.md) |
| RULE-12 | Contract chỉ được hiện thực dưới `modules/` (contract của `platform_core` hoặc kiểu trong `lib/src/api/` của module) được lấy ngoài module của nó bằng `getItOrNull` / `getAllOrEmpty` + fallback — không bao giờ `getIt` / `getAll`, không bao giờ là tham số constructor bắt buộc của lớp injectable ngoài module | `getIt` ném lỗi khi không có gì đăng ký; gỡ module làm app sập | arch_check R8 | `dart tools/arch_check/check.dart` | [§2](#2-module-và-khả-năng-gỡ-bỏ) |
| RULE-13 | Một `@Singleton` eager không bao giờ phụ thuộc vào kiểu do module DI chạy sau đăng ký — dùng `@LazySingleton`. Thứ tự là thứ tự trong `apps/<id>/lib/di/injection.dart` | GetIt ném `"<Type> is not registered"` khi boot; `flutter analyze` không thấy được | test (`apps/*/test/di_smoke_test.dart`), CI gate 3 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§4](#4-thứ-tự-đăng-ký-di) |
| RULE-14 | Interface thứ hai trên cùng một hiện thực được bind qua `@module` (`ISessionState` và `ISessionRefreshListenable` ← `AuthProvider`, trong `modules/auth/lib/src/feature/di/auth_di_module.dart`) | GetIt tra theo đúng kiểu, không theo supertype — lookup âm thầm trả về `null` | review | review | [§10](#10-giao-tiếp-giữa-các-module) |
| RULE-15 | Mọi package mà app ghép vào khai báo `@InjectableInit.microPackage()` tại `lib/di/module.dart`, kể cả khi nó không đăng ký gì (tham số duy nhất được phép: `ignoreUnregisteredTypesInPackages: ['firebase_core']` của `platform_notifications`) | `injection.dart` ghép một package qua `di/module.module.dart` được sinh ra của nó | analyzer (`injection.dart` import `module.module.dart`, tệp chỉ tồn tại khi có marker), CI build | `dart run build_runner build --workspace` | [§4](#4-thứ-tự-đăng-ký-di) |
| RULE-16 | Việc ghép nối được sửa tay và ngắn gọn: app ghép một package qua path dependency trong `pubspec.yaml`, một import `di/module.module.dart` của package và một dòng `ExternalModule(...)` trong `lib/di/injection.dart`; module generator và `remove_sample` sửa các chỗ này giúp bạn. Thứ tự của `_modulesBefore` / `_modulesAfter` có ý nghĩa (RULE-13) | Một nơi duy nhất liệt kê app gồm những gì, theo thứ tự boot | test (`apps/*/test/di_smoke_test.dart`), arch_check R10 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§4](#4-thứ-tự-đăng-ký-di) |

### 20–29 · Routing, điều hướng và ranh giới module

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-20 | Không bao giờ sửa `app_router.dart` để thêm route: đóng góp `IFeatureRouteModule` / `INavDestinationModule` / `IAppEntryLocation` qua DI | Router được lắp từ DI, nên module vẫn gỡ được | review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-21 | Controller được tạo tại route (`build` của `*_route_module.dart`); `Page` không bao giờ tự bọc mình trong `BlocProvider` / `ChangeNotifierProvider` khác | Bọc hai lần tạo hai controller; UI đọc nhầm cái | review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-22 | Điều hướng sang module khác đi qua navigator của chủ sở hữu trong `lib/src/api/navigators/` (export bởi `lib/<id>.dart`, hiện thực trong `src/feature/routing/`), lấy bằng `getItOrNull`; không bao giờ hardcode path hay `GoRouter.of(context).go(...)` vào module khác; shell dùng `ISignInLocation` / `IPostSignInLocation` | Path của route là chi tiết riêng của chủ sở hữu | arch_check R3 (import), arch_check R8 (lookup), review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-23 | `BuildContext` được truyền từ nơi gọi UI — không bao giờ đọc từ biến toàn cục như `NavigatorKeys.*.currentContext` | Context toàn cục sống lâu hơn widget của nó | review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-24 | Một mối quan tâm UI có ranh giới cho mỗi module; `dashboard` chỉ là khung; `INavDestinationModule` chỉ cho đích chính, với `order` duy nhất | Một module gom các màn hình không liên quan thì không thể gỡ riêng | review | review | [§7](#7-routing-và-vòng-đời-controller) |
| RULE-25 | Nhu cầu giữa các module dùng một trong sáu mô hình ở §10; hành động UI đi qua `I*ActionHandler` trong `lib/src/api/actions/` của chủ sở hữu (hiện thực trong `src/feature/handlers/`) — không dùng cho điều hướng thuần hay logic domain | Liên kết rõ ràng và một chiều | review | review | [§10](#10-giao-tiếp-giữa-các-module) |

### 30–39 · UI, bố cục responsive, bản địa hoá và trợ năng

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-30 | Mọi kích thước được scale qua `BuildContext` (`context.w/h/sp/r`, `context.edgeInsets`, token): không số thô trong layout, không `16.w` trần; trong hàm async đọc giá trị trước `await` đầu tiên | Chỉ việc đọc qua context mới rebuild khi xoay, chia màn hình và đổi kích thước | arch_check R7 (dạng trần), arch_check R20 (số thô trong constructor được liệt kê), review (phần còn lại) | `dart tools/arch_check/check.dart` | [§8](#8-ui-responsive) |
| RULE-31 | Widget tái sử dụng của `platform_ui` dùng tham số như nhận được và chỉ scale hằng số của chính nó; token đã scale không bao giờ scale lại | Scale hai lần — hoặc không lần nào — là lỗi layout âm thầm | review | review | [§8](#8-ui-responsive) |
| RULE-32 | Layout được chọn theo lớp kích thước cửa sổ (`context.windowSizeClass`, `context.adaptive`, `AdaptiveLayout`) — không bao giờ theo `Platform.is*`, model thiết bị hay `shortestSide` tự chế | Một thiết bị hiển thị nhiều kích thước cửa sổ | review, arch_check R17 (fork `Platform.is*` / `kIsWeb`, RULE-82) | `dart tools/arch_check/check.dart` | [§8](#8-ui-responsive) |
| RULE-33 | Màu, kiểu chữ, khoảng cách và bo góc lấy từ design token (`context.colors`, `AppTextStyles.*(context)`, `AppSpacing` / `AppRadius`); con số thay đổi trong hằng `raw*` | Một chỗ để đổi thương hiệu; sáng/tối miễn phí | arch_check R20 (số thô), review | `dart tools/arch_check/check.dart` | [guides/11_design_system](../guides/11_design_system.md) |
| RULE-34 | Mọi chữ người dùng thấy đều được dịch: ARB của module trong `assets/language/` của nó, đăng ký qua `IFeatureLocalization` — không bao giờ sửa `app_material_wrapper.dart` của shell; chuỗi toàn cục chỉ ở design system của `platform_ui`. `AppFailure.message` là chữ cho lập trình viên: màn hình ánh xạ `code` của failure sang chuỗi đã dịch | Delegate thu thập từ DI giữ module gỡ được | arch_check R21 (mọi locale có các key của `en.arb`), review (việc chuỗi có được dịch hay không) | `dart tools/arch_check/check.dart` | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |
| RULE-35 | Key ARB là `lowerCamelCase` | `gen-l10n` chép key thành getter, và code sinh ra không được analyze | arch_check R21 | `dart tools/arch_check/check.dart` | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |
| RULE-36 | Mỗi dialog và bottom sheet là một lớp widget riêng (`*_dialog.dart` → `…Dialog`, `*_bottom_sheet.dart` → `…BottomSheet`), không bao giờ là cây inline trong builder của `showDialog` / `showModalBottomSheet` | Tái sử dụng, test và review được | review | review | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |
| RULE-37 | Asset riêng của module nằm trong `assets/` của module; `assets/` của `platform_ui` chỉ chứa asset toàn cục (logo, icon, font) và chuỗi toàn cục | Một kho asset chung ràng buộc mọi module | review | review | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |
| RULE-38 | Chữ theo cỡ chữ của hệ điều hành: không bao giờ `withNoTextScaling` hay `TooltipVisibility(visible: false)` (shell giới hạn tỉ lệ ở `DisplayProfile.textScaleMax`, mặc định 2.0, không bao giờ dưới 2.0), không bao giờ khung chữ cao cố định; nút chỉ có icon mang `tooltip`, ảnh có ý nghĩa mang `semanticLabel` | Người thị lực kém và người dùng trình đọc màn hình | test (`platform/shell/test/shell/accessibility_test.dart`, `modules/auth/test/feature/login_page_test.dart`, `modules/dashboard/test/feature/dashboard_text_scale_test.dart`), analyzer (const assert trên `textScaleMax`), review (màn hình khác) | `cd platform/shell && flutter test test/shell/accessibility_test.dart` | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |
| RULE-39 | Vùng chạm ít nhất 48 × 48 dp (`kMinInteractiveDimension`); phía đầu/cuối dùng `edgeInsetsDirectional`, không `left` / `right` vật lý | Trợ năng vận động; ngôn ngữ phải-sang-trái | test (`platform/ui/test/ui_kit/default_sizes_test.dart`, `accessibility_states_test.dart`, `modal_overlay_test.dart`, `platform/ui/test/design_system/palette_contrast_test.dart`), review (widget khác) | `cd platform/ui && flutter test test/ui_kit test/design_system` | [§9](#9-bản-địa-hoá-dialog-và-trợ-năng) |

### 40–49 · Domain, data, storage, database và network

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-40 | Data source nằm trong `data_sources/remote/` và `data_sources/local/` — không bao giờ `datasources/` | Một quy ước cho mọi module | arch_check R14 | `dart tools/arch_check/check.dart` | [§5](#5-domain-và-data) |
| RULE-41 | Data source trả về Model (wrapper duy nhất: `BaseEntity<T>`), không bao giờ Entity hay kiểu sinh ra (row Drift được chuyển đổi ở ranh giới); Model hiện thực `BaseModel<E>` với `.toEntity()` | Kiểu transport và persistence ở lại trong `src/data/` | review | review | [§5](#5-domain-và-data) |
| RULE-42 | `RepositoryImpl` kế thừa `BaseRepository` và bọc công việc trong `execute()` / `executeSync()`; tầng data không bao giờ ném lỗi lên UI — nó trả `Result.failure(AppFailure)` | Lỗi đi qua ranh giới dưới dạng giá trị | review | review | [§5](#5-domain-và-data) |
| RULE-43 | Lỗi được phân loại bằng `ErrorHandler.handleError(e)` — không bao giờ tự chế `AppFailure.fromException()`; một họ exception mới đăng ký `ErrorClassifier` | Lỗi không phân loại rơi về mã 9999, "Unknown error occurred" | review | review | [§5](#5-domain-và-data) |
| RULE-44 | Storage của `platform_infra` không định nghĩa key: mỗi chủ sở hữu khai báo `StorageValue<T>` riêng, key lấy từ `utils/` của nó (RULE-09), không bao giờ trao nó cho package khác (hãy công bố interface — trong contract của `platform_core` khi trung lập với sản phẩm, như `IThemeStorage`; trong `lib/src/api/` của chủ sở hữu khi thuộc về module), và chọn `secure` cho token/PII, `pref` cho cài đặt | Một đối tượng key dùng chung cho phép mọi package đọc dữ liệu của package khác | review | review | [§3](#3-hằng-số-và-storage) |
| RULE-45 | Chủ sở hữu storage là singleton (`@singleton` / `@lazySingleton` / `@Singleton(as:)`) với `@PostConstruct(preResolve: true)` — không bao giờ `@injectable` | Factory trao ra cache rỗng; getter âm thầm trả về `null` | review | review | [§3](#3-hằng-số-và-storage) |
| RULE-46 | Module cần SQL khai báo database Drift riêng (bảng, DAO là `part of` nó) trên tầng database của `platform_infra`; không có `AppDatabase` dùng chung | Drift gắn bảng lúc biên dịch — một database chung sở hữu mọi bảng | review | review | [guides/07_database](../guides/07_database.md) |
| RULE-47 | Migration được đăng ký theo kiểu database của nó — `@LazySingleton(as: IDatabaseMigration<YourDatabase>)` — và lệnh mở `@preResolve` của database mang `@Order(1)` | Đăng ký không có kiểu sẽ không bao giờ được thu thập; bước đó âm thầm không chạy | review | review | [guides/07_database](../guides/07_database.md) |
| RULE-48 | SSL pinning là một quyết định rõ ràng theo flavor trong `AppProfile.sslPinning`: `SslPinning.pinned('<leaf>', '<backup>')` (ít nhất hai pin — leaf và dự phòng; trên Windows, macOS và Linux khoá của leaf phải nằm trong đó) hoặc `SslPinning.disabled('<reason>')`; flavor không có quyết định trên nền tảng có thể pin (mọi nền tảng trừ web) dừng boot (P04). Pin áp dụng cho mọi host mà isolate chính với tới qua `dart:io`. Quyết định `disabled` không phải là pin: `TEMPLATE PLACEHOLDER` của template cho staging và prod phải được thay trước khi phát hành | Lưu lượng không pin phải là một quyết định, không phải tai nạn | boot (P04), analyzer (const assert của `PinnedSsl` / `DisabledSsl`), test (`platform/core/test/common/pin_policy_matrix_test.dart`, `platform/core/test/common/ssl_pinning_enforcement_test.dart`, smoke test của mỗi app qua `checkDeclaredStarts`) | `cd platform/core && flutter test test/common/pin_policy_matrix_test.dart` | [guides/08_networking](../guides/08_networking.md) |
| RULE-49 | Entity là Freezed với `const Class._()`; use case là `@injectable`, làm một việc và trả về `Result<T>` | Một bề mặt domain bất biến, đồng nhất | review | review | [§5](#5-domain-và-data) |

### 50–59 · Quản lý state

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-50 | Màn hình BLoC dùng `BaseBloc` + event Freezed (`BaseCubit` chỉ khi không cần event); màn hình Provider kế thừa `BaseProvider<T>` và dùng `executeOperation` | Một mẫu cho mỗi thư viện state | review | review | [§6](#6-bloc-và-state) |
| RULE-51 | Lớp con event Freezed là private (`= _HomeProfileStarted`), và Bloc dùng `part` / `part of` cho `<name>_event.dart`, `<name>_state.dart` và `<name>_bloc.freezed.dart` | Event là API riêng của Bloc | review | review | [§6](#6-bloc-và-state) |
| RULE-52 | Mọi handler `on<Event>` là `async` và nhận `(event, emit)` — không bao giờ closure đồng bộ gọi công việc async không await | Nếu không: "emit was called after an event handler completed normally" | arch_check R18, review (handler khai báo ở tệp khác) | `dart tools/arch_check/check.dart` | [§6](#6-bloc-và-state) |
| RULE-53 | State `BlocViewState<T>` chốt `Result` của use case thì làm qua `emitResult` (`BlocResultMixin` / `CubitResultMixin`); state ánh xạ từ stream thì emit thủ công; code generic ghi rõ đối số kiểu (`BlocViewState<T>.loading()`, không bao giờ `const BlocViewState.loading()`) | State `const` trong helper `<T>` là `BlocViewState<Never>` và không bao giờ so sánh bằng | review | review | [§6](#6-bloc-và-state) |
| RULE-54 | State dùng chung giữa các module được chia sẻ qua interface `Stream` / `ValueListenable` trung lập, không bao giờ qua instance Bloc hay Provider; chủ sở hữu đăng ký lớp cụ thể `@singleton` và bind interface (RULE-14) | Các module dùng thư viện state khác nhau vẫn tách rời | review | review | [§10](#10-giao-tiếp-giữa-các-module) |

### 60–69 · Test, log và báo lỗi

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-60 | Test nằm trong `test/` của chính package (của module thì trong `test/{domain,data,feature}/`); code Flutter dùng `flutter_test`, code Dart thuần (domain, `tools`) dùng `package:test` | CI Gate 3 tự tìm mọi thư mục `test/` | CI gate 3 (tìm kiếm; thất bại nếu không thấy gì), review | `cd <package> && flutter test` | [§11](#11-test-log-và-lỗi) |
| RULE-61 | Fake viết tay — không mockito, không mocktail | Không sinh code cho test; fake mô tả contract của nó | review | `grep -rnE "mockito\|mocktail" --include=pubspec.yaml .` (rỗng) | [§11](#11-test-log-và-lỗi) |
| RULE-62 | Widget test có scale bọc widget được test trong `ResponsiveInit` | `ResponsiveScope.of` assert thay vì âm thầm dùng giá trị chưa scale | test (assert làm test thất bại) | `cd <package> && flutter test` | [§11](#11-test-log-và-lỗi) |
| RULE-63 | Mỗi app giữ `test/di_smoke_test.dart`: nó boot đồ thị DI thật cho mọi nền tảng profile khai báo trừ web (boot test chứng minh web, RULE-83) × mọi flavor, dựng mọi lazy singleton và factory `@injectable`, và hỏi `checkDeclaredStarts` xem mọi nền tảng và flavor có khởi động được không; plugin bị chạm trong lúc DI có test double ở đó | Bắt lỗi thứ tự DI và đăng ký thiếu trước khi thiết bị gặp | test (`apps/*/test/di_smoke_test.dart`), CI gate 3 | `cd apps/mobile && flutter test test/di_smoke_test.dart` | [§11](#11-test-log-và-lỗi) |
| RULE-64 | Thay đổi một công cụ gate (`arch_check`, `docs_check`, `dependency_sync`, `composer`, các generator, …) thêm vào `tools/test/` trường hợp lẽ ra đã bắt được lỗi | Gate không có test sẽ mục âm thầm | review (CI gate 1 chạy `tools/test`; không gì kiểm tra việc đã thêm case) | `cd tools && dart test` | [§11](#11-test-log-và-lỗi) |
| RULE-65 | Chẩn đoán lúc chạy đi qua `DynamicLogger.log`, không bao giờ `print` hay `debugPrint`; công cụ CLI ghi bằng `stdout.writeln` / `stderr.writeln` | `print` lọt vào log bản release và không lọc được | analyzer (`avoid_print`), arch_check R19 | `flutter analyze` · `dart tools/arch_check/check.dart` | [§11](#11-test-log-và-lỗi) |
| RULE-66 | Bí mật không bao giờ được commit (tệp env prod, keystore release và API key nằm trong gitignore; keystore duy nhất được theo dõi là khoá dev công khai `apps/mobile/android/keystore-dev.jks`) và không bao giờ được log (header `Authorization` / `Cookie` và trường thông tin đăng nhập bị che; log mạng chỉ chạy khi `kDebugMode`) | Lịch sử git và log thiết bị bị lộ | `.gitignore`, test (`platform/infra/test/network/logging_interceptor_test.dart`), review | review | [§11](#11-test-log-và-lỗi) |
| RULE-67 | Báo crash và lỗi được cắm vào bằng cách đăng ký `IErrorReporter` (và tuỳ chọn `IAnalytics`) trong app — không bao giờ tự gán `FlutterError.onError` / `PlatformDispatcher.instance.onError` (`runShellApp` sở hữu và nối chuỗi chúng) | Ghi đè một handler làm rơi các handler khác | review | review | [§11](#11-test-log-và-lỗi) |

### 70–79 · Công cụ, vệ sinh repository và tài liệu

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-70 | `flutter analyze` báo 0 issue — kể cả info — với `strict-casts`, `strict-inference`, `strict-raw-types` và các lint bổ sung | Kiểu chặt bắt được điều review bỏ sót | analyzer, CI gate 2 | `flutter analyze` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-71 | Không `// ignore:` / `// ignore_for_file:` trong Dart viết tay và không `analysis_options.yaml` riêng của package; tệp gốc chỉ tắt lint kèm chú thích giải thích lý do; deprecation được migrate, không bị bịt | Một suppression che lỗi thật tiếp theo | arch_check R13, review (thay đổi `analysis_options.yaml` gốc) | `dart tools/arch_check/check.dart` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-72 | Không script PowerShell (`.ps1`): viết công cụ `.dart` đa nền tảng; `.sh` / `.bat` chỉ khi Dart không làm được | Execution policy của Windows chặn `.ps1` | arch_check R12 | `dart tools/arch_check/check.dart` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-73 | Lệnh được viết không có tiền tố `fvm`; công cụ gọi shell phát hiện FVM qua `tools/shared/toolchain.dart` | `.fvmrc` không có nghĩa là đã cài `fvm` | review | review | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-74 | Phiên bản phụ thuộc chỉ nằm trong `pubspec_dependencies.yaml` và đến các package qua `dart tools/dependency_sync.dart` | Một catalog, không lệch phiên bản giữa package | CI gate 4 | `dart tools/dependency_sync.dart --check` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-75 | Mỗi package platform có một barrel được sinh, `lib/<package>.dart` (`platform_core` có thêm `lib/domain.dart` viết tay); `lib/<id>.dart` của module là API công khai viết tay, chỉ export `src/api/`; không barrel theo thư mục; không ai tự thêm `export` vào barrel được sinh; trong một package, tệp import tệp cụ thể, không bao giờ barrel của chính nó | Generator thay mọi `export`; module chỉ phơi bày contract của nó | CI barrel gate, analyzer (`prefer_relative_imports`), arch_check R3 (module khác chỉ qua `lib/<id>.dart`), review | `dart tools/barrel_generator/generate.dart platform/<group>/lib` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-76 | Tệp sinh ra (`*.g.dart`, `*.freezed.dart`, `*.module.dart`, `*.config.dart`, `gen/`) không bao giờ được commit hay sửa tay; sinh code là `dart run build_runner build --workspace`, không `-d` | Lần chạy sau xoá mất chỗ sửa | `.gitignore`, arch_check R6, review | `dart run build_runner build --workspace` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-77 | Analyze sạch không phải là build: thay đổi DI, phụ thuộc hay di chuyển kiểu kết thúc bằng build debug APK; kiểu mà code sinh ra dùng được import từ nơi thật của nó, không qua re-export giới hạn bằng `show` | Analyze loại trừ code sinh ra | CI build, CI platforms (RULE-83), review | `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev` | [§12](#12-công-cụ-sinh-code-và-barrel) |
| RULE-78 | Tên theo [`02_naming.md`](02_naming.md): package platform là `platform_<group>`, package module là id của nó; hậu tố tệp (`_page`, `_provider`, `_bloc`, `_usecase`, `_entity`, `i_<name>_repository`, `_repository_impl`, …); tiền tố `I` đánh dấu interface, không bao giờ lớp cụ thể | Tên nói lên tệp là gì | arch_check R15 (tiền tố `I`), review | `dart tools/arch_check/check.dart` | [02_naming](02_naming.md) |
| RULE-79 | Tài liệu thay đổi trong cùng PR với code, ở `docs/en` **và** `docs/vi` cùng hình dạng; mọi đường dẫn repo được nhắc tới đều tồn tại; quy tắc được phát biểu một lần — tại đây — và được trích ở nơi khác dưới dạng `RULE-NN` | Tài liệu lệch dạy sai mẫu | docs_check (CI gate 5), review | `dart tools/docs_check/check.dart` | [CONTRIBUTING § 5](../../../CONTRIBUTING.md#5-documentation-contract) |

### 80–89 · App

| ID | Quy tắc | Vì sao | Thực thi bởi | Kiểm tra | Chi tiết |
|---|---|---|---|---|---|
| RULE-80 | Mọi thứ riêng của app nằm trong `apps/<id>/`: `lib/app/app_profile.dart` (app là gì — id, tên, flavor, nền tảng, env, pin — và shell hành xử thế nào: display, router, locale, theme, network), `lib/app/app_hooks.dart` (code tại các điểm boot cố định), `lib/di/injection.dart` (những gì nó ghép). Package platform không bao giờ hardcode giá trị mà một app có thể muốn khác | App thứ hai phải khác được mà không sửa `platform/` | analyzer (const assert của profile), boot (P01–P05), test (`apps/*/test/di_smoke_test.dart`), review | `cd apps/mobile && flutter test` | [§13](#13-app) |
| RULE-81 | **Đã ngừng.** Capability của app không còn: contract tuỳ chọn của shell mà app không cung cấp thì đơn giản là không được đăng ký, và shell dùng fallback (`getItOrNull`, RULE-12) | — | — (từng là composer verify và arch_check R16, cả hai đã bỏ) | — | [§13](#13-app) |
| RULE-82 | Khác biệt nền tảng là quyết định của app, đọc từ `PlatformFacts`; `Platform.is*`, `kIsWeb`, `defaultTargetPlatform`, `TargetPlatform.*` và import có điều kiện (`if (dart.library.…)`) chỉ xuất hiện trong `resolveAppPlatform()` và các vị trí của `kPlatformForkAllowList`, mỗi chỗ có lý do; thư viện chỉ-native (`dart:ffi`, `package:drift/native.dart`, `package:sqlite3/sqlite3.dart`, `package:path_provider/path_provider.dart`) chỉ được import trong `lib/` có thể chạy web bởi đích native của một import có điều kiện nằm trong allow-list | Một chỗ để làm đúng chốt chặn web; import chỉ-native làm hỏng build web trong khi analyze vẫn sạch | arch_check R17, R22 | `dart tools/arch_check/check.dart` | [§13](#13-app) |
| RULE-83 | Mọi nền tảng app khai báo đều tái tạo được và boot được: runner của nó được commit (`android/`, `ios/` của mobile) hoặc được `composer runners` sinh ra vì `.gitignore` của app liệt kê `/<platform>/` (không bao giờ commit); mỗi app giữ `integration_test/boot_test.dart`, chạy `main()` và thất bại nếu `debugBootStage()` không đạt `BootStage.shown`, và flavor `dev` với `env.dev` của nó | Build không phải boot: một bản build web từng biên dịch sạch mà hiện trang trắng | CI platforms (`pr_quality_check.yml` cho web và Linux, `platforms_full.yml` cho phần còn lại) | `dart tools/composer/composer.dart runners --app admin && cd apps/admin && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` | [§13](#13-app) |

### Thêm hoặc thay đổi một quy tắc

1. Thêm một hàng trong khoảng phù hợp với id trống kế tiếp. Quy tắc đã ngừng giữ hàng của nó, đánh dấu **Đã ngừng**.
2. Ghi rõ cái gì thực thi nó. Nếu không có gì tự động, ghi `review`.
3. Giải thích nó trong một mục bên dưới hoặc trong guide, và liên kết từ **Chi tiết**.
4. Sao chép hàng sang [`docs/en/reference/01_rules.md`](../../en/reference/01_rules.md). Nếu quy tắc hay bị vi phạm, thêm id của nó vào bảng quy tắc hàng đầu trong `CLAUDE.md`.

---

## 1. Hướng phụ thuộc

Sổ đăng ký: RULE-01 · RULE-02 · RULE-06 · RULE-07.

Phụ thuộc hướng vào trong: app → module → platform. **Không package platform nào phụ thuộc vào module** (R1), nên module nào cũng xoá được. Trong `platform/`, mỗi thư mục là một package và R11 giữ hướng này (chỉ `dependencies:`; dev dependency không bao giờ được phát hành):

| Nhóm (thư mục) | Package | Được phụ thuộc vào |
|---|---|---|
| `platform/core` | `platform_core` | không gì cả — lá |
| `platform/infra` | `platform_infra` | core |
| `platform/notifications` | `platform_notifications` | core, infra |
| `platform/ui` | `platform_ui` | core, infra |
| `platform/shell` | `platform_shell` | core, infra, notifications, ui |

`platform_core` chứa các kiểu nền của domain (`Result`, `AppFailure`, `BaseEntity`, `UseCase`, được `lib/domain.dart` export cho domain của module), kernel (`ErrorHandler`, kiểu profile, helper getIt), contract của shell và `BaseRepository`. Quy tắc Dart thuần mà RULE-07 từng giữ cho package kernel riêng nay là RULE-03 trên `lib/domain.dart`.

Mọi import `package:` dưới `lib/` được khai báo trong `dependencies:` (R5); bước kiểm tra phụ thuộc không dùng bắt chiều ngược lại.

```bash
dart tools/arch_check/check.dart                        # R1, R5, R11
dart tools/unused_checker/check_unused_packages.dart    # declared, never imported
```

---

## 2. Module và khả năng gỡ bỏ

Sổ đăng ký: RULE-03 · RULE-04 · RULE-05 · RULE-12.

Một module là một package, `modules/<id>`, tên `<id>`. Các tầng của nó là thư mục:

| Thư mục | Chứa | Được import |
|---|---|---|
| `lib/<id>.dart` | API công khai: chỉ export `src/api/` | — |
| `lib/src/api/` | navigator, action handler, interface storage mà module khác dùng | `platform_core`, Flutter, package pub — không gì trong `src/{domain,data,feature}` của chính nó |
| `lib/src/domain/` | entity, interface repository, use case, params | domain của chính nó, `package:platform_core/domain.dart` (R2) |
| `lib/src/data/` | model, `data_sources/`, hiện thực repository | domain, platform — không bao giờ `src/feature/` |
| `lib/src/feature/` | page, `provider/` hoặc `bloc/`, `routing/`, `localization/` | domain, api, platform, `lib/<id>.dart` của module khác — không bao giờ `src/data/` |

Module khác chỉ được với tới qua `package:<other>/<other>.dart`, và chỉ từ `src/feature/` (R3). Trong app, chỉ `lib/di/injection.dart` import module (R10): bất kỳ import nào khác sẽ khiến app không biên dịch được ngay khi module bị gỡ.

Những gì shell hoặc module khác lấy từ một module có thể vắng mặt, nên được lấy theo kiểu tuỳ chọn (R8):

| Lookup | Khi không có gì được đăng ký |
|---|---|
| `getAllOrEmpty<T>()` | danh sách rỗng |
| `getItOrNull<T>()` | `null` |
| `getIt<T>()` / `getAll<T>()` | **ném lỗi** — không dùng cho contract của module |

R8 suy ra tập này từ code: mọi kiểu dưới `platform/core/lib/src/contracts/` hoặc `lib/src/api/` của module mà chỉ được hiện thực dưới `modules/`. Chính module hiện thực có thể lấy contract của nó một cách eager.

**Gỡ một module:** `dart tools/sample_cleanup/remove_sample.dart <id> --apply` xoá `modules/<id>/`, dòng của nó trong `workspace:` gốc, và path dependency, import và dòng `ExternalModule` trong mọi app. Nó từ chối module mà module khác phụ thuộc (onboarding và settings phụ thuộc auth; onboarding phụ thuộc home) trừ khi bạn nêu tên chúng cùng lúc. Sau đó:

```bash
flutter pub get && dart run build_runner build --workspace
dart tools/arch_check/check.dart && flutter analyze
cd apps/mobile && flutter test
```

---

## 3. Hằng số và storage

Sổ đăng ký: RULE-09 · RULE-44 · RULE-45.

**Hằng số.** Hằng số công khai nằm trong thư mục `utils/` của package sở hữu nó (R4), trong lớp có constructor private và thành viên `UPPER_SNAKE_CASE`. Design token (`AppSpacing`, `AppRadius`, `AppTextStyles`, …) ở `platform/ui/lib/src/design_system/styles/` — đó là chủ ý.

| Loại | Ví dụ |
|---|---|
| Path route | `modules/home/lib/src/feature/utils/home_path.dart` |
| Key storage | `platform/shell/lib/src/adapters/utils/theme_storage_keys.dart` |
| Endpoint API (+ key) | `modules/auth/lib/src/data/utils/auth_constants.dart` |

```dart
// modules/auth/lib/src/data/utils/auth_constants.dart
class AuthStorageKeys {
  AuthStorageKeys._();

  static const String TOKEN = 'token';
}
```

**Storage.** `platform_infra` cung cấp cơ chế (`StorageManager`, `StorageValue<T>`) và không key nào. Chủ sở hữu khai báo giá trị của mình, key lấy từ `utils/` của nó, dưới dạng singleton được nạp lúc khởi động:

```dart
// modules/auth/lib/src/data/data_sources/local/auth_local_data_source.dart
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
```

Chủ sở hữu storage `@injectable` sẽ tạo cache mới, rỗng mỗi lần inject: getter trả về `null`, âm thầm. Dùng `StorageType.secure` cho token và PII, `StorageType.pref` cho cài đặt. Hướng dẫn đầy đủ: [`../guides/06_storage.md`](../guides/06_storage.md).

---

## 4. Thứ tự đăng ký DI

Sổ đăng ký: RULE-13 · RULE-15 · RULE-16.

`lib/di/injection.dart` của mỗi app là một danh sách ngắn viết tay. Các package đăng ký theo thứ tự:

1. `_modulesBefore`: `PlatformCorePackageModule`, `PlatformInfraPackageModule`;
2. đăng ký trong `lib/` riêng của app (ví dụ `FirebaseOptions` của mobile);
3. `_modulesAfter`: `PlatformNotificationsPackageModule` (chỉ mobile), `PlatformShellPackageModule`, `PlatformUiPackageModule`, rồi mỗi module một `<Module>PackageModule`.

Có hai ràng buộc thật: `shell` trước `ui` (`ThemeProvider` inject `IThemeStorage`, do shell đăng ký), và `notifications` sau app (`PushNotificationService` là eager và inject `FirebaseOptions` của app). Một `@Singleton` eager cần kiểu được đăng ký sau phải là `@LazySingleton`.

Mọi package được ghép khai báo `@InjectableInit.microPackage()` tại `lib/di/module.dart`; build_runner viết `lib/di/module.module.dart` bên cạnh, và `injection.dart` import tệp đó. Thêm module bằng tay là ba chỗ sửa — path dependency trong `pubspec.yaml` của app, import, dòng `ExternalModule(...)` — module generator làm giúp bạn.

`flutter analyze` không thấy được lỗi thứ tự. Smoke test boot đồ thị:

```bash
cd apps/mobile && flutter test test/di_smoke_test.dart
grep -rn -A4 "gh.singleton" platform/*/lib/di/module.module.dart modules/*/lib/di/module.module.dart   # eager registrations
```

---

## 5. Domain và data

Sổ đăng ký: RULE-03 · RULE-40 · RULE-41 · RULE-42 · RULE-43 · RULE-49.

- **Domain** (`lib/src/domain/`): `entities/` (Freezed, `const Class._()`), `params/`, `repositories/` (interface), `usecases/` (`@injectable`, trả về `Result<T>`). Không Flutter, không Dio, không Drift — R2 đọc mọi import.
- **Data** (`lib/src/data/`): `data_sources/remote/` và `data_sources/local/` (R14), `models/`, `repositories_impl/`. Data source trả về Model — không bao giờ Entity, không bao giờ row Drift (`modules/cache/lib/src/data/models/cache_entry_model.dart` là ranh giới đó). `RepositoryImpl` kế thừa `BaseRepository` và bọc công việc trong `execute()`; lỗi đi qua `ErrorHandler.handleError(e)`; UI nhận `Result.failure(AppFailure)`, không bao giờ exception.

---

## 6. BLoC và state

Sổ đăng ký: RULE-50 · RULE-51 · RULE-52 · RULE-53.

- Lớp con event là private: `const factory HomeProfileEvent.started() = _HomeProfileStarted;`, với `part` / `part of` (`modules/home/lib/src/feature/bloc/home_profile_bloc.dart`).
- Mọi handler là `async (event, emit)`. Closure đồng bộ khởi động công việc async sẽ trả về ngay, và `emit` muộn sẽ ném lỗi.
- Hai kiểu state: `ViewState` cho Provider (`platform/ui/lib/src/provider/base/view_state_model.dart`) và `BlocViewState<T>` cho BLoC (`platform/ui/lib/src/bloc/bloc_view_state.dart`). `BaseBloc` / `BaseCubit` rỗng; mix in `BlocResultMixin<T>` / `CubitResultMixin<T>` và gọi `emitResult` để chốt một `Result`.

---

## 7. Routing và vòng đời controller

Sổ đăng ký: RULE-10 · RULE-20 · RULE-21 · RULE-22 · RULE-23 · RULE-24.

Không bao giờ sửa `platform/shell/lib/src/shell/navigation/app_router.dart` để thêm route. Module đăng ký một contract của `platform_core`:

| Contract | Mục đích |
|---|---|
| `IFeatureRouteModule` | route dạng stack |
| `INavDestinationModule` | một tab chính, sắp theo `order` duy nhất |
| `IAppEntryLocation` | nơi lần mở đầu tiên bắt đầu |
| `IDashboardRouteModule` | chỉ khung dashboard |

Điều hướng vào module khác đi qua navigator của nó (`modules/home/lib/src/api/navigators/home_navigator.dart`), lấy bằng `getItOrNull`. Shell dùng `ISignInLocation` / `IPostSignInLocation`. Truyền `BuildContext` của nơi gọi; không bao giờ `NavigatorKeys.*.currentContext`.

Controller màn hình là `@injectable` và được tạo trong `build` của route. `Page` không bao giờ tự bọc mình trong provider thứ hai — UI sẽ đọc một controller không ai điều khiển.

---

## 8. UI responsive

Sổ đăng ký: RULE-30 · RULE-31 · RULE-32.

Mọi kích thước đi qua `BuildContext`: `context.w(x)`, `context.h(x)`, `context.sp(x)`, `context.r(x)`. `context.h(16)` đăng ký theo dõi `ResponsiveScope`, nên rebuild khi xoay, chia màn hình hay đổi kích thước; `16.h` trần chỉ có thể đọc biến toàn cục và trở nên lỗi thời. `platform_ui` không cung cấp extension `num` nào, và R7 từ chối mọi extension như thế ở bất kỳ đâu.

```dart
SizedBox(height: context.h(16))   // not SizedBox(height: 16) — R20
```

- Token cũng nhận context: `AppSpacing.lg(context)`, `AppTextStyles.bodyMediumStyle(context)`; con số của chúng nằm trong hằng `raw*`.
- Trong hàm `async`, đọc từ context trước `await` đầu tiên.
- Widget tái sử dụng dùng tham số như nhận được; nơi gọi lo việc scale.
- Mặc định kích thước không tăng trên tablet (`ScaleBounds.downOnly()`); app tự chọn bật theo lớp cửa sổ trong profile ([design system](../guides/11_design_system.md)).
- Chọn layout theo lớp cửa sổ (`context.windowSizeClass`, `context.isExpandedOrWider`, `AdaptiveLayout`), không bao giờ theo thiết bị.

---

## 9. Bản địa hoá, dialog và trợ năng

Sổ đăng ký: RULE-34 · RULE-35 · RULE-36 · RULE-37 · RULE-38 · RULE-39.

- **Chuỗi.** Module sở hữu `assets/language/{en,vi}.arb` và `l10n.yaml` ở thư mục gốc của nó (output `lib/src/feature/gen/language`), đăng ký `IFeatureLocalization`, và đọc `context.l10nAuth.someKey`. Shell thu thập delegate bằng `getAllOrEmpty`. Chuỗi toàn cục nằm trong `platform_ui` (`platform/ui/assets/language/`). Key là `lowerCamelCase`; mọi locale có các key của `en.arb` (R21).
- **Failure.** Màn hình hiện chuỗi chọn theo `failure.code` (`context.l10n.failureMessage(code)`), không bao giờ `AppFailure.message`.
- **Dialog.** Mỗi dialog hay sheet một lớp widget, ví dụ `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart`.
- **Trợ năng.** Chữ theo cỡ chữ hệ điều hành tới `DisplayProfile.textScaleMax`; khung chữ lớn theo chữ; nút chỉ có icon có `tooltip`; vùng chạm ít nhất 48 dp; padding đầu/cuối dùng `context.edgeInsetsDirectional`.

```bash
cd platform/shell && flutter test test/shell/accessibility_test.dart
cd platform/ui && flutter test test/ui_kit test/design_system
```

---

## 10. Giao tiếp giữa các module

Sổ đăng ký: RULE-08 · RULE-14 · RULE-25 · RULE-54.

| # | Nhu cầu | Cơ chế |
|---|---|---|
| 1 | Logic nghiệp vụ | use case trong module sở hữu |
| 2 | Hạ tầng | một dịch vụ platform (`platform_infra`, …) |
| 3 | State dùng chung | contract `Stream` / `ValueListenable` trung lập, đăng ký kép |
| 4 | Tuỳ chọn UI (theme, locale) | contract storage của `platform_core`, shell hiện thực |
| 5 | Widget của module khác | interface builder trong `lib/src/api/` của chủ sở hữu |
| 6 | Hành động UI của module khác | `I*ActionHandler` trong `lib/src/api/actions/` của chủ sở hữu |

Đăng ký kép: chủ sở hữu đăng ký lớp cụ thể, rồi bind từng interface trong một `@module` — GetIt tra theo đúng kiểu, không theo supertype:

```dart
// modules/auth/lib/src/feature/di/auth_di_module.dart
@module
abstract class AuthDiModule {
  @lazySingleton
  ISessionState bindISessionState(AuthProvider provider) => provider;
  // …
}
```

Contract của `platform_core` giữ trung lập (RULE-08): chúng khai báo kiểu giá trị riêng (`SessionPrincipal`), trả về `Widget` thuần, và dùng `sealed class` thay vì Freezed.

---

## 11. Test, log và lỗi

Sổ đăng ký: RULE-60 · RULE-61 · RULE-62 · RULE-63 · RULE-64 · RULE-65 · RULE-66 · RULE-67.

CI Gate 3 chạy `flutter test` trong mọi thư mục có `pubspec.yaml` và `test/` (trừ `tools/` — nó chạy ở Gate 1). Fake viết tay. Widget có scale được bọc trong `ResponsiveInit`.

| Test | Giữ điều gì |
|---|---|
| `apps/<id>/test/di_smoke_test.dart` | Đồ thị DI thật boot được cho mọi nền tảng khai báo trừ web × mọi flavor; mọi lazy singleton và factory dựng được; `checkDeclaredStarts` rỗng (RULE-13, RULE-48, RULE-63) |
| `apps/<id>/integration_test/boot_test.dart` | `main()` trên thiết bị đạt `BootStage.shown` (RULE-83) |
| `platform/shell/test/shell/accessibility_test.dart` | Tooltip vẫn là nhãn ngữ nghĩa; tỉ lệ chữ được truyền qua (RULE-38) |
| `tools/test/` | mọi công cụ gate, trong workspace dùng một lần (RULE-64) |

**Log.** `DynamicLogger.log`, không bao giờ `print` (R19). `LoggingInterceptor` chỉ chạy ở debug và che thông tin đăng nhập. Tệp env prod, khoá release và API key nằm trong gitignore; `env.dev` và `env.stg` không chứa bí mật và được theo dõi.

**Lỗi.** `runShellApp` (`platform/shell/lib/src/shell/bootstrap.dart`) cài zone handler, `FlutterError.onError` và `PlatformDispatcher.instance.onError`, và gửi mỗi lỗi tới `IErrorReporter` của app nếu có đăng ký. Để thêm Crashlytics hay Sentry, đăng ký `@LazySingleton(as: IErrorReporter)` trong app. Một họ exception mới đăng ký `ErrorClassifier` bằng `ErrorHandler.registerClassifier`.

---

## 12. Công cụ, sinh code và barrel

Sổ đăng ký: RULE-70 · RULE-71 · RULE-72 · RULE-73 · RULE-74 · RULE-75 · RULE-76 · RULE-77.

- **Analyzer.** Một `analysis_options.yaml` gốc: `strict-casts`, `strict-inference`, `strict-raw-types`, cộng `unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `avoid_dynamic_calls`, `empty_catches`. 0 issue, kể cả info. Không `// ignore:`.
- **FVM là tuỳ chọn.** Viết lệnh trần; công cụ phát hiện FVM qua `tools/shared/toolchain.dart`.
- **Phiên bản** chỉ trong `pubspec_dependencies.yaml`, rồi `dart tools/dependency_sync.dart`.
- **Sinh code.** `dart run build_runner build --workspace` (không `-d`); tệp sinh ra nằm trong gitignore.
- **Barrel.** Mỗi package platform có một barrel được sinh, `lib/<package>.dart`. `tools/workspace_setup/configure.dart` sinh lại chúng sau khi sinh code; CI thất bại khi barrel đã commit khác đi. Sau khi thêm, đổi tên hay xoá tệp dưới `lib/` của platform, chạy `dart tools/barrel_generator/generate.dart platform/<group>/lib`. Module không có barrel được sinh: `lib/<id>.dart` của nó được viết tay và chỉ export `src/api/`.
- **Analyze không phải build.** Code sinh ra bị loại khỏi analyze, nên thay đổi DI hay di chuyển kiểu kết thúc bằng build debug APK. Import kiểu mà code sinh ra dùng từ nơi thật của nó, không qua re-export giới hạn bằng `show`.

```bash
dart run build_runner build --workspace
flutter analyze
cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

`dart tools/workspace_setup/configure.dart --stub-firebase` viết tệp Firebase chỉ-để-biên-dịch cho checkout không có dự án Firebase.

---

## 13. App

Sổ đăng ký: RULE-80 · RULE-81 · RULE-82 · RULE-83.

App nói nó là gì trong ba tệp:

| Tệp | Chứa |
|---|---|
| `lib/app/app_profile.dart` | `const AppProfile`: id, tên, flavor, nền tảng (mỗi cái một `PlatformFacts`: splash, push, deep link, secure storage, hướng màn hình, cửa sổ), quy tắc env, SSL pinning; tuỳ chọn `display`, `router`, `locale`, `theme`, `network` |
| `lib/app/app_hooks.dart` | `const ShellHooks`: code tại các điểm boot cố định |
| `lib/di/injection.dart` | các package nó ghép, theo thứ tự |

`main.dart` truyền chúng cho `runShellApp(profile:, hooks:, configureDependencies:)`. Lúc boot profile được kiểm tra (P01 nền tảng chưa khai báo, P02 flavor chưa khai báo, P03 key env bắt buộc bị rỗng, P04 không có quyết định pin, P05 có cửa sổ mà thiếu hook) và dừng lại, nêu tên vấn đề. Package platform giữ cơ chế và giá trị mặc định; nó không bao giờ sở hữu giá trị riêng của app.

Không còn khai báo capability (RULE-81, đã ngừng): contract tuỳ chọn mà không ai đăng ký thì đơn giản là vắng mặt, và shell dùng fallback.

**Fork theo nền tảng** (RULE-82). Fork chính sách duy nhất là `resolveAppPlatform()`. Mọi `Platform.is*`, `kIsWeb` hay `if (dart.library.…)` khác cần một mục kèm lý do trong `tools/arch_check/platform_forks.dart` (R17). Thư viện chỉ-native nằm sau một import có điều kiện trong allow-list, như `platform/infra/lib/src/database/database_connection_factory.dart` (R22).

**Runner** (RULE-83). Runner hoặc được commit (`android/` và `ios/` của mobile) hoặc được sinh: `.gitignore` của app liệt kê `/web/`, `/linux/`, … và `composer runners` viết chúng bằng `flutter create` cộng một bộ patch. Runner được sinh không có flavor native; truyền `--dart-define=APP_FLAVOR=<f>`.

**Boot test** (RULE-83). `debugBootStage()` báo `shown` khi `RootApp` đã mount và frame tới được engine. `integration_test/boot_test.dart` của mỗi app chờ trạng thái đó. CI boot web và Linux mỗi PR và các nền tảng khác trong `platforms_full.yml`.

```bash
dart tools/composer/composer.dart runners --app <id>
cd apps/<id> && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

Cách làm (nền tảng, flavor, pin, locale, hook, app thứ ba): [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

---

## Bảng tra quy tắc → lệnh

| Kiểm tra | Lệnh |
|---|---|
| Phân tầng, import, vệ sinh (R1–R8, R10–R15, R17–R22) | `dart tools/arch_check/check.dart` |
| Phụ thuộc không dùng | `dart tools/unused_checker/check_unused_packages.dart` |
| Lệch catalog phiên bản | `dart tools/dependency_sync.dart --check` |
| Phân tích tĩnh | `flutter analyze` |
| Thứ tự và đăng ký DI | `cd apps/<id> && flutter test test/di_smoke_test.dart` |
| Barrel platform khớp generator | `dart tools/workspace_setup/configure.dart`, rồi `git status` |
| Đường dẫn tài liệu, đối xứng en ↔ vi, RULE-ID | `dart tools/docs_check/check.dart` |
| Code sinh ra biên dịch được | `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev` |
| Một nền tảng đã khai báo boot được | `cd apps/<id> && flutter test integration_test/boot_test.dart -d <device> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` |

---

**Tiếp theo:** [`02_naming.md`](02_naming.md) · [`03_tooling.md`](03_tooling.md) · [`04_review_checklist.md`](04_review_checklist.md)
