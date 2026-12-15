🌍 *Choose Language:* [English](README.md) | [Tiếng Việt](README.vi.md)

# 🏛️ Flutter Monorepo Template
## 🌟 Clean Architecture, Provider và BLoC trên Pub Workspaces — CaoGiaHieu-dev

Một **template monorepo Flutter dùng Pub Workspaces**: Clean Architecture, SOLID và MVVM, hỗ trợ cả **Provider** lẫn **BLoC**, dùng GetIt / injectable cho DI và go_router cho routing. Template có **12 package trong workspace**: năm package `platform/`, bảy module mẫu (mỗi module một package) và hai app. Việc phân tầng được CI cưỡng chế, không chỉ dựa vào review.

**Sáu nền tảng.** Android, iOS, web, macOS, Windows và Linux. `apps/mobile` chạy trên Android và iOS (runner được commit, có native flavor) cùng web và Linux; `apps/admin` chạy trên web, macOS, Windows và Linux. Mọi nền tảng một app khai báo đều phải tái tạo được và phải boot được (RULE-83); xem [`apps/mobile/README.md`](apps/mobile/README.md).

> **Lưu ý về template:** các module có sẵn (auth, cache, home, settings, onboarding, splash, dashboard) là **code mẫu tham khảo**. Hãy sao chép mẫu của chúng hoặc xoá chúng (`remove_sample`); chúng không phải logic sản phẩm. Agent bắt đầu từ [`CLAUDE.md`](CLAUDE.md) (Claude Code) hoặc [`.agents/AGENTS.md`](.agents/AGENTS.md) (công cụ khác).

---

## 🗺️ 1. Kiến trúc

```mermaid
graph TD
    App["Apps<br/>apps/mobile, apps/admin<br/>(composition root)"]
    Mod["Modules<br/>modules/&lt;id&gt; — mỗi module một package<br/>src/feature → src/domain ← src/data"]
    Plat["Platform<br/>platform/ui · shell · notifications · infra · core"]

    App --> Mod
    App --> Plat
    Mod --> Plat
```

- **Hướng phụ thuộc:** `Feature → Domain ← Data` bên trong một module; module chỉ với tới module khác qua `lib/<id>.dart` công khai của module đó, và chỉ từ tầng feature (RULE-04). `platform/*` không bao giờ trỏ vào `modules/` (RULE-01).
- **Các nhóm platform** (RULE-02): `core` không với tới gì; `infra` → `core`; `notifications` → `core`, `infra`; `ui` → `core`, `infra`; `shell` → cả bốn.
- **Domain là Dart thuần** (RULE-03): `platform_core` mở nó qua `package:platform_core/domain.dart` (`Result`, `AppFailure`, `BaseEntity`, `UseCase`), và `lib/src/domain/` của module không import gì khác từ workspace.
- **App** ghép các module. Chỉ `apps/<id>/lib/di/injection.dart` import module (RULE-05), nên có thể xoá bất kỳ module nào mà app vẫn boot (RULE-12).

---

## 📂 2. Cấu trúc thư mục

```text
/ (gốc workspace)
├── apps/
│   ├── mobile/                    # Android, iOS (runner được commit) + web, Linux (được sinh)
│   │   ├── lib/main.dart          # runShellApp(profile:, hooks:, configureDependencies:)
│   │   ├── lib/app/               # app_profile.dart (const AppProfile), app_hooks.dart (const ShellHooks)
│   │   ├── lib/di/injection.dart  # Các package app này ghép, theo thứ tự DI — viết tay
│   │   ├── lib/firebase/          # FirebaseOptions của app (file options bị git bỏ qua)
│   │   ├── test/                  # di_smoke_test.dart và các test kiểm tra boot
│   │   ├── integration_test/      # boot_test.dart — chạy main() đến khi màn hình đầu tiên được vẽ
│   │   ├── test_driver/           # Driver của boot trên web (`flutter drive`)
│   │   └── android/  ios/  fastlane/  env.dev  env.stg
│   └── admin/                     # Web, macOS, Windows, Linux — mọi runner đều được sinh
├── modules/                       # MỘT package cho mỗi module, đặt tên theo id của nó
│   └── <id>/
│       ├── lib/<id>.dart          # API công khai (viết tay; chỉ export src/api/**)
│       ├── lib/di/module.dart     # @InjectableInit.microPackage()
│       ├── lib/src/api/           # Contract cho module khác: navigator, action handler
│       ├── lib/src/domain/        # Dart thuần: entity, interface repository, use case
│       ├── lib/src/data/          # Model, data_sources/{remote,local}, các repository implementation
│       ├── lib/src/feature/       # Page, provider/ hoặc bloc/, routing/, localization/
│       ├── assets/language/       # en.arb, vi.arb
│       └── test/{domain,data,feature}/
├── platform/                      # Hạ tầng — năm package
│   ├── core/                      # platform_core: Result, AppFailure, UseCase, helper getIt, ErrorHandler, contract, AppConfig, BaseRepository
│   ├── infra/                     # platform_infra: Dio + Retrofit, StorageManager, cơ chế database Drift
│   ├── notifications/             # platform_notifications: Firebase messaging, local notification
│   ├── ui/                        # platform_ui: co giãn responsive, design system + l10n toàn cục, UI kit, BaseProvider, BaseBloc
│   └── shell/                     # platform_shell: boot, router, material wrapper, storage adapter
├── tools/                         # Công cụ dòng lệnh — xem tools/README.md
├── docs/                          # Bản en/ và vi/ song song (bắt đầu ở docs/en/README.md), history/
├── .claude/skills/  .agents/      # Công thức tác vụ và điểm vào cho AI agent
├── .github/                       # CI workflow, CODEOWNERS, issue form, PR template
├── assets/branding/               # Ảnh nguồn của launcher icon (theme_generator đọc)
├── fastlane/                      # Fastfile gốc: chạy apps/mobile/fastlane từ thư mục gốc
├── pubspec.yaml                   # Nút workspace duy nhất: workspace: [...]
├── pubspec_dependencies.yaml      # Catalog phiên bản — nơi duy nhất chứa phiên bản (RULE-74)
├── analysis_options.yaml          # Bộ lint duy nhất (RULE-71)
└── CLAUDE.md  CONTRIBUTING.md  SECURITY.md  LICENSE  README.md  README.vi.md
```

Hằng số của module nằm trong thư mục `utils/` của chính nó; design token nằm ở `platform/ui/lib/src/design_system/styles/`.

---

## 🛠️ 3. Công cụ

Chạy từ thư mục gốc repository. Mọi công cụ, tham số và exit code: [`tools/README.vi.md`](tools/README.vi.md).

```bash
dart tools/workspace_setup/configure.dart                 # bản clone mới: pub get, gen-l10n, build_runner, barrel, runner
dart tools/module_generator/generate.dart profile --sm bloc --route tab   # module mới, nối vào mọi app
dart tools/sample_cleanup/remove_sample.dart --list       # xoá module mẫu: thêm <module>... --apply
dart tools/composer/composer.dart new kiosk --platforms android,web   # một app hoàn toàn mới
dart tools/composer/composer.dart runners --app admin     # sinh runner web/desktop bị git bỏ qua
dart tools/arch_check/check.dart                          # các luật phân tầng R1–R22
dart tools/docs_check/check.dart                          # đường dẫn doc, parity en↔vi, RULE-ID
dart tools/dependency_sync.dart --check                   # phiên bản khớp catalog
```

---

## 🏛️ 4. Các quy tắc

Mỗi quy tắc được phát biểu một lần, kèm lý do và cách cưỡng chế, trong [registry quy tắc](docs/vi/reference/01_rules.md#sổ-đăng-ký-quy-tắc). Đây là bản đồ, không phải luật.

1. **Domain** (`lib/src/domain/` của module) — entity, use case, interface repository, `Result<T>`, `AppFailure`. Dart thuần (RULE-03).
2. **Data** (`lib/src/data/`) — hiện thực repository của domain trên `platform_infra` (network, storage, database). Data source trả về model, ánh xạ bằng `.toEntity()`; repository trả `Result.failure`, không bao giờ ném lỗi lên UI (RULE-41, RULE-42).
3. **Feature** (`lib/src/feature/`) — UI và state (Provider hoặc BLoC). Nó nói chuyện với domain chỉ qua use case, và không bao giờ import phần bên trong của module khác (RULE-04).
4. **Platform** (`platform/*`) — chỉ là cơ chế; không bao giờ phụ thuộc vào module (RULE-01).

**Gọi chéo module** đi qua API công khai của chủ sở hữu. Navigator hay action handler là một interface trong `lib/src/api/` của chủ sở hữu, được `lib/<id>.dart` export, hiện thực trong feature của chủ sở hữu, và bên gọi resolve bằng `getItOrNull` (RULE-12, RULE-22, RULE-25):

```text
[onboarding feature]  ──►  HomeNavigator            (modules/home/lib/src/api/navigators/home_navigator.dart)
                                ▲
                                └── HomeNavigatorImpl   (modules/home/lib/src/feature/routing/)
```

---

## 💉 5. Dependency Injection

Mỗi package mà app ghép tự khai báo DI của nó bằng `injectable` (RULE-15):

```dart
// modules/<id>/lib/di/module.dart
@InjectableInit.microPackage()
void initMicroPackage() {}
```

App liệt kê các package trong `apps/<id>/lib/di/injection.dart` — một file thường, viết tay (RULE-16):

```dart
const _modulesBefore = [
  ExternalModule(PlatformCorePackageModule),
  ExternalModule(PlatformInfraPackageModule),
];

const _modulesAfter = [
  ExternalModule(PlatformNotificationsPackageModule), // chỉ mobile
  ExternalModule(PlatformShellPackageModule),
  ExternalModule(PlatformUiPackageModule),
  ExternalModule(AuthPackageModule),
  ExternalModule(HomePackageModule),
  // … một dòng cho mỗi module
];
```

Thứ tự: `_modulesBefore`, rồi các đăng ký trong `lib/` của chính app, rồi `_modulesAfter`. Để thêm module: thêm path dependency vào `pubspec.yaml` của app, import `di/module.module.dart` của nó, thêm một dòng `ExternalModule`. Module generator làm cả ba. Trình tự boot: [`06_app_shell.md`](docs/vi/architecture/06_app_shell.md).

> [!CAUTION]
> **RULE-13** — một `@Singleton` eager không được phụ thuộc vào kiểu được đăng ký sau; nó ném *"not registered"* lúc boot và `flutter analyze` không thấy được. `test/di_smoke_test.dart` của mỗi app boot đồ thị thật cho mọi nền tảng đã khai báo (trừ web) và mọi flavor, rồi nêu tên kiểu bị lỗi.
>
> **RULE-14** — GetIt không resolve supertype: gắn interface thứ hai qua một `@module` (xem `modules/auth/lib/src/feature/di/auth_di_module.dart`).

---

## 🚦 6. Routing

`go_router` với `go_router_builder`. Mỗi module sở hữu route của mình và đóng góp chúng qua DI; route kế thừa `GoRouteDataCustom`. `platform/shell/lib/src/shell/navigation/app_router.dart` không hardcode route nào; nó thu thập:

- `getAllOrEmpty<IFeatureRouteModule>()` — các stack route cấp cao nhất
- `getAllOrEmpty<INavDestinationModule>()`, sắp theo `order` — các nhánh bottom-nav
- `getItOrNull<IDashboardRouteModule>()` — khung dashboard (tuỳ chọn)
- `getItOrNull<IAppEntryLocation>()` — vị trí của lần chạy đầu tiên (tuỳ chọn)
- `getItOrNull<ISessionRefreshListenable>()` — làm mới redirect
- `getItOrNull<ShellHooks>()` — guard `redirect` và navigator observer của app

Shell không giữ kiểu feature nào, nhờ đó mọi module đều gỡ được. Hướng dẫn: [`04_routing.md`](docs/vi/guides/04_routing.md).

**Gỡ một module:** `dart tools/sample_cleanup/remove_sample.dart <module> --apply`, rồi `flutter pub get` và `dart run build_runner build --workspace`. Làm tay: xoá `modules/<id>/`, dòng của nó trong `workspace:` ở gốc, và dependency, import cùng dòng `ExternalModule` trong từng app.

---

## 🚀 7. CI/CD

Mỗi pull request chạy `.github/workflows/pr_quality_check.yml`: `arch_check`, test của các công cụ, setup và codegen, kiểm tra lệch barrel, `flutter analyze`, test từng package, kiểm tra catalog, `docs_check` và kiểm toán dependency không dùng; rồi build APK debug, boot web và Linux của mọi app khai báo chúng, và hai smoke test generator. `platforms_full.yml` boot macOS, Windows, iOS và Android trên `main`, trong merge queue, hằng tuần và khi có nhãn `ci:platforms`. Các lệnh theo thứ tự: [`CONTRIBUTING.md`](CONTRIBUTING.md) § 3. Mô tả đầy đủ: [`01_cicd.md`](docs/vi/operations/01_cicd.md).

Build release đi qua Fastlane từ thư mục gốc:

```bash
bundle install                                                                  # một lần
cp apps/mobile/fastlane/Config.example.yaml apps/mobile/fastlane/Config.yaml    # một lần — thiếu nó các lane sẽ dừng
bundle exec fastlane android build flavor:dev build_type:apk distribute_store:false distribute_firebase:false skip_setup:true change_log:test build_number:1 flutter_version:stable version:1.0.0
```

`Config.yaml` bị git bỏ qua; hãy điền nó trước khi phân phối: [`02_fastlane_release.md`](docs/vi/operations/02_fastlane_release.md). APK nằm ở `apps/mobile/build/app/outputs/flutter-apk/`.

---

## 🚀 8. Phát triển cục bộ

**Yêu cầu:** Flutter >= 3.50.3, Dart >= 3.14.3, JDK 17+, Ruby >= 3.2 (chỉ cho Fastlane), Node.js + một dự án Firebase (chỉ khi cấu hình Firebase thật). FVM là tuỳ chọn.

```bash
dart tools/workspace_setup/configure.dart --stub-firebase   # thiết lập; stub là file Firebase chỉ để biên dịch
cd apps/mobile                                              # thư mục gốc workspace không có android/ hay ios/
flutter run --flavor dev --dart-define-from-file=env.dev
```

- **Cần Firebase để biên dịch.** `apps/mobile/lib/firebase/firebase_module.dart` import ba file `firebase_options_*.dart` bị git bỏ qua. Dùng `--stub-firebase` (như trên, không có push) hoặc `dart tools/firebase/firebase_config.dart --app mobile` cho dự án thật. Xem [`01_setup.md`](docs/vi/getting-started/01_setup.md) § 3.
- **Màn đăng nhập mẫu không đăng nhập được.** `env.dev` để trống `BASE_URL` và repository không kèm backend, nên gửi form sẽ hiện "A network error occurred". Đặt `BASE_URL` trỏ tới server trả lời lời gọi mẫu: [`08_networking.md`](docs/vi/guides/08_networking.md).
- **Sau khi đổi một annotation:** `dart run build_runner build --workspace` (không có `-d`, RULE-76). Sau khi thêm, đổi tên hoặc xoá file trong `platform/*/lib`: `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` (RULE-75).
- **Build APK:** `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`.

> [!WARNING]
> `flutter analyze` bỏ qua file được sinh, nên analyze sạch **không** chứng minh app biên dịch được. Hãy kết thúc thay đổi DI hoặc dependency bằng một APK debug (RULE-77).

File lock được sinh ra và không bao giờ commit; phiên bản chỉ nằm trong `pubspec_dependencies.yaml` và `.fvmrc` (RULE-74). Để đổi tên template (`com.example.codebase`, Apple team ID, handle `@your-org`), xem [`01_setup.md`](docs/vi/getting-started/01_setup.md) § 8.

---

## 📚 Tài liệu

**Bắt đầu tại → [`docs/vi/README.md`](docs/vi/README.md)** *(English: [`docs/en/README.md`](docs/en/README.md))*

| Mục | Trả lời |
|:--|:--|
| [Bắt đầu](docs/vi/getting-started/01_setup.md) | Cài đặt, chạy app, tham quan các package, lệnh hằng ngày, feature đầu tiên |
| [Kiến trúc](docs/vi/architecture/01_overview.md) | Tổng quan, các package platform, domain, data, feature, app shell |
| [Hướng dẫn](docs/vi/guides/01_new_feature.md) | Module mới, quản lý state, routing, DI, storage, database, networking, l10n, design system, ghép app |
| [Quy tắc](docs/vi/reference/01_rules.md) | Registry: mỗi quy tắc một lần dưới dạng `RULE-NN`, kèm lý do và cái cưỡng chế nó |
| [Công cụ](docs/vi/reference/03_tooling.md) | Mọi script trong `tools/`, tham số và exit code |
| [Vận hành](docs/vi/operations/01_cicd.md) | CI workflow, Fastlane, ký, secret |

AI agent bắt đầu từ [`CLAUDE.md`](CLAUDE.md) hoặc [`.agents/AGENTS.md`](.agents/AGENTS.md); công thức tác vụ nằm ở [`.claude/skills/`](.claude/skills/). Repository đã thành hình hiện tại như thế nào (chỉ tiếng Anh): [`docs/history/`](docs/history/restructure-log.md).

---

## 🤝 Đóng góp, bảo mật & giấy phép

| File | Nội dung |
|:--|:--|
| [CONTRIBUTING.md](CONTRIBUTING.md) | Thiết lập, quy ước branch và commit, các kiểm tra trước khi tạo PR |
| [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) | Contributor Covenant 2.1 |
| [SECURITY.md](SECURITY.md) | Phiên bản được hỗ trợ và báo cáo lỗ hổng riêng tư |
| [LICENSE](LICENSE) | Giấy phép BSD 3-Clause |

---
*© CaoGiaHieu-dev. Phát hành theo [Giấy phép BSD 3-Clause](LICENSE).*
