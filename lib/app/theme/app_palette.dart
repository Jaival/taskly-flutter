import 'package:flutter/material.dart';

import 'device_colors.dart';

/// The colours of one palette in one brightness, named as in shadcn/ui:
/// mostly greys, with [primary] for actions and selections.
@immutable
class PaletteTokens {
  const PaletteTokens({
    required this.brightness,
    required this.background,
    required this.foreground,
    required this.card,
    required this.sidebar,
    required this.muted,
    required this.mutedForeground,
    required this.border,
    required this.input,
    required this.outline,
    required this.primary,
    required this.onPrimary,
    required this.destructive,
    required this.onDestructive,
    required this.success,
    required this.urgent,
    required this.high,
    required this.medium,
  });

  final Brightness brightness;

  /// The page, and the default text on it.
  final Color background;
  final Color foreground;

  /// Cards, dialogs, sheets and menus.
  final Color card;

  /// The navigation rail and drawer.
  final Color sidebar;

  /// Quiet surfaces (hovered and selected rows, segmented controls), and the
  /// secondary text that sits on any surface.
  final Color muted;
  final Color mutedForeground;

  /// Dividers and the edges of cards, and of form fields.
  final Color border;
  final Color input;

  /// Icons and text that should recede, like days outside the month.
  final Color outline;

  /// Buttons, checked boxes, the selected destination, focus.
  final Color primary;
  final Color onPrimary;

  final Color destructive;
  final Color onDestructive;
  final Color success;

  /// Priority colours. Low priority has none of its own: it's grey.
  final Color urgent;
  final Color high;
  final Color medium;

  bool get isDark => brightness == Brightness.dark;

  /// A faint wash of [primary] for selected things.
  Color get primarySoft => Color.alphaBlend(
    primary.withValues(alpha: isDark ? 0.2 : 0.12),
    background,
  );

  /// The focus ring: full-strength accent so keyboard focus always clears 3:1.
  Color get ring => primary;
}

/// Neutral surface and text steps for a palette's pinboard canvas and slips.
class _Grey {
  const _Grey({
    required this.canvasLight,
    required this.sidebarLight,
    required this.mutedLight,
    required this.borderLight,
    required this.inputLight,
    required this.mutedFgLight,
    required this.fgLight,
    required this.canvasDark,
    required this.sidebarDark,
    required this.cardDark,
    required this.mutedDark,
    required this.borderDark,
    required this.inputDark,
    required this.mutedFgDark,
    required this.fgDark,
  });

  final Color canvasLight,
      sidebarLight,
      mutedLight,
      borderLight,
      inputLight,
      mutedFgLight,
      fgLight;
  final Color canvasDark,
      sidebarDark,
      cardDark,
      mutedDark,
      borderDark,
      inputDark,
      mutedFgDark,
      fgDark;
}

/// Cool linen-slate studio pinboard (Taskly Violet, Emerald, Device colours).
const _linen = _Grey(
  canvasLight: Color(0xFFEFF1F5),
  sidebarLight: Color(0xFFE6E9F0),
  mutedLight: Color(0xFFE2E6EE),
  borderLight: Color(0xFFD6DBE5),
  inputLight: Color(0xFF737B8C),
  mutedFgLight: Color(0xFF525866),
  fgLight: Color(0xFF11131A),
  canvasDark: Color(0xFF0E1015),
  sidebarDark: Color(0xFF13161D),
  cardDark: Color(0xFF181B22),
  mutedDark: Color(0xFF1E222B),
  borderDark: Color(0xFF282D3A),
  inputDark: Color(0xFF6A7285),
  mutedFgDark: Color(0xFF98A0B3),
  fgDark: Color(0xFFF2F4F8),
);

const _neutral = _Grey(
  canvasLight: Color(0xFFF2F2F2),
  sidebarLight: Color(0xFFE9E9E9),
  mutedLight: Color(0xFFE5E5E5),
  borderLight: Color(0xFFD8D8D8),
  inputLight: Color(0xFF737373),
  mutedFgLight: Color(0xFF525252),
  fgLight: Color(0xFF0A0A0A),
  canvasDark: Color(0xFF0A0A0A),
  sidebarDark: Color(0xFF121212),
  cardDark: Color(0xFF171717),
  mutedDark: Color(0xFF242424),
  borderDark: Color(0xFF2C2C2C),
  inputDark: Color(0xFF6E6E6E),
  mutedFgDark: Color(0xFFA1A1A1),
  fgDark: Color(0xFFFAFAFA),
);

const _slate = _Grey(
  canvasLight: Color(0xFFEEF2F6),
  sidebarLight: Color(0xFFE4EAF1),
  mutedLight: Color(0xFFE0E7F0),
  borderLight: Color(0xFFD2DCE8),
  inputLight: Color(0xFF6B7C93),
  mutedFgLight: Color(0xFF4B5C74),
  fgLight: Color(0xFF0B1220),
  canvasDark: Color(0xFF080D18),
  sidebarDark: Color(0xFF0E1525),
  cardDark: Color(0xFF131C2E),
  mutedDark: Color(0xFF1D293D),
  borderDark: Color(0xFF25344D),
  inputDark: Color(0xFF647794),
  mutedFgDark: Color(0xFF96A7C0),
  fgDark: Color(0xFFF8FAFC),
);

const _stone = _Grey(
  canvasLight: Color(0xFFF3F1ED),
  sidebarLight: Color(0xFFEAE7E1),
  mutedLight: Color(0xFFE6E2DC),
  borderLight: Color(0xFFDAD5CD),
  inputLight: Color(0xFF78716B),
  mutedFgLight: Color(0xFF57524D),
  fgLight: Color(0xFF141210),
  canvasDark: Color(0xFF0D0B0A),
  sidebarDark: Color(0xFF151210),
  cardDark: Color(0xFF1B1816),
  mutedDark: Color(0xFF26221F),
  borderDark: Color(0xFF312C28),
  inputDark: Color(0xFF736B65),
  mutedFgDark: Color(0xFFA8A19B),
  fgDark: Color(0xFFFAFAF9),
);

/// The colour themes the user can pick from in Settings. Each pairs a
/// pinboard neutral with one accent, in light and dark.
enum AppPalette {
  taskly(
    'Taskly Violet',
    _linen,
    lightPrimary: Color(0xFF6148D1),
    darkPrimary: Color(0xFF968DFD),
  ),
  mono(
    'Mono',
    _neutral,
    lightPrimary: Color(0xFF171717),
    darkPrimary: Color(0xFFE5E5E5),
  ),
  // Blue is the accent here, so medium priority is violet instead.
  ocean(
    'Ocean',
    _slate,
    lightPrimary: Color(0xFF155DFC),
    darkPrimary: Color(0xFF51A2FF),
    lightMedium: Color(0xFF8E51FF),
    darkMedium: Color(0xFFA684FF),
  ),
  emerald(
    'Emerald',
    _linen,
    lightPrimary: Color(0xFF007A55),
    darkPrimary: Color(0xFF00D492),
  ),
  // The light accent is a shade darker than shadcn's, so text on it is
  // readable.
  rose(
    'Rose',
    _stone,
    lightPrimary: Color(0xFFC70036),
    darkPrimary: Color(0xFFFF637E),
  ),
  // Orange is the accent here, so high priority is amber instead. The light
  // accent is a shade darker than shadcn's, so white text on it is readable.
  ember(
    'Ember',
    _stone,
    lightPrimary: Color(0xFFCA3500),
    darkPrimary: Color(0xFFFF8904),
    lightHigh: Color(0xFFFE9A00),
    darkHigh: Color(0xFFFFB900),
  ),
  // The accent of the device's own theme (see [DeviceColors]), with linen
  // neutrals. Taskly Violet's accent where the device has none.
  device(
    'Device colours',
    _linen,
    lightPrimary: Color(0xFF6148D1),
    darkPrimary: Color(0xFF968DFD),
  );

  const AppPalette(
    this.label,
    this._grey, {
    required this.lightPrimary,
    required this.darkPrimary,
    this.lightHigh = const Color(0xFFFF6900),
    this.darkHigh = const Color(0xFFFF8904),
    this.lightMedium = const Color(0xFF2B7FFF),
    this.darkMedium = const Color(0xFF51A2FF),
  });

  /// Its name in Settings.
  final String label;

  final _Grey _grey;

  /// The accent, and the high and medium priority colours, in each
  /// brightness.
  final Color lightPrimary, darkPrimary;
  final Color lightHigh, darkHigh;
  final Color lightMedium, darkMedium;

  /// Its colours in [brightness]. The [device] palette takes its accent from
  /// [deviceColors], when there are some.
  PaletteTokens tokens(Brightness brightness, {DeviceColors? deviceColors}) {
    final g = _grey;
    final fromDevice = this == device ? deviceColors : null;
    final (lightPrimary, onLightPrimary) = fromDevice == null
        ? (this.lightPrimary, const Color(0xFFFFFFFF))
        : (fromDevice.light, fromDevice.onLight);
    final (darkPrimary, onDarkPrimary) = fromDevice == null
        ? (this.darkPrimary, g.canvasDark)
        : (fromDevice.dark, fromDevice.onDark);
    // An accent from the device can be any colour. When it's close to a
    // priority's, that priority changes, as in Ocean and Ember.
    final (
      lightHigh,
      darkHigh,
    ) = fromDevice != null && _sameHue(fromDevice.light, this.lightHigh)
        ? (const Color(0xFFFE9A00), const Color(0xFFFFB900))
        : (this.lightHigh, this.darkHigh);
    final (
      lightMedium,
      darkMedium,
    ) = fromDevice != null && _sameHue(fromDevice.light, this.lightMedium)
        ? (const Color(0xFF8E51FF), const Color(0xFFA684FF))
        : (this.lightMedium, this.darkMedium);
    return switch (brightness) {
      Brightness.light => PaletteTokens(
        brightness: brightness,
        background: g.canvasLight,
        foreground: g.fgLight,
        card: const Color(0xFFFFFFFF),
        sidebar: g.sidebarLight,
        muted: g.mutedLight,
        mutedForeground: g.mutedFgLight,
        border: g.borderLight,
        input: g.inputLight,
        outline: g.mutedFgLight,
        primary: lightPrimary,
        onPrimary: onLightPrimary,
        destructive: const Color(0xFFC81E1E),
        onDestructive: const Color(0xFFFFFFFF),
        success: const Color(0xFF008A33),
        urgent: const Color(0xFFDC2626),
        high: lightHigh,
        medium: lightMedium,
      ),
      Brightness.dark => PaletteTokens(
        brightness: brightness,
        background: g.canvasDark,
        foreground: g.fgDark,
        card: g.cardDark,
        sidebar: g.sidebarDark,
        muted: g.mutedDark,
        mutedForeground: g.mutedFgDark,
        border: g.borderDark,
        input: g.inputDark,
        outline: g.mutedFgDark,
        primary: darkPrimary,
        onPrimary: onDarkPrimary,
        destructive: const Color(0xFFFF6467),
        onDestructive: g.canvasDark,
        success: const Color(0xFF00C950),
        urgent: const Color(0xFFF87171),
        high: darkHigh,
        medium: darkMedium,
      ),
    };
  }
}

/// Whether [a] and [b] are close enough in hue to be confused, as two
/// colourful (not grey) colours.
bool _sameHue(Color a, Color b) {
  final (x, y) = (HSVColor.fromColor(a), HSVColor.fromColor(b));
  if (x.saturation < 0.25 || y.saturation < 0.25) return false;
  final apart = (x.hue - y.hue).abs() % 360;
  return (apart > 180 ? 360 - apart : apart) < 30;
}
