import 'package:material_ui/material_ui.dart'
    hide AnimatedContainer, Container, Dialog, Icon, Text;
import 'package:material_ui/material_ui.dart' as mui;

import 'app_language.dart';

export 'package:material_ui/material_ui.dart'
    hide AnimatedContainer, Container, Dialog, Icon, Text;

// Light-palette ARGB values from PosColors that should adapt automatically
// when Theme.of(context).brightness == Brightness.dark.
const int _lightTextPrimary = 0xFF0F172A;
const int _lightTextSecondary = 0xFF475569;
const int _lightTextMuted = 0xFF64748B;
const int _lightPrimaryDark = 0xFF0F766E;

const int _lightWhite = 0xFFFFFFFF;
const int _lightSurface = 0xFFF4F7FA;
const int _lightSurfaceMuted = 0xFFEEF2F6;
const int _lightPrimarySoft = 0xFFF0FDFA;
const int _lightPrimaryLight = 0xFFCCFBF1;
const int _lightBorder = 0xFFE2E8F0;
const int _lightBorderStrong = 0xFFCBD5E1;

const Color _darkTextPrimaryColor = Color(0xFFF1F5F9);
const Color _darkTextSecondaryColor = Color(0xFFCBD5E1);
const Color _darkTextMutedColor = Color(0xFF94A3B8);
const Color _darkPrimaryAccentColor = Color(0xFF2DD4BF);

const Color _darkCardColor = Color(0xFF111827);
const Color _darkSurfaceColor = Color(0xFF0B1120);
const Color _darkSurfaceMutedColor = Color(0xFF1E293B);
const Color _darkPrimarySoftColor = Color(0xFF0D2B2A);
const Color _darkPrimaryLightColor = Color(0xFF134E4A);
const Color _darkBorderColor = Color(0xFF1F2937);
const Color _darkBorderStrongColor = Color(0xFF334155);

Color? _adaptTextColorForDark(Color? color) {
  if (color == null) return null;
  switch (color.toARGB32()) {
    case _lightTextPrimary:
      return _darkTextPrimaryColor;
    case _lightTextSecondary:
      return _darkTextSecondaryColor;
    case _lightTextMuted:
      return _darkTextMutedColor;
    case _lightPrimaryDark:
      return _darkPrimaryAccentColor;
    default:
      return color;
  }
}

TextStyle? _adaptTextStyleForDark(TextStyle? style) {
  if (style == null || style.color == null) return style;
  final adapted = _adaptTextColorForDark(style.color);
  if (adapted == style.color) return style;
  return style.copyWith(color: adapted);
}

InlineSpan _adaptInlineSpanForDark(InlineSpan span) {
  if (span is! TextSpan) return span;
  return TextSpan(
    text: span.text,
    children: span.children?.map(_adaptInlineSpanForDark).toList(),
    style: _adaptTextStyleForDark(span.style),
    recognizer: span.recognizer,
    mouseCursor: span.mouseCursor,
    onEnter: span.onEnter,
    onExit: span.onExit,
    semanticsLabel: span.semanticsLabel,
    locale: span.locale,
    spellOut: span.spellOut,
  );
}

Color? _adaptSurfaceColorForDark(Color? color) {
  if (color == null) return null;
  switch (color.toARGB32()) {
    case _lightWhite:
      return _darkCardColor;
    case _lightSurface:
      return _darkSurfaceColor;
    case _lightSurfaceMuted:
      return _darkSurfaceMutedColor;
    case _lightPrimarySoft:
      return _darkPrimarySoftColor;
    case _lightPrimaryLight:
      return _darkPrimaryLightColor;
    default:
      return color;
  }
}

Color _adaptBorderColorForDark(Color color) {
  switch (color.toARGB32()) {
    case _lightBorder:
      return _darkBorderColor;
    case _lightBorderStrong:
      return _darkBorderStrongColor;
    default:
      return color;
  }
}

BorderSide _adaptBorderSideForDark(BorderSide side) {
  if (side == BorderSide.none) return side;
  final adapted = _adaptBorderColorForDark(side.color);
  if (adapted == side.color) return side;
  return side.copyWith(color: adapted);
}

Decoration? _adaptDecorationForDark(Decoration? decoration) {
  if (decoration is! BoxDecoration) return decoration;
  final nextColor = _adaptSurfaceColorForDark(decoration.color);
  BoxBorder? nextBorder = decoration.border;
  if (nextBorder is Border) {
    final top = _adaptBorderSideForDark(nextBorder.top);
    final right = _adaptBorderSideForDark(nextBorder.right);
    final bottom = _adaptBorderSideForDark(nextBorder.bottom);
    final left = _adaptBorderSideForDark(nextBorder.left);
    if (top != nextBorder.top ||
        right != nextBorder.right ||
        bottom != nextBorder.bottom ||
        left != nextBorder.left) {
      nextBorder = Border(top: top, right: right, bottom: bottom, left: left);
    }
  }
  if (nextColor == decoration.color && nextBorder == decoration.border) {
    return decoration;
  }
  return decoration.copyWith(color: nextColor, border: nextBorder);
}

/// App text widget. Shows English when the app language is English, using
/// the Burmese source text as the key for [enTranslations], and automatically
/// adapts light-palette ink colors in Dark Mode.
class Text extends StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : textSpan = null;

  const Text.rich(
    InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
    this.selectionColor,
  }) : data = null;

  final String? data;
  final InlineSpan? textSpan;
  final TextStyle? style;
  final StrutStyle? strutStyle;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final Locale? locale;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final TextWidthBasis? textWidthBasis;
  final TextHeightBehavior? textHeightBehavior;
  final Color? selectionColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveStyle = isDark ? _adaptTextStyleForDark(style) : style;

    return ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageListenable,
      builder: (context, language, _) {
        if (textSpan == null) {
          return mui.Text(
            trFor(language, data ?? ''),
            style: effectiveStyle,
            strutStyle: strutStyle,
            textAlign: textAlign,
            textDirection: textDirection,
            locale: locale,
            softWrap: softWrap,
            overflow: overflow,
            textScaler: textScaler,
            maxLines: maxLines,
            semanticsLabel: semanticsLabel == null
                ? null
                : trFor(language, semanticsLabel!),
            textWidthBasis: textWidthBasis,
            textHeightBehavior: textHeightBehavior,
            selectionColor: selectionColor,
          );
        }
        final effectiveSpan = isDark
            ? _adaptInlineSpanForDark(textSpan!)
            : textSpan!;
        return mui.Text.rich(
          effectiveSpan,
          style: effectiveStyle,
          strutStyle: strutStyle,
          textAlign: textAlign,
          textDirection: textDirection,
          locale: locale,
          softWrap: softWrap,
          overflow: overflow,
          textScaler: textScaler,
          maxLines: maxLines,
          semanticsLabel: semanticsLabel == null
              ? null
              : trFor(language, semanticsLabel!),
          textWidthBasis: textWidthBasis,
          textHeightBehavior: textHeightBehavior,
          selectionColor: selectionColor,
        );
      },
    );
  }
}

/// Dark-mode-aware [mui.Icon] that adapts light-palette ink colors in Dark Mode.
class Icon extends StatelessWidget {
  const Icon(
    this.icon, {
    super.key,
    this.size,
    this.fill,
    this.weight,
    this.grade,
    this.opticalSize,
    this.color,
    this.shadows,
    this.semanticLabel,
    this.textDirection,
    this.applyTextScaling,
    this.blendMode,
  });

  final IconData? icon;
  final double? size;
  final double? fill;
  final double? weight;
  final double? grade;
  final double? opticalSize;
  final Color? color;
  final List<Shadow>? shadows;
  final String? semanticLabel;
  final TextDirection? textDirection;
  final bool? applyTextScaling;
  final BlendMode? blendMode;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return mui.Icon(
      icon,
      size: size,
      fill: fill,
      weight: weight,
      grade: grade,
      opticalSize: opticalSize,
      color: isDark ? _adaptTextColorForDark(color) : color,
      shadows: shadows,
      semanticLabel: semanticLabel,
      textDirection: textDirection,
      applyTextScaling: applyTextScaling,
      blendMode: blendMode,
    );
  }
}

/// Dark-mode-aware [mui.Container] that adapts hardcoded light surface & border
/// colors when Dark Mode is active.
class Container extends StatelessWidget {
  Container({
    super.key,
    this.alignment,
    this.padding,
    this.color,
    this.decoration,
    this.foregroundDecoration,
    double? width,
    double? height,
    BoxConstraints? constraints,
    this.margin,
    this.transform,
    this.transformAlignment,
    this.child,
    this.clipBehavior = Clip.none,
  }) : constraints = (width != null || height != null)
           ? constraints?.tighten(width: width, height: height) ??
                 BoxConstraints.tightFor(width: width, height: height)
           : constraints;

  final AlignmentGeometry? alignment;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Decoration? decoration;
  final Decoration? foregroundDecoration;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? margin;
  final Matrix4? transform;
  final AlignmentGeometry? transformAlignment;
  final Widget? child;
  final Clip clipBehavior;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return mui.Container(
      alignment: alignment,
      padding: padding,
      color: isDark ? _adaptSurfaceColorForDark(color) : color,
      decoration: isDark ? _adaptDecorationForDark(decoration) : decoration,
      foregroundDecoration: isDark
          ? _adaptDecorationForDark(foregroundDecoration)
          : foregroundDecoration,
      constraints: constraints,
      margin: margin,
      transform: transform,
      transformAlignment: transformAlignment,
      clipBehavior: clipBehavior,
      child: child,
    );
  }
}

/// Dark-mode-aware [mui.AnimatedContainer] that adapts hardcoded light surface
/// & border colors when Dark Mode is active.
class AnimatedContainer extends StatelessWidget {
  AnimatedContainer({
    super.key,
    this.alignment,
    this.padding,
    this.color,
    this.decoration,
    this.foregroundDecoration,
    double? width,
    double? height,
    BoxConstraints? constraints,
    this.margin,
    this.transform,
    this.transformAlignment,
    this.child,
    this.clipBehavior = Clip.none,
    this.curve = Curves.linear,
    required this.duration,
    this.onEnd,
  }) : constraints = (width != null || height != null)
           ? constraints?.tighten(width: width, height: height) ??
                 BoxConstraints.tightFor(width: width, height: height)
           : constraints;

  final AlignmentGeometry? alignment;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final Decoration? decoration;
  final Decoration? foregroundDecoration;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry? margin;
  final Matrix4? transform;
  final AlignmentGeometry? transformAlignment;
  final Widget? child;
  final Clip clipBehavior;
  final Curve curve;
  final Duration duration;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return mui.AnimatedContainer(
      alignment: alignment,
      padding: padding,
      color: isDark ? _adaptSurfaceColorForDark(color) : color,
      decoration: isDark ? _adaptDecorationForDark(decoration) : decoration,
      foregroundDecoration: isDark
          ? _adaptDecorationForDark(foregroundDecoration)
          : foregroundDecoration,
      constraints: constraints,
      margin: margin,
      transform: transform,
      transformAlignment: transformAlignment,
      clipBehavior: clipBehavior,
      curve: curve,
      duration: duration,
      onEnd: onEnd,
      child: child,
    );
  }
}

/// Dark-mode-aware [mui.Dialog] that adapts hardcoded light background colors
/// when Dark Mode is active.
class Dialog extends StatelessWidget {
  const Dialog({
    super.key,
    this.backgroundColor,
    this.elevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.insetAnimationDuration = const Duration(milliseconds: 100),
    this.insetAnimationCurve = Curves.decelerate,
    this.insetPadding,
    this.clipBehavior,
    this.shape,
    this.alignment,
    this.child,
    this.constraints,
  });

  final Color? backgroundColor;
  final double? elevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final Duration insetAnimationDuration;
  final Curve insetAnimationCurve;
  final EdgeInsets? insetPadding;
  final Clip? clipBehavior;
  final ShapeBorder? shape;
  final AlignmentGeometry? alignment;
  final Widget? child;
  final BoxConstraints? constraints;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return mui.Dialog(
      backgroundColor: isDark
          ? _adaptSurfaceColorForDark(backgroundColor)
          : backgroundColor,
      elevation: elevation,
      shadowColor: shadowColor,
      surfaceTintColor: surfaceTintColor,
      insetAnimationDuration: insetAnimationDuration,
      insetAnimationCurve: insetAnimationCurve,
      insetPadding: insetPadding,
      clipBehavior: clipBehavior,
      shape: shape,
      alignment: alignment,
      constraints: constraints,
      child: child,
    );
  }
}
