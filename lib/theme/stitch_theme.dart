import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// ScanD "Nova" design system – giao diện tương lai nền tối không gian,
/// kính mờ (glass) và viền neon cyan → tím → hồng.
///
/// Tên lớp `StitchTheme` được giữ lại để mọi màn hình cũ tự chuyển sang bảng màu mới.
class StitchTheme {
  StitchTheme._();

  // ---------------------------------------------------------------------------
  // NOVA CORE PALETTE
  // ---------------------------------------------------------------------------
  static const Color void0 = Color(0xFF04050C); // nền sâu nhất
  static const Color void1 = Color(0xFF070A1A); // nền app
  static const Color panel = Color(0xFF0F1428); // thẻ
  static const Color panelHi = Color(0xFF161D38); // thẻ nổi / nút
  static const Color panelTop = Color(0xFF1D2547);
  static const Color stroke = Color(0x1AFFFFFF); // viền 10%
  static const Color strokeHi = Color(0x2EFFFFFF); // viền 18%

  static const Color neonCyan = Color(0xFF2EE6F6);
  static const Color neonViolet = Color(0xFF7C5CFF);
  static const Color neonMagenta = Color(0xFFFF4FD8);
  static const Color neonLime = Color(0xFF5CFFB0);
  static const Color neonAmber = Color(0xFFFFC857);
  static const Color neonRed = Color(0xFFFF5A7A);

  static const Color ink = Color(0xFFF1F4FF); // chữ chính
  static const Color inkMuted = Color(0xFFA3ADCF); // chữ phụ
  static const Color inkDim = Color(0xFF6B759A); // chữ mờ

  static const LinearGradient aurora = LinearGradient(
    colors: [neonCyan, neonViolet, neonMagenta],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  static const LinearGradient auroraSoft = LinearGradient(
    colors: [Color(0xFF22D3EE), Color(0xFF6A4DFF)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );
  static const LinearGradient glass = LinearGradient(
    colors: [Color(0x14FFFFFF), Color(0x05FFFFFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // ---------------------------------------------------------------------------
  // LEGACY TOKENS (ánh xạ sang Nova để các màn hình cũ đồng bộ giao diện)
  // ---------------------------------------------------------------------------
  static const Color surface = void1;
  static const Color surfaceLight = panel;
  static const Color surfaceWhite = panel;
  static const Color surfaceContainerLow = Color(0xFF131A33);
  static const Color surfaceContainer = Color(0xFF18203D);
  static const Color surfaceContainerHigh = Color(0xFF1D2547);
  static const Color surfaceContainerHighest = Color(0xFF232C52);
  static const Color surfaceNeutralPill = Color(0xFF18203D);

  static const Color surfaceProBase = void0;
  static const Color surfaceProEditor = void1;
  static const Color surfaceProElevated = panelHi;
  static const Color surfaceDarkControls = Color(0xFF060816);

  static const Color primary = Color(0xFF9C88FF);
  static const Color primaryContainer = Color(0xFF6A4DFF);
  static const Color primaryContainerLight = Color(0xFF221D4F);
  static const Color primaryContainerDark = Color(0xFF2A2170);
  static const Color primaryDarkAccent = Color(0xFF6A4DFF);
  static const Color primaryFixed = Color(0xFFCFC5FF);
  static const Color primaryFixedDim = Color(0xFFAE9EFF);

  static const Color secondary = Color(0xFF22D3EE);
  static const Color secondaryContainer = neonCyan;
  static const Color secondaryFixed = Color(0xFFA5F3FC);
  static const Color secondaryFixedDim = Color(0xFF67E8F9);

  static const Color tertiary = Color(0xFF34D399);
  static const Color tertiaryContainer = Color(0xFF0E7A5A);
  static const Color tertiaryFixed = Color(0xFF6EE7B7);
  static const Color tertiaryFixedDim = Color(0xFF34D399);

  static const Color onSurface = ink;
  static const Color onSurfaceVariant = inkMuted;
  static const Color textMain = ink;
  static const Color textSubtle = inkMuted;
  static const Color textDarkMuted = inkDim;
  static const Color outline = inkDim;
  static const Color outlineVariant = Color(0xFF39436A);
  static const Color borderLight = Color(0xFF232C4A);
  static const Color borderDark = Color(0xFF2A3355);

  static const Color statusSuccess = neonLime;
  static const Color statusWarning = neonAmber;
  static const Color surfaceWarningLight = Color(0xFF2A2312);
  static const Color statusDangerStamp = neonRed;
  static const Color error = neonRed;
  static const Color errorContainer = Color(0xFF3A1222);

  static const SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: void1,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  static ThemeData buildLightTheme() => buildDarkTheme();

  static ThemeData buildDarkTheme() {
    const colorScheme = ColorScheme.dark(
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: primaryContainer,
      onPrimaryContainer: Colors.white,
      secondary: neonCyan,
      onSecondary: void0,
      secondaryContainer: Color(0xFF123A4A),
      onSecondaryContainer: secondaryFixed,
      tertiary: neonMagenta,
      onTertiary: void0,
      error: neonRed,
      onError: Colors.white,
      errorContainer: errorContainer,
      surface: void1,
      onSurface: ink,
      onSurfaceVariant: inkMuted,
      surfaceContainerLowest: void0,
      surfaceContainerLow: surfaceContainerLow,
      surfaceContainer: surfaceContainer,
      surfaceContainerHigh: surfaceContainerHigh,
      surfaceContainerHighest: surfaceContainerHighest,
      outline: inkDim,
      outlineVariant: outlineVariant,
    );

    final shape16 =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'BeVietnamPro',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: void1,
      canvasColor: void1,
      dividerColor: stroke,
      dividerTheme: const DividerThemeData(color: stroke, thickness: 1),
      splashColor: neonViolet.withValues(alpha: 0.12),
      highlightColor: Colors.white.withValues(alpha: 0.04),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlayStyle,
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: stroke),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: strokeHi),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: ink,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 14,
          height: 1.45,
          color: inkMuted,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: panel,
        modalBackgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: strokeHi,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: panelTop,
        contentTextStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          color: ink,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: shape16,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceContainerLow,
        labelStyle: const TextStyle(color: inkMuted),
        hintStyle: const TextStyle(color: inkDim),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: stroke),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: neonViolet, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryContainer,
          foregroundColor: Colors.white,
          shape: shape16,
          textStyle: const TextStyle(
            fontFamily: 'BeVietnamPro',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          side: const BorderSide(color: strokeHi),
          shape: shape16,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      iconTheme: const IconThemeData(color: ink),
      listTileTheme: const ListTileThemeData(
        iconColor: primary,
        textColor: ink,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : inkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? neonViolet
              : surfaceContainerHigh,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? primaryContainer
                : surfaceContainerLow,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : inkMuted,
          ),
          side: WidgetStateProperty.all(const BorderSide(color: stroke)),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: neonCyan,
        linearTrackColor: surfaceContainerHigh,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panelHi,
        shape: shape16,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceContainerLow,
        selectedColor: primaryContainerLight,
        side: const BorderSide(color: stroke),
        labelStyle: const TextStyle(color: ink),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: neonViolet,
        thumbColor: Colors.white,
        inactiveTrackColor: surfaceContainerHigh,
      ),
      visualDensity: VisualDensity.standard,
    );
  }
}
