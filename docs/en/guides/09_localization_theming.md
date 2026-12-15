# Guide: Localization, Theming & Responsive UI

## Goal

You ship a module's own translations without touching the app shell, add a locale, style a widget with design tokens, and size it so it scales and adapts.

## Prerequisites

- A module with a UI — [`01_new_feature.md`](01_new_feature.md).
- How a module's translations reach `MaterialApp` without the shell naming them: [`../architecture/06_app_shell.md`](../architecture/06_app_shell.md).
- Where every token is defined and how to change the palette, font or scales: [`11_design_system.md`](11_design_system.md). This guide is about using them.

---

## 1. Add a translated string

- Every user-facing string goes through a delegate, toasts, dialogs and error messages included (RULE-34).
- A module's strings go in that module's ARB files (`modules/<id>/assets/language/`); genuinely global strings go in `platform_ui`'s ARB files (RULE-37).
- A failure's text is never `AppFailure.message` (developer text for logs). A generic fault is worded by `context.l10n.failureMessage(failure.code)`; a module that can say more classifies the failure itself and uses its own ARB key.

### Edit the ARB files

In `modules/home/assets/language/en.arb`. ARB is plain JSON, so a `//` comment breaks `gen-l10n`:

```json
{
  "@@locale": "en",
  "tabLabel": "Home",
  "refreshProfile": "Refresh profile"
}
```

Keys are `lowerCamelCase` (RULE-35). Add the same key to every locale file (`vi.arb`, …); `arch_check` R21 checks the parity.

### Check the module's `l10n.yaml`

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

Each module has its own `output-class` (`FeatureHomeLocalizations`, `FeatureAuthLocalizations`, …) so delegates never collide.

### Generate the Dart code

```bash
cd modules/home && flutter gen-l10n && cd -
```

`build_runner` does not touch ARB files. `dart tools/workspace_setup/configure.dart` runs `gen-l10n` for every package with an `l10n.yaml`. Missing translations are listed in `untranslated-messages.txt`.

### Register the delegate (once per module)

```dart
// modules/home/lib/src/feature/localization/home_localization_impl.dart
@Injectable(as: IFeatureLocalization)
class HomeLocalizationImpl implements IFeatureLocalization {
  @override
  LocalizationsDelegate<dynamic> get delegate =>
      FeatureHomeLocalizations.delegate;
}
```

### Expose a typed extension and use it

```dart
// modules/home/lib/src/feature/extensions/l10n_home_extension.dart
extension ContextHomeExtension on BuildContext {
  FeatureHomeLocalizations get l10nHome => FeatureHomeLocalizations.of(this)!;
}

// in a widget
Text(context.l10nHome.refreshProfile)
```

The module generator creates the ARB files, `l10n.yaml`, the delegate and the extension for you.

## 2. Add a locale

Adding a language touches `platform_ui` and every module that ships strings. Japanese (`ja`) as the example.

1. **Global strings.** Create `ja.arb` in `platform/ui/assets/language/` with `"@@locale": "ja"` and every key of `en.arb`. Add the language's display name to every `platform_ui` ARB (`en.arb`, `vi.arb`, `ja.arb`), next to `languageEn` / `languageVi`: `"languageJa": "Japanese"`.
2. **The picker name.** `AppLanguages.nameOf` (`platform/ui/lib/src/design_system/language/app_languages.dart`) maps a locale to its name; add `'ja' => l10n.languageJa`, or the picker shows the bare tag.
3. **Every module.** Add `assets/language/ja.arb`, every key translated, to each module with an `l10n.yaml` (`find modules -name l10n.yaml`). This is not optional: the extension force-unwraps its delegate, so a module with no `ja.arb` returns `null` and the first `context.l10nHome` after the user picks Japanese throws.
4. **Order.** Append `ja` to `preferred-supported-locales` in each `l10n.yaml` (and the generator's template) to keep the picker order explicit.
5. **iOS.** Add `<string>ja</string>` to `CFBundleLocalizations` in `apps/mobile/ios/Runner/Info.plist`. Android needs nothing.
6. **Regenerate.** `dart tools/workspace_setup/configure.dart`, then check every `untranslated-messages.txt` is empty.

### Say which apps offer it

What an app offers is its `LanguageSet`: `LocaleProfile.supported` in `apps/<id>/lib/app/app_profile.dart` (`null` means every language `platform_ui` ships) intersected with the locales `gen-l10n` built. `MaterialApp`, `LanguageProvider`, the `language` request header and the Settings picker all read it. A new ARB file therefore adds the locale to every app that names no `supported` list; an app that lists its languages keeps its list.

```dart
// apps/<id>/lib/app/app_profile.dart: a Vietnamese-only app
locale: LocaleProfile(supported: ['vi'], fallback: 'vi', initial: 'vi'),
```

`fallback` (default `en`) is what a stored, device or requested language outside `supported` resolves to; `initial` is what a first launch opens in. A `fallback` the app does not offer throws at boot.

## 3. Style a widget with design tokens

Tokens live in `platform/ui/lib/src/design_system/styles/`. Colours come from a `ThemeExtension` (`context.colors`), so they flip with light and dark.

| Token class | File | Purpose |
|:--|:--|:--|
| `AppSpacing` | `app_spacing.dart` | Paddings, margins, gaps |
| `AppRadius` | `app_radius.dart` | Corner radii |
| `AppTextStyles` | `app_text_styles.dart` | Typography |
| `AppGradients` | `app_gradients.dart` | Gradients |
| `AppShadows` | `app_shadows.dart` | Elevation shadows |

Every accessor except `AppShadows` takes a `BuildContext`, because scaling resolves through the context:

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
> Never hard-code a `Color`, `fontSize`, spacing number or `BorderRadius` in a widget (RULE-33). If a token is missing, add it to `platform_ui`. And never re-scale an already-scaled token: `context.w(AppSpacing.lg(context))` scales twice.

Changing the palette, font, scales or canvas has its own page: [`11_design_system.md`](11_design_system.md).

## 4. Size every dimension through context

Every dimension is scaled through a `BuildContext` (RULE-30):

| Extension | Use for |
|:--|:--|
| `context.w(x)` | Widths, horizontal padding and margin |
| `context.h(x)` | Heights, vertical gaps |
| `context.sp(x)` | Font sizes |
| `context.r(x)` | Border radii, square and circular sizes |

There is no `num` extension: `24.h` does not compile, and `arch_check` R7 rejects it anyway; R20 rejects a raw number in the layout and paint constructors it lists.

```dart
// wrong
SizedBox(height: 24)
// right
SizedBox(height: context.h(24))
// better: a token
SizedBox(height: AppSpacing.lgH(context))
```

`context.edgeInsets(all: 16)` scales `horizontal:` with `w` and `vertical:` with `h`. For a start or end side use `context.edgeInsetsDirectional(start:, end:)`: `left:` / `right:` do not flip in a right-to-left locale. Values that are not physical sizes (`TextStyle.height`, `flex`) are exempt.

By default nothing scales past the design size: a tablet or desktop window draws the design 1:1 and the extra room goes to layout, chosen by window size class — [`11_design_system.md`](11_design_system.md).

## 5. Scale a reusable widget's own constants, never its parameters

A reusable widget in `platform_ui`'s `ui_kit` uses the parameters it receives as given (RULE-31): the caller scales before passing. A widget's own defaults are the opposite: it must scale those, or it is not responsive. `CustomButton.rectangle` (`platform/ui/lib/src/ui_kit/buttons/custom_button.dart`) shows both: a `height` the caller passes is used as given (lifted to the 48 dp tap target, RULE-39), and when the caller passes nothing the widget scales its own default:

```dart
final height = math.max(
  kMinInteractiveDimension,
  this.height ?? context.h(SharedUiConstants.BUTTON_HEIGHT),
);
```

Call sites scale what they pass: `CustomButton.rectangle(height: context.h(56), …)`. The widget's non-token defaults live in the package's `utils/` (`platform/ui/lib/src/ui_kit/utils/shared_ui_constants.dart`), in design pixels.

## 6. Extract dialogs and bottom sheets into classes

Never build a dialog inline inside `showDialog()` / `showModalBottomSheet()` (RULE-36). Give it its own file and class:

| Kind | File suffix | Class suffix |
|:--|:--|:--|
| Dialog | `_dialog.dart` | `Dialog` |
| Bottom sheet | `_bottom_sheet.dart` | `BottomSheet` |

The example is `platform/ui/lib/src/ui_kit/dialogs/retry_dialog.dart`: a `RetryDialog` shown through `AppOverlay.showDialog`. Inline builders cannot be reused or tested, and they end up with hard-coded strings and sizes.

---

## Verify

```bash
cd modules/<id> && flutter gen-l10n                     # then check untranslated-messages.txt is empty
dart tools/unused_checker/check_unused_translate.dart   # no key left unused
dart tools/arch_check/check.dart                        # R7 / R20 sizing, R21 key parity
flutter analyze
cd modules/<id> && flutter test                         # page tests run under ResponsiveInit (RULE-62)
```

On a device, switch the language in Settings and toggle light and dark: every string and colour on your screen must follow. Run once on a phone and once in a wide window.

Review checklist:

- [ ] No hard-coded user-facing string
- [ ] New key in all ARB locale files, `gen-l10n` run
- [ ] New locale: an ARB in `platform_ui` and every module, its name in `AppLanguages.nameOf`, the iOS `CFBundleLocalizations`
- [ ] Colours via `context.colors.*`, typography via `AppTextStyles.*(context)`
- [ ] Every dimension scaled through context or taken from a token, never twice
- [ ] Reusable widgets use parameters as received and scale only their own constants
- [ ] Dialogs and bottom sheets are their own suffixed classes

## Troubleshooting

| Symptom | Cause | Fix |
|:--|:--|:--|
| `context.l10nX.newKey` does not exist | `gen-l10n` has not run since the ARB edit | `cd modules/<id> && flutter gen-l10n` |
| `gen-l10n` fails on an ARB file | A `//` comment or trailing comma: ARB is strict JSON | Remove it |
| The app throws on the first `context.l10nX` after picking a new language | That module has no ARB for the language | Add the ARB to every module (step 2) |
| The picker shows a bare tag such as `ja` | `AppLanguages.nameOf` has no case for it | Add the case (step 2) |
| A widget does not resize on rotation or split screen | A raw number, or a value computed outside `build` | Scale through `context` inside `build` |
| `ResponsiveScope.of` asserts in a widget test | The widget is not wrapped in `ResponsiveInit` | Wrap it (RULE-62) |
| A size is twice what the design says | A value was scaled twice | Use the token as-is (steps 3 and 5) |
| A colour is wrong in dark mode | A hard-coded `Color` | Use `context.colors.*` |

## Related

- Rules: RULE-30, RULE-31, RULE-33, RULE-34, RULE-35, RULE-36, RULE-37, RULE-62 — [`../reference/01_rules.md`](../reference/01_rules.md)
- [`11_design_system.md`](11_design_system.md) — tokens, scale policy and adaptive layouts
- [`13_app_composition.md`](13_app_composition.md) — an app's `LocaleProfile`, `ThemeProfile` and `DisplayProfile`
- [`../architecture/05_features.md`](../architecture/05_features.md) — a module's layout
- [`06_storage.md`](06_storage.md) — how theme and locale are persisted
