import 'package:material_ui/material_ui.dart';

class AppColors {
  static bool isDark = true;

  static Color get background =>
      isDark ? const Color(0xFF0B0E14) : const Color(0xFFF4F6FA);
  static Color get surface =>
      isDark ? const Color(0xFF141923) : const Color(0xFFFFFFFF);
  static Color get surfaceElevated =>
      isDark ? const Color(0xFF1B2230) : const Color(0xFFEEF2F8);
  static Color get border =>
      isDark ? const Color(0xFF252E40) : const Color(0xFFDCE3EE);

  static Color get primary =>
      isDark ? const Color(0xFF7B9BFF) : const Color(0xFF4F6FEF);
  static Color get onPrimary => isDark ? const Color(0xFF0B0E14) : Colors.white;
  static Color get primaryBright =>
      isDark ? const Color(0xFF9AB4FF) : const Color(0xFF6381F7);
  static Color get primaryDeep =>
      isDark ? const Color(0xFF5374E8) : const Color(0xFF3B57CC);

  static const Color purpleStart = Color(0xFF6E35E8);
  static const Color purpleEnd = Color(0xFF3A1A78);

  static Color get green =>
      isDark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
  static Color get greenSoft =>
      isDark ? const Color(0xFF16A34A) : const Color(0xFF15803D);
  static Color get red =>
      isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
  static Color get amber =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
  static Color get cyan =>
      isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

  static Color get textPrimary =>
      isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);
  static Color get textSecondary =>
      isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
  static Color get textMuted =>
      isDark ? const Color(0xFF64748B) : const Color(0xFF64748B);
}

class AppTheme {
  static ThemeData get darkTheme => _buildTheme(isDark: true);
  static ThemeData get lightTheme => _buildTheme(isDark: false);

  static ThemeData _buildTheme({required bool isDark}) {
    final bg = isDark ? const Color(0xFF0B0E14) : const Color(0xFFF4F6FA);
    final surface = isDark ? const Color(0xFF141923) : const Color(0xFFFFFFFF);
    final surfaceElev = isDark
        ? const Color(0xFF1B2230)
        : const Color(0xFFEEF2F8);
    final border = isDark ? const Color(0xFF252E40) : const Color(0xFFDCE3EE);
    final primary = isDark ? const Color(0xFF7B9BFF) : const Color(0xFF4F6FEF);
    final green = isDark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);
    final red = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    final textPrimary = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF475569);
    const textMuted = Color(0xFF64748B);
    final onPrimary = isDark ? const Color(0xFF0B0E14) : Colors.white;
    final navBg = isDark ? const Color(0xFF0F131C) : const Color(0xFFFFFFFF);

    final base = isDark
        ? ThemeData.dark(useMaterial3: true)
        : ThemeData.light(useMaterial3: true);

    return base.copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme:
          (isDark ? const ColorScheme.dark() : const ColorScheme.light())
              .copyWith(
                primary: primary,
                secondary: green,
                surface: surface,
                error: red,
                onPrimary: onPrimary,
                onSurface: textPrimary,
              ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border, width: 1),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: navBg,
        selectedItemColor: primary,
        unselectedItemColor: textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: isDark ? 0 : 8,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElev,
        hintStyle: const TextStyle(color: textMuted),
        labelStyle: TextStyle(color: textSecondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.iOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.linux: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.macOS: _SmoothSlideFadeTransitionsBuilder(),
          TargetPlatform.windows: _SmoothSlideFadeTransitionsBuilder(),
        },
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerColor: border,
    );
  }
}

class _SmoothSlideFadeTransitionsBuilder extends PageTransitionsBuilder {
  const _SmoothSlideFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.06, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}
