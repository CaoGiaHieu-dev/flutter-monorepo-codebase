<!-- translated-from: docs/en/operations/02_fastlane_release.md@63804d7 -->
# Fastlane & Release

Trang này trả lời: **Fastlane được nối dây thế nào, có những lane nào và chúng nhận gì, app được ký ra sao, và quy trình release đầy đủ là gì.** Đọc xong bạn có thể cấu hình `Config.yaml`, chạy bất kỳ lane nào từ gốc repo, và đưa một bản build lên Firebase App Distribution, Google Play hoặc TestFlight.

> [!IMPORTANT]
> Hai file bạn phải tự cung cấp: một **keystore release** (`key.properties`, cộng `key-stg.properties` cho staging), thiếu nó thì bản build release staging hoặc prod từ chối chạy ([§4](#4-ký)), và **`apps/mobile/env.prod`**, thiếu nó thì build prod fail cứng ([§6](#6-flavor-và-file-env)). Đọc cả hai trước lần upload lên store đầu tiên.

---

## 1. Vì sao chạy được từ bất kỳ đâu

Fastlane thường buộc bạn vào thư mục chứa `Fastfile`. Repo này bỏ ràng buộc đó bằng một proxy hai file.

```
Gemfile                        ← root: fastlane + cocoapods, loads fastlane/Pluginfile
fastlane/Fastfile              ← root proxy
fastlane/Pluginfile            ← forwards to apps/mobile/fastlane/Pluginfile
apps/mobile/Gemfile            ← same gems, for running from apps/mobile/
apps/mobile/fastlane/Fastfile          ← real entry point
apps/mobile/fastlane/Pluginfile        ← the ONE plugin list
apps/mobile/fastlane/modules/
    helpers.rb                 ← config loading + all shared logic
    android_lanes.rb           ← platform :android
    ios_lanes.rb               ← platform :ios
    flutter_lanes.rb           ← cross-platform lanes
apps/mobile/fastlane/Config.yaml       ← YOUR config (gitignored, created by you)
apps/mobile/fastlane/Config.example.yaml
```

`fastlane/Fastfile` ở gốc chỉ import các module thật. Nó cố ý không `Dir.chdir`: Fastlane parse Fastfile bên trong khối `chdir` của chính nó rồi khôi phục thư mục, nên một `chdir` ở đó bị hoàn tác trước khi lane nào chạy. Thay vào đó, mọi đường dẫn trong các module được resolve tuyệt đối từ vị trí của chính file (`apps/mobile/fastlane/modules/helpers.rb`):

```ruby
FASTLANE_DIR = File.expand_path("..", __dir__)   # apps/mobile/fastlane
APP_DIR = File.expand_path("..", FASTLANE_DIR)   # apps/mobile
CONFIG_FILE = File.join(FASTLANE_DIR, "Config.yaml")
```

File dart-define, `ExportOptions.plist`, artifact build, `ios/` cho CocoaPods và mọi đường dẫn credential từ `Config.yaml` đều dựng từ `APP_DIR`, và `flutter build` chạy bên trong `APP_DIR`. Vì vậy `bundle exec fastlane android build …` chạy giống hệt từ gốc repo và từ `apps/mobile/`. Cả hai Fastfile đặt `FASTLANE_SKIP_DOCS` để một lần chạy không ghi lại `README.md`, và đặt encoding ngoài mặc định của Ruby là UTF-8.

---

## 2. Cấu hình

`Config.yaml` là bắt buộc: `helpers.rb` dừng ngay nếu thiếu. Tạo nó một lần:

```bash
cp apps/mobile/fastlane/Config.example.yaml apps/mobile/fastlane/Config.yaml
```

`apps/mobile/fastlane/.gitignore` bỏ qua `*.yaml` (trừ file ví dụ), nên `Config.yaml` đã điền của bạn và mọi credential `*.json` / `*.p8` bên cạnh nằm ngoài git. Trong CI, `fastlane.yml` ghi nó từ secret `FASTLANE_CONFIG_YAML_B64` ([`01_cicd.md` §7](01_cicd.md#7-secrets)). Đường dẫn tương đối trong `Config.yaml` được resolve theo `apps/mobile/`, dù bạn chạy fastlane từ thư mục nào; đường dẫn tuyệt đối dùng nguyên.

### Các trường cần điền

| Key | Ý nghĩa |
|:---|:---|
| `flutter.default_version` | Câu trả lời mặc định cho prompt "Flutter version". `stable` nghĩa là Flutter mà máy này resolve (ghim `.fvmrc` khi đã cài fvm, không thì cái trên PATH); phiên bản chính xác phải khớp nó ([§7](#7-thiết-lập-toolchain-bên-trong-một-lane)) |
| `default_app_version` | Câu trả lời mặc định cho prompt "app version" |
| `valid_flavors` | Tên flavor được chấp nhận. `none` luôn được chấp nhận thêm vào danh sách này |
| `app_bundle_ids.ios` / `.android` | Bundle ID gốc, không có hậu tố flavor |
| `firebase.app_ids.<platform>.<flavor>` | Firebase App ID theo platform và flavor, cộng key `default`. Flavor không có mục sẽ lùi về `default` kèm cảnh báo, tức upload lên app mặc định |
| `firebase.credentials_map.<flavor>` | Đường dẫn JSON service account của Firebase theo flavor; không có mục thì lùi về `default` |
| `app_store_connect.api_key_id` / `.issuer_id` | Định danh API key của App Store Connect |
| `app_store_connect.apple_ids.<flavor>` | Apple ID dạng số theo flavor, bắt buộc cho việc upload TestFlight |
| `paths.firebase_testers_file` | File văn bản chứa email tester cho Firebase App Distribution |
| `paths.google_play_key_prod` / `_dev` | Các file JSON service account của Google Play |
| `paths.app_store_connect_key_filepath` | File API key `.p8`. Tên của nó phải là `AuthKey_<app_store_connect.api_key_id>.p8`: `xcrun altool --apiKey <id>` không nhận đường dẫn key và chỉ tìm key theo tên đó. Ở máy local, file đặt tên khác vẫn upload được qua một bản sao tạm đổi tên kèm cảnh báo; `fastlane.yml` từ chối nó |

### Gem và plugin

Plugin duy nhất, `fastlane-plugin-firebase_app_distribution`, đã được liệt kê trong `apps/mobile/fastlane/Pluginfile`. Cài mọi thứ một lần và luôn chạy qua Bundler:

```bash
bundle install                         # from the repository root (or from apps/mobile/)
bundle exec fastlane android build …   # same from either directory
```

Các file `Gemfile.lock` được sinh và không commit (`.gitignore` ở gốc bỏ qua mọi `*.lock`), nên mỗi máy và mỗi lần CI resolve các gem tương thích mới nhất; thêm ràng buộc phiên bản vào cả hai Gemfile để giữ một gem lại. Chúng cần Ruby 3.2 trở lên (`fastlane.yml` dùng 3.3). Nếu `bundle exec fastlane` trả `bundler: command not found: fastlane` sau khi cài thành công, thư mục chứa file thực thi của gem không nằm trong `PATH` (`gem env | grep "EXECUTABLE DIRECTORY"` cho biết tên nó). Đừng chạy `fastlane add_plugin`: plugin đã có sẵn, lệnh này tương tác nên lỗi trong CI. Thêm plugin mới bằng tay vào `apps/mobile/fastlane/Pluginfile`.

---

## 3. Lane

Mọi lane đều tương tác: tham số nào bạn bỏ sẽ được hỏi, và truyền nó trên dòng lệnh thì bỏ qua prompt, đó là điều làm lane thân thiện với CI. Không có terminal (CI, pipe) thì tham số bị bỏ nhận giá trị mặc định và lane nói rõ: `flutter_version` → `flutter.default_version`, `version` → `default_app_version`, `build_number` → `auto`, `build_type` → `apk`, `track` → `internal`, và `distribute_store` / `distribute_firebase` → `false`, nên không gì được upload trừ khi dòng lệnh yêu cầu. `flavor` không có mặc định. Giá trị dòng lệnh được kiểm trước mọi bước thiết lập: `version` là một đến ba số nguyên ngăn bởi dấu chấm, `build_number` là số nguyên dương hoặc `auto`, `build_type` là `apk` hoặc `aab`, `flavor` thuộc `valid_flavors`.

### Android — `apps/mobile/fastlane/modules/android_lanes.rb`

| Lane | Làm gì | Tham số |
|:---|:---|:---|
| `android build` | Build APK hoặc AAB và phân phối | `flavor`, `build_type` (`apk`/`aab`), `version`, `build_number`, `flutter_version`, `distribute_store`, `distribute_firebase`, `track`, `change_log`, `change_log_file`, `skip_setup`, `skip_build`, `flutter_upgrade` |
| `android upload` | Upload artifact đã build sẵn lên Play (ép `skip_build`, `skip_setup`, `distribute_store:true`) | `flavor`, `build_type`, `version`, `track` |
| `android store` | Release prod lên Play (ép `flavor:prod`, `build_type:aab`, `distribute_store:true`) | `version`, `build_number`, `track` |

### iOS — `apps/mobile/fastlane/modules/ios_lanes.rb`

| Lane | Làm gì | Tham số |
|:---|:---|:---|
| `ios build` | Build IPA và phân phối lên TestFlight và/hoặc Firebase | `flavor`, `version`, `build_number`, `flutter_version`, `distribute_store`, `distribute_firebase`, `change_log`, `change_log_file`, `skip_setup`, `skip_build`, `flutter_upgrade` |
| `ios upload` | Upload IPA có sẵn lên TestFlight, không build lại | `flavor`, `version` |
| `ios store` | Release prod lên TestFlight (ép `flavor:prod`, `distribute_store:true`) | `version`, `build_number` |

### Đa nền tảng — `apps/mobile/fastlane/modules/flutter_lanes.rb`

| Lane | Làm gì | Tham số |
|:---|:---|:---|
| `flutter` | Hỏi một lần các input chung, dựng toolchain một lần, rồi chạy `fastlane ios build` tiếp đến `fastlane android build` | `flavor`, `version`, `build_number`, `build_type`, `flutter_version`, `distribute_store`, `distribute_firebase`, `track`, `change_log`, `skip_setup`, `flutter_upgrade` |
| `store` | Cùng cách điều phối với mặc định prod và store: `ios store` rồi `android store` | `version`, `build_number`, `track`, `flutter_version`, `change_log`, `skip_setup`, `flutter_upgrade` |

Cả hai lane đa nền tảng chạy iOS trước và hủy cả lần chạy nếu nó lỗi. Mọi lane iOS cần macOS có Xcode: trên máy khác nó dừng trước prompt đầu tiên, nêu tên lane và máy. Trên Linux, build Android bằng `android build` / `android store`.

### Change log

Một lane lấy change log theo thứ tự: `change_log:` (luôn thắng), `change_log_file:` (đường dẫn truyền rõ ràng; các lane đa nền tảng ghi nó một lần vào thư mục tạm ngoài repo và xóa sau đó), rồi một prompt tương tác. Không gì được đọc ngầm. Các track hợp lệ là `internal`, `alpha` (closed testing), `beta` (open testing) và `production`; một track closed-testing tùy chỉnh tạo trong Play Console được truyền bằng tên riêng của nó dưới dạng `track:<name>`.

### Ví dụ

```bash
# Dev APK to Firebase testers
bundle exec fastlane android build flavor:dev build_type:apk distribute_firebase:true change_log:"Fix login bug"

# Local build only — no distribution, no toolchain setup (fastest)
bundle exec fastlane android build flavor:dev build_type:apk distribute_firebase:false distribute_store:false skip_setup:true

# Prod AAB to the Play internal track
bundle exec fastlane android store version:1.2.0 build_number:45 track:internal

# Prod IPA to TestFlight
bundle exec fastlane ios store version:1.2.0 build_number:45

# Both platforms, dev flavor, Firebase only
bundle exec fastlane flutter flavor:dev version:1.2.0 build_number:auto distribute_firebase:true distribute_store:false

# Both platforms, prod, to both stores
bundle exec fastlane store version:1.2.0 build_number:auto track:internal
```

### Số build

`build_number` nhận số nguyên dương hoặc `auto` (giá trị rỗng cũng nghĩa là `auto`). Với `auto`, `determine_build_number` tự tính:

| Phân phối | `auto` resolve thành |
|:---|:---|
| store, iOS | build TestFlight mới nhất cho phiên bản đó + 1 |
| store, Android | version code Google Play cao nhất trên track + 1 |
| chỉ Firebase | release Firebase App Distribution mới nhất + 1 |
| không (build local) | số build trong `apps/mobile/pubspec.yaml` (`version: 1.0.0+N` cho `N`) |

Khi `auto` cần store hoặc Firebase mà việc tra cứu lỗi (thiếu file credential, vẫn còn placeholder ví dụ trong `Config.yaml`), lane dừng trước mọi bước thiết lập và bảo bạn truyền `build_number:<n>`. Nó không bao giờ lùi về số trong pubspec ở đó, vì số ấy sẽ đụng với một release đã upload. `versionCode` và `versionName` được gắn với Flutter trong `build.gradle.kts`, nên `--build-number` / `--build-name` mà lane truyền thắng pubspec.

---

## 4. Ký

`apps/mobile/android/app/build.gradle.kts` khai báo ba signing config, mỗi cái đọc một file properties từ `apps/mobile/android/`:

| Config | File properties | Dùng bởi flavor |
|:---|:---|:---|
| `dev` | `key-dev.properties` | `dev` |
| `staging` | `key-stg.properties` | `staging` |
| `prod` | `key.properties` | `prod` |

### Build release từ chối key dev

| Build | Flavor `staging` / `prod` thiếu file properties của nó |
|:---|:---|
| `--debug`, `--profile` | Ký bằng key dev đã commit, nên bản clone mới chạy được mọi flavor |
| `--release` (APK hoặc AAB) | Fail ở `pre<Flavor>ReleaseBuild`, trước khi gói hay ký gì |

Lỗi nêu tên file còn thiếu. Chốt chặn gắn vào task `pre…ReleaseBuild` mà mọi điểm vào release đều chạy (`flutter build`, các lane Fastlane, `./gradlew assemble…|bundle…`), nên không đường nào tạo được bản release ký bằng key công khai. Các lane Android kiểm tra điều tương tự trước mọi thứ khác, nên thiếu file sẽ dừng `android build flavor:prod|staging` trong khoảng hai giây.

Riêng staging có một lối thoát, cho pipeline cố ý phát staging cho tester bằng key dev: `-PallowDevKeystoreForStaging=true`, hoặc `export ORG_GRADLE_PROJECT_allowDevKeystoreForStaging=true` cho cả một job CI. Prod không có. Ai cũng ký được bản cập nhật cho app staging ký bằng key dev, nên hãy dùng `key-stg.properties` thật.

### Keystore dev được commit

`apps/mobile/android/key-dev.properties` và `keystore-dev.jks` được theo dõi trong git để bản clone mới build và chạy được. Với `dev` thì không sao; `apps/mobile/android/.gitignore` bỏ qua mọi `*.jks`, `*.keystore`, `key.properties` và `key-*.properties` khác.

> [!CAUTION]
> Không bao giờ phát hành bản production bằng keystore dev. Nó công khai trong repo: ai cũng ký được một APK mà hệ điều hành coi là bản cập nhật cho app của bạn.

Tạo key release của riêng bạn:

```bash
keytool -genkey -v -keystore ~/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Rồi tạo `apps/mobile/android/key.properties` (đã được git bỏ qua):

```properties
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

Staging đọc `key-stg.properties` cùng định dạng, tốt nhất trỏ tới một key thứ hai. Giữ `.jks` ngoài repo và sao lưu ở nơi bền vững: mất nó nghĩa là bạn không bao giờ phát hành được bản cập nhật cho listing Play đó nữa (RULE-66).

---

## 5. Bundle ID

`helpers.rb` suy ra bundle ID bằng cách nối hậu tố flavor. Hậu tố staging khác nhau theo platform (Gradle dùng `.stg`, project Xcode dùng `.staging`), nên helper nhận platform và khớp từng project native chính xác:

```ruby
def get_bundle_id_with_suffix(base_bundle_id, flavor, platform)
  return base_bundle_id if flavor.nil? || flavor.empty?
  case flavor
  when 'dev' then "#{base_bundle_id}.dev"
  when 'staging' then platform == :ios ? "#{base_bundle_id}.staging" : "#{base_bundle_id}.stg"
  else base_bundle_id
  end
end
```

| Flavor | Android: Gradle `applicationIdSuffix` | Android: bundle ID của Fastlane | iOS: Xcode `PRODUCT_BUNDLE_IDENTIFIER` | iOS: bundle ID của Fastlane |
|:---|:---|:---|:---|:---|
| `dev` | `.dev` | `<base>.dev` | `com.example.codebase.dev` | `<base>.dev` |
| `staging` | `.stg` | `<base>.stg` | `com.example.codebase.staging` | `<base>.staging` |
| `prod` | không có | `<base>` | `com.example.codebase` | `<base>` |

`<base>` là `app_bundle_ids.android` / `app_bundle_ids.ios` từ `Config.yaml`. Các danh sách này được duy trì độc lập và không gì kiểm tra chúng khớp nhau: nếu bạn thêm flavor hay đổi hậu tố, hãy đổi helper, Gradle và Xcode trong cùng một commit, nếu không một lần upload staging sẽ tìm một listing trên store không khớp với artifact.

---

## 6. Flavor và file env

| Flavor | Hậu tố applicationId | File dart-define Fastlane mong đợi | Có sẵn |
|:---|:---|:---|:---|
| `dev` | `.dev` | `apps/mobile/env.dev` | có |
| `staging` | `.stg` | `apps/mobile/env.stg` | có |
| `prod` | không có | `apps/mobile/env.prod` | không: bạn phải tự tạo |

`helpers.rb` ánh xạ flavor sang file (`env.dev`, `env.stg`, còn lại `env.prod`) và từ chối build khi file thiếu. Đường dẫn là tuyệt đối, dựng từ `APP_DIR`, nên là cùng một file từ cả hai điểm vào.

> [!IMPORTANT]
> Không build được bản release prod cho tới khi bạn tạo `apps/mobile/env.prod`. Đó là chủ ý: bỏ cờ kèm cảnh báo sẽ để một bản build prod thành công với mọi `String.fromEnvironment` trong `platform/core/lib/src/kernel/utils/env_constants.dart` trống, tạo ra APK đã ký trỏ tới URL API rỗng. Chép tên key từ `apps/mobile/env.dev`.

`env.prod` bị git bỏ qua theo tên trong `apps/mobile/.gitignore`; `env.dev` và `env.stg` được commit có chủ ý (không bí mật, bản clone mới phải build được). Trong CI, build prod nhận `env.prod` từ secret `ENV_PROD_B64`.

---

## 7. Thiết lập toolchain bên trong một lane

Trừ khi bạn truyền `skip_setup:true`, mọi lane gọi `setup_flutter_environment`. FVM là tùy chọn: nó chỉ được dùng khi workspace ghim một phiên bản (`.fvmrc`) và `fvm` đã được cài, cùng quy tắc với `tools/shared/toolchain.dart`; `FASTLANE_USE_FVM=true|false` ghi đè việc phát hiện.

| `flutter_version` | Với FVM | Không FVM |
|:---|:---|:---|
| `stable` (hoặc rỗng) | `fvm install`, ghim `.fvmrc` | `flutter` trên PATH, nguyên trạng |
| chính xác, ví dụ `3.50.3` | phải bằng ghim `.fvmrc`, nếu không lane dừng | phải bằng `flutter --version`, nếu không lane dừng |

Không gì được nâng cấp ngầm; `flutter_upgrade:true` (tùy chọn, chỉ không FVM) chạy `flutter channel stable` và `flutter upgrade --force` trước. Rồi nó chạy `install_dependencies`: `flutter clean`, `flutter pub get` (không commit lock file; version đến từ `pubspec_dependencies.yaml`, RULE-74), `flutter gen-l10n` cho mọi `l10n.yaml`, `dart run build_runner build --workspace`, và lượt barrel, cùng thứ tự với `tools/workspace_setup/configure.dart`. Vì nó chạy `flutter clean` và `build_runner` đầy đủ nên chậm; dùng `skip_setup:true` cho các bản build local lặp đi lặp lại.

---

## 8. Quy trình release

1. **Chọn phiên bản.** Quyết định `version` (build name). Dùng `build_number:auto` trừ khi bạn cần một mã cụ thể.
2. **Kiểm tra việc ký.** `test -f apps/mobile/android/key.properties`: thiếu nó thì bản build release dừng ở `preProdReleaseBuild` ([§4](#4-ký)).
3. **Kiểm tra file env tồn tại cho flavor** ([§6](#6-flavor-và-file-env)). Với prod, hãy tạo `apps/mobile/env.prod` trước.
4. **Xác nhận `Config.yaml` đã điền đủ**, đặc biệt `firebase.app_ids`, `app_store_connect.apple_ids` và các đường dẫn credential.
5. **Chạy thử ở máy local**, không phân phối:
   ```bash
   bundle exec fastlane android build flavor:prod build_type:aab \
     distribute_store:false distribute_firebase:false skip_setup:true
   ```
6. **Phát hành.**
   ```bash
   # Testers first
   bundle exec fastlane android build flavor:prod build_type:apk distribute_firebase:true \
     version:1.2.0 build_number:auto change_log:"…"

   # Then the stores
   bundle exec fastlane store version:1.2.0 build_number:auto track:internal
   ```
7. **Promote** từ `internal` lên `production` trong Play Console khi đã kiểm chứng. Lane upload với `release_status: 'draft'`, nên không gì lên sóng nếu không có promote tường minh.
8. **Lưu trữ obfuscation symbol.** Mọi lane build với `--obfuscate --split-debug-info=apps/mobile/obfuscate` và in ra đường dẫn đó. Thiếu các file symbol thì `flutter symbolize` không đọc được crash nào của bản release này; giữ chúng cùng release (`fastlane.yml` upload chúng thành artifact). Lần build kế sẽ ghi đè chúng.

### Checklist trước khi release

- [ ] `apps/mobile/android/key.properties` tồn tại và trỏ tới keystore release của bạn, đã sao lưu ngoài repo
- [ ] File env của flavor đích tồn tại (`apps/mobile/env.prod` cho prod)
- [ ] `Config.yaml` đầy đủ; các file credential JSON và `.p8` có ở đường dẫn đã cấu hình
- [ ] `flutter analyze` sạch và test package pass: `pr_quality_check.yml` chặn điều này trên PR, nhưng các pipeline release thì không ([`01_cicd.md`](01_cicd.md#6-cổng-chất-lượng))
- [ ] `sslPinning` trong `apps/mobile/lib/app/app_profile.dart` có pin thật cho flavor này nếu bản build phục vụ traffic production: template khai báo `disabled` kèm lý do, tức traffic không được pin (RULE-48)
- [ ] Release notes cho store đã viết, và số build không đụng với release nào đã có

---

## 9. Tình trạng iOS

Các lane iOS là thật và khá hoàn chỉnh, không phải bản nháp:

- `run_flutter_build` xóa `Podfile.lock` và chạy `pod deintegrate && pod install --repo-update` trước mỗi lần build iOS.
- Nó chọn `ios/flavors/<flavor>/ExportOptions.plist` khi có flavor, ngược lại `ios/ExportOptions.plist`. Nếu `flutter build ipa` archive được mà export lỗi, nó thử lại `xcodebuild -exportArchive` tối đa ba lần, chỉ khi file đó tồn tại. Chép `apps/mobile/fastlane/ExportOptions.example.plist` vào đó, bỏ `.example` và thay mọi giá trị `YOUR_*`.
- `distribute_to_app_store` gọi thẳng `xcrun altool --upload-app`, với `API_PRIVATE_KEYS_DIR` đặt về thư mục của key `.p8`.

Những gì chưa nối: các bước iOS của `azure-ci-cd.yml` và `flutter_build.yml` bị comment, và không workflow nào cài chứng chỉ ký. Tùy chọn `self-hosted` của `fastlane.yml` phải là một máy Mac mà keychain đã có chúng; chọn `platform: android` để chỉ build Android. `ios/flavors/<flavor>/GoogleService-Info.plist` bị git bỏ qua; `fastlane.yml` khôi phục nó từ `GOOGLE_SERVICE_INFO_<FLAVOR>_PLIST_B64` khi secret có mặt.

---

## Xem thêm

- [`01_cicd.md`](01_cicd.md): pipeline, secret, và các mục còn mở được liệt kê ở đó
- [`../getting-started/01_setup.md`](../getting-started/01_setup.md): flavor, file env, khởi tạo Firebase
- [`../reference/03_tooling.md`](../reference/03_tooling.md): các script `tools/` mà Fastlane gọi
