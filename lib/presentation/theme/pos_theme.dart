import '../l10n/ui.dart';

class PosColors {
  static const primary = Color(0xFF0D9488);
  static const primaryDark = Color(0xFF0F766E);
  static const primaryLight = Color(0xFFCCFBF1);
  static const primarySoft = Color(0xFFF0FDFA);
  static const surface = Color(0xFFF4F7FA);
  static const surfaceMuted = Color(0xFFEEF2F6);
  static const card = Colors.white;
  static const border = Color(0xFFE2E8F0);
  static const borderStrong = Color(0xFFCBD5E1);
  static const textPrimary = Color(0xFF0F172A);
  static const textSecondary = Color(0xFF475569);
  static const textMuted = Color(0xFF64748B);
  static const danger = Color(0xFFE11D48);
  static const warning = Color(0xFFD97706);
  static const success = Color(0xFF16A34A);

  // Dark palette tokens
  static const darkPrimary = Color(0xFF14B8A6);
  static const darkPrimaryLight = Color(0xFF134E4A);
  static const darkPrimarySoft = Color(0xFF0D2B2A);
  static const darkSurface = Color(0xFF0B1120);
  static const darkSurfaceMuted = Color(0xFF1E293B);
  static const darkCard = Color(0xFF111827);
  static const darkBorder = Color(0xFF1F2937);
  static const darkBorderStrong = Color(0xFF334155);
  static const darkTextPrimary = Color(0xFFF1F5F9);
  static const darkTextSecondary = Color(0xFF94A3B8);
  static const darkTextMuted = Color(0xFF64748B);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color surfaceMutedOf(BuildContext context) =>
      isDark(context) ? darkSurfaceMuted : surfaceMuted;

  static Color cardOf(BuildContext context) =>
      isDark(context) ? darkCard : card;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : border;

  static Color borderStrongOf(BuildContext context) =>
      isDark(context) ? darkBorderStrong : borderStrong;

  static Color textPrimaryOf(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color textSecondaryOf(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color primarySoftOf(BuildContext context) =>
      isDark(context) ? darkPrimarySoft : primarySoft;

  static Color primaryLightOf(BuildContext context) =>
      isDark(context) ? darkPrimaryLight : primaryLight;
}

class PosGradients {
  static const primary = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0D9488), Color(0xFF0F766E)],
  );

  static const surfaceWash = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF0FDFA), Color(0xFFF4F7FA)],
  );
}

class PosShadows {
  static const subtle = [
    BoxShadow(color: Color(0x080F172A), blurRadius: 8, offset: Offset(0, 2)),
  ];
  static const card = [
    BoxShadow(color: Color(0x0D0F172A), blurRadius: 14, offset: Offset(0, 4)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x180F172A), blurRadius: 24, offset: Offset(0, 8)),
  ];
  static const primaryGlow = [
    BoxShadow(color: Color(0x2E0D9488), blurRadius: 12, offset: Offset(0, 4)),
  ];
}

ThemeData buildPosTheme() {
  final base = ColorScheme.fromSeed(
    seedColor: PosColors.primary,
    brightness: Brightness.light,
  );
  final scheme = base.copyWith(
    primary: PosColors.primary,
    onPrimary: Colors.white,
    primaryContainer: PosColors.primaryLight,
    onPrimaryContainer: PosColors.primaryDark,
    secondary: const Color(0xFF0F766E),
    onSecondary: Colors.white,
    secondaryContainer: PosColors.primarySoft,
    onSecondaryContainer: PosColors.primaryDark,
    surface: PosColors.card,
    onSurface: PosColors.textPrimary,
    onSurfaceVariant: PosColors.textSecondary,
    outline: PosColors.border,
    outlineVariant: PosColors.border,
    error: PosColors.danger,
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  const buttonTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    height: 1.3,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: PosColors.surface,
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        height: 1.25,
        color: PosColors.textPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.25,
        height: 1.3,
        color: PosColors.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
        height: 1.3,
        color: PosColors.textPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: PosColors.textPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.4,
        color: PosColors.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.4,
        color: PosColors.textPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        height: 1.35,
        color: PosColors.textSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: PosColors.textSecondary,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: PosColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: PosColors.border)),
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: PosColors.textPrimary,
      ),
      iconTheme: IconThemeData(color: PosColors.textPrimary, size: 22),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PosColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(
        fontSize: 13.5,
        color: PosColors.textMuted,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: PosColors.textSecondary,
      ),
      floatingLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: PosColors.primaryDark,
      ),
      prefixIconColor: PosColors.textSecondary,
      suffixIconColor: PosColors.textSecondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.borderStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.danger, width: 1.8),
      ),
      errorStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: PosColors.danger,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PosColors.primary,
        foregroundColor: Colors.white,
        shape: buttonShape,
        textStyle: buttonTextStyle,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        minimumSize: const Size(0, 44),
        elevation: 1,
        shadowColor: PosColors.primary.withValues(alpha: 0.3),
        disabledBackgroundColor: const Color(0xFFCBD5E1),
        disabledForegroundColor: Colors.white,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: PosColors.textPrimary,
        shape: buttonShape,
        textStyle: buttonTextStyle.copyWith(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: PosColors.borderStrong, width: 1.1),
      ).copyWith(
        overlayColor: WidgetStatePropertyAll(
          PosColors.primary.withValues(alpha: 0.08),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PosColors.primaryDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: buttonTextStyle.copyWith(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ).copyWith(
        overlayColor: WidgetStatePropertyAll(
          PosColors.primary.withValues(alpha: 0.08),
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: PosColors.primary,
      foregroundColor: Colors.white,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        side: const WidgetStatePropertyAll(BorderSide(color: PosColors.border)),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return PosColors.primary;
          }
          return Colors.white;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.white;
          }
          return PosColors.textSecondary;
        }),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelColor: PosColors.primaryDark,
      unselectedLabelColor: PosColors.textSecondary,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      overlayColor: WidgetStatePropertyAll(
        PosColors.primary.withValues(alpha: 0.08),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
      indicatorColor: PosColors.primaryLight,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? PosColors.primaryDark : PosColors.textSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? PosColors.primaryDark : PosColors.textSecondary,
        );
      }),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.white;
        return Colors.white;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return PosColors.primary;
        return PosColors.borderStrong;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: PosColors.borderStrong, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return PosColors.primary;
        return Colors.white;
      }),
      checkColor: const WidgetStatePropertyAll(Colors.white),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: PosColors.primaryLight,
      checkmarkColor: PosColors.primaryDark,
      side: const BorderSide(color: PosColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: PosColors.textPrimary,
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: PosColors.primaryDark,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      avatarBoxConstraints: const BoxConstraints.tightFor(
        width: 18,
        height: 18,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x260F172A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: PosColors.textPrimary,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.4,
        color: PosColors.textSecondary,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: Colors.white,
      elevation: 8,
      showDragHandle: true,
      dragHandleColor: PosColors.borderStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PosColors.textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x1F0F172A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PosColors.border),
      ),
      textStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: PosColors.textPrimary,
      ),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: PosColors.textPrimary,
      iconColor: PosColors.textSecondary,
      selectedColor: PosColors.primaryDark,
      selectedTileColor: Color(0x77CCFBF1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    dividerTheme: const DividerThemeData(
      color: PosColors.border,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: PosColors.primary,
      linearTrackColor: PosColors.primaryLight,
    ),
    badgeTheme: const BadgeThemeData(
      textStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: PosColors.textPrimary,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: Colors.white,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

ThemeData buildPosDarkTheme() {
  final base = ColorScheme.fromSeed(
    seedColor: PosColors.darkPrimary,
    brightness: Brightness.dark,
  );
  final scheme = base.copyWith(
    primary: PosColors.darkPrimary,
    onPrimary: const Color(0xFF042F2E),
    primaryContainer: PosColors.darkPrimaryLight,
    onPrimaryContainer: const Color(0xFF99F6E4),
    secondary: const Color(0xFF2DD4BF),
    onSecondary: const Color(0xFF042F2E),
    secondaryContainer: PosColors.darkPrimarySoft,
    onSecondaryContainer: const Color(0xFFCCFBF1),
    surface: PosColors.darkCard,
    onSurface: PosColors.darkTextPrimary,
    onSurfaceVariant: PosColors.darkTextSecondary,
    outline: PosColors.darkBorder,
    outlineVariant: PosColors.darkBorderStrong,
    error: const Color(0xFFFB7185),
  );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  const buttonTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.1,
    height: 1.3,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: PosColors.darkSurface,
    splashFactory: InkRipple.splashFactory,
    visualDensity: VisualDensity.standard,
    textTheme: const TextTheme(
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        height: 1.25,
        color: PosColors.darkTextPrimary,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.25,
        height: 1.3,
        color: PosColors.darkTextPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
        height: 1.3,
        color: PosColors.darkTextPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: PosColors.darkTextPrimary,
      ),
      bodyLarge: TextStyle(
        fontSize: 15,
        height: 1.4,
        color: PosColors.darkTextPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        height: 1.4,
        color: PosColors.darkTextPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        height: 1.35,
        color: PosColors.darkTextSecondary,
      ),
      labelLarge: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: PosColors.darkTextSecondary,
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: PosColors.darkCard,
      foregroundColor: PosColors.darkTextPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: PosColors.darkBorder)),
      titleTextStyle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: PosColors.darkTextPrimary,
      ),
      iconTheme: IconThemeData(color: PosColors.darkTextPrimary, size: 22),
    ),
    cardTheme: CardThemeData(
      color: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: PosColors.darkBorder),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PosColors.darkSurfaceMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: const TextStyle(
        fontSize: 13.5,
        color: PosColors.darkTextMuted,
        fontWeight: FontWeight.w400,
      ),
      labelStyle: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: PosColors.darkTextSecondary,
      ),
      floatingLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: PosColors.darkPrimary,
      ),
      prefixIconColor: PosColors.darkTextSecondary,
      suffixIconColor: PosColors.darkTextSecondary,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.darkBorderStrong),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.darkBorderStrong),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.darkPrimary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: PosColors.danger, width: 1.8),
      ),
      errorStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: Color(0xFFFB7185),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PosColors.darkPrimary,
        foregroundColor: Colors.white,
        shape: buttonShape,
        textStyle: buttonTextStyle,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        minimumSize: const Size(0, 44),
        elevation: 0,
        disabledBackgroundColor: PosColors.darkBorderStrong,
        disabledForegroundColor: PosColors.darkTextMuted,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: PosColors.darkCard,
        foregroundColor: PosColors.darkTextPrimary,
        shape: buttonShape,
        textStyle: buttonTextStyle.copyWith(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: PosColors.darkBorderStrong, width: 1.1),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PosColors.darkPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: buttonTextStyle.copyWith(fontWeight: FontWeight.w600),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: PosColors.darkPrimary,
      foregroundColor: const Color(0xFF042F2E),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        side: const WidgetStatePropertyAll(
          BorderSide(color: PosColors.darkBorderStrong),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return PosColors.darkPrimary;
          }
          return PosColors.darkSurfaceMuted;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const Color(0xFF042F2E);
          }
          return PosColors.darkTextPrimary;
        }),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: Colors.transparent,
      labelColor: PosColors.darkPrimary,
      unselectedLabelColor: PosColors.darkTextSecondary,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      unselectedLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      overlayColor: WidgetStatePropertyAll(
        PosColors.darkPrimary.withValues(alpha: 0.12),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 66,
      indicatorColor: PosColors.darkPrimaryLight,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
          color: selected ? const Color(0xFF99F6E4) : PosColors.darkTextSecondary,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 22,
          color: selected ? const Color(0xFF99F6E4) : PosColors.darkTextSecondary,
        );
      }),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return PosColors.darkPrimary;
        return PosColors.darkBorderStrong;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: PosColors.darkBorderStrong, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return PosColors.darkPrimary;
        return PosColors.darkSurfaceMuted;
      }),
      checkColor: const WidgetStatePropertyAll(Color(0xFF042F2E)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: PosColors.darkSurfaceMuted,
      selectedColor: PosColors.darkPrimaryLight,
      checkmarkColor: const Color(0xFF99F6E4),
      side: const BorderSide(color: PosColors.darkBorderStrong),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: PosColors.darkTextPrimary,
      ),
      secondaryLabelStyle: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xFF99F6E4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      avatarBoxConstraints: const BoxConstraints.tightFor(
        width: 18,
        height: 18,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: PosColors.darkBorderStrong),
      ),
      titleTextStyle: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
        color: PosColors.darkTextPrimary,
      ),
      contentTextStyle: const TextStyle(
        fontSize: 14,
        height: 1.4,
        color: PosColors.darkTextSecondary,
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: PosColors.darkCard,
      elevation: 8,
      showDragHandle: true,
      dragHandleColor: PosColors.darkBorderStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PosColors.darkSurfaceMuted,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentTextStyle: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: PosColors.darkTextPrimary,
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PosColors.darkBorderStrong),
      ),
      textStyle: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: PosColors.darkTextPrimary,
      ),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      textColor: PosColors.darkTextPrimary,
      iconColor: PosColors.darkTextSecondary,
      selectedColor: Color(0xFF99F6E4),
      selectedTileColor: Color(0x66134E4A),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    dividerTheme: const DividerThemeData(
      color: PosColors.darkBorder,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: PosColors.darkPrimary,
      linearTrackColor: PosColors.darkPrimaryLight,
    ),
    badgeTheme: const BadgeThemeData(
      textStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: PosColors.darkSurfaceMuted,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: PosColors.darkTextPrimary,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: PosColors.darkCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}
