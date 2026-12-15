import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/extensions/context_extension.dart';
import '../../design_system/styles/app_radius.dart';
import '../../design_system/styles/app_spacing.dart';
import '../../design_system/styles/app_text_styles.dart';
import '../../responsive/context_extension.dart';
import '../utils/shared_ui_constants.dart';

class CustomInputField extends StatefulWidget {
  const CustomInputField({
    super.key,
    this.controller,
    this.validator,
    this.hintText,
    this.prefixIcon,
    this.keyboardType,
    this.maxLines = 1,
    this.minLines,
    this.showCounter = false,
    this.inputFormatters = const [],
    this.maxLength = 255,
    this.suffixIcon,
    this.border,
    this.contentPadding,
    this.enable = true,
    this.focusNode,
    this.textInputAction,
    this.onFieldSubmitted,
    this.closeWhenTapOutside = true,
    this.onTap,
    this.hintStyle,
    this.paddingBottom,
    this.obscureText = false,
    this.autofillHints,
  });
  final TextEditingController? controller;
  final String? Function(String? value)? validator;
  final String? hintText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final int maxLines;
  final int? minLines;
  final bool showCounter;
  final bool closeWhenTapOutside;
  final bool enable;
  final List<TextInputFormatter> inputFormatters;
  final int maxLength;
  final InputBorder? border;
  final EdgeInsetsGeometry? contentPadding;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final VoidCallback? onTap;
  final TextStyle? hintStyle;
  final double? paddingBottom;
  final bool obscureText;

  /// What the field holds for password managers and OS autofill
  /// (`AutofillHints.email`, `AutofillHints.password`, …); `null` opts out.
  final Iterable<String>? autofillHints;

  @override
  State<CustomInputField> createState() => _CustomInputFieldState();
}

class _CustomInputFieldState extends State<CustomInputField> {
  /// Created only when the caller passes no [CustomInputField.focusNode]; this
  /// state owns — and must dispose — that node alone, never the caller's.
  FocusNode? _ownedFocusNode;

  FocusNode get focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void didUpdateWidget(CustomInputField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Switched to a caller-provided node: the one we created is now unused.
    if (widget.focusNode != null && _ownedFocusNode != null) {
      _ownedFocusNode!.dispose();
      _ownedFocusNode = null;
    }
  }

  @override
  void dispose() {
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  /// The border for one state.
  ///
  /// A border the caller passes is used for every state, as before. Otherwise
  /// the resting border is `textSecondary` (3:1 or better against the field's
  /// `surface` fill, WCAG 1.4.11), a focused field gets a thicker `primary`
  /// one and an invalid field an `error` one, so the three states differ
  /// without relying on a hairline.
  InputBorder _border(
    BuildContext context, {
    required Color color,
    required double width,
  }) {
    return widget.border ??
        OutlineInputBorder(
          borderRadius: AppRadius.mdRadius(context),
          borderSide: BorderSide(color: color, width: context.r(width)),
        );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final border = _border(
      context,
      color: colors.textSecondary,
      width: SharedUiConstants.INPUT_BORDER_WIDTH,
    );
    final focusedBorder = _border(
      context,
      color: colors.primary,
      width: SharedUiConstants.INPUT_ACTIVE_BORDER_WIDTH,
    );
    final errorBorder = _border(
      context,
      color: colors.error,
      width: SharedUiConstants.INPUT_BORDER_WIDTH,
    );
    final focusedErrorBorder = _border(
      context,
      color: colors.error,
      width: SharedUiConstants.INPUT_ACTIVE_BORDER_WIDTH,
    );
    // A disabled field is exempt from the contrast rule; the quieter token
    // tells it apart from one that takes input.
    final disabledBorder = _border(
      context,
      color: colors.border,
      width: SharedUiConstants.INPUT_BORDER_WIDTH,
    );
    return TextFormField(
      enabled: widget.enable,
      focusNode: focusNode,
      obscureText: widget.obscureText,
      autofillHints: widget.autofillHints,
      buildCounter:
          (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) {
            if (widget.showCounter) {
              // The counter sits at the end of the field; nudge it back
              // towards the start — leftwards in LTR, rightwards in RTL.
              final isRtl = Directionality.of(context) == TextDirection.rtl;
              return Container(
                padding: EdgeInsets.only(
                  bottom:
                      widget.paddingBottom ??
                      context.h(SharedUiConstants.INPUT_COUNTER_OFFSET_X),
                ),
                transform: Matrix4.translationValues(
                  (isRtl ? 1 : -1) *
                      context.w(SharedUiConstants.INPUT_COUNTER_OFFSET_X),
                  -context.h(SharedUiConstants.INPUT_COUNTER_OFFSET_Y),
                  0,
                ),
                child: Text(
                  '$currentLength/$maxLength',
                  style: AppTextStyles.labelMediumStyle(
                    context,
                  ).copyWith(color: context.colors.textSecondary),
                ),
              );
            }
            return const SizedBox();
          },
      autovalidateMode: AutovalidateMode.onUserInteraction,
      maxLength: widget.maxLength,
      controller: widget.controller,
      cursorColor: context.colors.textPrimary,
      cursorErrorColor: context.colors.textPrimary,
      style: AppTextStyles.bodyMediumStyle(context),
      keyboardType: widget.keyboardType,
      validator: widget.validator,
      minLines: widget.minLines,
      textInputAction: widget.textInputAction,
      onTap: widget.onTap,
      onFieldSubmitted: (value) {
        widget.onFieldSubmitted?.call(value);
      },
      onTapOutside: (event) {
        if (widget.closeWhenTapOutside) {
          focusNode.unfocus();
        }
      },
      maxLines: widget.maxLines,
      inputFormatters: widget.inputFormatters,
      decoration: InputDecoration(
        hintText: widget.hintText,
        hintStyle:
            widget.hintStyle ??
            AppTextStyles.bodyMediumStyle(
              context,
            ).copyWith(color: context.colors.textSecondary),
        errorStyle: AppTextStyles.labelMediumStyle(
          context,
        ).copyWith(color: context.colors.error),
        border: border,
        enabledBorder: border,
        errorBorder: errorBorder,
        // RULE-39: `context.h` only scales down, so on a small window the
        // dense padding alone leaves a field shorter than 48 dp.
        constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
        isDense: true,
        focusedBorder: focusedBorder,
        disabledBorder: disabledBorder,
        suffixIcon: widget.suffixIcon,
        prefixIcon: widget.prefixIcon,
        suffixIconConstraints: const BoxConstraints(),
        prefixIconConstraints: const BoxConstraints(),
        focusedErrorBorder: focusedErrorBorder,
        fillColor: context.colors.surface,
        filled: true,
        prefix: widget.prefixIcon == null
            ? Padding(
                padding: EdgeInsetsDirectional.only(
                  start: AppSpacing.md(context),
                ),
              )
            : null,
        suffix: widget.suffixIcon == null
            ? Padding(
                padding: EdgeInsetsDirectional.only(
                  end: AppSpacing.md(context),
                ),
              )
            : null,
        contentPadding:
            widget.contentPadding ??
            EdgeInsets.symmetric(vertical: AppSpacing.mdH(context)),
      ),
    );
  }
}
