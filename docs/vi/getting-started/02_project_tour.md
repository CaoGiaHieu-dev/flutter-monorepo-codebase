<!-- translated-from: docs/en/getting-started/02_project_tour.md@8240431 -->
# Tham quan dự án

Mỗi thư mục dùng để làm gì, và muốn đổi một thứ thì vào đâu. Đọc [01_setup.md](01_setup.md) trước nếu dự án chưa chạy được.

---

## 1. Bố cục cấp cao nhất

```text
.
├── apps/                      các app — điểm lắp ráp
│   ├── mobile/                Android, iOS, web, Linux; Firebase
│   └── admin/                 web, Windows, macOS, Linux
├── modules/                   mỗi mảng sản phẩm một package (code mẫu)
│   ├── auth/  cache/  dashboard/  home/
│   └── onboarding/  settings/  splash/
├── platform/                  hạ tầng dùng chung, năm package
│   ├── core/  infra/  notifications/
│   └── ui/  shell/
├── tools/                     gate CLI và bộ sinh code
├── docs/                      tài liệu này (en + vi)
├── pubspec.yaml               workspace: liệt kê cả 12 package
└── pubspec_dependencies.yaml  danh mục phiên bản — nơi duy nhất chứa phiên bản
```

Thư mục gốc không có `android/` hay `ios/`: chạy app từ thư mục của nó (`cd apps/mobile && flutter run --flavor dev --dart-define-from-file=env.dev`).

---

## 2. Các package

| Package | Đường dẫn | Sở hữu |
|:--|:--|:--|
| `platform_core` | `platform/core` | `Result`, `AppFailure`, lớp nền use case và repository, helper `getIt`, `ErrorHandler`, hợp đồng shell, các kiểu `AppProfile` |
| `platform_infra` | `platform/infra` | HTTP client, lưu trữ key-value mã hoá, bộ mở database Drift |
| `platform_notifications` | `platform/notifications` | thông báo đẩy và cục bộ (Firebase) |
| `platform_ui` | `platform/ui` | kích thước responsive, design system, widget, bản dịch toàn cục, lớp nền Provider và BLoC |
| `platform_shell` | `platform/shell` | boot, router, cây app |
| `auth` | `modules/auth` | đăng nhập, session, trang đăng nhập (Provider) |
| `cache` | `modules/cache` | ví dụ database Drift, không có UI |
| `home` | `modules/home` | tab home (BLoC) |
| `settings` | `modules/settings` | tab cài đặt: theme, ngôn ngữ, đăng xuất |
| `onboarding` | `modules/onboarding` | màn hình lần mở đầu |
| `splash` | `modules/splash` | splash bằng Dart |
| `dashboard` | `modules/dashboard` | thanh dưới đáy hoặc thanh bên bao quanh các tab |

Bảy module là **mẫu**: khuôn để chép theo, hoặc để xoá bằng `dart tools/sample_cleanup/remove_sample.dart <module> --apply`. Mỗi package platform chứa gì: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## 3. Bên trong một module

```text
modules/auth/
├── lib/
│   ├── auth.dart              API công khai: thứ module khác được import
│   ├── di/module.dart         @InjectableInit.microPackage()
│   └── src/
│       ├── api/               hợp đồng cho module khác (navigator, action handler)
│       ├── domain/            Dart thuần: entity, interface repository, use case
│       ├── data/              model, data_sources/, hiện thực repository
│       └── feature/           trang, provider/ hoặc bloc/, routing/, utils/
├── assets/language/           en.arb, vi.arb
├── l10n.yaml
├── test/{domain,data,feature}/
└── pubspec.yaml
```

Các tầng: [domain](../architecture/03_domain.md), [data](../architecture/04_data.md), [feature](../architecture/05_features.md).

---

## 4. Bên trong một app

Một app là ba file bạn sửa và một điểm vào:

| File | Bạn đổi gì ở đó |
|:--|:--|
| `apps/mobile/lib/app/app_profile.dart` | flavor, platform, key env, pin SSL, hiển thị, router, ngôn ngữ, theme, mạng |
| `apps/mobile/lib/app/app_hooks.dart` | báo lỗi, thiết lập trước DI, guard route, observer, cửa sổ desktop |
| `apps/mobile/lib/di/injection.dart` | app lắp những package nào, theo thứ tự nào |
| `apps/mobile/lib/main.dart` | không gì: một lời gọi `runShellApp` |

Chúng ăn khớp với nhau ra sao: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).

---

## 5. "Tôi muốn đổi X — vào đâu?"

| Tôi muốn… | Vào |
|:--|:--|
| thêm màn hình hoặc module | `dart tools/module_generator/generate.dart <name>` — [`../guides/01_new_feature.md`](../guides/01_new_feature.md) |
| gọi một endpoint mới | `lib/src/data/` của module — [`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md) |
| thêm route hoặc tab | `lib/src/feature/routing/` của module — [`../guides/04_routing.md`](../guides/04_routing.md) |
| thêm một chuỗi đã dịch | `assets/language/*.arb` của module — [`../guides/09_localization_theming.md`](../guides/09_localization_theming.md) |
| đổi màu, khoảng cách, font | `platform/ui/lib/src/design_system/` — [`../guides/11_design_system.md`](../guides/11_design_system.md) |
| thêm platform, flavor hay pin cho một app | `apps/<id>/lib/app/app_profile.dart` — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| lắp hay bỏ một module trong một app | `apps/<id>/lib/di/injection.dart` và `pubspec.yaml` của nó — [`../guides/05_di.md`](../guides/05_di.md) |
| đổi phiên bản một phụ thuộc | `pubspec_dependencies.yaml`, rồi `dart tools/dependency_sync.dart` |
| kiểm tra một import có được phép không | [`../architecture/01_overview.md`](../architecture/01_overview.md) |

---

## Đọc tiếp

- [03_daily_workflow.md](03_daily_workflow.md) — chạy lệnh nào, khi nào
- [04_first_feature_tutorial.md](04_first_feature_tutorial.md) — module đầu tiên, từ đầu đến cuối
