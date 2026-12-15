<!-- translated-from: docs/en/getting-started/03_daily_workflow.md@63804d7 -->
# 03 · Quy trình hằng ngày

**Trang này trả lời:** tôi chạy lệnh nào, và khi nào? Bỏ qua thì hỏng gì?

**Đọc xong bạn có thể:** làm việc trong monorepo này mà không sa vào những chỗ tốn thời gian kinh điển: code sinh ra đã cũ và barrel đã cũ.

---

## 1. Vòng lặp

```text
   sửa source
        │
        ├─ đụng tới annotation?  ──► dart run build_runner build --workspace
        │
        ├─ thêm/đổi tên/xóa file trong lib/ của package platform/?  ──► dart tools/barrel_generator/generate.dart platform/<pkg>/lib
        │
        ├─ thêm platform, hoặc nâng cấp Flutter?  ──► dart tools/composer/composer.dart runners --app <id> [--force]
        │
        ├─ sửa pubspec_dependencies.yaml?  ──► dart tools/dependency_sync.dart
        │
        ▼
   flutter analyze  ──►  flutter test (theo từng package)  ──►  commit
```

---

## 2. `build_runner` — sau khi đụng tới annotation

```bash
dart run build_runner build --workspace
```

Chạy nó mỗi khi bạn thêm, bớt hoặc sửa bất kỳ thứ nào dưới đây:

| Annotation / thay đổi | Generator | Sinh ra |
| :--- | :--- | :--- |
| `@freezed`, một union case mới, một field mới | `freezed` | `*.freezed.dart` |
| `@JsonSerializable`, `fromJson` / `toJson` | `json_serializable` | `*.g.dart` |
| `@injectable`, `@lazySingleton`, `@Singleton(as:)`, `@module`, `@PostConstruct`, `@disposeMethod` | `injectable_generator` | `*.module.dart`, và `lib/di/injection.config.dart` của mỗi app |
| `@RestApi`, `@GET`, `@POST` | `retrofit_generator` | `*.g.dart` |
| `@DriftDatabase`, `@DriftAccessor`, một bảng mới | `drift_dev` | `<name>_database.g.dart`, cạnh database của bạn |
| `@TypedGoRoute`, `@TypedShellRoute` | `go_router_builder` | `*_route_module.g.dart` |
| Một asset mới trong `platform/ui/assets/` | `flutter_gen_runner` | `lib/src/design_system/gen/assets.gen.dart` |

> [!WARNING]
> Triệu chứng khi quên: `Undefined class '_$SomethingImpl'`, `The getter '$myRoute' isn't defined`, `Type X is not registered inside GetIt`.

> [!CAUTION]
> Không bao giờ sửa tay file sinh ra (`*.g.dart`, `*.freezed.dart`, `*.module.dart`, `injection.config.dart`). Chỉnh sửa của bạn bị hủy ở lần chạy sau (RULE-76). Hãy sửa source có annotation.

Muốn vòng lặp sửa nhanh: `dart run build_runner watch --workspace`.

---

## 3. Barrel generator — sau khi đổi file của một package platform

Mỗi package `platform/` mở API công khai qua một barrel sinh tự động, `lib/<package_name>.dart` (RULE-75). `lib/<id>.dart` của module thì khác: nó viết tay và chỉ export những gì module khác được dùng, nên không có gì để sinh lại ở đó.

```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
dart tools/barrel_generator/generate.dart platform/infra/lib
```

Tool chỉ nhận đường dẫn `platform/<pkg>/lib` và không gì khác (đường dẫn khác thoát với mã `64`). Nó bỏ qua `*.g.dart`, `*.freezed.dart`, `*_test.dart` và file `part of`, nhưng export các thư viện sinh ra khác đang có trên đĩa, nên chạy nó sau `build_runner` và `flutter gen-l10n`. Trong một package, file import file cụ thể, không bao giờ import barrel.

> [!WARNING]
> Triệu chứng khi quên: class mới compile được trong package của nó nhưng vô hình với nơi import. CI cũng bắt barrel cũ: sau `configure.dart` nó làm fail build nếu generator đổi hoặc thêm bất kỳ file `.dart` nào.

---

## 4. `dependency_sync` — sau khi sửa catalog version

Version package không bao giờ được ghi tay vào `pubspec.yaml` của package. Nguồn sự thật duy nhất là `pubspec_dependencies.yaml` ở gốc repo (RULE-74).

```bash
# 1. Sửa pubspec_dependencies.yaml
# 2. Đẩy version xuống mọi thành viên workspace:
dart tools/dependency_sync.dart

# Chỉ kiểm tra — thoát 1 nếu có chỗ lệch. Dùng trong CI / pre-commit:
dart tools/dependency_sync.dart --check
```

Dependency Android native trong `apps/mobile/android/app/build.gradle.kts` (hiện là `coreLibraryDesugaring`) nằm ngoài catalog này; nâng chúng là sửa Gradle bằng tay.

---

## 5. Phần còn lại của `tools/`

| Tool | Lệnh | Dùng khi |
| :--- | :--- | :--- |
| **Module generator** | `dart tools/module_generator/generate.dart <name> [--sm provider\|bloc\|none] [--route stack\|tab\|none] [--no-ui] [--apps <id,id>] [--no-build]` | Dựng khung một module mới (một package dưới `modules/<name>`). Nó thêm package vào workspace và vào `pubspec.yaml` cùng `injection.dart` của từng app ghép nó. `apps/admin` chỉ ghép auth và settings, nên truyền `--apps mobile` cho module không thuộc về đó |
| **Composer** | `dart tools/composer/composer.dart new` / `runners` / `matrix` | `new` tạo một app, `runners` sinh runner của các platform mà app để git bỏ qua, `matrix` in các platform CI boot — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| **Gỡ một sample** | `dart tools/sample_cleanup/remove_sample.dart <module>... [--apply]` | Bỏ một module khỏi repo; mặc định chạy thử — [`../guides/12_module_isolation.md`](../guides/12_module_isolation.md) |
| **Unused checker** | `dart tools/unused_checker/check_script.dart` | Dọn dẹp định kỳ. Nó chạy cả bốn phép kiểm (asset, file, package, bản dịch); mỗi phép có script riêng. Phép kiểm package là một bước CI |
| **Outdated checker** | `dart tools/check_outdated.dart` | Trước buổi nâng dependency. Nó liệt kê những gì pub.dev có bản mới hơn; trong terminal nó đưa checklist tương tác để áp vào catalog |
| **AI code review** | `dart tools/code_review/code_review.dart --changed` | Lượt kiểm tùy chọn trước PR, không bao giờ là gate chặn merge. Cần Gemini API key |
| **Workspace setup** | `dart tools/workspace_setup/configure.dart` | Thiết lập lần đầu của một bản clone, sau một lần rebase lớn, hoặc khi mọi thứ hỏng không giải thích được ([`01_setup.md`](01_setup.md)) |

Ví dụ module generator:

```bash
# Module 'profile', Provider, một route stack (mặc định):
dart tools/module_generator/generate.dart profile

# Module 'chat', BLoC, một tab bottom-nav, chỉ mobile ghép:
dart tools/module_generator/generate.dart chat --sm bloc --route tab --apps mobile

# Chỉ domain và data, không UI, cho 'payment':
dart tools/module_generator/generate.dart payment --no-ui
```

Mọi tool CLI trong `tools/` dùng `stdout.writeln()` / `stderr.writeln()`; `print()` bị cấm (RULE-65).

---

## 6. Trước khi commit

Những lệnh CI chạy, theo thứ tự của nó ([`../operations/01_cicd.md`](../operations/01_cicd.md)). Chạy những lệnh mà thay đổi của bạn đụng tới:

```bash
# Gate 1 — các rule phân tầng, và test riêng của các tool gate (chỉ khi bạn đổi tools/)
dart tools/arch_check/check.dart
(cd tools && dart test)

# Gate 2 — phân tích tĩnh, sạch trên cả workspace (info cũng tính)
flutter analyze

# Gate 3 — test nằm theo từng package, nên chạy mọi package có thư mục test/
for pubspec in $(find apps modules platform -name pubspec.yaml -not -path '*/build/*' -not -path '*/.dart_tool/*' | sort); do
  dir=$(dirname "$pubspec")
  [ -d "$dir/test" ] || continue
  (cd "$dir" && flutter test) || { echo "FAILED: $dir"; break; }
done

# Gate 4 — catalog version đã đồng bộ
dart tools/dependency_sync.dart --check

# Gate 5 — docs vẫn mô tả đúng cây này
dart tools/docs_check/check.dart

# CI cũng chặn — không dependency nào được khai báo mà không ai import (RULE-06)
dart tools/unused_checker/check_unused_packages.dart
```

Test nằm ở `<package>/test/`. Vòng lặp tự tìm chúng thay vì liệt kê, nên nó vẫn chạy khi bạn thêm package có test hoặc gỡ một cái. CI áp dụng cùng quy tắc nhưng chạy mọi package và fail ở cuối; vòng lặp dừng ở package fail đầu tiên và nêu tên nó. Dùng fake viết tay (RULE-61), `flutter_test` trong package Flutter và `package:test` trong package Dart thuần. Trên Windows, chạy vòng lặp trong Git Bash.

Import chưa khai báo bị `arch_check` (R5) bắt; unused checker lo chiều ngược lại.

> [!CAUTION]
> `flutter analyze` không bắt được lỗi thứ tự DI (RULE-13): một `@Singleton` eager phụ thuộc type mà module đăng ký sau vẫn compile êm và ném `not registered` lúc boot. Vòng lặp Gate 3 bắt được: `test/di_smoke_test.dart` của mỗi app boot graph thật cho mọi platform đã khai báo trừ web, nhân với mọi flavor (RULE-63). Khi nó fail, [`../guides/05_di.md`](../guides/05_di.md) chỉ cách tìm thủ phạm.

### Chứng minh app vẫn build được

Phân tích tĩnh pass không có nghĩa build Android pass. Sau khi đổi DI, dependency hay vị trí type (RULE-77):

```bash
cd apps/mobile
flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

### Chạy và boot web và desktop

Runner được sinh nhận flavor qua define, không phải `--flavor`. Cổng web cố định giữ storage của trình duyệt giữa các lần chạy (admin 5310, mobile 5320):

```bash
cd apps/mobile
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

Thay đổi đụng tới một platform (boot của shell, storage, database, một runner, composer) chạy boot test của từng platform nó đụng tới (RULE-83). Nó chờ đến khi màn hình đầu tiên được vẽ, nên fail trên trang trắng mà mọi unit test đều pass:

```bash
cd apps/mobile
flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

Bản web (`flutter drive`) cần một chromedriver; xem [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

---

## 7. Những cái bẫy thường gặp

| Bẫy | Triệu chứng | Cách sửa |
| :--- | :--- | :--- |
| Quên `build_runner` sau khi đổi annotation | `Undefined class '_$…Impl'`, type DI chưa đăng ký | `dart run build_runner build --workspace` |
| Quên barrel generator sau khi thêm file vào package platform | Class mới vô hình ngoài package của nó | `dart tools/barrel_generator/generate.dart platform/<pkg>/lib` |
| Sửa tay file sinh ra | Thay đổi biến mất ở lần codegen sau | Sửa source có annotation |
| Thêm module vào app bằng tay và sót một bước | `not registered`, hoặc module không có trong app | Dependency pubspec, import trong `injection.dart` và dòng `ExternalModule` đều phải có — [`../guides/13_app_composition.md`](../guides/13_app_composition.md) |
| Chạy `pub get` bên trong một sub-package | Xuất hiện `pubspec.lock` lạc chỗ | Xóa chúng, chạy `flutter pub get` ở gốc |
| Chạy `flutter build apk` từ gốc repo | `Target file "lib\main.dart" not found` | `cd apps/mobile` trước |
| Đặt tên flavor bằng `--flavor` trên web hoặc runner được sinh | Chúng không có flavor native để chọn | `--dart-define=APP_FLAVOR=<flavor>` |
| Chạy `flutter run -d chrome` không có `--web-port` | Mỗi lần chạy là lần đầu: storage trình duyệt thuộc về origin | `--web-port 5310` (admin) hoặc `5320` (mobile) |
| Hard-code version trong pubspec của package | `dependency_sync --check` fail | Chuyển vào `pubspec_dependencies.yaml`, đồng bộ lại |
| Import một package mà không khai báo | Compile được ở máy, vỡ khi tách ra | Khai báo trong `pubspec.yaml` của package đó; `arch_check` R5 bắt được |
| Đăng ký controller của màn hình thành singleton | State rò rỉ giữa các lần vào màn hình | Controller màn hình là `@injectable` (RULE-10) — [`../guides/05_di.md`](../guides/05_di.md) |

---

## Tiếp theo đi đâu

| Bạn muốn… | Đọc |
| :--- | :--- |
| Hiểu kiến trúc | [../architecture/01_overview.md](../architecture/01_overview.md) |
| Tạo feature đầu tiên | [../guides/01_new_feature.md](../guides/01_new_feature.md) |
| Xem danh sách rule đầy đủ | [../reference/01_rules.md](../reference/01_rules.md) |
| Tài liệu tham chiếu tooling | [../reference/03_tooling.md](../reference/03_tooling.md) |
