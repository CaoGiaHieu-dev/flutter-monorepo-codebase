import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../design_system/extensions/context_extension.dart';
import '../../design_system/styles/app_radius.dart';
import '../../responsive/context_extension.dart';
import '../utils/shared_ui_constants.dart';

/// A filled, rounded-rectangle button.
///
/// ```dart
/// CustomButton.rectangle(
///   onPressed: submit,
///   child: Text(context.l10nAuth.login),
/// )
/// ```
///
/// Sizes left `null` fall back to the kit's defaults, scaled here — the
/// height from [SharedUiConstants.BUTTON_HEIGHT], the radius from
/// `AppRadius.md`. A size the caller passes is taken as already scaled.
///
/// The height never drops below [kMinInteractiveDimension] (48 dp, RULE-39),
/// whatever the window or the caller asks for: `context.h` only scales down,
/// so on a 360x640 phone a plain `context.h(48)` is 38 dp — a target too small
/// to hit reliably.
class CustomButton extends StatelessWidget {
  const CustomButton.rectangle({
    super.key,
    this.child,
    this.elevation = 0,
    this.padding = EdgeInsets.zero,
    this.color,
    this.borderSide = BorderSide.none,
    this.onPressed,
    this.height,
    this.radius,
    this.minWidth = double.infinity,
    this.disable = false,
    this.disableColor,
    this.gradientFillColors,
  });

  /// The radius of the button's corners.
  final double? radius;

  /// The elevation of the button.
  final double elevation;

  /// The height of the button.
  final double? height;

  /// The minimum width of the button; fills the available width by default.
  final double minWidth;

  /// The padding inside the button.
  final EdgeInsetsGeometry padding;

  /// The fill colour; the palette's `primary` by default.
  final Color? color;

  /// The fill colour while disabled; the palette's `surfaceVariant` by
  /// default (nothing for a transparent button), so a disabled button never
  /// looks like an enabled one.
  final Color? disableColor;

  /// The button's content.
  final Widget? child;

  /// The border of the button.
  final BorderSide borderSide;

  /// Called on tap.
  final VoidCallback? onPressed;

  /// Whether the button is disabled.
  final bool disable;

  /// A gradient fill, drawn instead of [color]. A disabled button drops it for
  /// the plain disabled fill.
  final List<Color>? gradientFillColors;

  @override
  Widget build(BuildContext context) {
    final radius = this.radius ?? AppRadius.md(context);
    final height = math.max(
      kMinInteractiveDimension,
      this.height ?? context.h(SharedUiConstants.BUTTON_HEIGHT),
    );
    final colors = context.colors;
    final gradient = disable ? null : gradientFillColors;
    final backgroundColor = gradient == null ? color ?? colors.primary : null;
    final isTransparent = color == Colors.transparent;
    // The label colour a plain `Text` child gets: the palette's on-colour for
    // the brand fill (the Material default is white, 1.8:1 on the dark
    // theme's cyan), the page's text colour on a transparent button, and
    // Material's own pick for any other fill the caller chose.
    final labelColor = isTransparent
        ? colors.textPrimary
        : (color == null ? colors.textInverse : null);
    // A transparent button has no background of its own, so its ripple has to
    // read against whatever is behind it. `textPrimary` inverts with the
    // theme, so the feedback shows in both.
    final feedback = isTransparent
        ? colors.textPrimary.withValues(
            alpha: SharedUiConstants.TRANSPARENT_BUTTON_FEEDBACK_ALPHA,
          )
        : null;

    Widget button = MaterialButton(
      minWidth: minWidth,
      height: height,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: borderSide,
      ),
      onPressed: disable ? null : onPressed,
      color: backgroundColor,
      elevation: elevation,
      enableFeedback: false,
      highlightElevation: isTransparent ? 0 : null,
      highlightColor: feedback,
      splashColor: feedback,
      textColor: labelColor,
      disabledColor:
          disableColor ??
          (isTransparent ? Colors.transparent : colors.surfaceVariant),
      disabledTextColor: colors.textSecondary,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      // Desktop themes default to a compact density, which would take 8 dp
      // off [height].
      visualDensity: VisualDensity.standard,
      padding: EdgeInsets.zero,
      child: Padding(padding: padding, child: child),
    );

    if (gradient != null) {
      button = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: gradient),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: button,
      );
    }

    if (minWidth > 0) {
      return ConstrainedBox(
        constraints: BoxConstraints(minWidth: minWidth),
        child: button,
      );
    }
    return button;
  }
}
