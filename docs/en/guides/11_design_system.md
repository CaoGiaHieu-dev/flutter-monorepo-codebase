# Guide: Configuring the design system

## Goal

You make the template look like your product: swap the brand palette, change the typeface, retune the spacing and radius scales, move the design canvas, and decide how far each window class may scale. You also lay screens out for tablets, foldables and split screen, and add a new token that reaches widgets through `context`.

## Prerequisites

- A working setup — [`../getting-started/01_setup.md`](../getting-started/01_setup.md).
- This is the configuration guide. The rules about using tokens in widget code are in [`09_localization_theming.md`](09_localization_theming.md).
- What `platform_ui` contains: [`../architecture/02_core.md`](../architecture/02_core.md).

---

## 1. Find the file to edit

Everything lives in `platform_ui` (`platform/ui/lib/src/`). Tokens are the raw design values; the theme is the wiring that hands them to Material.

| Class | File (under `design_system/`) | Owns |
|:--|:--|:--|
| `AppSpacing` | `styles/app_spacing.dart` | padding, margin and gap scale |
| `AppRadius` | `styles/app_radius.dart` | corner radii, ready-made `BorderRadius` |
| `AppTextStyles` | `styles/app_text_styles.dart` | typography, resolved from the active theme |
| `AppGradients` | `styles/app_gradients.dart` | gradients, resolved from the active theme |
| `AppShadows` | `styles/app_shadows.dart` | elevation shadows (context-free, section 9) |
| `ThemeSystemExtension` | `theme/theme_system_extensions.dart` | the palette: every colour token and its `light` / `dark` values |
| `ThemeProvider` | `theme/theme_provider.dart` | builds `ThemeData` from the palette, owns light and dark switching |
| `ContextExtension` | `extensions/context_extension.dart` | `context.colors`, `context.colorScheme`, `context.l10n` |

Tokens stay in `styles/`, not `utils/`: they are the design system's public API (RULE-09 allows it).

| I want to change… | Edit |
|:--|:--|
| A brand colour | `theme/theme_system_extensions.dart`: `light` and `dark`; or one app's `ThemeProfile` |
| Add a colour slot | `theme/theme_system_extensions.dart` (section 2) |
| The typeface | `platform/ui/pubspec.yaml` (`flutter: fonts:`) and `applyFont` in `theme/theme_provider.dart` |
| A spacing step or a corner radius | the `raw*` constant in `styles/app_spacing.dart` or `app_radius.dart` |
| The design canvas, or how far a window class may scale | the app's `DisplayProfile` in `apps/<id>/lib/app/app_profile.dart` (sections 5 and 6) |
| The layout on a tablet, foldable or split screen | the page: `context.adaptive`, `AdaptiveLayout`, `AdaptiveSplitView`, `AdaptiveContent` (section 7) |
| A whole new token class | a new file in `styles/`, then the barrel generator (section 8) |

## 2. Change the brand palette

Colours are delivered as a Flutter `ThemeExtension`, so they flip with light and dark and animate between them. `ThemeSystemExtension` declares one `final Color` per token (`primary`, `primaryContainer`, `secondary`, `background`, `surface`, `textPrimary`, … borders, status colours, `shadow`, `scrim`, the gradient list).

**Only re-colouring?** Edit the hex values of both palettes, `light` and `dark`, in `theme/theme_system_extensions.dart`, and hot-restart. Always edit both, or dark mode keeps the sample palette. That changes the template palette for every app.

**One app with its own brand?** Override tokens in its profile; nothing under `platform/` changes:

```dart
// apps/<id>/lib/app/app_profile.dart
theme: ThemeProfile(
  mode: ThemeModeSetting.dark,                       // what a first launch opens in
  light: {PaletteToken.primary: 0xFF1D4ED8},
  dark: {PaletteToken.primary: 0xFF60A5FA},
),
```

Every colour in `PaletteToken` is overridable. `ThemeProvider` builds both palettes once and derives the `ColorScheme` and the extension from the result, so `context.colors.primary` and `Theme.of(context).colorScheme.primary` agree. `shadow` and `scrim` are not overridable, and the gradient derives from `primary` and `primaryContainer`.

**Adding a token** (say `brandAccent`): in `theme_system_extensions.dart` add the `final Color brandAccent;` field and constructor entry, a line in `copyWith`, a `Color.lerp` line in `lerp`, and a value in both `light` and `dark`. `context.colors.brandAccent` then works. To let an app override it, also add it to `PaletteToken` (`platform/core/lib/src/kernel/profile/theme_profile.dart`) and to `withOverrides`.

> [!WARNING]
> A missing `lerp` entry compiles but the new colour snaps instead of fading on a theme toggle. A missing `copyWith` entry silently drops the token from an app's overrides.

Read colours in a widget with `context.colors.surface`. Prefer `context.colors.*`, which names the token you mean; `context.colorScheme` is for talking to a Material component in its own terms.

## 3. Change the typeface

Typography is built once per theme in `theme/theme_provider.dart`, then scaled. The typeface, Plus Jakarta Sans, is bundled in `platform_ui`: one file per weight under one family, in `platform/ui/assets/fonts/plus_jakarta_sans/`, declared in `platform/ui/pubspec.yaml`. `FontFamily.plusJakartaSans` is generated by `flutter_gen` (`lib/src/design_system/gen/fonts.gen.dart`) with a `packages/` prefix and the package name: a font declared by a package resolves only under that prefixed name.

```dart
// platform/ui/lib/src/design_system/theme/theme_provider.dart
final geometry = Typography.material2021().englishLike;

TextTheme applyFont(TextTheme colors) =>
    geometry.merge(colors).apply(fontFamily: FontFamily.plusJakartaSans);
```

Bundled, not `google_fonts`: one family with a real file per weight lets Flutter pick the true bold, works offline and downloads nothing. The licence travels with the files and is registered by `registerBaseUiLicenses()`.

**Another font:** put its files under `platform/ui/assets/fonts/<name>/` with its licence, list each weight under `flutter: fonts:`, run `dart run build_runner build --workspace` so `FontFamily` gains the constant, and point `applyFont` at it. Keep the `geometry.merge`: it is where the sizes come from. Update the licence registration too.

**How scaling works.** Every size of the type scale goes through `context.sp`, so type follows the app's text scale bounds (section 6): with the default it shrinks on a window narrower than the 375-wide design and never grows past it. That is why `ThemeProvider.currentTheme` takes a `BuildContext`. `AppTextStyles` reads the finished theme, so its styles are already scaled:

> [!CAUTION]
> Do not add `.sp` at the call site: `AppTextStyles.bodyMediumStyle(context).copyWith(fontSize: context.sp(14))` scales twice and pins a number.

**The user's font size is a second, separate factor.** `context.sp` fits the design to the window; the user's OS font size is applied on top by `Text`, and the shell passes it through up to `DisplayProfile.textScaleMax` (2x by default, up to 4x; below 2x is refused, RULE-38). Do not cancel it with `withNoTextScaling` or `TextScaler.noScaling`. A box sized with `context.h` does not grow with the text, so give text containers padding or a `minHeight` rather than a fixed height.

## 4. Change the spacing and radius scales

Both classes have a context-taking accessor for widgets and a `raw*` constant that is the single source of the number:

```dart
// platform/ui/lib/src/design_system/styles/app_spacing.dart
static double lg(BuildContext context) => context.w(rawLg);
static const double rawLg = 16;
```

To retune a scale, edit the `raw*` constant (RULE-33). Spacing steps run `xxs → xs → sm → md → lg → xl → xxl → xxxl → huge`, each with an `H` variant (`lgH`) on the height axis; radius runs `xs → … → xxl` plus `circular`.

| Extension | Scales against | Use for |
|:--|:--|:--|
| `context.w(x)` | window width ratio | padding, margins, horizontal gaps, widths |
| `context.h(x)` | window height ratio | vertical gaps, fixed heights |
| `context.r(x)` | the smaller of the two factors | corner radii, circles: anything that must stay round |
| `context.sp(x)` | text ratio | font sizes only |
| `context.spMin(x)` | `sp`, capped at the design value | text that must stay at the design size where a profile lets text grow |

Default to `w` for spacing; use `h` only for values that are vertical and should shrink on short screens. Shorthands: `context.edgeInsets(all: X)` (axes `w` and `h`), `context.edgeInsetsDirectional(start: X)`, `context.borderRadius(all: X)`, `context.verticalSpace(X)`, `context.horizontalSpace(X)`. `left` and `right` are physical; for "where the line begins" use `edgeInsetsDirectional` and `AlignmentDirectional.centerStart`, which flip in a right-to-left locale.

## 5. Change the design canvas size

Everything scales relative to a reference canvas: the screen your designer worked at. It is the app's `DisplayProfile.designSize`, 375 by 812 by default (an iPhone X artboard):

```dart
// apps/<id>/lib/app/app_profile.dart
display: DisplayProfile(designSize: SizeSpec(390, 844)),
```

`MainScope` (`platform/shell/lib/src/shell/main_scope.dart`) hands the profile to `ResponsiveInit` once, at the root of the tree. `context.w(16)` means 16 logical pixels on the 375-wide design.

> [!CAUTION]
> Changing `designSize` re-scales the whole app: a window narrower than the artboard shrinks the design by that ratio. Change it only when your design source of truth changed, then check a small phone, a tall phone and a tablet.

Both sides of a `SizeSpec` must be positive, so a bad value fails `flutter analyze` where it is written. A window with no area yet (Android's first frame) is read as the artboard, factor 1.

## 6. Set the scale policy per window class

A scale factor is the window-to-artboard ratio on one axis. Left alone it grows without limit: a 1280-wide desktop window against a 375-wide artboard is 3.4x, and a title clips. So every factor is clamped. The app chooses a `ScalePolicy` per `WindowClass` in `DisplayProfile.scale`:

| Policy | Range | Use for |
|:--|:--|:--|
| `ScalePolicy.downOnly()`, the default for an unlisted class | 0 to 1 | Shrink on a window smaller than the artboard, draw 1:1 on a larger one |
| `ScalePolicy.bounded(max: 1.2, textMax: 1.1)` | 0 to `max` | Opt-in, capped growth, text bounded separately |
| `ScalePolicy.fixed()` | 1 to 1 | Always the design size, for a class laid out in real logical pixels |

The template's default, spelled out (leave `display:` out and you get exactly this):

```dart
display: DisplayProfile(
  designSize: SizeSpec(375, 812),
  // Tablets in landscape, unfolded foldables and desktop windows draw 1:1 and
  // give the extra room to the layout (section 7).
  scale: {WindowClass.expanded: ScalePolicy.fixed()},
  // Keeps height scaling sane in a short split-screen pane.
  splitScreenMode: true,
),
```

A profile applies to its class and, until a larger class declares its own, to the larger ones too, like a `min-width` media query. The shell maps each policy to a `ResponsiveProfile` for `ResponsiveInit`. What that gives:

| Window | Class | Result |
|:--|:--|:--|
| Phone narrower than 375 | `compact` | Shrinks to fit |
| Phone 375 wide or more, tablet in portrait | `compact`, `medium` | 1:1 on width; `h` and `r` still shrink on a short window, never below 700/812 with `splitScreenMode` |
| 840 wide or more | `expanded` and up | 1:1 on every axis (`fixed`) |

To grow a class, add an entry such as `WindowClass.medium: ScalePolicy.bounded(max: 1.2, textMax: 1.1)`. A class that grows meets its neighbour in a visible step (here 1.2x at 839 wide and 1x at 840). `DisplayProfile.phoneMaxShortestSide` (default 600) is the threshold under which the shell treats a display as a phone and locks it to portrait, unless the platform's `PlatformFacts.orientation` says `free`. `context.responsive` exposes what was resolved, for a debug overlay or a test.

`ResponsiveInit` reads `MediaQuery.sizeOf(context)` and publishes metrics through an `InheritedWidget`, so exactly the widgets that read a scaled value rebuild on a resize. That is why there is no `num` extension: `16.w` could only read a global (`arch_check` R7). `ResponsiveScope.of` asserts when no `ResponsiveInit` is above, so a widget test that scales must wrap its subject in it (RULE-62).

## 7. Lay out for tablets, foldables and split screen

Section 6 decides how big to draw; this section decides what to draw with the room a larger window gives. It all lives in `platform/ui/lib/src/responsive/adaptive/` and classifies the window, not the device. Choose a layout by window size class, never by `Platform.is*` or device model (RULE-32).

| `WindowSizeClass` | Width (logical px) | Typical window |
|:--|:--|:--|
| `compact` | under 600 | Phone in portrait, a narrow split-screen pane |
| `medium` | 600 to 839 | Tablet or foldable in portrait |
| `expanded` | 840 to 1199 | Tablet in landscape, an unfolded foldable, a small desktop window |
| `large` | 1200 to 1599 | Large tablet, a desktop window |
| `extraLarge` | 1600 and up | A large desktop window |

Compare classes with `isAtLeast` / `isSmallerThan`, never with raw widths. `context.windowHeightClass` tells a landscape phone apart if you lift the portrait lock.

- **A value per class:** `context.adaptive(compact: 1, expanded: 3)`. A class with no value falls back to the nearest smaller one, so adding a breakpoint never changes the layouts that already work.
- **A subtree per class:** `AdaptiveLayout(compact: (_) => const InboxList(), expanded: (_) => const InboxWithPreview())`, same fallback. Crossing into another builder replaces the subtree, so keep state that must survive a resize in the route-level controller. `AdaptiveBuilder` does the same in code.
- **Master and detail:** `AdaptiveSplitView(primary:, secondary:, secondaryPlaceholder:)`. It splits by the first rule that applies: a vertical fold or hinge (side by side, divided at the fold), a horizontal fold (`tabletopSplit`, top and bottom), a window of `splitAt` or wider (default `expanded`, side by side, `primaryFraction` 0.4), otherwise `primary` alone. In the last case the app pushes the item's route; `AdaptiveSplitView.isSplit(itemContext)` is how a list item knows which to do. The fold rules apply only when the view spans the window along the fold, so make it the route's full body.
- **A readable width:** `AdaptiveContent(child: …)` caps its child at 640 window pixels (`AdaptiveConstants.CONTENT_MAX_WIDTH`) and centres it at the top. The login page uses it (`modules/auth/lib/src/feature/pages/login_page.dart`). `maxWidth` is never scaled; `padding` is used as given.
- **The reference:** `modules/dashboard/lib/src/feature/pages/dashboard_page.dart` shows a bottom bar on `compact` and a `NavigationRail` from `medium` up (extended from `large`), built from the same destinations each tab contributes through `INavDestinationModule`. What the dashboard must not own: [`../architecture/05_features.md`](../architecture/05_features.md).

## 8. Add a new token class

Say you want `AppElevation`. Follow the shape of the existing classes: a private constructor, `raw*` constants, context-taking accessors. Create a new file `app_elevation.dart` in the `styles/` folder:

```dart
class AppElevation {
  AppElevation._();

  static double raised(BuildContext context) => context.r(rawRaised);

  /// Design value, unscaled: the single source of the number above.
  static const double rawRaised = 4;
}
```

Regenerate the barrel so it is exported, then use it:

```bash
dart tools/barrel_generator/generate.dart platform/ui/lib
```

`platform_ui` has one barrel, `lib/platform_ui.dart`, and the generator lists every file under `lib/` in it; never hand-edit it (RULE-75). Any module importing `package:platform_ui/platform_ui.dart` then writes `Material(elevation: AppElevation.raised(context), …)`.

## 9. Change gradients and shadows

`AppGradients` reads live theme colours, so a gradient recolours with the palette. To change it, edit the colour list in the palette (`primaryGradientColors`), not the widget.

`AppShadows` is the odd one out: its getters take no `BuildContext`. The shadow colour is the palette's `shadow` token, read from `ThemeSystemExtension.light`, and each size applies its own alpha. On a dark palette a black shadow is nearly invisible; if your product leans on elevation in dark mode, give `dark.shadow` its own value and make the getters take a `BuildContext`. `shadow` is not a `PaletteToken`, so a profile cannot override it.

---

## Verify

```bash
dart run build_runner build --workspace                 # after a font change: FontFamily gains the constant
dart tools/barrel_generator/generate.dart platform/ui/lib   # after adding a token file
flutter analyze
dart tools/arch_check/check.dart                        # R7 / R20: no bare sizing extension, no raw layout number
cd platform/ui && flutter test
```

Then look at the app: hot-restart, toggle light and dark, and resize. Check a small phone, a tall phone, a tablet in both orientations and a split-screen pane. A change to `designSize` or a scale policy moves every screen at once.

Review checklist (the registry says which rules a machine holds; these are what review still checks):

- [ ] **RULE-33**: no hard-coded `Color`, `fontSize`, spacing number or `BorderRadius`; a missing token is added to `platform_ui`, and a scale is retuned in its `raw*` constant
- [ ] **RULE-30**: every dimension scales; nothing expects sizes to grow on a tablet (growth is an opt-in per window class)
- [ ] **RULE-31**: a widget scales its own constants, never its parameters, and no already-scaled value is scaled again (`context.w(AppSpacing.lg(context))`, or `copyWith(fontSize: …)` on an `AppTextStyles` style)
- [ ] **RULE-32**: layouts are chosen by window size class, never by device model or `Platform.isIOS`

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| A new colour snaps instead of fading on a theme toggle | No `lerp` entry for the new token | Add it to `lerp` (section 2) |
| Dark mode still shows the sample palette | Only `light` was edited | Edit `dark` too (section 2) |
| `FontFamily.<name>` does not exist | `build_runner` has not run since the `pubspec.yaml` font change | `dart run build_runner build --workspace` (section 3) |
| Bold text looks smeared | The bold weight is not bundled, so the engine synthesises it | Ship a file per weight under one family (section 3) |
| Text is scaled twice | `context.sp` applied to an `AppTextStyles` style | Use the style as returned (section 3) |
| Everything shrank on a 375-wide phone | `designSize` was changed | Revert it, or accept the new artboard (section 5) |
| A layout jumps between 839 and 840 px wide | Neighbouring window classes have different scale policies | Expected when one class grows; check both sides (section 6) |
| A foldable's hinge is ignored by `AdaptiveSplitView` | The view does not span the window along the fold | Make the view the route's full body (section 7) |
| A new token class is not visible to modules | The barrel was not regenerated | Run the barrel generator for `platform/ui/lib` (section 8) |
| A black shadow is invisible in dark mode | `AppShadows` is context-free and both palettes share one `shadow` | Give `dark.shadow` its own value and make the getters take a `BuildContext` (section 9) |

## Related

- Rules: RULE-30, RULE-31, RULE-32, RULE-33, RULE-38 (text follows the OS font size), RULE-39 (48 dp tap targets) — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`09_localization_theming.md`](09_localization_theming.md) — using tokens in widget code, and translations
- [`13_app_composition.md`](13_app_composition.md) — the app's `DisplayProfile` and `ThemeProfile`
- [`../architecture/02_core.md`](../architecture/02_core.md) — where `platform_ui` sits and what it contains
