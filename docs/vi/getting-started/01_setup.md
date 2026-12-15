<!-- translated-from: docs/en/getting-started/01_setup.md@63804d7 -->
# 01 · Cài đặt & chạy lần đầu

**Trang này trả lời:** tôi cần cài gì, và những lệnh chính xác nào đưa tôi từ `git clone` tới một app đang chạy?

**Đọc xong bạn có thể:** chạy app trên thiết bị ở flavor `dev`, và biết vì sao hai lỗi chạy lần đầu phổ biến nhất xảy ra.

---

## 1. Điều kiện cần

| Yêu cầu | Phiên bản | Phiên bản lấy từ đâu |
| :--- | :--- | :--- |
| Flutter SDK | **3.50.3** trở lên | `pubspec.yaml` → `environment.flutter: ">=3.50.3"`; `.fvmrc` ghim 3.50.3 |
| Dart SDK | **3.14.3** trở lên | `pubspec.yaml` → `environment.sdk: ">=3.14.3 <4.0.0"` |
| JDK | **17 trở lên** | `apps/mobile/android/app/build.gradle.kts` |
| Android SDK | compileSdk **37**, NDK `28.2.13676358` | `apps/mobile/android/app/build.gradle.kts` |
| Xcode + CocoaPods | iOS deployment target **15.0** | `apps/mobile/ios/Podfile` |
| Chrome | chỉ để chạy hoặc boot app trên **web** | boot test điều khiển nó qua chromedriver cùng bản build |
| Toolchain desktop Linux | chỉ cho **Linux**: `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libstdc++-12-dev libsecret-1-dev`, và một Secret Service (gnome-keyring, KWallet) | các package CI cài (`.github/workflows/pr_quality_check.yml`, job `platforms`); không có Secret Service thì giá trị bảo mật nằm trong bộ nhớ suốt lần chạy |
| Visual Studio 2022 | chỉ cho **Windows**: "Desktop development with C++" kèm thành phần ATL | bản build Windows của `flutter_secure_storage` cần ATL |
| Ruby 3.2 trở lên | chỉ cho Fastlane | [`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md) |
| Node.js + npm, tài khoản Google, một project Firebase | chỉ cho cấu hình Firebase **thật** (§3) | bỏ qua cả ba nếu dùng stub ở §3 |

FVM là tùy chọn. `.fvmrc` ghim phiên bản Flutter; dùng FVM thì chạy `fvm install` một lần. Mọi lệnh trong tài liệu này viết không có tiền tố `fvm` (RULE-73); nếu dùng FVM, hãy tự thêm tiền tố.

---

## 2. Clone và thiết lập workspace

Đây là một Pub Workspace. Cả 15 thành viên (hai app, bảy module, năm package platform và `tools`) dùng chung một lần resolve dependency. Một script chuẩn bị tất cả:

```bash
git clone <repo-url>
cd flutter-monorepo-codebase

dart tools/workspace_setup/configure.dart
```

`configure.dart` chạy lần lượt, dừng ở lỗi đầu tiên:

1. `dart pub global activate flutterfire_cli` (chỉ đường Firebase thật dùng, §3).
2. `flutter clean` ở gốc.
3. `flutter pub get`: resolve cả workspace và ghi một `pubspec.lock` duy nhất ở gốc (git bỏ qua).
4. `flutter gen-l10n` trong mọi package có `l10n.yaml` (`platform/ui` và các module auth, home, onboarding, settings).
5. `dart run build_runner build --workspace`: injectable, freezed, json_serializable, retrofit, go_router_builder, drift, flutter_gen.
6. Barrel generator cho mọi package `platform/` (`lib/<id>.dart` của module viết tay, RULE-75).
7. `dart tools/composer/composer.dart runners`: runner của mọi platform mà `.gitignore` của app liệt kê (`/web/`, `/linux/`, …). Nó cần mạng một lần, để lấy `sqlite3.wasm`. git bỏ qua kết quả (RULE-83).

Tùy chọn: `--stub-firebase` ghi trước các bản thay thế Firebase chỉ để compile (§3.2, điều CI làm); `--no-runners` bỏ bước 7 (build chỉ Android, máy offline). Muốn chạy các bước codegen bằng tay: `flutter pub get`, rồi `flutter gen-l10n` trong từng package có `l10n.yaml`, rồi `dart run build_runner build --workspace`.

Ở lần chạy sạch, build_runner in vài cảnh báo `Missing dependencies` từ `injectable_config_builder`. Đó là chuyện bình thường: DI module của mỗi package được sinh riêng, và `injection.config.dart` của app ghép chúng lại. Nếu xuất hiện `pubspec.lock` theo từng package, có gì đó đã chạy `pub get` sai thư mục; xóa chúng đi.

---

## 3. Tạo Firebase options (bắt buộc — repo không compile nếu thiếu)

> [!CAUTION]
> Bản clone mới sẽ không compile. Đây là lỗi chạy lần đầu phổ biến nhất.

`apps/mobile/lib/firebase/firebase_module.dart` import `firebase_options_dev.dart`, `firebase_options_staging.dart` và `firebase_options_prod.dart`. Chúng được sinh theo từng project và git bỏ qua, vì mang định danh Firebase của bạn. Cho tới khi chúng có mặt, `flutter analyze` báo `Target of URI doesn't exist: 'firebase_options_dev.dart'`. Cả ba phải tồn tại dù bạn chỉ chạy `dev`. Hai lối ra ở dưới.

### 3.1 Có một project Firebase

Bạn cần Node.js và Firebase CLI (`npm install -g firebase-tools`), một project Firebase bạn truy cập được, và một lần `firebase login` tương tác. Rồi, từ thư mục gốc repo:

```bash
dart tools/firebase/firebase_config.dart --app mobile
```

Nó hỏi Firebase project ID, bundle ID gốc (`com.example.codebase`) và các flavor, rồi chạy `flutterfire configure` trong `apps/mobile/` cho từng flavor. Nó ghi `lib/firebase/firebase_options_<flavor>.dart`, `ios/flavors/<flavor>/GoogleService-Info.plist` và `android/app/src/<flavor>/google-services.json`. Nó cần terminal (stdin và stdout) và đặt mọi flavor vào một project bạn gõ; muốn project Firebase riêng cho từng flavor thì chạy `flutterfire configure` bằng tay, mỗi flavor một lần, từ `apps/mobile/`. Build app Android còn cần `google-services.json` của flavor: plugin Gradle Google Services lỗi nếu thiếu.

### 3.2 Chưa có project Firebase? Dùng stub

```bash
dart tools/workspace_setup/configure.dart --stub-firebase
```

Nó ghi ba file options Dart và một `google-services.json` cho mỗi flavor Android (tên package đọc từ `build.gradle.kts`), chỉ ở nơi chưa có, và liệt kê những gì đã ghi. App khi đó compile và build được, nhưng mọi thứ dựa vào Firebase (push, FCM token) không chạy. Hãy thay stub bằng cấu hình thật trước khi dựa vào chúng. Tất cả các file này git đều bỏ qua.

Stub Dart mà nó ghi:

```dart
// CI-only stub. Not a real Firebase configuration: analysis and unit
// tests never initialise Firebase, they only need this to compile.
// Generate the real file with `flutterfire configure`.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
    apiKey: 'ci-stub',
    appId: 'ci-stub',
    messagingSenderId: 'ci-stub',
    projectId: 'ci-stub',
  );
}
```

Và file cho Android:

```json
{
  "project_info": {
    "project_number": "000000000000",
    "project_id": "local-stub"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:000000000000:android:0000000000000000",
        "android_client_info": {
          "package_name": "com.example.codebase.dev"
        }
      },
      "api_key": [
        { "current_key": "local-stub" }
      ]
    }
  ],
  "configuration_version": "1"
}
```

---

## 4. Sinh code sau khi cài đặt

`configure.dart` đã chạy cả chuỗi codegen một lần. Từ đó, chỉ chạy lại phần thay đổi của bạn đụng tới:

```bash
dart run build_runner build --workspace   # sau khi đổi một annotation
```

`--workspace` chạy các builder trên mọi package trong một lượt; đừng chạy build_runner bên trong một package riêng lẻ. Đừng truyền `-d` / `--delete-conflicting-outputs` (RULE-76): nó đã bị gỡ. Đã thêm, đổi tên hay xóa file dưới `lib/` của một package `platform/`? Chạy lại barrel generator của nó sau codegen ([`03_daily_workflow.md`](03_daily_workflow.md)). Không bao giờ sửa tay `*.g.dart`, `*.freezed.dart`, `*.module.dart` hay `injection.config.dart`; hãy sửa annotation nguồn.

---

## 5. File môi trường và flavor

Template có sẵn ba flavor. Giá trị tới Dart qua `--dart-define-from-file` và tới Android qua việc Gradle giải mã `dart-defines` trong `apps/mobile/android/app/build.gradle.kts`.

| Flavor | File env | Hậu tố application ID | Trạng thái |
| :--- | :--- | :--- | :--- |
| `dev` | `apps/mobile/env.dev` | `.dev` | có sẵn |
| `staging` | `apps/mobile/env.stg` | `.stg` | có sẵn |
| `prod` | `apps/mobile/env.prod` | không có | bạn phải tự tạo |

`env.prod` không có trong repo; chép tên key của `apps/mobile/env.dev` (`BASE_URL`, `WEB_DOMAIN`, `APP_LINK_MODE`, `APP_NAME`) và điền giá trị của bạn. `env.dev` và `env.stg` được commit có chủ ý, để bản clone mới build được: đừng để bí mật trong đó. `env.prod` bị git bỏ qua theo tên; `git check-ignore -v apps/mobile/env.prod` xác nhận điều đó.

Dart đọc `BASE_URL` và `APP_NAME` qua `EnvConstants` (`platform/core/lib/src/kernel/utils/env_constants.dart`). `WEB_DOMAIN` và `APP_LINK_MODE` chỉ Gradle và Xcode đọc ([`../guides/04_routing.md`](../guides/04_routing.md)). App yêu cầu key nào được khai báo trong profile dưới dạng `EnvRule`: `BASE_URL` bắt buộc ở `prod`, và bản prod để trống nó sẽ dừng ở màn hình lỗi boot (`P03`) thay vì chạy mà không có mạng ([`../guides/13_app_composition.md`](../guides/13_app_composition.md)). Muốn thêm key sản phẩm cần, thêm vào các file env, vào `AppProfile.env` và, nếu Dart đọc, vào `EnvConstants`.

---

## 6. Chạy app

Cả `flutter run` và `flutter build` phải chạy từ `apps/mobile/`: gốc workspace không có project `android/` hay `ios/`. Chạy từ gốc sẽ lỗi kiểu `Target file "lib/main.dart" not found`. Không bao giờ chạy `flutter create` ở gốc workspace.

```bash
cd apps/mobile
flutter run --flavor dev --dart-define-from-file=env.dev
```

`apps/mobile` chạy trên Android, iOS, web và Linux. Runner `android/` và `ios/` của nó được commit, kèm flavor native. Runner `web/` và `linux/` do `configure.dart` sinh và git bỏ qua, như mọi runner của `apps/admin`. Runner được sinh không có flavor native, nên đặt tên flavor bằng `--dart-define=APP_FLAVOR=<flavor>` thay cho `--flavor`, và giữ cổng web cố định (`localStorage` thuộc về origin):

```bash
flutter run -d chrome --web-port 5320 --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev   # admin: 5310
flutter run -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev
```

Thêm hoặc gỡ platform, và boot nó như CI: [`../guides/13_app_composition.md`](../guides/13_app_composition.md).

### Bạn sẽ thấy gì ở lần chạy đầu

Với `env.dev` được commit như hiện tại, app mẫu chạy được nhưng không đăng nhập được: `BASE_URL` trống và repo không kèm backend. Đó là chuyện bình thường, không phải cài đặt hỏng.

| Bước | Màn hình | Vì sao |
| :--- | :--- | :--- |
| 1 | Một splash (splash Dart trên Android; trên iOS splash native giữ suốt quá trình boot) | `PlatformFacts.splash` trong `apps/mobile/lib/app/app_profile.dart`. Trong lúc đó `auth` cố khôi phục phiên; không có token đã lưu thì nó trả lời "đã đăng xuất" ngay tại chỗ |
| 2 | Onboarding: "Welcome to Codebase" và nút **Get Started** | `onboarding` đóng góp vị trí vào app lần đầu. Chỉ hiện một lần |
| 3 | Đăng nhập: một ô email và một ô mật khẩu | Form chỉ kiểm tra cả hai đã được điền |
| 4 | Một spinner, rồi toast "A network error occurred. Please try again." | `POST /user/login` tới `BASE_URL` trống: một đường dẫn không có host, bị từ chối trước khi kết nối |

Để vượt bước 4, trỏ nó tới một backend (đặt `BASE_URL` trong `apps/mobile/env.dev`; endpoint và các trường response nằm ở [`../guides/08_networking.md`](../guides/08_networking.md)), hoặc tự viết data source đứng sau `IAuthRepository` ([`../guides/02_new_domain_data.md`](../guides/02_new_domain_data.md)). Test của module (`cd modules/auth && flutter test`) chạy với fake nên pass mà không cần server.

### Build APK

```bash
cd apps/mobile
flutter build apk --flavor dev --debug --dart-define-from-file=env.dev
```

Sản phẩm nằm ở `apps/mobile/build/app/outputs/flutter-apk/app-dev-debug.apk`. Lưu ý đường dẫn env tính từ `apps/mobile/`.

Hai thiết lập Android nên để nguyên. `apps/mobile/android/gradle.properties` đặt `android.builtInKotlin=true`: các plugin đã chuyển sang hỗ trợ Kotlin tích hợp của Flutter cần nó, và thiếu nó thì build chết vì một symbol không thấy bên trong plugin. Cảnh báo `KGP` về các plugin còn áp Kotlin Gradle Plugin là một hạn chót, không phải nhiễu. Và `AndroidManifest.xml` tắt backup app (`allowBackup="false"` và `data_extraction_rules`), vì khóa của secure storage nằm trong Android Keystore và không bao giờ được backup: khôi phục sẽ trả về giá trị app không giải mã được. Trên iOS, `Runner/AppDelegate.swift`, `SceneDelegate.swift` và `Info.plist` dùng vòng đời UIScene; giữ cả ba đi cùng nhau.

### Từ VS Code

`.vscode/launch.json` định nghĩa **App (Dev)**, **App (Staging)**, **App (Prod)**, **Mobile (Web, Dev)** và **Mobile (Linux, Dev)** cho `apps/mobile`, cùng **Admin (Web, Dev)** và **Admin (Desktop, Dev)** cho `apps/admin`. Các cấu hình web và desktop cần runner được sinh mà `configure.dart` ghi ra.

---

## 7. Kiểm tra cài đặt

```bash
flutter analyze                     # kỳ vọng: No issues found!
(cd platform/infra && flutter test)
```

Nếu `flutter analyze` không sạch:

| Bạn thấy | Nguyên nhân | Cách sửa |
| :--- | :--- | :--- |
| `Target of URI doesn't exist: 'firebase_options_dev.dart'` (và `_prod`, `_staging`) | Thiếu các Firebase options mà git bỏ qua | [§3](#3-tạo-firebase-options-bắt-buộc--repo-không-compile-nếu-thiếu), thật hoặc stub |
| `Target of URI doesn't exist` dưới `gen/language`, `Undefined name 'Assets'` | gen-l10n hoặc flutter_gen chưa chạy | `dart tools/workspace_setup/configure.dart` |
| `Undefined class '_$…'`, không thấy `.g.dart` / `.freezed.dart` / `.module.dart` | build_runner chưa chạy, hoặc đã cũ | `dart run build_runner build --workspace` |
| `configure.dart` dừng ở `composer runners` | Không có mạng, hoặc Flutter SDK chưa bật platform đó | Sửa nguyên nhân rồi chạy lại `dart tools/composer/composer.dart runners`, hoặc dùng `configure.dart --no-runners` cho build chỉ Android |

---

## 8. Biến nó thành của bạn

Template giao với tên giữ chỗ, và vài định danh trong đó thuộc về tác giả. Không gate nào kiểm tra chúng: đổi tên sót một chỗ vẫn analyze và build được, rồi lỗi muộn hơn khi upload lên store, khi push hay khi deep link. Đi qua các danh sách một lần, rồi chạy `flutter analyze`, `cd apps/mobile && flutter test test/di_smoke_test.dart` và một lần build APK debug (RULE-77).

### 8.1 Tên và định danh của app mobile

| Cái gì | Đổi ở đâu |
| :--- | :--- |
| Tên hiển thị | `APP_NAME` trong `apps/mobile/env.dev`, `env.stg`, `env.prod`; giá trị dự phòng là `name` trong `apps/mobile/lib/app/app_profile.dart`. Trên iOS nhãn là `APP_DISPLAY_NAME` trong `ios/Runner.xcodeproj/project.pbxproj` |
| Application ID Android | `namespace` và `applicationId` trong `apps/mobile/android/app/build.gradle.kts` (`com.example.codebase`; `.dev` và `.stg` đến từ `applicationIdSuffix`); chuyển `src/main/kotlin/com/example/codebase/` và dòng `package` của `MainActivity.kt` |
| Bundle ID và team iOS | mọi `PRODUCT_BUNDLE_IDENTIFIER` và `DEVELOPMENT_TEAM` trong `project.pbxproj` (team là Apple team ID của tác giả) |
| Scheme và domain deep link | `DEEP_LINK_SCHEME` theo flavor ở cả `build.gradle.kts` lẫn `project.pbxproj`; `WEB_DOMAIN` trong các file env ([`../guides/04_routing.md`](../guides/04_routing.md)) |
| Firebase | chạy `dart tools/firebase/firebase_config.dart --app mobile` với bundle ID mới (§3.1) |
| Fastlane | `app_bundle_ids` trong `apps/mobile/fastlane/Config.yaml` ([`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md)); các hậu tố phải khớp với Gradle và Xcode |
| Icon và splash | ảnh dưới `assets/branding/`, rồi `dart tools/theme_generator/theme_setting.dart --app mobile` |
| Chữ mẫu | `welcomeToOnboarding` và các key cùng loại trong `modules/onboarding/assets/language/*.arb`; giữ cùng key ở cả hai file (`arch_check` R21) |

Runner được sinh lấy application hoặc bundle ID từ domain tổ chức: truyền `--org <domain>` cho `dart tools/composer/composer.dart runners --app <id> --force`.

### 8.2 Những tên nên để nguyên

Tên package Dart (`codebase`, `mobile_app`, `admin_app`, `platform_*`, và id của từng module) cùng id app `mobile` và `admin` là nội bộ: không cái nào tới store hay người dùng. `arch_check` phân loại package theo đường dẫn, và composer suy ra `<id>_app` từ id app. Không có tool đổi tên, nên hãy giữ nguyên.

### 8.3 Flavor và ngôn ngữ

Flavor thứ tư không phải là sửa profile: `Flavor` trong `platform_core` có ba giá trị, và Gradle, Xcode, `Config.yaml` đều khai báo cùng ba cái đó. Trỏ `staging` tới backend QA của bạn qua `env.stg`. Một ngôn ngữ mới đụng tới mọi package có chuỗi và `Info.plist` của iOS: [`../guides/09_localization_theming.md`](../guides/09_localization_theming.md).

### 8.4 Giữ chỗ trong repo

| File | Thay |
| :--- | :--- |
| `SECURITY.md`, `CODE_OF_CONDUCT.md` | các địa chỉ `…@your-domain.example`, bằng địa chỉ có người theo dõi |
| `.github/CODEOWNERS` | mọi `@your-org/<team>`: GitHub âm thầm bỏ qua team không tồn tại |
| `.github/ISSUE_TEMPLATE/config.yml` | ba liên kết `github.com/CaoGiaHieu-dev/flutter-monorepo-codebase` |
| `LICENSE`, `README.md` / `README.vi.md`, `CLAUDE.md` | tên tác giả và tên dự án |
| `tools/code_review/` | tên dự án trong `review_prompt.md` (AI review tùy chọn) |
| `.github/ISSUE_TEMPLATE/bug_report.yml`, `feature_request.yml` | các label `bug`, `enhancement`, `triage` phải có trong repo của bạn |

Bạn cũng có thể bắt đầu lịch sử mới (`rm -rf .git && git init`) thay vì thừa hưởng của template. Khóa ký và bí mật CI không nằm trong repo; bạn tự tạo: [`../operations/02_fastlane_release.md`](../operations/02_fastlane_release.md), [`../operations/01_cicd.md`](../operations/01_cicd.md).

---

## Tiếp theo đi đâu

| Bạn muốn… | Đọc |
| :--- | :--- |
| Hiểu mỗi package làm gì | [02_project_tour.md](02_project_tour.md) |
| Biết khi nào chạy lệnh nào | [03_daily_workflow.md](03_daily_workflow.md) |
| Hiểu kiến trúc | [../architecture/01_overview.md](../architecture/01_overview.md) |
| **Bước tiếp:** build, test và gỡ feature đầu tiên của bạn, từ đầu đến cuối | [04_first_feature_tutorial.md](04_first_feature_tutorial.md) |
| Xây một feature thật | [../guides/01_new_feature.md](../guides/01_new_feature.md) |
