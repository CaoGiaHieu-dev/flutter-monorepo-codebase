🌍 *Choose Language:* [English](README.md) | [Tiếng Việt](README.vi.md)

# 🛠️ Công cụ phát triển

Các công cụ dòng lệnh để thiết lập, sinh mã, kiểm tra và dọn dẹp monorepo này. `tools/` là một thành viên của workspace (package `core_tools`, xem `tools/pubspec.yaml`), nên mọi công cụ chạy được sau lệnh `flutter pub get` ở gốc. **Luôn chạy từ thư mục gốc của repository.**

Bảng một trang (lệnh, mục đích, exit code, cổng CI): [`docs/vi/reference/03_tooling.md`](../docs/vi/reference/03_tooling.md). Mỗi công cụ cũng tự in `--help`.

> **Quy tắc**: công cụ ghi bằng `stdout.writeln()` / `stderr.writeln()`, không bao giờ dùng `print()` (RULE-65). Công cụ gọi `dart` / `flutter` đi qua `tools/shared/toolchain.dart` (tự phát hiện FVM); không bao giờ viết tiền tố `fvm` (RULE-73).

---

## 📁 Cấu trúc thư mục

```text
tools/
├── pubspec.yaml                     # Package core_tools (thành viên workspace)
├── arch_check/                      # Luật phân tầng R1-R22 (Cổng CI 1)
│   ├── check.dart                   # Các luật và --help của chúng
│   ├── dart_source.dart             # Lexer Dart: mọi import/export, comment và chuỗi bị làm trống
│   ├── source_rules.dart            # Các phép quét từ vựng đằng sau R8, R18, R19, R20
│   ├── platform_forks.dart          # Allow-list của R17, mỗi mục kèm lý do
│   └── native_imports.dart          # R22: thư viện chỉ-native nằm sau configurable import
├── composer/                        # App mới, runner của chúng, ma trận boot của CI
│   ├── composer.dart                # new / runners / matrix
│   ├── src/                         # new_app.dart, runners.dart, matrix.dart
│   └── app_template/                # File Mustache mà `composer new` render vào apps/<id>/
├── module_generator/                # CLI tạo module mới
│   ├── generate.dart                # Điểm vào
│   ├── src/module_generator.dart    # Tham số, kiểm tra, ghi file, nối dây, bước build
│   └── templates/                   # Template Mustache (api, common, domain, data, feature)
├── sample_cleanup/
│   └── remove_sample.dart           # Liệt kê và xoá nguyên module
├── workspace_setup/
│   ├── configure.dart               # Script thiết lập bản clone mới
│   └── firebase_stubs.dart          # --stub-firebase: file Firebase chỉ để biên dịch
├── barrel_generator/
│   └── generate.dart                # Ghi barrel duy nhất của một package platform
├── docs_check/                      # Đường dẫn doc, en-vi parity, trích dẫn RULE-ID (Cổng CI 5)
│   ├── check.dart
│   ├── parity.dart  rule_ids.dart  translations.dart
│   ├── allowlist.txt                # Đường dẫn cố ý vắng mặt, mỗi dòng kèm lý do
│   └── parity_allowlist.txt         # Khác biệt hình dạng en/vi có chủ đích, mỗi dòng kèm lý do
├── unused_checker/                  # Package, file, asset, key dịch không dùng
├── code_review/                     # Review bằng Gemini AI (chỉ tham khảo)
├── coverage_report/report.dart      # Coverage theo dòng của từng package từ lcov.info (chỉ tham khảo)
├── firebase/firebase_config.dart    # Cấu hình Firebase theo flavor cho một app
├── theme_generator/theme_setting.dart  # Splash screen và app icon
├── android_compliance/              # Kiểm tra page size 16KB (16kb_check.sh, 16kb_check.bat)
├── dependency_sync.dart             # Catalog phiên bản -> mọi pubspec (Cổng CI 4)
├── check_outdated.dart              # Package catalog đã cũ trên pub.dev
├── shared/                          # app_locator, contract_scan, toolchain (FVM), duyệt workspace
└── test/                            # Test của chính các công cụ (Cổng CI 1)
```

---

## 🚀 Sử dụng nhanh

### 🏗️ Module generator
Một module là **một package**, `modules/<name>`, các tầng là thư mục dưới `lib/src/` và API công khai nằm ở `lib/<name>.dart`.

```bash
dart tools/module_generator/generate.dart profile                        # màn hình Provider + route stack (mặc định)
dart tools/module_generator/generate.dart chat --sm bloc --route tab     # BLoC + tab điều hướng dưới
dart tools/module_generator/generate.dart payment --no-ui                # chỉ domain + data, không màn hình, không route
dart tools/module_generator/generate.dart chat --apps mobile             # chỉ ghép vào mobile
```

| Tuỳ chọn | Giá trị |
|:--|:--|
| `<name>` | `lower_snake_case`; không phải `app` hay `platform*`; không trùng `modules/<name>` có sẵn hay package trong catalog |
| `--sm` | `provider` (mặc định) · `bloc` · `none` |
| `--route` | `stack` (mặc định) · `tab` · `none` |
| `--no-ui` | không có tầng feature: không màn hình, không route, không file ARB |
| `--apps` | id app, ngăn cách bằng dấu phẩy (mặc định: mọi app) |
| `--no-build` | chỉ ghi và nối dây; bỏ qua `pub get`, `gen-l10n` và `build_runner` |

Nó ghi `modules/<name>/` (pubspec, `lib/<name>.dart`, `lib/di/module.dart`, interface repository của domain, repository của data, và với module có UI thì thêm page, controller, localization, route và test), thêm package vào danh sách `workspace:` ở gốc, và trong mỗi app được ghép thì thêm path dependency, import `di/module.module.dart` và một dòng `ExternalModule` vào `lib/di/injection.dart`. Sau đó chạy `flutter pub get`, `gen-l10n` và `build_runner`. Tham số bị từ chối thoát `64`, tên bị từ chối thoát `1`; cả hai trường hợp đều chưa ghi gì. Nếu một bước build lỗi thì module vẫn nằm trên đĩa và các lệnh còn lại được in ra. Một `tab` mới có `order` lớn hơn order cao nhất hiện có 10. Hướng dẫn từng bước: [`01_new_feature.md`](../docs/vi/guides/01_new_feature.md).

### 🧹 Xoá module
```bash
dart tools/sample_cleanup/remove_sample.dart --list           # mọi module và ai phụ thuộc vào nó
dart tools/sample_cleanup/remove_sample.dart auth home        # chạy thử: cái gì sẽ bị xoá hoặc sửa
dart tools/sample_cleanup/remove_sample.dart auth home --apply
```

Nó xoá `modules/<id>/` và bỏ dòng `workspace:` ở gốc, cùng với path dependency, import và mục `ExternalModule` trong mọi app. Nó từ chối module mà module khác còn phụ thuộc (`onboarding` và `settings` cần `auth`; `onboarding` cần `home`) trừ khi bạn gọi tên chúng cùng lúc. Sau đó chạy `flutter pub get`, `build_runner`, `arch_check`, `flutter analyze` và smoke test của từng app. Doc nhắc tới module đã xoá được `docs_check` báo ở mức INFO, không phải lỗi.

### 🧩 Composer (app và runner)
```bash
dart tools/composer/composer.dart new reports --platforms web,windows --modules auth,settings --name "Codebase Reports"
dart tools/composer/composer.dart runners --app admin                      # sinh các runner bị git bỏ qua
dart tools/composer/composer.dart runners --app admin --platform linux --force   # sau khi nâng cấp Flutter
dart tools/composer/composer.dart matrix pr                                # một dòng JSON cho CI
```

- `new <id>` tạo `apps/<id>` (profile, hook, `lib/di/injection.dart`, smoke test và boot test, `env.dev`, `.gitignore`) từ `tools/composer/app_template/` và thêm nó vào workspace gốc. Nó không sinh runner. Sau đó hãy sửa tay `lib/app/app_profile.dart` và `lib/di/injection.dart`.
- `runners` sinh runner của mọi platform có dòng `/<platform>/` trong `.gitignore` của app: `flutter create` trong một thư mục tạm, rồi áp một bộ patch cố định (entitlement mạng cho macOS, liên kết `libgcc_s` trước `flutter` trên Linux, `sqlite3.wasm` và `drift_worker.js` cho app web dùng database). Runner không nằm trong `.gitignore` (`android/` và `ios/` của mobile) không bao giờ bị ghi. `--offline` không gọi mạng. Chạy hai lần thì lần hai không ghi gì. Đây là cách một platform có thể tái tạo được (RULE-83).
- `matrix pr|full` in các dòng boot mà CI dùng: `pr` một dòng cho mỗi app khai báo web hoặc Linux, `full` một dòng cho mỗi app và Android, iOS, Windows hoặc macOS.

Exit `0` xong · `1` một bước lỗi · `64` tham số sai. Các công thức: [`13_app_composition.md`](../docs/vi/guides/13_app_composition.md).

### 🛡️ Kiểm tra kiến trúc (Cổng 1)
```bash
dart tools/arch_check/check.dart          # thoát 1 khi vi phạm
dart tools/arch_check/check.dart --help   # mọi luật, đầy đủ
```
Nó chỉ đọc import và pubspec, không cần codegen, và xong trong vài giây. Tham số nào khác `--help` đều thoát `64`.

| Luật | Điều nó giữ |
|:--|:--|
| R1 | `platform/*` không bao giờ import hay khai báo package dưới `modules/` |
| R2 | Domain là Dart thuần: `lib/src/domain/**` và `lib/domain.dart` của `platform_core` |
| R3 | Trong một module, feature và data không import nhau và `src/api` không import tầng nào khác; module khác chỉ qua `package:<m>/<m>.dart`, và chỉ từ `src/feature` |
| R4 | Hằng số công khai nằm trong `utils/` (`styles/` được miễn) |
| R5 | Mọi package được import đều được khai báo |
| R6 | File tên `*.g.dart` / `*.freezed.dart` / `*.config.dart` / `*.module.dart` mang header của generator |
| R7 | Kích thước responsive đi qua `BuildContext` (`context.w(16)`, không bao giờ `16.w`) |
| R8 | Contract có thể gỡ được resolve bằng `getItOrNull` / `getAllOrEmpty` bên ngoài module của nó |
| R10 | Chỉ `apps/<id>/lib/di/injection.dart` import module |
| R11 | Hướng platform: `core` không với tới gì; `infra` → `core`; `notifications` → `core`, `infra`; `ui` → `core`, `infra`; `shell` → cả bốn |
| R12 | Không có `.ps1` |
| R13 | Không có `// ignore:` / `// ignore_for_file:`; chỉ một `analysis_options.yaml` ở gốc |
| R14 | `data_sources/`, không bao giờ `datasources/` |
| R15 | Tiền tố `I` chỉ đánh dấu interface |
| R17 | Rẽ nhánh platform (`Platform.isX`, `kIsWeb`, `dart.library.…`) chỉ trong allow-list của `platform_forks.dart` |
| R18 | Handler `on<Event>` là `async` |
| R19 | Không `print` / `debugPrint`; dùng `DynamicLogger` |
| R20 | Không số thô cho layout và paint |
| R21 | Mọi file ARB có đúng các key của `en.arb`, ở dạng `lowerCamelCase` |
| R22 | Thư viện chỉ-native (`dart:ffi`, `drift/native`, …) chỉ nằm sau configurable import |

R9 và R16 đã nghỉ hưu. Id trong registry của từng luật nằm ở [`01_rules.md`](../docs/vi/reference/01_rules.md).

### 📚 Docs check (Cổng 5)
```bash
dart tools/docs_check/check.dart                                   # thoát 1 khi có đường dẫn chết, lệch parity hoặc lỗi RULE-ID
dart tools/docs_check/check.dart --verbose                         # kèm khối allowlist để copy-paste
dart tools/docs_check/check.dart --stale-translations              # file vi tụt hậu so với bản en
dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md   # sau khi đồng bộ một file (commit en trước)
```
- **Đường dẫn.** Mọi đoạn trong backtick bắt đầu bằng thư mục cấp cao nhất có thật, và mọi markdown link, đều phải tồn tại. Một đoạn có segment `<placeholder>` là mẫu: chỉ phần trước nó phải tồn tại. Một glob phải khớp ít nhất một thứ.
- **Parity.** `docs/en/<f>.md` và `docs/vi/<f>.md`, cùng `<name>.md` và `<name>.vi.md`, phải có cùng số heading theo từng cấp, khối code và dòng bảng. Khác biệt có chủ đích đặt trong `parity_allowlist.txt`.
- **RULE-ID.** Mọi `RULE-NN` phải là một dòng của registry, định nghĩa một lần, và registry vi định nghĩa cùng các id.
- **Allowlist.** `allowlist.txt` liệt kê đường dẫn vắng mặt đúng đắn, mỗi dòng một đường dẫn kèm lý do: được sinh ra, bí mật, hướng dẫn hoặc placeholder, hay lịch sử (chỉ được nhắc trong `docs/history/`). Còn lại là drift: sửa tài liệu.
- Đường dẫn chết trỏ vào module mẫu đã xoá (`modules/<id>` không còn) được tóm tắt ở mức INFO.

### 📦 Barrel generator (chỉ package platform)
```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
```
Ghi barrel duy nhất của package, `lib/<package_name>.dart`: một `export` cho mọi file Dart dưới `lib/`, đã sắp xếp, rồi `dart format`. Chạy sau khi thêm, đổi tên hoặc xoá file trong `lib/`, và sau `gen-l10n` / `build_runner`, vì thư viện sinh ra có trên đĩa cũng được export. Nó bỏ qua `*.g.dart`, `*.freezed.dart`, file `part of` và đích của configurable import (file chứa directive được export thay thế). Chỉ năm package `platform/` có barrel sinh tự động (RULE-75): `lib/<id>.dart` của module viết tay. CI fail nếu bước barrel làm đổi một file `.dart` đã được track.

### ⚙️ Thiết lập workspace
```bash
dart tools/workspace_setup/configure.dart                  # bản clone mới: mọi thứ
dart tools/workspace_setup/configure.dart --stub-firebase  # + file Firebase chỉ để biên dịch nếu thiếu (CI chạy cái này)
dart tools/workspace_setup/configure.dart --no-runners     # bỏ qua các runner được sinh
```
Theo thứ tự: kích hoạt `flutterfire_cli` (không với `--stub-firebase`), `flutter clean`, `flutter pub get`, `gen-l10n` trong mọi package có `l10n.yaml`, `dart run build_runner build --workspace`, barrel generator cho mọi package `platform/`, rồi `composer runners`. Nó dừng ở lệnh lỗi đầu tiên với exit code của lệnh đó. `--stub-firebase` ghi `firebase_options_<flavor>.dart` cho mỗi flavor và một `google-services.json` cho mỗi flavor Android, chỉ khi chưa có; app biên dịch được nhưng không thứ gì dựa trên Firebase hoạt động.

### 📦 Công cụ phụ thuộc
```bash
dart tools/dependency_sync.dart           # ghi phiên bản của catalog vào mọi pubspec, rồi pub get
dart tools/dependency_sync.dart --check   # chỉ báo drift; thoát 1 khi có drift (Cổng CI 4)
dart tools/check_outdated.dart            # phiên bản mới trên pub.dev; trên terminal, đề nghị nâng catalog
```
`pubspec_dependencies.yaml` là nơi duy nhất chứa phiên bản (RULE-74). `--check` cũng fail với dependency hosted mà catalog không ghim.

### 🧹 Unused checker
```bash
dart tools/unused_checker/check_unused_packages.dart   # khai báo nhưng không import (CI, chặn; RULE-06)
dart tools/unused_checker/check_script.dart            # mọi kiểm tra: package, file, asset, key dịch
```
Mỗi script có `--help`. Kiểm tra file, asset và bản dịch hoạt động theo tham chiếu văn bản, nên báo nhầm với mọi thứ được tham chiếu động. Hãy xác nhận trước khi xoá.

### 🤖 Code review (AI, chỉ tham khảo)
```bash
dart tools/code_review/code_review.dart --changed
dart tools/code_review/code_review.dart --all --focus architecture,security
```
Cần Gemini API key (`--api-key`, `GEMINI_API_KEY`, hoặc `tools/code_review/.gemini_api_key` bị git bỏ qua). Chi tiết: [`code_review/README.vi.md`](code_review/README.vi.md).

### 🔥 Firebase, theme, coverage, Android
```bash
dart tools/firebase/firebase_config.dart --app mobile       # tương tác; cần Firebase CLI đã đăng nhập
dart tools/theme_generator/theme_setting.dart --app mobile  # splash + icon; cần android/ và ios/ của app
dart tools/coverage_report/report.dart                      # sau `flutter test --coverage` trong từng package
dart tools/coverage_report/report.dart --min 60 --min-package 40   # biến nó thành cổng
./tools/android_compliance/16kb_check.sh apps/mobile/build/app/outputs/flutter-apk/app-<flavor>-release.apk
```
`--app` bắt buộc khi workspace có nhiều hơn một app. `firebase_config.dart` cần terminal ở cả stdin và stdout. Bản `.bat` của kiểm tra 16 KB chỉ tìm Git Bash và chạy `.sh`.

---

## ✅ Test cho các công cụ

Mỗi cổng là một trong các script này, và một cổng lặng lẽ thôi fail trông y hệt một PR sạch. `tools/test/` chạy từng công cụ như một subprocess trên một workspace tạm và kiểm tra exit code cùng output. Nó là nửa sau của Cổng CI 1.

```bash
cd tools && dart test                            # toàn bộ bộ test
cd tools && dart test test/arch_check_test.dart  # một công cụ
```

Khi bạn đổi một cổng, hãy thêm ca test lẽ ra đã bắt được lỗi (RULE-64).

---

## 🔑 Yêu cầu

- **Dart SDK** >= 3.14.3 và **Flutter SDK** >= 3.50.3 (`.fvmrc` ghim phiên bản; FVM là tuỳ chọn)
- **Ruby**: chỉ cho Fastlane
- **Gemini API key**: chỉ cho công cụ code review
- **Firebase CLI** (`npm install -g firebase-tools`, rồi `firebase login`): chỉ cho `firebase_config.dart`

---

**Tiếp theo:** [`04_review_checklist.md`](../docs/vi/reference/04_review_checklist.md) · [`01_rules.md`](../docs/vi/reference/01_rules.md) · [`03_daily_workflow.md`](../docs/vi/getting-started/03_daily_workflow.md)
