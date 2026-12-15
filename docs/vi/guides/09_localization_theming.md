<!-- translated-from: docs/en/guides/09_localization_theming.md@63804d7 -->
# Hướng dẫn: Localization, Theming & Responsive UI

## Mục tiêu

Bạn đưa bản dịch riêng của một module vào mà không đụng tới app shell, thêm một locale, tạo kiểu cho widget bằng design token, và định kích thước để nó co giãn và thích ứng.

## Điều kiện cần

- Một module có UI — [`01_new_feature.md`](01_new_feature.md).
- Bản dịch của module tới `MaterialApp` thế nào mà shell không cần gọi tên: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).
- Mỗi token được định nghĩa ở đâu và cách đổi palette, font hay scale: [`11_design_system.md`](11_design_system.md). Guide này nói về cách dùng chúng.

---

## 1. Thêm một chuỗi đã dịch

- Mọi chuỗi người dùng đọc đều đi qua delegate, kể cả toast, dialog và thông báo lỗi (RULE-34).
- Chuỗi của module nằm trong file ARB của module đó (`modules/<id>/assets/language/`); chuỗi thật sự toàn cục nằm trong file ARB của `platform_ui` (RULE-37).
- Nội dung lỗi không bao giờ là `AppFailure.message` (chữ cho developer, dành cho log). Lỗi chung được diễn đạt bằng `context.l10n.failureMessage(failure.code)`; module nói được cụ thể hơn thì tự phân loại failure và dùng key ARB riêng.

### Sửa các file ARB

Trong `modules/home/assets/language/en.arb`. ARB là JSON thuần, nên một chú thích `//` làm hỏng `gen-l10n`:

```json
{
  "@@locale": "en",
  "tabLabel": "Home",
  "refreshProfile": "Refresh profile"
}
```

Key là `lowerCamelCase` (RULE-35). Thêm cùng key vào mọi file locale (`vi.arb`, …); `arch_check` R21 kiểm tra sự đồng đều.

### Kiểm tra `l10n.yaml` của module

```yaml
# modules/home/l10n.yaml
arb-dir: assets/language
template-arb-file: en.arb
output-localization-file: app_localizations.dart
output-class: FeatureHomeLocalizations
preferred-supported-locales: [en, vi]
untranslated-messages-file: untranslated-messages.txt
output-dir: lib/src/feature/gen/language
```

Mỗi module có `output-class` riêng (`FeatureHomeLocalizations`, `FeatureAuthLocalizations`, …) để các delegate không đụng nhau.

### Sinh code Dart

```bash
cd modules/home && flutter gen-l10n && cd -
```

`build_runner` không đụng tới file ARB. `dart tools/workspace_setup/configure.dart` chạy `gen-l10n` cho mọi package có `l10n.yaml`. Bản dịch còn thiếu được liệt kê trong `untranslated-messages.txt`.

### Đăng ký delegate (một lần cho mỗi module)

```dart
// modules/home/lib/src/feature/localization/home_localization_impl.dart
@Injectable(as: IFeatureLocalization)
class HomeLocalizationImpl implements IFeatureLocalization {
  @override
  LocalizationsDelegate<dynamic> get delegate =>
      FeatureHomeLocalizations.delegate;
}
```

### Mở một extension có kiểu và dùng nó

```dart
// modules/home/lib/src/feature/extensions/l10n_home_extension.dart
extension ContextHomeExtension on BuildContext {
  FeatureHomeLocalizations get l10nHome => FeatureHomeLocalizations.of(this)!;
}

// trong một widget
Text(context.l10nHome.refreshProfile)
```

Module generator tạo sẵn file ARB, `l10n.yaml`, delegate và extension cho bạn.

## 2. Thêm một locale

Thêm một ngôn ngữ đụng tới `platform_ui` và mọi module có chuỗi. Lấy tiếng Nhật (`ja`) làm ví dụ.

1. **Chuỗi toàn cục.** Tạo `ja.arb` trong `platform/ui/assets/language/` với `"@@locale": "ja"` và mọi key của `en.arb`. Thêm tên hiển thị của ngôn ngữ vào mọi ARB của `platform_ui` (`en.arb`, `vi.arb`, `ja.arb`), cạnh `languageEn` / `languageVi`: `"languageJa": "Japanese"`.
2. **Tên trong picker.** `AppLanguages.nameOf` (`platform/ui/lib/src/design_system/language/app_languages.dart`) ánh xạ locale sang tên; thêm `'ja' => l10n.languageJa`, nếu không picker hiện thẻ trần.
3. **Mọi module.** Thêm `assets/language/ja.arb`, dịch đủ key, vào từng module có `l10n.yaml` (`find modules -name l10n.yaml`). Việc này không tùy chọn: extension ép bỏ null delegate của nó, nên module không có `ja.arb` trả `null` và `context.l10nHome` đầu tiên sau khi người dùng chọn tiếng Nhật sẽ ném lỗi.
4. **Thứ tự.** Nối `ja` vào `preferred-supported-locales` trong từng `l10n.yaml` (và template của generator) để thứ tự trong picker rõ ràng.
5. **iOS.** Thêm `<string>ja</string>` vào `CFBundleLocalizations` trong `apps/mobile/ios/Runner/Info.plist`. Android không cần gì.
6. **Sinh lại.** `dart tools/workspace_setup/configure.dart`, rồi kiểm tra mọi `untranslated-messages.txt` trống.

### Nói app nào cung cấp nó

Thứ app cung cấp là `LanguageSet` của nó: `LocaleProfile.supported` trong `apps/<id>/lib/app/app_profile.dart` (`null` nghĩa là mọi ngôn ngữ `platform_ui` có) giao với các locale `gen-l10n` đã build. `MaterialApp`, `LanguageProvider`, header request `language` và picker trong Settings đều đọc nó. Vì vậy một file ARB mới thêm locale cho mọi app không nêu danh sách `supported`; app nào liệt kê ngôn ngữ của mình thì giữ danh sách đó.

```dart
// apps/<id>/lib/app/app_profile.dart: app chỉ có tiếng Việt
locale: LocaleProfile(supported: ['vi'], fallback: 'vi', initial: 'vi'),
```

`fallback` (mặc định `en`) là nơi một ngôn ngữ đã lưu, của thiết bị hay được yêu cầu nằm ngoài `supported` được quy về; `initial` là ngôn ngữ lần chạy đầu mở bằng. `fallback` mà app không cung cấp sẽ ném lỗi lúc boot.

## 3. Tạo kiểu cho widget bằng design token

Token nằm trong `platform/ui/lib/src/design_system/styles/`. Màu đến từ một `ThemeExtension` (`context.colors`), nên chúng tự lật theo sáng và tối.

| Class token | File | Mục đích |
|:--|:--|:--|
| `AppSpacing` | `app_spacing.dart` | Padding, margin, khoảng cách |
| `AppRadius` | `app_radius.dart` | Bo góc |
| `AppTextStyles` | `app_text_styles.dart` | Typography |
| `AppGradients` | `app_gradients.dart` | Gradient |
| `AppShadows` | `app_shadows.dart` | Bóng độ cao |

Mọi accessor trừ `AppShadows` đều nhận `BuildContext`, vì việc scale được giải quyết qua context:

```dart
Container(
  color: context.colors.surface,
  padding: EdgeInsets.all(AppSpacing.lg(context)),
  child: Text(
    context.l10nHome.refreshProfile,
    style: AppTextStyles.bodyMediumStyle(context),
  ),
)
```

> [!CAUTION]
> Không bao giờ hard-code `Color`, `fontSize`, số spacing hay `BorderRadius` trong widget (RULE-33). Thiếu token thì thêm vào `platform_ui`. Và không bao giờ scale lại một token đã scale: `context.w(AppSpacing.lg(context))` scale hai lần.

Đổi palette, font, scale hay canvas có trang riêng: [`11_design_system.md`](11_design_system.md).

## 4. Định mọi kích thước qua context

Mọi kích thước được scale qua một `BuildContext` (RULE-30):

| Extension | Dùng cho |
|:--|:--|
| `context.w(x)` | Chiều rộng, padding và margin ngang |
| `context.h(x)` | Chiều cao, khoảng cách dọc |
| `context.sp(x)` | Cỡ chữ |
| `context.r(x)` | Bo góc, kích thước vuông và tròn |

Không có extension trên `num`: `24.h` không compile, và `arch_check` R7 vẫn từ chối nó; R20 từ chối số thô trong các constructor layout và paint nó liệt kê.

```dart
// sai
SizedBox(height: 24)
// đúng
SizedBox(height: context.h(24))
// tốt hơn: dùng token
SizedBox(height: AppSpacing.lgH(context))
```

`context.edgeInsets(all: 16)` scale `horizontal:` bằng `w` và `vertical:` bằng `h`. Với phía đầu hoặc cuối dòng dùng `context.edgeInsetsDirectional(start:, end:)`: `left:` / `right:` không lật ở locale đọc từ phải sang trái. Giá trị không phải kích thước vật lý (`TextStyle.height`, `flex`) được miễn.

Mặc định không gì scale vượt quá design size: cửa sổ tablet hay desktop vẽ thiết kế 1:1 và chỗ rộng thêm dành cho layout, chọn theo window size class — [`11_design_system.md`](11_design_system.md).

## 5. Scale hằng số riêng của widget dùng lại, không scale tham số

Widget dùng lại trong `ui_kit` của `platform_ui` dùng nguyên tham số nó nhận (RULE-31): người gọi scale trước khi truyền. Mặc định riêng của widget thì ngược lại: nó phải scale chúng, nếu không thì không responsive. `CustomButton.rectangle` (`platform/ui/lib/src/ui_kit/buttons/custom_button.dart`) cho thấy cả hai: `height` người gọi truyền được dùng nguyên (nâng lên vùng chạm 48 dp, RULE-39), và khi người gọi không truyền gì thì widget scale mặc định của chính nó:

```dart
final height = math.max(
  kMinInteractiveDimension,
  this.height ?? context.h(SharedUiConstants.BUTTON_HEIGHT),
);
```

Nơi gọi scale thứ nó truyền: `CustomButton.rectangle(height: context.h(56), …)`. Các mặc định không phải token của widget nằm trong `utils/` của package (`platform/ui/lib/src/ui_kit/utils/shared_ui_constants.dart`), tính bằng design pixel.

## 6. Tách dialog và bottom sheet thành class

Không bao giờ dựng dialog inline trong `showDialog()` / `showModalBottomSheet()` (RULE-36). Cho nó file và class riêng:

| Loại | Hậu tố file | Hậu tố class |
|:--|:--|:--|
| Dialog | `_dialog.dart` | `Dialog` |
| Bottom sheet | `_bottom_sheet.dart` | `BottomSheet` |

Ví dụ là `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart`: một `RetryDialog` hiển thị qua `AppOverlay.showDialog`. Builder inline không dùng lại hay test được, và rốt cuộc chứa chuỗi cùng kích thước hard-code.

---

## Kiểm tra

```bash
cd modules/<id> && flutter gen-l10n                     # rồi kiểm tra untranslated-messages.txt trống
dart tools/unused_checker/check_unused_translate.dart   # không còn key thừa
dart tools/arch_check/check.dart                        # R7 / R20 kích thước, R21 đồng đều key
flutter analyze
cd modules/<id> && flutter test                         # test trang chạy dưới ResponsiveInit (RULE-62)
```

Trên thiết bị, đổi ngôn ngữ trong Settings và bật tắt sáng/tối: mọi chuỗi và màu trên màn hình của bạn phải theo. Chạy một lần trên điện thoại và một lần trong cửa sổ rộng.

Checklist review:

- [ ] Không chuỗi nào người dùng đọc bị hard-code
- [ ] Key mới có trong mọi file ARB locale, đã chạy `gen-l10n`
- [ ] Locale mới: một ARB trong `platform_ui` và mọi module, tên trong `AppLanguages.nameOf`, `CFBundleLocalizations` của iOS
- [ ] Màu qua `context.colors.*`, typography qua `AppTextStyles.*(context)`
- [ ] Mọi kích thước scale qua context hoặc lấy từ token, không bao giờ hai lần
- [ ] Widget dùng lại dùng nguyên tham số nhận được và chỉ scale hằng số riêng
- [ ] Dialog và bottom sheet là class riêng có hậu tố

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| `context.l10nX.newKey` không tồn tại | Chưa chạy `gen-l10n` sau khi sửa ARB | `cd modules/<id> && flutter gen-l10n` |
| `gen-l10n` lỗi trên một file ARB | Chú thích `//` hoặc dấu phẩy thừa: ARB là JSON nghiêm ngặt | Xóa nó |
| App ném lỗi ở `context.l10nX` đầu tiên sau khi chọn ngôn ngữ mới | Module đó không có ARB cho ngôn ngữ | Thêm ARB vào mọi module (bước 2) |
| Picker hiện thẻ trần như `ja` | `AppLanguages.nameOf` chưa có case cho nó | Thêm case (bước 2) |
| Widget không đổi kích thước khi xoay hay chia đôi màn hình | Số thô, hoặc giá trị tính ngoài `build` | Scale qua `context` bên trong `build` |
| `ResponsiveScope.of` assert trong widget test | Widget chưa được bọc trong `ResponsiveInit` | Bọc nó (RULE-62) |
| Kích thước gấp đôi thiết kế | Một giá trị bị scale hai lần | Dùng token nguyên trạng (bước 3 và 5) |
| Màu sai ở dark mode | Một `Color` hard-code | Dùng `context.colors.*` |

## Liên quan

- Rule: RULE-30, RULE-31, RULE-33, RULE-34, RULE-35, RULE-36, RULE-37, RULE-62 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`11_design_system.md`](11_design_system.md) — token, scale policy và layout thích ứng
- [`13_app_composition.md`](13_app_composition.md) — `LocaleProfile`, `ThemeProfile` và `DisplayProfile` của app
- [`../architecture/05_features.md`](../architecture/05_features.md) — cấu trúc một module
- [`06_storage.md`](06_storage.md) — theme và locale được lưu thế nào
