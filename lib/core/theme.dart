import 'package:fluent_ui/fluent_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Colour tokens from tokens.css (Light, Dark, Plum night).
class Palette {
  const Palette({
    required this.bg, required this.surface, required this.subtle, required this.line,
    required this.controlLine, required this.ink, required this.inkMuted, required this.primary,
    required this.primaryHover, required this.onPrimary, required this.accent, required this.primarySoft,
    required this.select, required this.champagne, required this.success, required this.successSoft,
    required this.warning, required this.warningSoft, required this.error, required this.errorSoft,
    required this.info, required this.infoSoft, required this.violet, required this.violetSoft,
    required this.brightness,
  });
  final Color bg, surface, subtle, line, controlLine, ink, inkMuted, primary, primaryHover, onPrimary,
      accent, primarySoft, select, champagne, success, successSoft, warning, warningSoft, error,
      errorSoft, info, infoSoft, violet, violetSoft;
  final Brightness brightness;

  (Color, Color) tone(String t) => switch (t) {
        'success' => (success, successSoft),
        'warning' => (warning, warningSoft),
        'error' => (error, errorSoft),
        'info' => (info, infoSoft),
        'violet' => (violet, violetSoft),
        _ => (accent, primarySoft),
      };
}

const light = Palette(
  bg: Color(0xFFF5F3F4), surface: Color(0xFFFFFFFF), subtle: Color(0xFFF1EDEF), line: Color(0xFFE4DEE1),
  controlLine: Color(0xFF80767B), ink: Color(0xFF2D272A), inkMuted: Color(0xFF635A5F),
  primary: Color(0xFF8A2D5C), primaryHover: Color(0xFF75244E), onPrimary: Color(0xFFFFFFFF),
  accent: Color(0xFF8A2D5C), primarySoft: Color(0xFFF7E9F0), select: Color(0xFF8A2D5C),
  champagne: Color(0xFFC99A45), success: Color(0xFF15681A), successSoft: Color(0xFFE5F3E5),
  warning: Color(0xFF85480A), warningSoft: Color(0xFFFCEFDA), error: Color(0xFFA9232A),
  errorSoft: Color(0xFFFBE7E8), info: Color(0xFF0B5C9F), infoSoft: Color(0xFFE4F0FB),
  violet: Color(0xFF553A93), violetSoft: Color(0xFFEEE9F9), brightness: Brightness.light,
);

const dark = Palette(
  bg: Color(0xFF1C191B), surface: Color(0xFF282326), subtle: Color(0xFF322C30), line: Color(0xFF423A3F),
  controlLine: Color(0xFF93878E), ink: Color(0xFFF5EFF2), inkMuted: Color(0xFFC8BDC3),
  primary: Color(0xFFE58CB7), primaryHover: Color(0xFFEEA5C8), onPrimary: Color(0xFF2A0E1C),
  accent: Color(0xFFEE9CC3), primarySoft: Color(0xFF432434), select: Color(0xFFE58CB7),
  champagne: Color(0xFFE0B96E), success: Color(0xFF86D48A), successSoft: Color(0xFF1F3A22),
  warning: Color(0xFFFFBD63), warningSoft: Color(0xFF42301A), error: Color(0xFFFF999D),
  errorSoft: Color(0xFF46232A), info: Color(0xFF93C8F5), infoSoft: Color(0xFF1E3246),
  violet: Color(0xFFC3AEF6), violetSoft: Color(0xFF31264A), brightness: Brightness.dark,
);

const plum = Palette(
  bg: Color(0xFF150B15), surface: Color(0xFF221422), subtle: Color(0xFF2E1C2E), line: Color(0xFF432A42),
  controlLine: Color(0xFF98809A), ink: Color(0xFFFBF1F8), inkMuted: Color(0xFFD0BACD),
  primary: Color(0xFFA83870), primaryHover: Color(0xFF973064), onPrimary: Color(0xFFFFFFFF),
  accent: Color(0xFFF59CC7), primarySoft: Color(0xFF3D1D36), select: Color(0xFFF2C879),
  champagne: Color(0xFFF2C879), success: Color(0xFF8FDC93), successSoft: Color(0xFF17331D),
  warning: Color(0xFFFFC270), warningSoft: Color(0xFF3D2A14), error: Color(0xFFFFA0A6),
  errorSoft: Color(0xFF451C27), info: Color(0xFF9CCDFA), infoSoft: Color(0xFF172C47),
  violet: Color(0xFFCBB6FA), violetSoft: Color(0xFF2F2050), brightness: Brightness.dark,
);

/// Login screen colours (same in every theme).
class LoginColors {
  static const bg = Color(0xFF0C0916);
  static const field = Color(0xFF17122A);
  static const line = Color(0xFF2A2340);
  static const ink = Color(0xFFFFFFFF);
  static const muted = Color(0xFFB9B3CC);
  static const purple = Color(0xFF7B3AED);
  static const lime = Color(0xFFD5FD44);
}

/// Current palette. Changing it rebuilds the app from the root.
class AppTheme {
  static final themeName = ValueNotifier<String>('light');
  static Palette get p => switch (themeName.value) { 'dark' => dark, 'plum' => plum, _ => light };

  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      themeName.value = prefs.getString('theme') ?? 'light';
    } catch (_) {}
  }

  static Future<void> set(String name) async {
    themeName.value = name;
    try {
      (await SharedPreferences.getInstance()).setString('theme', name);
    } catch (_) {}
  }

  static FluentThemeData data() {
    final c = p;
    return FluentThemeData(
      brightness: c.brightness,
      scaffoldBackgroundColor: c.bg,
      cardColor: c.surface,
      micaBackgroundColor: c.bg,
      menuColor: c.surface,
      inactiveColor: c.inkMuted,
      accentColor: AccentColor.swatch({
        'darkest': c.primaryHover, 'darker': c.primaryHover, 'dark': c.primary, 'normal': c.primary,
        'light': c.primary, 'lighter': c.primary, 'lightest': c.primarySoft,
      }),
      typography: Typography.raw(
        display: TextStyle(fontSize: 40, height: 44 / 40, fontWeight: FontWeight.w700, color: c.ink),
        titleLarge: TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w600, color: c.ink),
        title: TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w600, color: c.ink),
        subtitle: TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: c.ink),
        bodyLarge: TextStyle(fontSize: 16, height: 22 / 16, color: c.ink),
        body: TextStyle(fontSize: 14, height: 20 / 14, color: c.ink),
        bodyStrong: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: c.ink),
        caption: TextStyle(fontSize: 12, height: 16 / 12, color: c.inkMuted),
      ),
    );
  }
}
