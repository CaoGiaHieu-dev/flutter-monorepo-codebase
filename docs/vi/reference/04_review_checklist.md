<!-- translated-from: docs/en/reference/04_review_checklist.md@b90bd5c -->
# Checklist review PR

**Tệp này trả lời:** điều gì phải đúng trước khi PR này được merge?

Mỗi ô nêu hàng sổ đăng ký mà nó kiểm tra; bản thân quy tắc nằm trong [`01_rules.md`](01_rules.md). Bỏ qua các mục PR không chạm tới. Thứ gì gate kiểm tra được thì hãy chạy nó thay vì nhìn bằng mắt.

---

## 0. Chạy các gate trước

Theo thứ tự của `.github/workflows/pr_quality_check.yml`:

```bash
dart tools/arch_check/check.dart                     # Gate 1 — R1–R8, R10–R15, R17–R22
(cd tools && dart test)                              # Gate 1 — the gate tools' own tests
dart tools/workspace_setup/configure.dart            # pub get, gen-l10n, build_runner, platform barrels, runners
git status --short -- '*.dart'                       # barrel drift — must be empty
flutter analyze                                      # Gate 2 — 0 issues
# Gate 3 — `flutter test` in every package with a test/ (apps/*: the DI smoke test)
dart tools/dependency_sync.dart --check              # Gate 4
dart tools/docs_check/check.dart                     # Gate 5
dart tools/unused_checker/check_unused_packages.dart # declared but never imported
```

- [ ] Tất cả các lệnh trên đều qua
- [ ] **RULE-63** — DI smoke test của mỗi app bị chạm tới đều qua
- [ ] **RULE-76** — không tệp sinh ra nào bị sửa tay hay commit
- [ ] **RULE-75** — barrel của platform được sinh lại sau khi sinh code nếu có tệp `lib/` của platform được thêm, đổi tên hay xoá; `lib/<id>.dart` của module chỉ export `src/api/`
- [ ] **RULE-77** — thay đổi DI, phụ thuộc hay di chuyển kiểu có build debug APK theo sau
- [ ] **RULE-83** — thay đổi chạm nền tảng đã chạy boot test của các nền tảng đó; không runner được sinh nào bị commit

---

## 1. Phân tầng

- [ ] **RULE-01 · RULE-02** — không package platform nào phụ thuộc vào module; phụ thuộc platform theo core ← infra ← notifications / ui ← shell
- [ ] **RULE-03** — `lib/src/domain/` chỉ import domain của chính nó và `package:platform_core/domain.dart` (không Flutter, Dio, Drift)
- [ ] **RULE-04** — `src/feature/` không import `src/data/` (và ngược lại); module khác chỉ được import dưới dạng `package:<m>/<m>.dart`, từ `src/feature/`
- [ ] **RULE-05** — không tệp nào của app ngoài `lib/di/injection.dart` import module
- [ ] **RULE-06** — mọi import được khai báo trong `dependencies:`; mục không dùng đã bị xoá
- [ ] **RULE-09** — hằng số công khai nằm trong thư mục `utils/`
- [ ] **RULE-78** — tên theo [`02_naming.md`](02_naming.md)

---

## 2. Domain và data

- [ ] **RULE-49** — entity là Freezed với `const Class._()`; use case là `@injectable`, làm một việc, trả về `Result<T>`
- [ ] **RULE-40** — data source nằm dưới `data_sources/remote/` và `data_sources/local/`
- [ ] **RULE-41** — data source trả về Model, không bao giờ Entity hay row Drift
- [ ] **RULE-42 · RULE-43** — `RepositoryImpl` dùng `execute()`; lỗi đi qua `ErrorHandler.handleError(e)`; không gì ném lỗi lên UI

---

## 3. Storage, database và network

- [ ] **RULE-44 · RULE-45** — key mới nằm trong `utils/` của chủ sở hữu; chủ sở hữu là singleton với `@PostConstruct(preResolve: true)`; `secure` / `pref` được chọn có chủ đích; chỉ chia sẻ qua interface
- [ ] **RULE-46 · RULE-47** — bảng nằm trong database riêng của module sở hữu; thay đổi schema đã tăng `schemaVersion` và đăng ký `IDatabaseMigration<YourDatabase>` có kiểu
- [ ] **RULE-48** — mỗi flavor vẫn có quyết định pinning trong `AppProfile.sslPinning`

---

## 4. Dependency injection và ghép nối

- [ ] **RULE-10** — controller màn hình là `@injectable`; singleton thật sự dùng toàn app
- [ ] **RULE-11** — phụ thuộc đến qua constructor
- [ ] **RULE-12** — contract của module được lấy bên ngoài nó bằng `getItOrNull` / `getAllOrEmpty` + fallback
- [ ] **RULE-13** — không `@Singleton` eager nào phụ thuộc vào module chạy sau; plugin bị chạm lúc DI có test double trong smoke test
- [ ] **RULE-14** — interface thứ hai được bind qua `@module`
- [ ] **RULE-15 · RULE-16** — package mới có `lib/di/module.dart`, và mỗi app ghép nó có path dependency, import và dòng `ExternalModule` ở đúng chỗ

```bash
cd apps/mobile && flutter test test/di_smoke_test.dart
cd apps/admin && flutter test test/di_smoke_test.dart
```

---

## 5. Routing và làm việc giữa các module

- [ ] **RULE-20** — không sửa `app_router.dart`; module đóng góp `IFeatureRouteModule` / `INavDestinationModule` / `IAppEntryLocation`
- [ ] **RULE-21** — controller được tạo tại route; `Page` không tự bọc lại
- [ ] **RULE-22 · RULE-25** — điều hướng và hành động UI vào module khác đi qua contract trong `lib/src/api/` của nó
- [ ] **RULE-23** — `BuildContext` đến từ nơi gọi, không từ `NavigatorKeys`
- [ ] **RULE-24** — một mối quan tâm UI cho mỗi module; tab điều hướng có `order` duy nhất
- [ ] **RULE-08 · RULE-54** — contract mới của `platform_core` trung lập với sản phẩm; state dùng chung là `Stream` / `ValueListenable` trung lập

---

## 6. UI và state

- [ ] **RULE-50 · RULE-51 · RULE-52 · RULE-53** — `BaseProvider` / `BaseBloc`; event `part` private; handler `async (event, emit)`; `emitResult` cho một `Result`
- [ ] **RULE-30 · RULE-31** — mọi kích thước qua `BuildContext`; không gì bị scale hai lần
- [ ] **RULE-32 · RULE-33** — layout theo lớp cửa sổ; màu, kiểu chữ và khoảng cách từ token
- [ ] **RULE-34 · RULE-35** — không chuỗi người dùng thấy nào bị hardcode; key ARB `lowerCamelCase`, mọi locale đầy đủ
- [ ] **RULE-36 · RULE-37** — dialog và sheet là lớp riêng; asset của module trong `assets/` của module
- [ ] **RULE-38 · RULE-39** — không ghi đè tỉ lệ chữ; nút icon có `tooltip`; vùng chạm ≥ 48 dp; padding đầu/cuối theo hướng

---

## 7. App và nền tảng

- [ ] **RULE-80** — giá trị riêng của app nằm trong `apps/<id>/` (profile, hook, `injection.dart`), không phải hằng số trong `platform/`
- [ ] **RULE-82** — không fork nền tảng mới ngoài allow-list của R17; không import chỉ-native trong `lib/` có thể chạy web

---

## 8. Vệ sinh, test và tài liệu

- [ ] **RULE-70 · RULE-71** — analyze sạch, không thêm suppression
- [ ] **RULE-72 · RULE-73 · RULE-74** — không `.ps1`; không hardcode `fvm`; phiên bản được đổi trong catalog và đã đồng bộ
- [ ] **RULE-65 · RULE-66 · RULE-67** — không `print`; không bí mật nào bị commit hay log; báo lỗi qua `IErrorReporter`
- [ ] **RULE-60 · RULE-61 · RULE-62 · RULE-64** — test trong `test/` của package; fake viết tay; `ResponsiveInit` cho widget có scale; thay đổi gate có thêm case trong `tools/test/`
- [ ] **RULE-79** — tài liệu được cập nhật ở `docs/en/` **và** `docs/vi/`; quy tắc mới hay thay đổi là một hàng sổ đăng ký ở cả hai

---

**Xem thêm:** [`01_rules.md`](01_rules.md) · [`02_naming.md`](02_naming.md) · [`03_tooling.md`](03_tooling.md)
