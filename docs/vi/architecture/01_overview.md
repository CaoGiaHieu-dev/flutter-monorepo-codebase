<!-- translated-from: docs/en/architecture/01_overview.md@48abab5 -->
# Tổng quan kiến trúc

Trang này trả lời câu hỏi **"repository được bố trí ra sao, và package nào được import package nào?"**. Đọc một lần, rồi dùng nó để đặt một file mới và kiểm tra một dòng `import`.

Cách *làm* một việc: [phần hướng dẫn](../guides/01_new_feature.md). Mọi luật, kèm thứ cưỡng chế nó: [registry luật](../reference/01_rules.md).

---

## 1. Luật phụ thuộc

Dự án theo Clean Architecture: phụ thuộc hướng vào trong, về phía logic nghiệp vụ. Logic nghiệp vụ không bao giờ biết đến Flutter, Dio, Drift hay SharedPreferences.

```mermaid
graph TD
    App["<b>Các app</b><br/><code>apps/mobile</code> · <code>apps/admin</code><br/><i>điểm lắp ráp</i>"]
    subgraph Module["<b>Một module</b> — <code>modules/&lt;id&gt;</code>, một package"]
        Feature["<b>feature</b><br/><i>trang, controller, route</i>"]
        Domain["<b>domain</b><br/><i>Dart thuần</i>"]
        Data["<b>data</b><br/><i>model, data source, repository</i>"]
    end
    Platform["<b>Platform</b><br/><code>platform/*</code><br/><i>hạ tầng</i>"]

    App --> Module
    App --> Platform
    Feature --> Domain
    Data --> Domain
    Feature --> Platform
    Data --> Platform

    style Domain fill:#2d6a4f,color:#fff
    style Platform fill:#1d3557,color:#fff
```

Đọc mũi tên là "được phép import". Không gì trỏ ra khỏi domain, và không gì trong `platform/` trỏ tới một module (RULE-01).

---

## 2. Các package

Workspace có 12 package: 2 app, 7 module và 5 package platform.

| Loại | Đường dẫn | Sở hữu | Được import | Cấm import |
|:--|:--|:--|:--|:--|
| **App** | `apps/<id>/` | `lib/app/app_profile.dart` (app là gì), `lib/app/app_hooks.dart`, `lib/di/injection.dart` (app lắp những gì), `lib/main.dart` | các package platform; một module chỉ từ `lib/di/injection.dart` (RULE-05) | — |
| **Module** | `modules/<id>/` | một mảng sản phẩm: domain, data và feature của nó, cộng một API công khai trong `lib/<id>.dart` | các package platform; module khác chỉ qua `lib/<id>.dart` của nó (RULE-04) | `src/` của module khác |
| **Platform** | `platform/<group>/` | hạ tầng dùng chung cho mọi app: Result, helper DI, mạng, lưu trữ, database, UI kit, boot và router | các package platform khác, theo chiều ở bên dưới (RULE-02) | mọi module (RULE-01) |

Mỗi tầng có trang riêng: [platform](02_core.md) · [domain](03_domain.md) · [data](04_data.md) · [feature](05_features.md) · [app shell](06_app_shell.md).

### Bên trong một module: ba tầng và một API công khai

Một module là **một** package. Các tầng của nó là thư mục dưới `lib/src/`:

| Thư mục | Chứa | Được import |
|:--|:--|:--|
| `lib/src/domain/` | entity, interface repository, use case, params | chỉ các file domain của chính nó và `package:platform_core/domain.dart` (RULE-03) |
| `lib/src/data/` | model, `data_sources/{remote,local}`, hiện thực repository | domain của chính nó, các package platform — không bao giờ feature của chính nó |
| `lib/src/feature/` | trang, `provider/` hoặc `bloc/`, `routing/`, `utils/`, bản dịch | domain và API của chính nó, các package platform, `lib/<id>.dart` của module khác — không bao giờ data của chính nó |
| `lib/src/api/` | hợp đồng cho module khác dùng: navigator, action handler | không gì trong `domain`, `data`, `feature` của chính nó |
| `lib/<id>.dart` | API công khai: chỉ export `src/api/**` | — |

Feature không bao giờ import data: hai bên gặp nhau ở interface repository của domain, và DI gắn bản hiện thực vào (`Feature → Domain ← Data`). `arch_check` R3 cưỡng chế điều này (RULE-04).

### Bên trong `platform/`: năm nhóm, một chiều

| Package | Đường dẫn | Phụ thuộc |
|:--|:--|:--|
| `platform_core` | `platform/core` | không gì trong workspace |
| `platform_infra` | `platform/infra` | core |
| `platform_notifications` | `platform/notifications` | core, infra |
| `platform_ui` | `platform/ui` | core, infra |
| `platform_shell` | `platform/shell` | cả bốn |

`arch_check` R11 cưỡng chế chiều này (RULE-02). Mỗi package chứa gì: [02_core.md](02_core.md).

---

## 3. Vì sao dùng Pub Workspace

`pubspec.yaml` ở gốc liệt kê mọi package dưới `workspace:`. Một lần `flutter pub get` giải quyết tất cả trên một lockfile, nên mọi package dùng cùng một phiên bản của mỗi phụ thuộc. Phiên bản nằm ở một chỗ, `pubspec_dependencies.yaml`, và `dart tools/dependency_sync.dart` ghi chúng vào từng `pubspec.yaml` (RULE-74).

Mỗi package vẫn phải khai báo thứ nó import (`arch_check` R5). Nhờ vậy ranh giới luôn thấy rõ: module nào không khai `platform_infra` thì không chạm được tới mạng.

---

## 4. Thứ cưỡng chế ranh giới

Riêng review thì không giữ được phân tầng. Các gate làm việc đó:

| Ranh giới | Luật | Gate |
|:--|:--|:--|
| Platform không bao giờ chạm tới module | RULE-01 | `arch_check` R1 |
| Chiều giữa các nhóm platform | RULE-02 | `arch_check` R11 |
| Domain là Dart thuần | RULE-03 | `arch_check` R2 |
| Feature ↛ data; module khác chỉ qua `lib/<id>.dart` | RULE-04 | `arch_check` R3 |
| Chỉ `lib/di/injection.dart` import module | RULE-05 | `arch_check` R10 |
| Hợp đồng chỉ module hiện thực thì resolve bằng `getItOrNull` | RULE-12 | `arch_check` R8 |
| Thứ tự DI boot được | RULE-13 | `apps/<id>/test/di_smoke_test.dart` |

Chạy tất cả bằng các lệnh trong [`../reference/03_tooling.md`](../reference/03_tooling.md).

---

## 5. Đọc tiếp

- Các package platform cung cấp gì: [02_core.md](02_core.md)
- Một app boot và lắp module ra sao: [06_app_shell.md](06_app_shell.md)
- Viết module đầu tiên: [`../getting-started/04_first_feature_tutorial.md`](../getting-started/04_first_feature_tutorial.md)
