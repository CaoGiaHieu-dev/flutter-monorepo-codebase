<!-- translated-from: docs/en/operations/01_cicd.md@63804d7 -->
# CI/CD

Trang này trả lời: **có những pipeline nào, mỗi cái làm gì, chúng cần secret nào, và còn thiếu gì.** Đọc xong bạn có thể cấu hình secret của repo, kích hoạt một bản build, và tái hiện mọi bước CI ở máy mình trước khi push.

> [!IMPORTANT]
> Các pipeline release phụ thuộc vào secret của repo cho mọi đầu vào mà git bỏ qua: Firebase options, `google-services.json`, `env.prod`, keystore release, `Config.yaml` của fastlane ([§7](#7-secrets)). Thiếu chúng, pipeline dừng ở bước đầu tiên và nêu tên secret còn thiếu. Đừng cho rằng đã có dấu tích xanh cho tới khi bạn cấu hình xong và chạy pipeline một lần.

---

## 1. Danh mục pipeline

Template có sáu pipeline: năm cái trên GitHub Actions, một cái trên Azure DevOps.

| Pipeline | File | Kích hoạt | Kết quả |
|:---|:---|:---|:---|
| **PR Quality Check** | `.github/workflows/pr_quality_check.yml` | **PR vào `main`/`develop`/`master`** + thủ công | Pass/fail: cổng chặn merge, rồi build APK dev debug, boot web và Linux của mọi app khai báo chúng, và hai smoke test của module generator |
| Platforms (full matrix) | `.github/workflows/platforms_full.yml` | Push lên `main` (lọc theo path), merge queue, hằng tuần, PR gắn nhãn `ci:platforms`, thủ công | Boot test trên macOS, Windows, iOS simulator và Android emulator; build web release và Wasm |
| Build and Distribute | `.github/workflows/flutter_build.yml` | Thủ công | APK release đã ký lên Firebase App Distribution, kèm obfuscation symbol dưới dạng artifact |
| Fastlane build and distribute | `.github/workflows/fastlane.yml` | Thủ công | Giao cho các lane Fastlane |
| AI Code Review | `.github/workflows/code_review.yml` | PR + thủ công | Artifact báo cáo Markdown + comment trên PR (chỉ tham khảo) |
| Azure Build + Distribute | `azure-ci-cd.yml` | Chỉ thủ công | APK prod + artifact symbol lên Firebase |

Các workflow GitHub build hoặc kiểm tra repo đều khai báo `permissions: contents: read` chỉ-đọc. Chỉ job `report` của `platforms_full.yml` thêm `issues: write`, để mở issue cho một lần chạy theo lịch bị lỗi. `pr_quality_check.yml` là pipeline duy nhất chặn merge. Mục lục mọi workflow là `.github/workflows/README.md`.

---

## 2. `flutter_build.yml` — Build and Distribute

Pipeline release Android, chỉ chạy thủ công: **Actions → Build and Distribute → Run workflow**.

### Input

| Input | Bắt buộc | Mặc định | Ghi chú |
|:---|:---|:---|:---|
| `flavor` | có | `prod` | `dev` / `staging` / `prod` |
| `version` | có | `1.0.0` | Thành `--build-name`; số build là `github.run_number` |
| `notes` | không | không có | Nối vào release notes của Firebase |
| `groups` | không | `test` | Alias nhóm tester Firebase, ngăn cách bằng dấu phẩy; mỗi alias phải có trong console; để trống thì upload mà không mời ai |

### Các bước, theo thứ tự

1. Checkout, **Java 17**, Flutter từ `.fvmrc` (cùng một nguồn duy nhất mà mọi workflow đọc).
2. **Khôi phục đầu vào build bị git bỏ qua từ secret**, chỉ cho flavor được chọn ([§7](#7-secrets)): `firebase_options_<flavor>.dart` của flavor (hai flavor còn lại nhận stub chỉ để compile), `google-services.json`, và với prod thì `env.prod` cùng `keystore.jks` và `key.properties`. Thiếu secret thì fail ở đây kèm tên, trước khi tốn thời gian build. Gradle từ chối bản release prod nếu thiếu `key.properties` ([`02_fastlane_release.md` §4](02_fastlane_release.md#4-ký)). Staging chưa có secret keystore, nên bước này export `ORG_GRADLE_PROJECT_allowDevKeystoreForStaging=true` và in cảnh báo: bản staging được ký bằng keystore dev công khai.
3. `flutter pub get`, rồi `dart tools/workspace_setup/configure.dart --no-runners` (pub get, l10n, `build_runner`, barrel; bỏ qua runner được sinh vì bản build Android đọc `android/` đã commit).
4. **Build APK**: `cd apps/mobile`, rồi `flutter build apk --flavor="$FLAVOR" --build-name="$VERSION" --build-number="$GITHUB_RUN_NUMBER" --dart-define-from-file=<file env> --obfuscate --split-debug-info=<dir> --no-tree-shake-icons`.
5. **Upload obfuscation symbol** thành artifact (90 ngày) trước khi phân phối, để upload lỗi không làm mất chúng. Đọc một crash bằng `flutter symbolize -i <file-stack-trace> -d <artifact>/app.android-arm64.symbols`.
6. **Phân phối** bằng Firebase CLI, xác thực bằng `FIREBASE_SERVICE_ACCOUNT_KEY` ghi vào một file tạm.

`cd apps/mobile` không phải tùy chọn: project Flutter nằm ở đó, không ở gốc workspace. Firebase App ID không theo flavor: mọi flavor upload lên `secrets.FIREBASE_ANDROID_APP_ID`, nên đặt nó là app của flavor bạn dispatch. Job chạy trên `ubuntu-latest` vì runner macOS bị tính phí cao hơn nhiều.

---

## 3. `code_review.yml` — AI Code Review

Chạy bộ review dùng Gemini của repo (`tools/code_review/code_review.dart`) trên các pull request đụng tới Dart dưới `apps/*/lib`, `modules/` hoặc `platform/`, cộng một lần dispatch thủ công với phạm vi và ngôn ngữ báo cáo. Nó upload báo cáo Markdown và đăng comment review inline ở các dòng nằm trong diff của PR.

Không có secret `GEMINI_API_KEY` (người dùng template mới, hoặc PR từ fork) thì bộ review bị bỏ qua kèm một thông báo và job vẫn xanh. Bước cuối đếm các phát hiện mức HIGH và cảnh báo, nhưng `exit 1` bị comment: **review chỉ mang tính tham khảo và không bao giờ chặn merge.** Chỉ bỏ comment khi bạn tin tỉ lệ dương tính giả của bộ review.

---

## 4. `fastlane.yml` — Fastlane build and distribute

Dispatch thủ công giao việc build cho Fastlane, chạy từ gốc repo (`fastlane/Fastfile` ở gốc import các lane từ `apps/mobile/fastlane/`; [`02_fastlane_release.md` §1](02_fastlane_release.md#1-vì-sao-chạy-được-từ-bất-kỳ-đâu)).

### Input

| Input | Mặc định | Ghi chú |
|:---|:---|:---|
| `build-on` | `self-hosted` | `self-hosted` hoặc `macos-latest`; thứ gì build iOS cần một máy Mac đã cài ký |
| `platform` | `both` | `both`, `android` hoặc `ios` |
| `flutter_version` | trống | Trống nghĩa là phiên bản `.fvmrc` ghim; có giá trị thì giá trị thắng |
| `version`, `build_number` | `1.0.0`, trống | `--build-name`; số build trống nghĩa là bản mới nhất trên store hoặc Firebase cộng một |
| `flavor`, `build_type` | `prod`, `apk` | `dev` / `staging` / `prod`; build type chỉ cho Android |
| `change_log` | `Initial release` | Release notes; luôn thắng mọi file cũ |
| `distribute_store`, `track` | `false`, `internal` | Play Store và/hoặc TestFlight; `track` là track của Play |
| `distribute_firebase` | `true` | Firebase App Distribution |

### Các bước

1. Checkout, Java 17, Ruby 3.3 với `bundle install` ở gốc (`Gemfile` ở gốc nạp plugin từ `apps/mobile/fastlane/Pluginfile`), Flutter ở phiên bản đã resolve.
2. **Khôi phục đầu vào build bị git bỏ qua từ secret**: `Config.yaml`, file Firebase của flavor, `env.prod`, keystore release (prod), và các file credential mà `Config.yaml` trỏ tới; chỉ những file mà kiểu phân phối đã chọn cần.
3. `bundle exec fastlane <lane> …`. Input tới script qua `env:`, không bao giờ nội suy, nên change log có dấu nháy vẫn được truyền nguyên văn. Lane tự thiết lập toolchain (`pub get`, `gen-l10n`, `build_runner`, barrel của platform).
4. **Upload obfuscation symbol** thành artifact (90 ngày), kể cả khi phân phối lỗi.

Ký code iOS không được workflow nào thiết lập: `platform: both` hoặc `ios` cần runner mà keychain đã có chứng chỉ, trên thực tế là một máy Mac self-hosted.

---

## 5. `azure-ci-cd.yml` — Azure DevOps

Hai stage trên pool self-hosted tên `codebase`, `trigger: none`. **Build**: tải `env.prod`, `firebase_options_prod.dart` và `google-services.prod.json` dưới dạng secure file, cài Flutter, `flutter pub get`, `dart tools/workspace_setup/configure.dart`, tải các file keystore, build APK prod, và publish APK cùng obfuscation symbol thành artifact. **Distribute**: tải artifact và Firebase service account rồi chạy `firebase appdistribution:distribute`. Nó chỉ build prod. Định nghĩa các biến pipeline `flutter-version`, `flutterPath`, `version`, `numberBuild`, `note` và `FIREBASE-ANDROID-ID` ở tab Variables của Azure; secure file thiếu trong library làm task của nó fail trước khi build gì. Các task iOS có sẵn nhưng bị comment.

---

## 6. Cổng chất lượng

`pr_quality_check.yml` chạy trên mọi pull request vào `main`, `develop` hoặc `master`. Nó là pipeline duy nhất chặn được merge. Job `quality`, theo thứ tự: checkout, Flutter từ `.fvmrc`, `flutter pub get`, rồi:

| # | Gate | Lệnh | Chặn |
|:--|:---|:---|:---|
| 1 | Rule kiến trúc | `dart tools/arch_check/check.dart` | có |
| 1 | Test riêng của các tool gate | `cd tools && dart test` | có |
| | Thiết lập: codegen, stub Firebase chỉ để compile, các runner được sinh | `dart tools/workspace_setup/configure.dart --stub-firebase` | có |
| | Barrel khớp generator (RULE-75) | fail nếu bất kỳ file `*.dart` đang theo dõi đổi hoặc xuất hiện file chưa theo dõi | có |
| 2 | Phân tích tĩnh, 0 vấn đề kể cả info | `flutter analyze` | có |
| 3 | Test, theo từng package | `flutter test --coverage` trong mọi package có `test/`, trừ `tools/` | có |
| | Báo cáo coverage | `dart tools/coverage_report/report.dart` | không, chỉ tham khảo |
| 4 | Catalog lệch | `dart tools/dependency_sync.dart --check` | có |
| 5 | Tài liệu đúng và đồng đều en/vi | `dart tools/docs_check/check.dart` | có |
| | Kiểm dependency thừa (RULE-06) | `dart tools/unused_checker/check_unused_packages.dart` | có |
| | Platform cần boot, lấy từ profile của app | `dart tools/composer/composer.dart matrix pr`, đầu ra dùng cho job `platforms` | có |

Gate 1 chạy đầu có chủ ý: nó chỉ đọc import và pubspec, không cần codegen, nên lỗi phân tầng fail ngay sau khi resolve dependency. Không có lock file nào được commit, nên Gate 4 là thứ giữ một PR đúng với version đã khai báo. Gate 3 lặp theo package vì test nằm trong `test/` riêng của từng package và một `flutter test` ở gốc không tìm thấy chúng; nó fail khi không tìm thấy gì. `test/di_smoke_test.dart` của mỗi app nằm trong đó (RULE-63). Mỗi gate là một script dưới `tools/`, và các gate có test riêng trong `tools/test/` (RULE-64).

`flutter analyze` sạch không chứng minh app build được: `analysis_options.yaml` loại file sinh ra, nên một type chuyển giữa các package có thể để `.freezed.dart` tham chiếu một symbol nó không thấy. Chỉ một bản build thật mới bắt được (RULE-77). Đó là việc của bốn job còn lại, mỗi job `needs: quality`:

- **`build`**: Java 17, `configure.dart --stub-firebase --no-runners`, rồi `cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev`. Debug không cần keystore và `env.dev` được commit, nên không cần secret.
- **`generator-smoke`**: không gì khác chạy các template Mustache của module generator, nên job này sinh một module BLoC có tab (`dart tools/module_generator/generate.dart smoke --sm bloc --route tab`) và bắt nó qua `flutter analyze`, test của chính nó, `arch_check` và kiểm dependency thừa.
- **`generator-smoke-compose`**: sinh một module Provider với route stack (`smoke_p`), một module không có state management và không có route (`smoke_n`), một module không UI (`smoke_d --no-ui`), và một app hoàn chỉnh (`composer new smoke_app --platforms android,ios,web,linux --modules smoke_p,smoke_d`). Rồi chạy `pub get`, codegen, `composer runners --app smoke_app --platform web`, `flutter analyze`, `arch_check`, `dependency_sync --check`, test của các package mới và của app mới, smoke test của `apps/mobile` và `apps/admin`, và boot app mới trên web.
- **`platforms`**: boot mọi app khai báo web hoặc Linux (bên dưới).

Đặt cả năm job làm status check bắt buộc trong branch protection rule; `platforms` chạy một lần cho mỗi app, nên mỗi lần chạy của nó là một check riêng.

### Boot platform (RULE-83)

Build không phải boot: một bản build web đã compile, analyze sạch và qua mọi unit test mà vẫn hiện trang trắng. Mỗi app giữ `integration_test/boot_test.dart`, chạy `main()` trên thiết bị và fail trừ khi `debugBootStage()` đạt `BootStage.shown`. Không workflow nào liệt kê app hay platform: các dòng đến từ `lib/app/app_profile.dart` của từng app qua `dart tools/composer/composer.dart matrix pr|full`, nên app hoặc platform mới không cần sửa workflow. Mọi lần boot là flavor `dev` với `env.dev`.

**Mỗi PR: job `platforms`.** Một job cho mỗi app khai báo web hoặc Linux, trên ubuntu, timeout 40 phút (prompt keyring của Linux không tự kết thúc). Sau `configure.dart --stub-firebase` (sinh các runner) nó boot:

- **web**: `browser-actions/setup-chrome` cài Chrome và chromedriver khớp ở cổng 4444, và `flutter drive … -d web-server --headless` chạy boot test;
- **Linux, hai lần**, dưới Xvfb: một lần với `gnome-keyring` đã mở khóa trên một session bus riêng (bước này rồi kiểm tra Secret Service giữ một mục), một lần với `DBUS_SESSION_BUS_ADDRESS=unix:path=/nonexistent/bus`, nơi `SecureStoragePolicy.memoryFallback` giữ giá trị bảo mật trong bộ nhớ và app vẫn phải boot.

**Ma trận đầy đủ: `platforms_full.yml`.** Các platform mà một PR không boot. Job `plan` in `matrix full` (một dòng cho mỗi app và mỗi Android, iOS, Windows hoặc macOS đã khai báo) và các app web; rồi `boot` chạy theo từng dòng trên OS của dòng đó (macOS và Windows chạy boot test; iOS build cho simulator rồi boot; Android build APK debug rồi boot emulator API 34), `web-release` build mọi app web bằng `flutter build web --release` và `--wasm` (chỉ compile), và `report` mở hoặc cập nhật issue "Platforms (full matrix) failing" chỉ khi một lần chạy theo lịch bị lỗi. Dòng của app có `lib/firebase/` chỉ boot khi secret `FIREBASE_CONFIG_ARCHIVE` được đặt; nếu không thì chặng đó build và đăng một thông báo.

Nó chạy khi push lên `main` đụng tới `platform/**`, `modules/**`, `tools/composer/**`, `tools/workspace_setup/**`, `tools/shared/**`, `tools/barrel_generator/**`, `apps/**`, `pubspec_dependencies.yaml`, `.fvmrc` hoặc chính file workflow; khi `merge_group`; hằng tuần vào thứ Hai 03:17 UTC (không có lockfile nên cái này bắt dependency trôi và runner image lệch); khi PR mang nhãn `ci:platforms`; và bằng tay. GitHub không có sẵn nhãn `ci:platforms`: tạo nó một lần, và chạy workflow bằng tay một lần trước khi dựa vào nó, vì macOS, Windows, iOS và emulator không chạy ở nơi nào khác.

**Cache.** Không có lockfile nào được commit, nên mỗi `subosito/flutter-action` khóa pub cache theo `pubspec_dependencies.yaml` và mọi `pubspec.yaml`. Cache `sqlite3.wasm` được khôi phục trước `configure.dart` (bước cuối của nó đọc cache) và cache build-hook native sau nó (`flutter clean` của nó xóa `.dart_tool/`). Đầu ra codegen không bao giờ được cache.

**Còn thiếu:** các pipeline release đều chạy thủ công và không chạy gate nào của riêng chúng, nên một lần dispatch từ nhánh chưa từng mở PR sẽ build, ký và phân phối code chưa được kiểm. Thêm các gate vào `flutter_build.yml` giữa "Install Dependencies" và "Build APK", hoặc chỉ cắt release từ nhánh đã merge.

---

## 7. Secrets

### GitHub Actions

Mọi file dưới đây đều bị git bỏ qua, nên runner sạch không có file nào; các workflow release giải mã chúng từ secret. `<FLAVOR>` là `DEV`, `STAGING` hoặc `PROD`; chỉ cần flavor đang build. Trừ khi ghi raw, một secret chứa base64 của file (`base64 -w0 <file>`; thiếu `-w0` thì Linux chèn ngắt dòng và `base64 -d` lỗi).

| Secret | Ghi vào | Dùng bởi | Cách tạo |
|:---|:---|:---|:---|
| `FIREBASE_OPTIONS_<FLAVOR>_DART_B64` | `apps/mobile/lib/firebase/firebase_options_<flavor>.dart` | `flutter_build.yml`, `fastlane.yml` | `dart tools/firebase/firebase_config.dart --app mobile`, rồi base64 file |
| `GOOGLE_SERVICES_<FLAVOR>_JSON_B64` | `apps/mobile/android/app/src/<flavor>/google-services.json` | cả hai, Android | base64 file |
| `GOOGLE_SERVICE_INFO_<FLAVOR>_PLIST_B64` | `ios/flavors/<flavor>/GoogleService-Info.plist` under `apps/mobile/` | `fastlane.yml`, iOS; tùy chọn | base64 file |
| `ENV_PROD_B64` | `apps/mobile/env.prod` | cả hai, bản build prod | base64 file |
| `KEYSTORE_BASE64` | `apps/mobile/android/keystore.jks` | cả hai, Android prod | base64 `upload-keystore.jks` |
| `KEYSTORE_PASSWORD` / `KEY_PASSWORD` / `KEY_ALIAS` | `apps/mobile/android/key.properties` (raw) | cả hai, Android prod | Mật khẩu keystore, mật khẩu key, alias của key |
| `FASTLANE_CONFIG_YAML_B64` | `apps/mobile/fastlane/Config.yaml` | `fastlane.yml`, luôn luôn | base64 file |
| `FIREBASE_SERVICE_ACCOUNT_KEY` | JSON raw; một file tạm cho Firebase CLI, hoặc `firebase.credentials_map.<flavor>` trong `Config.yaml` | cả hai, phân phối Firebase | Một service account có vai trò Firebase App Distribution Admin |
| `GOOGLE_PLAY_JSON_KEY_B64` | `paths.google_play_key_prod` từ `Config.yaml` | `fastlane.yml`, Play Store | base64 JSON service account của Play |
| `APP_STORE_CONNECT_API_KEY_P8_B64` | `paths.app_store_connect_key_filepath`, phải kết thúc bằng `AuthKey_<api_key_id>.p8` | `fastlane.yml`, TestFlight | base64 `AuthKey_XXXX.p8` |
| `FIREBASE_ANDROID_APP_ID` | không có | `flutter_build.yml` | Firebase App ID, ví dụ `1:1234567890:android:abcdef` |
| `GEMINI_API_KEY` | không có | `code_review.yml` | Tạo tại <https://aistudio.google.com/app/apikey> |
| `FIREBASE_CONFIG_ARCHIVE` | giải nén vào `apps/<id>/` trước `configure.dart` | `platforms_full.yml`, tùy chọn | `cd apps/mobile && tar -czf - lib/firebase/firebase_options_*.dart android/app/src/*/google-services.json ios/flavors/*/GoogleService-Info.plist \| base64 -w0` |

`GITHUB_TOKEN` do GitHub cấp. Thêm các secret khác ở **Settings → Secrets and variables → Actions**. Secret keystore prod là bắt buộc cho prod; với staging, xem cảnh báo ở §2.

### Azure DevOps

Azure dùng thư viện **Secure files** thay thế (**Pipelines → Library → Secure files**), với đúng các tên sau: `env.prod`, `firebase_options_prod.dart`, `google-services.prod.json`, `key.properties` (kèm `storeFile=../keystore.jks`), `keystore.jks`, và `firebase-service-account.json` (cùng JSON với `FIREBASE_SERVICE_ACCOUNT_KEY` của GitHub, dùng ở stage Distribute). `FIREBASE-ANDROID-ID` là một biến pipeline.

---

## 8. Tái hiện CI ở máy mình

Chạy những lệnh này trước khi push; chúng là các lệnh pipeline dùng.

```bash
# 1. pub get thường, rồi Gate 1: phần đầu của pr_quality_check.yml, không cần codegen
flutter pub get
dart tools/arch_check/check.dart
(cd tools && dart test)

# 2. Thiết lập workspace đầy đủ (bước setup của CI), rồi các gate còn lại theo thứ tự.
#    Kiểm barrel của CI là cây làm việc sau bước này:
#    `git status -- '*.dart'` không được hiện gì mà bạn không tự đổi
dart tools/workspace_setup/configure.dart --stub-firebase
flutter analyze
dart tools/dependency_sync.dart --check
dart tools/docs_check/check.dart
dart tools/unused_checker/check_unused_packages.dart

# 3. Test theo từng package (Gate 3), rồi bảng coverage
for pubspec in $(find apps modules platform -name pubspec.yaml -not -path '*/build/*' -not -path '*/.dart_tool/*' | sort); do
  dir=$(dirname "$pubspec")
  [ -d "$dir/test" ] || continue
  (cd "$dir" && flutter test --coverage) || { echo "FAILED: $dir"; break; }
done
dart tools/coverage_report/report.dart

# 4. Job platforms: boot test của mỗi app trên web và Linux
#    (chromedriver ở :4444 cho web; màn hình và Secret Service cho Linux)
dart tools/composer/composer.dart matrix pr
(cd apps/admin && flutter test integration_test/boot_test.dart -d linux --dart-define-from-file=env.dev --dart-define=APP_FLAVOR=dev)

# 5. Job build, và các job generator-smoke trong một bản clone nháp, không bao giờ trong cây làm việc của bạn:
(cd apps/mobile && flutter build apk --flavor dev --debug --dart-define-from-file=env.dev)
dart tools/module_generator/generate.dart smoke --sm bloc --route tab
flutter analyze && (cd modules/smoke && flutter test) && dart tools/arch_check/check.dart
```

Ở máy local đường dẫn dart-define là `env.dev`, tính từ `apps/mobile/`; CI trỏ tới cùng các file bằng đường dẫn tuyệt đối. Bản build đầu tiên trên máy sạch cần các Firebase options và `google-services.json` mà `configure.dart --stub-firebase` tạo stub (đủ cho phân tích, test và build debug, chưa đủ cho Firebase chạy thật).

---

## 9. Danh sách việc cần sửa

Các mục đang mở, theo thứ tự ưu tiên tương đối:

- [ ] `flutter_build.yml`: chạy các gate của `pr_quality_check.yml` trước khi build, để một lần dispatch thủ công không thể phát hành code chưa được kiểm
- [ ] `flutter_build.yml` và `fastlane.yml`: thêm secret keystore cho staging, khôi phục `apps/mobile/android/key-stg.properties` từ chúng và bỏ tùy chọn `allowDevKeystoreForStaging`
- [ ] `code_review.yml`: quyết định có bỏ comment `exit 1` hay không
- [ ] `platforms_full.yml`: tạo nhãn `ci:platforms` và chạy workflow bằng tay một lần: các chặng macOS, Windows, iOS và emulator của nó chưa từng chạy trong repo này
- [ ] `flutter_build.yml`: làm `FIREBASE_ANDROID_APP_ID` theo từng flavor
- [ ] `fastlane.yml`: cài ký iOS (ví dụ `match`) nếu muốn build iOS trên runner do GitHub cung cấp

---

## Xem thêm

- [`02_fastlane_release.md`](02_fastlane_release.md): lane, ký và quy trình release
- [`../getting-started/01_setup.md`](../getting-started/01_setup.md): chạy lần đầu, khởi tạo Firebase, flavor
- [`../reference/03_tooling.md`](../reference/03_tooling.md): mọi script dưới `tools/`
