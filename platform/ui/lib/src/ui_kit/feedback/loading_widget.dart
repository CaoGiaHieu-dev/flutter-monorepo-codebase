import 'package:material_ui/material_ui.dart';

import '../../design_system/extensions/context_extension.dart';
import '../../design_system/gen/language/app_localizations.dart';
import '../../responsive/context_extension.dart';
import '../utils/shared_ui_constants.dart';

/// A reusable loading widget that displays a centered circular progress indicator
///
/// This widget provides a consistent loading experience throughout the application.
/// It displays an adaptive circular progress indicator (Material on Android,
/// Cupertino on iOS) centered within a rounded container.
///
/// The widget is designed to be used in various contexts such as:
/// - Full-screen loading states
/// - Loading overlays
/// - Button loading states
/// - Content loading placeholders
///
/// Example usage:
/// ```dart
/// // Basic usage with default styling
/// LoadingWidget()
///
/// // Custom background color
/// LoadingWidget(color: context.colors.surface.withValues(alpha: 0.9))
///
/// // In a conditional widget
/// isLoading ? LoadingWidget() : ContentWidget()
/// ```
class LoadingWidget extends StatelessWidget {
  /// Creates a loading widget with optional custom background color
  ///
  /// [color] Optional background color for the loading container.
  /// If not provided, uses the theme's surface color.
  const LoadingWidget({
    super.key,
    this.color,
    this.radius,
    this.dimension,
  });

  /// Background color for the loading container
  ///
  /// When null, the widget uses the current theme's surface color
  /// to ensure proper contrast with the progress indicator.
  final Color? color;

  /// Corner radius, already scaled by the caller. Defaults to
  /// [SharedUiConstants.LOADING_WIDGET_RADIUS], scaled with `r`.
  final double? radius;

  /// Side length of the square, already scaled by the caller. Defaults to
  /// [SharedUiConstants.LOADING_WIDGET_DIMENSION], scaled with `r` so the
  /// square stays square.
  final double? dimension;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ClipRRect(
        // Rounded corners for a modern appearance
        borderRadius: BorderRadius.circular(
          radius ?? context.r(SharedUiConstants.LOADING_WIDGET_RADIUS),
        ),
        child: ColoredBox(
          // Use provided color or fallback to theme surface color
          color: color ?? context.colors.surface,
          child: SizedBox.square(
            // Square dimensions for consistent sizing
            dimension:
                dimension ??
                context.r(SharedUiConstants.LOADING_WIDGET_DIMENSION),
            child: UnconstrainedBox(
              // Adaptive progress indicator that follows platform conventions
              // - Material design on Android
              // - Cupertino design on iOS
              //
              // Labelled: a bare spinner is silent to a screen reader, which
              // would leave the user not knowing the app is busy. Optional
              // lookup: a host with no localisation delegates still builds.
              child: CircularProgressIndicator.adaptive(
                semanticsLabel: AppLocalizations.of(context)?.loading,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
