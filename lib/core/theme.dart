import 'package:flutter/material.dart';

/// Mindgeek design tokens (`Warm`, `Claude`, `Neutral`, `Slate` base palettes
/// and `Mindgeek` Terracotta, `Claude`, `Black`, `Ash` accents).
class MgColors {
  final Color primary;
  final Color primaryFill;
  final Color onPrimary;
  final Color primarySoft;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color text;
  final Color muted;
  final Color subtle;
  final Color border;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color errorSoft;
  final Color info;
  final Color infoSoft;

  const MgColors({
    required this.primary,
    required this.primaryFill,
    required this.onPrimary,
    required this.primarySoft,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.text,
    required this.muted,
    required this.subtle,
    required this.border,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.errorSoft,
    required this.info,
    required this.infoSoft,
  });

  static MgColors of(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Theme.of(context).extension<MgThemeExt>()?.colors ??
        buildColors(brightness: brightness, baseKey: 'warm', accentKey: 'mindgeek');
  }
}

class MgThemeExt extends ThemeExtension<MgThemeExt> {
  final MgColors colors;
  const MgThemeExt(this.colors);

  @override
  MgThemeExt copyWith({MgColors? colors}) => MgThemeExt(colors ?? this.colors);

  @override
  MgThemeExt lerp(ThemeExtension<MgThemeExt>? other, double t) => this;
}

const Map<String, ({String label, Color swatch})> kBasePresets = {
  'warm': (label: 'Warm Paper', swatch: Color(0xFFF5F2EB)),
  'claude': (label: 'Claude Ivory', swatch: Color(0xFFF0EEE6)),
  'neutral': (label: 'Neutral', swatch: Color(0xFFF5F5F5)),
  'slate': (label: 'Cool Slate', swatch: Color(0xFFE2E8F0)),
};

const Map<String, ({String label, Color swatch})> kAccentPresets = {
  'mindgeek': (label: 'Mindgeek Terracotta', swatch: Color(0xFFC96F50)),
  'claude': (label: 'Coral Clay', swatch: Color(0xFFD97757)),
  'black': (label: 'Ink Monochrome', swatch: Color(0xFF1F1E1D)),
  'ash': (label: 'Warm Ash', swatch: Color(0xFF6F6E69)),
};

MgColors buildColors({
  required Brightness brightness,
  required String baseKey,
  required String accentKey,
}) {
  final dark = brightness == Brightness.dark;

  final (bg, surface, surface2, border, text, muted, subtle) = switch ((baseKey, dark)) {
    ('claude', false) => (
        const Color(0xFFF5F4EE),
        const Color(0xFFFFFFFF),
        const Color(0xFFF0EEE6),
        const Color(0xFFE5E3D8),
        const Color(0xFF141413),
        const Color(0xFF5E5D59),
        const Color(0xFF87867F),
      ),
    ('claude', true) => (
        const Color(0xFF262624),
        const Color(0xFF303030),
        const Color(0xFF3A3A37),
        const Color(0xFF47463F),
        const Color(0xFFF5F4EE),
        const Color(0xFFB7B5A9),
        const Color(0xFF8F8D85),
      ),
    ('neutral', false) => (
        const Color(0xFFF5F5F5),
        const Color(0xFFFFFFFF),
        const Color(0xFFFAFAFA),
        const Color(0xFFE5E5E5),
        const Color(0xFF171717),
        const Color(0xFF5F5F5F),
        const Color(0xFF8A8A8A),
      ),
    ('neutral', true) => (
        const Color(0xFF121212),
        const Color(0xFF1C1C1C),
        const Color(0xFF242424),
        const Color(0xFF333333),
        const Color(0xFFEDEDED),
        const Color(0xFFA3A3A3),
        const Color(0xFF858585),
      ),
    ('slate', false) => (
        const Color(0xFFF3F5F8),
        const Color(0xFFFFFFFF),
        const Color(0xFFF8FAFC),
        const Color(0xFFE2E8F0),
        const Color(0xFF0F172A),
        const Color(0xFF4F5D72),
        const Color(0xFF7C8798),
      ),
    ('slate', true) => (
        const Color(0xFF0F141B),
        const Color(0xFF161C25),
        const Color(0xFF1D2430),
        const Color(0xFF2A3342),
        const Color(0xFFE6EAF0),
        const Color(0xFF9AA6B8),
        const Color(0xFF7A8596),
      ),
    (_, false) => (
        const Color(0xFFF5F2EB),
        const Color(0xFFFFFDF8),
        const Color(0xFFFAF6EE),
        const Color(0xFFE5DFD5),
        const Color(0xFF292724),
        const Color(0xFF6B655C),
        const Color(0xFF827C72),
      ),
    (_, true) => (
        const Color(0xFF1A1917),
        const Color(0xFF23211E),
        const Color(0xFF2A2825),
        const Color(0xFF3A3632),
        const Color(0xFFECE6DA),
        const Color(0xFFA8A196),
        const Color(0xFF8F887D),
      ),
  };

  final (primary, fill, onPrimary, soft) = switch ((accentKey, dark)) {
    ('claude', false) => (const Color(0xFFD97757), const Color(0xFFB85C3E), const Color(0xFFFFFFFF), const Color(0xFFF8E7E0)),
    ('claude', true) => (const Color(0xFFE38B6E), const Color(0xFFE38B6E), const Color(0xFF1F1D1A), const Color(0xFF3D2B24)),
    ('black', false) => (const Color(0xFF1F1E1D), const Color(0xFF1F1E1D), const Color(0xFFFFFFFF), const Color(0xFFE8E5DF)),
    ('black', true) => (const Color(0xFFECE6DA), const Color(0xFFECE6DA), const Color(0xFF1A1917), const Color(0xFF35322E)),
    ('ash', false) => (const Color(0xFF5C5B57), const Color(0xFF5C5B57), const Color(0xFFFFFFFF), const Color(0xFFEAE8E3)),
    ('ash', true) => (const Color(0xFFC2C0B8), const Color(0xFFC2C0B8), const Color(0xFF1A1917), const Color(0xFF343330)),
    (_, false) => (const Color(0xFFC96F50), const Color(0xFFA9553A), const Color(0xFFFFFFFF), const Color(0xFFF6E4DC)),
    (_, true) => (const Color(0xFFD97A5A), const Color(0xFFE08A6C), const Color(0xFF1F1D1A), const Color(0xFF3A2A23)),
  };

  return MgColors(
    primary: primary,
    primaryFill: fill,
    onPrimary: onPrimary,
    primarySoft: soft,
    bg: bg,
    surface: surface,
    surface2: surface2,
    text: text,
    muted: muted,
    subtle: subtle,
    border: border,
    success: dark ? const Color(0xFF8FB196) : const Color(0xFF4E6B54),
    successSoft: dark ? const Color(0xFF26302A) : const Color(0xFFE5EDE6),
    warning: dark ? const Color(0xFFD9B46F) : const Color(0xFF80611F),
    warningSoft: dark ? const Color(0xFF352D1F) : const Color(0xFFF5ECD9),
    error: dark ? const Color(0xFFE08585) : const Color(0xFFA54444),
    errorSoft: dark ? const Color(0xFF3A2424) : const Color(0xFFF6E1DF),
    info: dark ? const Color(0xFF93AFC7) : const Color(0xFF4F6B84),
    infoSoft: dark ? const Color(0xFF232D36) : const Color(0xFFE3EAF0),
  );
}

ThemeData buildMgTheme({
  required Brightness brightness,
  required String baseKey,
  required String accentKey,
}) {
  final c = buildColors(brightness: brightness, baseKey: baseKey, accentKey: accentKey);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.primaryFill,
    onPrimary: c.onPrimary,
    primaryContainer: c.primarySoft,
    onPrimaryContainer: c.text,
    secondary: c.info,
    onSecondary: Colors.white,
    secondaryContainer: c.infoSoft,
    onSecondaryContainer: c.text,
    error: c.error,
    onError: Colors.white,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.muted,
    outline: c.border,
    outlineVariant: c.border,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.bg,
    dividerColor: c.border,
    extensions: [MgThemeExt(c)],
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: c.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c.primary, width: 1.5),
      ),
      labelStyle: TextStyle(color: c.muted, fontSize: 13),
      hintStyle: TextStyle(color: c.subtle, fontSize: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primaryFill,
        foregroundColor: c.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface2,
      selectedColor: c.primarySoft,
      side: BorderSide(color: c.border),
      labelStyle: TextStyle(color: c.text, fontSize: 12.5),
      shape: const StadiumBorder(),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.primaryFill,
      unselectedLabelColor: c.muted,
      indicatorColor: c.primary,
      dividerColor: c.border,
    ),
  );
}
