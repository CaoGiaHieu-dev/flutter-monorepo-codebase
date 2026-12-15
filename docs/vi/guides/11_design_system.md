<!-- translated-from: docs/en/guides/11_design_system.md@63804d7 -->
# Hướng dẫn: Cấu hình design system

## Mục tiêu

Bạn biến template thành giao diện của sản phẩm mình: đổi palette thương hiệu, đổi typeface, chỉnh lại thang spacing và radius, dời canvas thiết kế, và quyết định mỗi window class được scale tới đâu. Bạn cũng bố cục màn hình cho tablet, foldable và chia đôi màn hình, và thêm một token mới đến được widget qua `context`.

## Điều kiện cần

- Một môi trường đã cài xong — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- Đây là guide cấu hình. Các rule về dùng token trong code widget nằm ở [`09_localization_theming.md`](09_localization_theming.md).
- `platform_ui` chứa gì: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## 1. Tìm file cần sửa

Mọi thứ nằm trong `platform_ui` (`platform/ui/lib/src/`). Token là các giá trị thiết kế thô; theme là phần nối đưa chúng cho Material.

| Class | File (dưới `design_system/`) | Sở hữu |
|:--|:--|:--|
| `AppSpacing` | `styles/app_spacing.dart` | thang padding, margin và khoảng cách |
| `AppRadius` | `styles/app_radius.dart` | bo góc, `BorderRadius` dựng sẵn |
| `AppTextStyles` | `styles/app_text_styles.dart` | typography, lấy từ theme đang dùng |
| `AppGradients` | `styles/app_gradients.dart` | gradient, lấy từ theme đang dùng |
| `AppShadows` | `styles/app_shadows.dart` | bóng độ cao (không cần context, mục 9) |
| `ThemeSystemExtension` | `theme/theme_system_extensions.dart` | palette: mọi token màu và giá trị `light` / `dark` của chúng |
| `ThemeProvider` | `theme/theme_provider.dart` | dựng `ThemeData` từ palette, quản lý chuyển sáng tối |
| `ContextExtension` | `extensions/context_extension.dart` | `context.colors`, `context.colorScheme`, `context.l10n` |

Token ở lại trong `styles/`, không vào `utils/`: chúng là API công khai của design system (RULE-09 cho phép).

| Tôi muốn đổi… | Sửa |
|:--|:--|
| Một màu thương hiệu | `theme/theme_system_extensions.dart`: `light` và `dark`; hoặc `ThemeProfile` của một app |
| Thêm một slot màu | `theme/theme_system_extensions.dart` (mục 2) |
| Typeface | `platform/ui/pubspec.yaml` (`flutter: fonts:`) và `applyFont` trong `theme/theme_provider.dart` |
| Một bước spacing hay một bo góc | hằng `raw*` trong `styles/app_spacing.dart` hoặc `app_radius.dart` |
| Canvas thiết kế, hoặc một window class được scale tới đâu | `DisplayProfile` của app trong `apps/<id>/lib/app/app_profile.dart` (mục 5 và 6) |
| Bố cục trên tablet, foldable hay chia đôi màn hình | chính trang đó: `context.adaptive`, `AdaptiveLayout`, `AdaptiveSplitView`, `AdaptiveContent` (mục 7) |
| Cả một class token mới | một file mới trong `styles/`, rồi barrel generator (mục 8) |

## 2. Đổi palette thương hiệu

Màu được giao dưới dạng `ThemeExtension` của Flutter, nên chúng lật theo sáng tối và chuyển mượt giữa hai bên. `ThemeSystemExtension` khai báo một `final Color` cho mỗi token (`primary`, `primaryContainer`, `secondary`, `background`, `surface`, `textPrimary`, … viền, màu trạng thái, `shadow`, `scrim`, danh sách gradient).

**Chỉ đổi màu?** Sửa giá trị hex của cả hai palette, `light` và `dark`, trong `theme/theme_system_extensions.dart`, rồi hot-restart. Luôn sửa cả hai, nếu không dark mode giữ palette mẫu. Cách này đổi palette của template cho mọi app.

**Một app có thương hiệu riêng?** Ghi đè token trong profile của nó; không đụng gì dưới `platform/`:

```dart
// apps/<id>/lib/app/app_profile.dart
theme: ThemeProfile(
  mode: ThemeModeSetting.dark,                       // lần chạy đầu mở bằng chế độ này
  light: {PaletteToken.primary: 0xFF1D4ED8},
  dark: {PaletteToken.primary: 0xFF60A5FA},
),
```

Mọi màu trong `PaletteToken` đều ghi đè được. `ThemeProvider` dựng cả hai palette một lần rồi suy ra `ColorScheme` và extension từ kết quả, nên `context.colors.primary` và `Theme.of(context).colorScheme.primary` khớp nhau. `shadow` và `scrim` không ghi đè được, còn gradient suy từ `primary` và `primaryContainer`.

**Thêm một token** (giả sử `brandAccent`): trong `theme_system_extensions.dart` thêm field `final Color brandAccent;` cùng mục constructor, một dòng trong `copyWith`, một dòng `Color.lerp` trong `lerp`, và một giá trị ở cả `light` lẫn `dark`. `context.colors.brandAccent` khi đó dùng được. Để app ghi đè được, thêm nó vào `PaletteToken` (`platform/core/lib/src/kernel/profile/theme_profile.dart`) và vào `withOverrides`.

> [!WARNING]
> Thiếu mục `lerp` thì vẫn compile nhưng màu mới nhảy ngay thay vì mờ dần khi đổi theme. Thiếu mục `copyWith` thì token âm thầm rơi khỏi phần ghi đè của app.

Đọc màu trong widget bằng `context.colors.surface`. Ưu tiên `context.colors.*`, nó gọi đúng tên token bạn muốn; `context.colorScheme` dùng khi nói chuyện với một component Material theo ngôn ngữ của nó.

## 3. Đổi typeface

Typography được dựng một lần cho mỗi theme trong `theme/theme_provider.dart`, rồi được scale. Typeface, Plus Jakarta Sans, được bundle trong `platform_ui`: mỗi weight một file dưới cùng một family, trong `platform/ui/assets/fonts/plus_jakarta_sans/`, khai báo trong `platform/ui/pubspec.yaml`. `FontFamily.plusJakartaSans` do `flutter_gen` sinh (`lib/src/design_system/gen/fonts.gen.dart`) với tiền tố `packages/` và tên package: font do package khai báo chỉ resolve dưới tên có tiền tố đó.

```dart
// platform/ui/lib/src/design_system/theme/theme_provider.dart
final geometry = Typography.material2021().englishLike;

TextTheme applyFont(TextTheme colors) =>
    geometry.merge(colors).apply(fontFamily: FontFamily.plusJakartaSans);
```

Bundle, không dùng `google_fonts`: một family với một file thật cho mỗi weight để Flutter chọn đúng bold, chạy offline và không tải gì. Giấy phép đi cùng file và được đăng ký bởi `registerBaseUiLicenses()`.

**Font khác:** đặt file của nó dưới `platform/ui/assets/fonts/<name>/` cùng giấy phép, liệt kê từng weight dưới `flutter: fonts:`, chạy `dart run build_runner build --workspace` để `FontFamily` có thêm hằng, và trỏ `applyFont` vào nó. Giữ `geometry.merge`: kích thước đến từ đó. Cập nhật cả việc đăng ký giấy phép.

**Việc scale hoạt động thế nào.** Mọi cỡ trong thang chữ đi qua `context.sp`, nên chữ theo giới hạn scale chữ của app (mục 6): mặc định nó co lại trên cửa sổ hẹp hơn thiết kế rộng 375 và không bao giờ lớn hơn thiết kế. Đó là lý do `ThemeProvider.currentTheme` nhận `BuildContext`. `AppTextStyles` đọc theme đã hoàn chỉnh, nên style của nó đã được scale sẵn:

> [!CAUTION]
> Đừng thêm `.sp` ở nơi gọi: `AppTextStyles.bodyMediumStyle(context).copyWith(fontSize: context.sp(14))` scale hai lần và ghim cứng một con số.

**Cỡ chữ của người dùng là một hệ số thứ hai, tách riêng.** `context.sp` khớp thiết kế với cửa sổ; cỡ chữ của OS do người dùng đặt được `Text` áp thêm lên trên, và shell cho nó đi qua tới `DisplayProfile.textScaleMax` (mặc định 2x, tối đa 4x; dưới 2x bị từ chối, RULE-38). Đừng hủy nó bằng `withNoTextScaling` hay `TextScaler.noScaling`. Hộp định cỡ bằng `context.h` không lớn theo chữ, nên cho khung chứa chữ padding hoặc `minHeight` thay vì chiều cao cố định.

## 4. Đổi thang spacing và radius

Cả hai class có accessor nhận context cho widget và một hằng `raw*` là nguồn duy nhất của con số:

```dart
// platform/ui/lib/src/design_system/styles/app_spacing.dart
static double lg(BuildContext context) => context.w(rawLg);
static const double rawLg = 16;
```

Để chỉnh lại một thang, sửa hằng `raw*` (RULE-33). Các bước spacing chạy `xxs → xs → sm → md → lg → xl → xxl → xxxl → huge`, mỗi bước có biến thể `H` (`lgH`) trên trục chiều cao; radius chạy `xs → … → xxl` cộng `circular`.

| Extension | Scale theo | Dùng cho |
|:--|:--|:--|
| `context.w(x)` | tỉ lệ chiều rộng cửa sổ | padding, margin, khoảng cách ngang, chiều rộng |
| `context.h(x)` | tỉ lệ chiều cao cửa sổ | khoảng cách dọc, chiều cao cố định |
| `context.r(x)` | hệ số nhỏ hơn trong hai hệ số | bo góc, hình tròn: mọi thứ phải giữ tròn |
| `context.sp(x)` | tỉ lệ chữ | chỉ cỡ chữ |
| `context.spMin(x)` | `sp`, chặn ở giá trị thiết kế | chữ phải giữ cỡ thiết kế khi một profile cho chữ lớn lên |

Mặc định dùng `w` cho spacing; chỉ dùng `h` cho giá trị theo chiều dọc và nên co lại trên màn hình thấp. Cách viết tắt: `context.edgeInsets(all: X)` (trục `w` và `h`), `context.edgeInsetsDirectional(start: X)`, `context.borderRadius(all: X)`, `context.verticalSpace(X)`, `context.horizontalSpace(X)`. `left` và `right` là vật lý; với "chỗ dòng bắt đầu" dùng `edgeInsetsDirectional` và `AlignmentDirectional.centerStart`, chúng lật ở locale đọc từ phải sang trái.

## 5. Đổi kích thước canvas thiết kế

Mọi thứ scale so với một canvas tham chiếu: màn hình mà designer đã làm việc. Đó là `DisplayProfile.designSize` của app, mặc định 375 nhân 812 (artboard iPhone X):

```dart
// apps/<id>/lib/app/app_profile.dart
display: DisplayProfile(designSize: SizeSpec(390, 844)),
```

`MainScope` (`platform/shell/lib/src/shell/main_scope.dart`) đưa profile cho `ResponsiveInit` một lần, ở gốc cây. `context.w(16)` nghĩa là 16 logical pixel trên thiết kế rộng 375.

> [!CAUTION]
> Đổi `designSize` scale lại cả app: cửa sổ hẹp hơn artboard co thiết kế theo tỉ lệ đó. Chỉ đổi khi nguồn thiết kế thật sự đổi, rồi kiểm tra điện thoại nhỏ, điện thoại cao và tablet.

Cả hai cạnh của `SizeSpec` phải dương, nên giá trị sai fail `flutter analyze` ngay nơi viết. Cửa sổ chưa có diện tích (khung hình đầu của Android) được đọc như chính artboard, hệ số 1.

## 6. Đặt scale policy theo window class

Hệ số scale là tỉ lệ cửa sổ so với artboard trên một trục. Để yên thì nó tăng vô hạn: cửa sổ desktop rộng 1280 so với artboard 375 là 3,4x, và tiêu đề bị cắt. Vì vậy mọi hệ số đều bị chặn. App chọn một `ScalePolicy` cho mỗi `WindowClass` trong `DisplayProfile.scale`:

| Policy | Khoảng | Dùng cho |
|:--|:--|:--|
| `ScalePolicy.downOnly()`, mặc định cho class không liệt kê | 0 đến 1 | Co lại trên cửa sổ nhỏ hơn artboard, vẽ 1:1 trên cửa sổ lớn hơn |
| `ScalePolicy.bounded(max: 1.2, textMax: 1.1)` | 0 đến `max` | Tự chọn cho lớn lên có trần, chữ có giới hạn riêng |
| `ScalePolicy.fixed()` | 1 đến 1 | Luôn đúng cỡ thiết kế, cho class bố cục bằng logical pixel thật |

Mặc định của template, viết rõ ra (bỏ `display:` đi thì bạn nhận đúng như vậy):

```dart
display: DisplayProfile(
  designSize: SizeSpec(375, 812),
  // Tablet nằm ngang, foldable mở và cửa sổ desktop vẽ 1:1 và dành chỗ
  // rộng thêm cho bố cục (mục 7).
  scale: {WindowClass.expanded: ScalePolicy.fixed()},
  // Giữ việc scale chiều cao hợp lý trong một ô chia đôi màn hình thấp.
  splitScreenMode: true,
),
```

Một profile áp dụng cho class của nó và, cho tới khi class lớn hơn khai báo riêng, cho cả các class lớn hơn, như media query `min-width`. Shell ánh xạ từng policy sang một `ResponsiveProfile` cho `ResponsiveInit`. Kết quả:

| Cửa sổ | Class | Kết quả |
|:--|:--|:--|
| Điện thoại hẹp hơn 375 | `compact` | Co lại cho vừa |
| Điện thoại rộng từ 375, tablet dọc | `compact`, `medium` | 1:1 theo chiều rộng; `h` và `r` vẫn co trên cửa sổ thấp, không dưới 700/812 với `splitScreenMode` |
| Rộng từ 840 | `expanded` trở lên | 1:1 trên mọi trục (`fixed`) |

Để cho một class lớn lên, thêm mục như `WindowClass.medium: ScalePolicy.bounded(max: 1.2, textMax: 1.1)`. Class lớn lên gặp class kế bên thành một bậc nhìn thấy được (ở đây 1,2x ở rộng 839 và 1x ở rộng 840). `DisplayProfile.phoneMaxShortestSide` (mặc định 600) là ngưỡng dưới đó shell coi màn hình là điện thoại và khóa dọc, trừ khi `PlatformFacts.orientation` của platform là `free`. `context.responsive` cho thấy những gì đã resolve, để làm overlay debug hoặc test.

`ResponsiveInit` đọc `MediaQuery.sizeOf(context)` và phát metrics qua một `InheritedWidget`, nên đúng những widget đọc giá trị đã scale mới build lại khi đổi kích thước. Đó là lý do không có extension trên `num`: `16.w` chỉ đọc được một biến toàn cục (`arch_check` R7). `ResponsiveScope.of` assert khi không có `ResponsiveInit` phía trên, nên widget test có scale phải bọc đối tượng trong nó (RULE-62).

## 7. Bố cục cho tablet, foldable và chia đôi màn hình

Mục 6 quyết định vẽ to cỡ nào; mục này quyết định vẽ gì với chỗ cửa sổ lớn hơn cho thêm. Tất cả nằm trong `platform/ui/lib/src/responsive/adaptive/` và phân loại cửa sổ, không phải thiết bị. Chọn bố cục theo window size class, không bao giờ theo `Platform.is*` hay tên thiết bị (RULE-32).

| `WindowSizeClass` | Chiều rộng (logical px) | Cửa sổ tiêu biểu |
|:--|:--|:--|
| `compact` | dưới 600 | Điện thoại dọc, ô chia đôi màn hình hẹp |
| `medium` | 600 đến 839 | Tablet hoặc foldable dọc |
| `expanded` | 840 đến 1199 | Tablet ngang, foldable mở, cửa sổ desktop nhỏ |
| `large` | 1200 đến 1599 | Tablet lớn, cửa sổ desktop |
| `extraLarge` | từ 1600 | Cửa sổ desktop lớn |

So sánh class bằng `isAtLeast` / `isSmallerThan`, không bao giờ bằng chiều rộng thô. `context.windowHeightClass` giúp phân biệt điện thoại nằm ngang nếu bạn gỡ khóa dọc.

- **Một giá trị cho mỗi class:** `context.adaptive(compact: 1, expanded: 3)`. Class không có giá trị lùi về class nhỏ hơn gần nhất, nên thêm breakpoint không bao giờ đổi các bố cục đang chạy tốt.
- **Một cây con cho mỗi class:** `AdaptiveLayout(compact: (_) => const InboxList(), expanded: (_) => const InboxWithPreview())`, cùng cách lùi. Vượt sang builder khác thì thay cả cây con, nên giữ state phải sống qua việc đổi kích thước trong controller ở cấp route. `AdaptiveBuilder` làm điều tương tự bằng code.
- **Master và detail:** `AdaptiveSplitView(primary:, secondary:, secondaryPlaceholder:)`. Nó chia theo quy tắc đầu tiên khớp: nếp gập hoặc bản lề dọc (cạnh nhau, chia đúng tại nếp gập), nếp gập ngang (`tabletopSplit`, trên và dưới), cửa sổ rộng từ `splitAt` (mặc định `expanded`, cạnh nhau, `primaryFraction` 0,4), còn lại thì chỉ `primary`. Ca cuối thì app đẩy route của mục; `AdaptiveSplitView.isSplit(itemContext)` giúp một mục danh sách biết nên làm gì. Quy tắc nếp gập chỉ áp dụng khi view trải suốt cửa sổ dọc theo nếp gập, nên hãy làm nó là toàn bộ thân của route.
- **Một chiều rộng dễ đọc:** `AdaptiveContent(child: …)` chặn con ở 640 window pixel (`AdaptiveConstants.CONTENT_MAX_WIDTH`) và căn giữa ở phía trên. Trang đăng nhập dùng nó (`modules/auth/lib/src/feature/pages/login_page.dart`). `maxWidth` không bao giờ được scale; `padding` được dùng nguyên.
- **Mẫu tham chiếu:** `modules/dashboard/lib/src/feature/pages/dashboard_page.dart` hiện thanh dưới ở `compact` và `NavigationRail` từ `medium` trở lên (mở rộng từ `large`), dựng từ cùng các destination mà mỗi tab đóng góp qua `INavDestinationModule`. Những gì dashboard không được sở hữu: [`../architecture/05_features.md`](../architecture/05_features.md).

## 8. Thêm một class token mới

Giả sử bạn muốn `AppElevation`. Theo hình dạng các class có sẵn: constructor private, hằng `raw*`, accessor nhận context. Tạo một file mới `app_elevation.dart` trong thư mục `styles/`:

```dart
class AppElevation {
  AppElevation._();

  static double raised(BuildContext context) => context.r(rawRaised);

  /// Giá trị thiết kế, chưa scale: nguồn duy nhất của con số trên.
  static const double rawRaised = 4;
}
```

Sinh lại barrel để nó được export, rồi dùng:

```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
```

`platform_ui` có một barrel duy nhất, `lib/platform_ui.dart`, và generator liệt kê mọi file dưới `lib/` trong đó; đừng bao giờ sửa tay (RULE-75). Module nào import `package:platform_ui/platform_ui.dart` khi đó viết `Material(elevation: AppElevation.raised(context), …)`.

## 9. Đổi gradient và bóng

`AppGradients` đọc màu theme đang chạy, nên gradient đổi màu theo palette. Để đổi nó, sửa danh sách màu trong palette (`primaryGradientColors`), không sửa widget.

`AppShadows` là ngoại lệ: các getter của nó không nhận `BuildContext`. Màu bóng là token `shadow` của palette, đọc từ `ThemeSystemExtension.light`, và mỗi cỡ áp alpha riêng. Trên palette tối, bóng đen gần như vô hình; nếu sản phẩm dựa vào độ cao ở dark mode, cho `dark.shadow` giá trị riêng và cho các getter nhận `BuildContext`. `shadow` không phải `PaletteToken`, nên profile không ghi đè được.

---

## Kiểm tra

```bash
dart run build_runner build --workspace                 # sau khi đổi font: FontFamily có thêm hằng
dart tools/barrel_generator/generate.dart platform/ui/lib   # sau khi thêm file token
flutter analyze
dart tools/arch_check/check.dart                        # R7 / R20: không extension kích thước trần, không số thô trong layout
cd platform/ui && flutter test
```

Rồi nhìn app: hot-restart, bật tắt sáng tối, và đổi kích thước. Kiểm tra điện thoại nhỏ, điện thoại cao, tablet ở cả hai hướng và một ô chia đôi màn hình. Đổi `designSize` hay scale policy làm dịch mọi màn hình cùng lúc.

Checklist review (registry nói rule nào máy giữ; đây là những gì review vẫn phải kiểm):

- [ ] **RULE-33**: không `Color`, `fontSize`, số spacing hay `BorderRadius` hard-code; token thiếu thì thêm vào `platform_ui`, và thang được chỉnh trong hằng `raw*` của nó
- [ ] **RULE-30**: mọi kích thước đều scale; không gì kỳ vọng kích thước lớn lên trên tablet (lớn lên là tự chọn theo window class)
- [ ] **RULE-31**: widget scale hằng số của chính nó, không bao giờ tham số, và không giá trị đã scale nào bị scale lại (`context.w(AppSpacing.lg(context))`, hoặc `copyWith(fontSize: …)` trên style của `AppTextStyles`)
- [ ] **RULE-32**: bố cục chọn theo window size class, không bao giờ theo tên thiết bị hay `Platform.isIOS`

## Xử lý sự cố

| Triệu chứng | Nguyên nhân | Cách sửa |
|:--|:--|:--|
| Màu mới nhảy ngay thay vì mờ dần khi đổi theme | Thiếu mục `lerp` cho token mới | Thêm vào `lerp` (mục 2) |
| Dark mode vẫn hiện palette mẫu | Chỉ sửa `light` | Sửa cả `dark` (mục 2) |
| `FontFamily.<name>` không tồn tại | `build_runner` chưa chạy sau khi đổi font trong `pubspec.yaml` | `dart run build_runner build --workspace` (mục 3) |
| Chữ đậm trông nhòe | Weight bold chưa được bundle nên engine tự tổng hợp | Đưa mỗi weight một file dưới cùng một family (mục 3) |
| Chữ bị scale hai lần | Áp `context.sp` lên style của `AppTextStyles` | Dùng style như đã trả về (mục 3) |
| Mọi thứ co lại trên điện thoại rộng 375 | `designSize` đã bị đổi | Hoàn lại, hoặc chấp nhận artboard mới (mục 5) |
| Bố cục nhảy giữa rộng 839 và 840 px | Các window class kề nhau có scale policy khác nhau | Bình thường khi một class lớn lên; kiểm tra cả hai phía (mục 6) |
| Bản lề foldable bị `AdaptiveSplitView` bỏ qua | View không trải suốt cửa sổ dọc theo nếp gập | Làm view là toàn bộ thân của route (mục 7) |
| Class token mới không thấy được từ các module | Chưa sinh lại barrel | Chạy barrel generator cho `platform/ui/lib` (mục 8) |
| Bóng đen vô hình ở dark mode | `AppShadows` không cần context và hai palette dùng chung một `shadow` | Cho `dark.shadow` giá trị riêng và cho getter nhận `BuildContext` (mục 9) |

## Liên quan

- Rule: RULE-30, RULE-31, RULE-32, RULE-33, RULE-38 (chữ theo cỡ chữ của OS), RULE-39 (vùng chạm 48 dp) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`09_localization_theming.md`](09_localization_theming.md) — dùng token trong code widget, và bản dịch
- [`13_app_composition.md`](13_app_composition.md) — `DisplayProfile` và `ThemeProfile` của app
- [`../architecture/02_core.md`](../architecture/02_core.md) — `platform_ui` nằm đâu và chứa gì
