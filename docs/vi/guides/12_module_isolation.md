<!-- translated-from: docs/en/guides/12_module_isolation.md@63804d7 -->
# Giữ một module gỡ được

## Mục tiêu

Mọi module trong template này đều có thể được gỡ khỏi một app, hoặc khỏi repo, mà phần còn lại vẫn build và boot. Bạn học quy tắc làm điều đó đúng, `remove_sample` kiểm tra gì, và cách chứng minh cho module bạn tự viết.

## Điều kiện cần

- Một checkout đầy đủ build được — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- Một module để kiểm tra — [`01_new_feature.md`](01_new_feature.md).
- Vì sao các tầng có hình dạng này: [`../architecture/01_overview.md`](../architecture/01_overview.md).

---

## 1. Quy tắc phụ thuộc

Một module là một package, `modules/<id>`, với API công khai trong `lib/<id>.dart` và code trong `lib/src/{api,domain,data,feature}`. Khả năng gỡ dựa trên ba quy tắc, mỗi quy tắc do `arch_check` giữ:

| Rule | Điều bị cấm | Vì sao |
|:--|:--|:--|
| R1 (RULE-01) | Package `platform/*` import hoặc khai báo một module | Shell và platform phải build được mà không cần module nào |
| R3 (RULE-04) | Module import `src/` của module khác, hoặc import module khác từ `src/domain` hay `src/data` | Chỉ `package:<other>/<other>.dart`, chỉ từ `src/feature`, để bề mặt module khác có thể làm hỏng nhỏ và tường minh |
| R10 (RULE-05) | File app khác `lib/di/injection.dart` import một module | Một file liệt kê app ghép gì; xóa module chỉ sửa file đó và pubspec, không gì khác |

R8 (RULE-12) hoàn tất bộ ba: contract chỉ được cài dưới `modules/` được resolve ngoài module của nó bằng `getItOrNull` / `getAllOrEmpty` kèm fallback, để app boot được khi bên cài đặt đã biến mất.

## 2. `remove_sample` kiểm tra gì

```bash
dart tools/sample_cleanup/remove_sample.dart --list                  # mọi module và ai phụ thuộc vào nó
dart tools/sample_cleanup/remove_sample.dart <module>...             # chạy thử
dart tools/sample_cleanup/remove_sample.dart <module>... --apply     # ghi thật
```

Nó từ chối module mà module khác phụ thuộc, và bảo bạn nêu tên chúng cùng nhau hoặc bỏ dependency trước. Trong sample, `onboarding` và `settings` phụ thuộc `auth`, còn `onboarding` phụ thuộc `home`. Khi áp dụng, nó xóa `modules/<id>/`, bỏ module khỏi danh sách `workspace:` ở gốc, và bỏ path dependency, import cùng dòng `ExternalModule` của nó khỏi mọi app. Sau đó:

```bash
flutter pub get
dart run build_runner build --workspace
dart tools/arch_check/check.dart && flutter analyze
cd apps/<id> && flutter test      # DI smoke test của từng app
```

Cũng các bước đó làm bằng tay sẽ gỡ module khỏi riêng một app: xóa pubspec dependency và hai dòng của nó trong `injection.dart` của app đó, và để module lại trong repo.

## 3. Làm cho module của bạn gỡ được

1. **Chỉ phụ thuộc module khác qua thư viện công khai của nó.** Thêm module kia làm path dependency và import `package:<other>/<other>.dart` từ `src/feature` (R3).
2. **Mở ra những gì người khác cần từ `lib/src/api/`**, và export từ `lib/<id>.dart` của bạn: navigator, action handler, builder — [`10_cross_feature.md`](10_cross_feature.md). Giữ nhỏ; đó là contract công khai của bạn. Cái gì không được export ở đó là riêng tư.
3. **Resolve contract của module khác một cách tùy chọn.** `getItOrNull` kèm fallback, không bao giờ `getIt` (R8).
4. **Giữ việc đăng ký bên trong module.** Module tự đăng ký route, localization và handler qua DI; không file shell hay app nào gọi tên nó ngoài `injection.dart` (R1, R10).
5. **Khai báo dependency trung thực.** Mọi import `package:` đều có trong `pubspec.yaml` của bạn (R5); nếu bạn phụ thuộc một module, `remove_sample` sẽ buộc chủ của nó gỡ cả hai cùng nhau.

## 4. Chứng minh

Gỡ module trong một nhánh nháp và để các gate trả lời:

```bash
dart tools/sample_cleanup/remove_sample.dart <module> --apply
flutter pub get && dart run build_runner build --workspace
dart tools/arch_check/check.dart
flutter analyze
cd apps/mobile && flutter test test/di_smoke_test.dart
```

Nếu analyzer fail ở module khác, module đó import module bạn mà không có fallback: sửa bên phụ thuộc, không sửa phép kiểm. Nếu smoke test fail với "not registered", có thứ gì đó resolve contract của bạn bằng `getIt` trần (RULE-12). Build debug APK (`cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`) là bằng chứng cuối (RULE-77).

---

## Kiểm tra

```bash
dart tools/arch_check/check.dart                         # R1, R3, R8, R10
dart tools/sample_cleanup/remove_sample.dart --list      # các module phụ thuộc vào module của bạn
cd apps/mobile && flutter test test/di_smoke_test.dart
```

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `remove_sample`: `<a>` depends on `<b>` | Module khác liệt kê module này trong pubspec | Gỡ chúng cùng nhau, hoặc bỏ dependency khỏi bên phụ thuộc trước |
| `arch_check` R3 ở một import | Module import `package:<other>/src/...`, hoặc từ `src/data` hay `src/domain` | Import `package:<other>/<other>.dart` từ `src/feature`; export phần còn thiếu từ chủ sở hữu |
| `arch_check` R10 ở một file app | File app khác `injection.dart` import một module | Chuyển phần dùng ra sau một contract resolve bằng `getItOrNull` |
| `arch_check` R1 ở một package platform | Package `platform/*` gọi tên một module | Chuyển code vào module, hoặc biến dependency thành contract trong `platform_core` |
| Smoke test: "not registered" sau khi gỡ | `getIt` trần của type thuộc module đã gỡ | Resolve bằng `getItOrNull` kèm fallback |
| `flutter pub get` lỗi sau khi gỡ tay | `workspace:` ở gốc hoặc pubspec của app vẫn gọi tên module | Bỏ đường dẫn ở cả hai, hoặc dùng `remove_sample` |

## Liên quan

- Rule: RULE-01, RULE-04, RULE-05, RULE-12, RULE-77 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`10_cross_feature.md`](10_cross_feature.md) — contract giữa các module
- [`13_app_composition.md`](13_app_composition.md) — `injection.dart` và pubspec của app
- [`../reference/03_tooling.md`](../reference/03_tooling.md) — `arch_check` và `remove_sample`
- Skill: `.claude/skills/remove_module`
