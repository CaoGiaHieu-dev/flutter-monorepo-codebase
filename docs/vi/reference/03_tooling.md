<!-- translated-from: docs/en/reference/03_tooling.md@b90bd5c -->
# Tham khảo công cụ

**Trang này trả lời:** chạy script nào, với đối số gì, mã thoát nghĩa là gì, và CI gate nào chạy nó?

Mọi công cụ nằm trong `tools/`, là Dart thuần (trừ bản kiểm tra 16 KB) và chạy từ **thư mục gốc repository**. Công cụ phát hiện FVM qua `tools/shared/toolchain.dart` (RULE-73) và in bằng `stdout.writeln` / `stderr.writeln` (RULE-65). Ghi chú dài hơn cho từng công cụ: [`tools/README.md`](../../../tools/README.md).

Mã thoát: `0` thành công, `1` kiểm tra thất bại hoặc không làm được việc, `64` đối số sai (không ghi gì). Các script `unused_checker` riêng lẻ dùng `2` cho "có phát hiện".

---

## Vấn đề → công cụ

| Vấn đề | Lệnh |
|---|---|
| Clone mới, nối mọi thứ lại | `dart tools/workspace_setup/configure.dart` (`--stub-firebase` khi không có dự án Firebase) |
| Kiểm tra quy tắc phân tầng | `dart tools/arch_check/check.dart` |
| Kiểm tra tài liệu còn mô tả đúng cây thư mục | `dart tools/docs_check/check.dart` |
| Đã sửa một công cụ gate | `cd tools && dart test` |
| Tạo module | `dart tools/module_generator/generate.dart <name> --sm <provider\|bloc\|none> --route <stack\|tab\|none>` |
| Gỡ một module (mẫu hay không) | `dart tools/sample_cleanup/remove_sample.dart <module>...` (chạy thử), rồi `--apply` |
| Tạo app | `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>]` |
| Sinh runner web / desktop mà `.gitignore` của app liệt kê | `dart tools/composer/composer.dart runners --app <id>` (`--force` sau khi nâng Flutter) |
| Chứng minh một nền tảng đã khai báo boot được | `cd apps/<id> && flutter test integration_test/boot_test.dart -d <device> --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev` |
| Đã thêm, đổi tên hay xoá tệp dưới `lib/` của platform | `dart tools/barrel_generator/generate.dart platform/<group>/lib` |
| Đổi phiên bản phụ thuộc | sửa `pubspec_dependencies.yaml`, rồi `dart tools/dependency_sync.dart` |
| Asset, tệp, bản dịch, package chết | `dart tools/unused_checker/check_script.dart` |
| Cái gì đã cũ trên pub.dev | `dart tools/check_outdated.dart` |
| Độ phủ test theo package | `flutter test --coverage` từng package, rồi `dart tools/coverage_report/report.dart` |
| Firebase cho dev / staging / prod | `dart tools/firebase/firebase_config.dart --app mobile` |
| Màn hình splash và icon app | `dart tools/theme_generator/theme_setting.dart --app mobile` |
| Kiểm tra trang 16 KB của Android 15+ | `./tools/android_compliance/16kb_check.sh <apk>` |
| Review bằng AI một thay đổi | `dart tools/code_review/code_review.dart --changed` |

## Tổng quan CI gate

`.github/workflows/pr_quality_check.yml`, job `quality`, theo thứ tự này. Pipeline đầy đủ: [`../operations/01_cicd.md`](../operations/01_cicd.md).

| Gate | Lệnh | Chặn merge? |
|:--|:--|:--|
| 1 | `dart tools/arch_check/check.dart`, rồi `cd tools && dart test` | Có |
| — | `dart tools/workspace_setup/configure.dart --stub-firebase`, rồi kiểm tra lệch barrel (RULE-75) | Có |
| 2 | `flutter analyze` | Có |
| 3 | `flutter test --coverage` trong mọi package có `test/`, rồi `dart tools/coverage_report/report.dart` | Test có; độ phủ không |
| 4 | `dart tools/dependency_sync.dart --check` | Có |
| 5 | `dart tools/docs_check/check.dart` | Có |
| — | `dart tools/unused_checker/check_unused_packages.dart` | Có |
| — | `dart tools/composer/composer.dart matrix pr`, rồi job `platforms`: boot test của mỗi app trên web và Linux (RULE-83) | Có |

Các job sau `quality`: `generator-smoke` và `generator-smoke-compose` (sinh module và một app, rồi analyze, test và boot chúng), `platforms`, và `build` (debug APK, RULE-77). macOS, Windows, iOS và Android boot trong `platforms_full.yml`.

---

## `arch_check`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/arch_check/check.dart` | Kiểm tra quy tắc R1–R8, R10–R15, R17–R22 trên import, pubspec, tên tệp và mã nguồn | `0` sạch · `1` có vi phạm · `64` mọi đối số trừ `--help` | 1 |
| `dart tools/arch_check/check.dart --help` | Mô tả từng quy tắc | `0` | — |

Quy tắc → hàng trong sổ đăng ký: R1 RULE-01 · R2 RULE-03 · R3 RULE-04 · R4 RULE-09 · R5 RULE-06 · R6 RULE-76 · R7 RULE-30 · R8 RULE-12 · R10 RULE-05 · R11 RULE-02 · R12 RULE-72 · R13 RULE-71 · R14 RULE-40 · R15 RULE-78 · R17 RULE-82 (fork theo nền tảng, allow-list trong `tools/arch_check/platform_forks.dart`) · R18 RULE-52 · R19 RULE-65 · R20 RULE-30 / RULE-33 · R21 RULE-34 / RULE-35 · R22 RULE-82. R9 và R16 đã ngừng. Không cần sinh code và chạy trong vài giây.

## `module_generator`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/module_generator/generate.dart <name> [--sm provider\|bloc\|none] [--route stack\|tab\|none] [--no-ui] [--apps <id,id>] [--no-build]` | Viết `modules/<name>/` (một package: `lib/<name>.dart`, `lib/di/module.dart`, `lib/src/{api,domain,data,feature}/`, test), thêm nó vào `workspace:` gốc và vào `pubspec.yaml` và `injection.dart` của mỗi app, rồi `pub get`, `gen-l10n` và `build_runner` | `0` · `1` module đã tồn tại, hoặc một bước build thất bại (tệp vẫn được giữ; phần còn lại được in ra) · `64` đối số sai | các job `generator-smoke` |

- Mặc định: `--sm provider`, `--route stack`, mọi app. `--route tab` tạo một `INavDestinationModule`. `--no-ui` chỉ viết domain và data.
- Test của module được sinh chạy qua ngay khi sinh. Ví dụ từng bước: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md).

## `sample_cleanup`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/sample_cleanup/remove_sample.dart --list` | Mọi module, mô tả của nó và các module phụ thuộc vào nó | `0` | — |
| `dart tools/sample_cleanup/remove_sample.dart <module>...` | Chạy thử: thư mục sẽ xoá và tệp sẽ sửa | `0` · `1` một module mà module khác vẫn phụ thuộc · `64` cờ không biết | — |
| `dart tools/sample_cleanup/remove_sample.dart <module>... --apply` | Xoá `modules/<module>/`, dòng của nó trong `workspace:` gốc, và path dependency, import và dòng `ExternalModule` trong mọi app | như trên | — |

Nêu tên các module phụ thuộc cùng lúc (onboarding và settings phụ thuộc auth; onboarding phụ thuộc home). Sau đó: `flutter pub get`, `dart run build_runner build --workspace`, arch_check, analyze và test của mỗi app. `docs_check` báo các tham chiếu vào module mẫu đã gỡ ở mức INFO, không phải thất bại.

## `composer`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/composer/composer.dart new <id> --platforms <a,b> [--modules <x,y>] [--name "<Name>"]` | Tạo `apps/<id>/` từ `tools/composer/app_template/` (profile, hook, `injection.dart`, smoke test và boot test) và thêm nó vào `workspace:` gốc; không sinh runner | `0` · `1` bị từ chối (id đã có, module hay nền tảng không biết), không ghi gì · `64` đối số sai | `generator-smoke-compose` |
| `dart tools/composer/composer.dart runners [--app <id>] [--platform <a,b>] [--org <domain>] [--force] [--offline]` | Sinh runner cho mọi nền tảng có dòng `/<platform>/` trong `.gitignore` của app: `flutter create` trong thư mục tạm, chép thư mục nền tảng vào, `pub get`, rồi một bộ patch cố định (entitlement mạng cho macOS; trên Linux liên kết `gcc_s` trước `flutter`, cách vòng qua lỗi engine của Flutter 3.50.3; `sqlite3.wasm` và `drift_worker.js` cho app web có database) | `0` · `1` một bước thất bại · `64` đối số sai | `configure.dart` (bước cuối) |
| `dart tools/composer/composer.dart matrix pr\|full` | Một dòng JSON: các hàng CI boot (`pr`: web và Linux mỗi app; `full`: Android, iOS, Windows, macOS) | `0` · `64` không phải `pr` hay `full` | các job `platforms` |

`runners` không ghi gì hai lần: runner đã có chỉ được patch; `--force` sinh lại nó. Runner được commit (`android/`, `ios/` của mobile) đơn giản là không được liệt kê trong `.gitignore`. Công thức: [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

## `barrel_generator`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/barrel_generator/generate.dart platform/<group>/lib` | Viết barrel duy nhất của package platform, `lib/<package>.dart`, export mọi thư viện dưới `lib/`, rồi `dart format` nó | `0` · `1` sinh hoặc format thất bại · `64` không phải `lib/` của package | Kiểm tra lệch barrel sau `configure.dart` |

Chạy nó sau `build_runner` / `gen-l10n` (thư viện được sinh có trên đĩa cũng được export). Nó thay mọi `export` trong barrel. `lib/<id>.dart` của module được viết tay; đừng chạy generator trên module (RULE-75).

## `docs_check`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/docs_check/check.dart` | Mọi đường dẫn repo trong backtick và liên kết tương đối trong mọi `*.md` tồn tại; đối xứng en ↔ vi (heading mỗi cấp, khối code, hàng bảng); mọi `RULE-NN` có trong sổ đăng ký | `0` · `1` tham chiếu chết, lệch đối xứng hoặc RULE-ID không biết · `64` đối số sai | 5 |
| `dart tools/docs_check/check.dart --stale-translations` | Liệt kê tệp `docs/vi` chậm hơn bản tiếng Anh | `0` (tham khảo) | — |
| `dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md` | Đóng dấu bản dịch đã đồng bộ (commit bản tiếng Anh trước) | `0` | — |

Đường dẫn có đoạn `<placeholder>` chỉ được kiểm tra tới placeholder. Đường dẫn vắng mặt hợp lệ ghi trong `tools/docs_check/allowlist.txt`, khác biệt hình dạng có chủ ý trong `tools/docs_check/parity_allowlist.txt`, mỗi mục có lý do.

## `dependency_sync`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/dependency_sync.dart` | Ghi phiên bản của catalog vào mọi package, rồi `pub get` | `0` · `1` catalog hay pubspec không hợp lệ, hoặc phụ thuộc hosted không được ghim · `64` | — |
| `dart tools/dependency_sync.dart --check` | Báo lệch, không ghi gì | `0` · `1` có lệch · `64` | 4 |

## `workspace_setup`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/workspace_setup/configure.dart [--stub-firebase] [--no-runners]` | `flutter clean`, `pub get`, `gen-l10n` trong mọi package có `l10n.yaml`, `build_runner`, barrel của platform, rồi `composer runners` | `0` · mã của lệnh thất bại · `64` | Trước Gate 2 |

`--stub-firebase` trước tiên viết tệp Firebase chỉ-để-biên-dịch ở nơi chưa có (CI làm vậy). `--no-runners` bỏ qua runner (build chỉ Android, máy offline).

## `unused_checker`

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/unused_checker/check_script.dart` | Cả bốn kiểm tra, kèm tổng kết | `0` · `1` một kiểm tra thất bại · `64` | — |
| `dart tools/unused_checker/check_unused_packages.dart` | Phụ thuộc đã khai báo mà không bao giờ import (RULE-06) | `0` · `2` có phát hiện · `1` thất bại · `64` | Bước chặn |
| `dart tools/unused_checker/check_unused_assets.dart` | Asset không được tham chiếu | `0` · `2` · `1` · `64` | — |
| `dart tools/unused_checker/check_unused_translate.dart` | Key ARB không bao giờ dùng | `0` · `2` · `1` · `64` | — |
| `dart tools/unused_checker/check_unused_file.dart` | Tệp Dart mồ côi | `0` · `2` · `1` · `64` | — |

Kiểm tra asset, tệp và bản dịch so khớp văn bản, nên thứ được dùng động sẽ là dương tính giả.

## Công cụ khác

| Lệnh | Mục đích | Mã thoát | CI gate |
|:--|:--|:--|:--|
| `dart tools/check_outdated.dart` | Package trong catalog có phiên bản mới hơn; trên terminal, đề nghị nâng | `0` · `1` · `64` | — |
| `dart tools/coverage_report/report.dart [--min <pct>] [--min-package <pct>]` | Độ phủ dòng theo package từ mọi `coverage/lcov.info` | `0` · `1` không có dữ liệu hoặc trượt ngưỡng · `64` | 3 (tham khảo) |
| `dart tools/firebase/firebase_config.dart --app <id>` | `flutterfire configure` theo flavor (tương tác; cần Firebase CLI đã đăng nhập) | `0` · `1` · `64` | — |
| `dart tools/theme_generator/theme_setting.dart --app <id>` | Màn hình splash và icon app, cho app có `android/` và `ios/` | `0` · `1` (tệp được khôi phục) · `64` | — |
| `./tools/android_compliance/16kb_check.sh <apk>` | Tuân thủ trang 16 KB của Android 15+ (có `.bat` bên cạnh cho Windows) | `0` · `1` | — |
| `dart tools/code_review/code_review.dart --changed \| --staged \| --all \| --file <f>` | Review bằng Gemini theo `tools/code_review/review_prompt.md`; cần `GEMINI_API_KEY` | `0` · `1` · `64` | Workflow tham khảo |
| `cd tools && dart test` | Mọi công cụ gate chạy trên workspace dùng một lần (RULE-64) | `0` · `1` | 1 |

---

**Tiếp theo:** [`04_review_checklist.md`](04_review_checklist.md) · [`01_rules.md`](01_rules.md) · [`../getting-started/03_daily_workflow.md`](../getting-started/03_daily_workflow.md)
