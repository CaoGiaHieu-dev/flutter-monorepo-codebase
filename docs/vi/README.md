<!-- translated-from: docs/en/README.md@358e85b -->
# Tài liệu

🌍 *Ngôn ngữ:* [English](../en/README.md) | **Tiếng Việt**

Mọi thứ bạn cần để làm việc trong monorepo Flutter này, sắp xếp theo **việc bạn đang muốn làm**. Code mẫu lấy từ một file thì ghi tên file đó, nên bạn mở được bản gốc.

---

## Bắt đầu từ đâu?

| Nếu bạn… | Vào |
|---|---|
| 🚀 **Vừa clone repo** và muốn chạy được app | [`getting-started/`](getting-started/01_setup.md) |
| 🧭 **Muốn hiểu hệ thống** — các tầng, ranh giới, vì sao | [`architecture/`](architecture/01_overview.md) |
| 🔨 **Muốn làm một thứ gì đó** — màn hình, API, bảng dữ liệu | [`guides/`](guides/01_new_feature.md) |
| 📖 **Cần tra nhanh** — quy ước đặt tên, một luật, một lệnh | [`reference/`](reference/01_rules.md) |
| 🚢 **Cần build, ký và phát hành** | [`operations/`](operations/01_cicd.md) |

Mới vào dự án? Đọc theo thứ tự: **`getting-started/01` → `04` (tutorial: module đầu tiên của bạn, từ đầu tới cuối) → `02` → `architecture/01` → guide của thứ bạn đang làm.**

---

## 🚀 Getting started

Từ số 0 đến app chạy được, và nhịp làm việc hàng ngày sau đó.

| Trang | Trả lời |
|---|---|
| [`01_setup.md`](getting-started/01_setup.md) | Cần cài gì, chính xác những lệnh nào đưa tôi từ `git clone` đến app chạy được, và phải đổi tên những gì để nó thành của tôi? |
| [`02_project_tour.md`](getting-started/02_project_tour.md) | Mỗi thư mục để làm gì, package nào sở hữu cái gì, và muốn đổi một thứ thì vào đâu? |
| [`03_daily_workflow.md`](getting-started/03_daily_workflow.md) | Chạy lệnh nào, khi nào? Bỏ qua thì hỏng gì? |
| [`04_first_feature_tutorial.md`](getting-started/04_first_feature_tutorial.md) | Làm sao dựng, test rồi gỡ một module nhỏ từ đầu tới cuối — trong 30 phút, mọi lệnh đều đã kiểm chứng? |

---

## 🧭 Architecture

Hệ thống được bố trí thế nào và vì sao. Đọc để đặt một file mới, hoặc để kiểm tra một `import` có được phép không.

| Trang | Trả lời |
|---|---|
| [`01_overview.md`](architecture/01_overview.md) | Repository được bố trí ra sao — app, module, platform — và cái nào được import cái nào? |
| [`02_core.md`](architecture/02_core.md) | Năm package platform mỗi cái chứa gì, và tôi cần cái nào? |
| [`03_domain.md`](architecture/03_domain.md) | Những gì đặt trong `lib/src/domain/` của một module, vì sao nó là Dart thuần, và `Result<T>` cho ta cái gì? |
| [`04_data.md`](architecture/04_data.md) | `lib/src/data/` của một module hiện thực repository của domain ra sao, và data source không bao giờ được làm gì? |
| [`05_features.md`](architecture/05_features.md) | `lib/src/feature/` của một module được tổ chức ra sao, nó gắn vào shell thế nào, và dùng module khác ra sao? |
| [`06_app_shell.md`](architecture/06_app_shell.md) | Một app boot ra sao, các package của nó được lắp thế nào, và shell làm gì khi thiếu một module? |

---

## 🔨 Guides

Từng bước, có code chạy được. Mỗi guide đi theo **Mục tiêu → Điều kiện cần → các bước → Kiểm tra → Xử lý sự cố → Liên quan**. Phần *vì sao* nằm ở `architecture/`.

| Trang | Trả lời |
|---|---|
| [`01_new_feature.md`](guides/01_new_feature.md) | Làm sao thêm một module mới cùng các màn hình của nó, từ đầu đến cuối — và gỡ một module? |
| [`02_new_domain_data.md`](guides/02_new_domain_data.md) | Làm sao thêm một năng lực nghiệp vụ mới — entity, use case, repository, data source? |
| [`03_state_management.md`](guides/03_state_management.md) | Màn hình này nên dùng nhánh state-management nào, và viết controller ra sao? |
| [`04_routing.md`](guides/04_routing.md) | Làm sao thêm một màn hình hay một tab, và điều hướng sang màn hình thuộc module khác? |
| [`05_di.md`](guides/05_di.md) | Dùng annotation nào, app lắp module của tôi ra sao, và vì sao app ném "not registered" lúc khởi động? |
| [`06_storage.md`](guides/06_storage.md) | Làm sao lưu một giá trị sống sót qua khởi động lại — mà không package nào khác đọc/ghi đè được? |
| [`07_database.md`](guides/07_database.md) | Làm sao lưu dữ liệu quan hệ để xoá package của tôi là xoá luôn database của nó? |
| [`08_networking.md`](guides/08_networking.md) | Làm sao để gọi endpoint mới, cho một request bỏ qua auth hoặc retry, cắm token refresh và bật certificate pinning? |
| [`09_localization_theming.md`](guides/09_localization_theming.md) | Một module tự mang bản dịch của nó ra sao, và màu/font/kích thước giữ nhất quán thế nào? |
| [`10_cross_feature.md`](guides/10_cross_feature.md) | Module A cần thứ gì đó từ module B — làm sao, mà không chạm vào phần bên trong của nó? |
| [`11_design_system.md`](guides/11_design_system.md) | Mọi màu, font, bước spacing và bo góc định nghĩa ở đâu — sửa file nào để đổi nhận diện cho app, và giao diện scale cũng như thích ứng ra sao trên tablet, máy gập và chia đôi màn hình? |
| [`12_module_isolation.md`](guides/12_module_isolation.md) | Một module giữ phần bên trong riêng tư ra sao, và nó lộ ra những gì qua `lib/<id>.dart`? |
| [`13_app_composition.md`](guides/13_app_composition.md) | Một app khai gì trong profile và hook, lắp module ra sao, và tạo app thứ ba thế nào? |

---

## 📖 Reference

Ngắn, đặc, làm ra để Ctrl+F.

| Trang | Trả lời |
|---|---|
| [`01_rules.md`](reference/01_rules.md) | Bảng đăng ký luật — mỗi luật một lần, dạng `RULE-NN`, kèm lý do, thứ thực thi và cách kiểm chứng. |
| [`02_naming.md`](reference/02_naming.md) | File này, class này, thư mục này đặt tên là gì? |
| [`03_tooling.md`](reference/03_tooling.md) | Chạy script nào, với tham số gì, khi nào? |
| [`04_review_checklist.md`](reference/04_review_checklist.md) | PR này phải thoả điều gì trước khi merge? |

---

## 🚢 Operations

Build, ký và phát hành.

| Trang | Trả lời |
|---|---|
| [`01_cicd.md`](operations/01_cicd.md) | Có những pipeline nào, chúng kiểm tra gì, và cần secret gì? |
| [`02_fastlane_release.md`](operations/02_fastlane_release.md) | Có những lane Fastlane nào, app được ký ra sao, và quy trình phát hành đầy đủ là gì? |

---

## Tôi muốn… → đọc cái này

| Việc | Bắt đầu ở | Rồi tới |
|---|---|---|
| Thêm màn hình mới | [`guides/01_new_feature.md`](guides/01_new_feature.md) | [`guides/04_routing.md`](guides/04_routing.md) |
| Gọi một endpoint API mới | [`guides/02_new_domain_data.md`](guides/02_new_domain_data.md) | [`guides/08_networking.md`](guides/08_networking.md) |
| Thêm một bảng database | [`guides/07_database.md`](guides/07_database.md) | [`architecture/04_data.md`](architecture/04_data.md) |
| Lưu một token hoặc một cờ | [`guides/06_storage.md`](guides/06_storage.md) | [`guides/05_di.md`](guides/05_di.md) |
| Thêm một chuỗi dịch | [`guides/09_localization_theming.md`](guides/09_localization_theming.md) | — |
| Thêm một ngôn ngữ | [`guides/09_localization_theming.md`](guides/09_localization_theming.md) § 2 | — |
| Cấu hình một app — platform, flavor, pin, ngôn ngữ, hook — hoặc tạo app thứ ba | [`guides/13_app_composition.md`](guides/13_app_composition.md) | [`architecture/06_app_shell.md`](architecture/06_app_shell.md) |
| Đổi theme, màu hoặc spacing | [`guides/11_design_system.md`](guides/11_design_system.md) | [`architecture/02_core.md`](architecture/02_core.md) |
| Dàn layout một màn hình cho tablet, máy gập hoặc chia đôi màn hình | [`guides/11_design_system.md`](guides/11_design_system.md) § 7 | [`architecture/02_core.md`](architecture/02_core.md) |
| Chia sẻ state giữa hai module | [`guides/10_cross_feature.md`](guides/10_cross_feature.md) | [`guides/05_di.md`](guides/05_di.md) |
| Gỡ một module | [`guides/01_new_feature.md`](guides/01_new_feature.md) | [`reference/03_tooling.md`](reference/03_tooling.md) |
| Chọn Provider hay BLoC | [`guides/03_state_management.md`](guides/03_state_management.md) | — |
| Sửa lỗi "not registered" lúc khởi động | [`guides/05_di.md`](guides/05_di.md) | [`architecture/06_app_shell.md`](architecture/06_app_shell.md) |
| Sửa CI đang đỏ | [`operations/01_cicd.md`](operations/01_cicd.md) | [`reference/03_tooling.md`](reference/03_tooling.md) |
| Phát hành một bản build | [`operations/02_fastlane_release.md`](operations/02_fastlane_release.md) | [`operations/01_cicd.md`](operations/01_cicd.md) |
| Review PR của người khác | [`reference/04_review_checklist.md`](reference/04_review_checklist.md) | [`reference/01_rules.md`](reference/01_rules.md) |
| Biết một `import` có hợp lệ không | [`reference/01_rules.md`](reference/01_rules.md) | [`architecture/01_overview.md`](architecture/01_overview.md) |

---

## Hợp đồng tài liệu

Bản đầy đủ nằm ở [`CONTRIBUTING.md` § 5](../../CONTRIBUTING.md#5-documentation-contract). Tóm tắt:

1. **Nguồn chân lý, uy tín nhất trước:** code → bảng đăng ký luật ([`reference/01_rules.md`](reference/01_rules.md)) → `docs/en/**` → `CLAUDE.md` / `.agents/AGENTS.md` / skill → `README.md` → `docs/vi/**`. Khi hai nơi mâu thuẫn, sửa nơi thấp hơn.
2. **Một luật được phát biểu một lần**, trong bảng đăng ký. Mọi nơi khác trích `RULE-NN` và link về đó; `docs_check` fail khi gặp id mà bảng đăng ký không định nghĩa.
3. **`docs/vi` phản chiếu `docs/en`** — cùng file, heading, code block và dòng bảng, trong cùng PR. Sau khi đồng bộ một bản dịch, đóng dấu nó: `dart tools/docs_check/check.dart --stamp-translations docs/vi/<file>.md`.
4. **Không bao giờ viết tài liệu cho một ý định.** Code mẫu chép từ file thật; lệnh chạy được trên cây code của commit đó; hạn chế được nói thẳng.

Lịch sử không còn là hướng dẫn hiện hành nằm ở [`../history/`](../history/restructure-log.md), chỉ có tiếng Anh.

---

## Quy ước trong bộ tài liệu này

- **Mọi link đều là đường dẫn tương đối.** Chúng chạy đúng trên GitHub, trong bản xem trước của IDE, và trên docs server chạy cục bộ.
- **Code block nào đến từ một file thì ghi tên file đó** ở dòng comment đầu — mở file ra để xem bản hiện tại.
- Các callout có trọng lượng khác nhau: `> [!NOTE]` là bối cảnh, `> [!WARNING]` là thứ sẽ cắn bạn, `> [!CAUTION]` là thứ có thể làm mất dữ liệu hoặc ship một bản build hỏng.

> [!NOTE]
> Bảy module có sẵn ở đây (auth, cache, home, settings, onboarding, splash, dashboard) là **code mẫu**: khuôn để chép theo hoặc xoá, không phải logic production. AI agent bắt đầu từ [`../../CLAUDE.md`](../../CLAUDE.md) hoặc [`../../.agents/AGENTS.md`](../../.agents/AGENTS.md), vốn trích bảng đăng ký thay vì phát biểu lại.
