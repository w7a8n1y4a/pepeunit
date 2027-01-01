import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

const String defaultFont = 'gost_type_b';
const String defaultFontFamily = 'OpenGost Type B';
const String _codeFamily = 'JetBrains Mono';

const Map<String, String> appFonts = {
  defaultFont: defaultFontFamily,
  'gost_type_a': 'OpenGost Type A',
  'fira_code': 'Fira Code',
  'lato': 'Lato',
  'open_sans': 'Open Sans',
  'roboto': 'Roboto',
  'inter': 'Inter',
};

String fontCode(String? code) =>
    appFonts.containsKey(code) ? code! : defaultFont;

String fontFamily(String? code) => appFonts[code] ?? defaultFontFamily;

/// Height of н and x in the bundled regular faces, in em.
double _xHeight(String family) => switch (family) {
  'OpenGost Type A' => 1000 / 2200,
  'Fira Code' => 1050 / 2000,
  'Lato' => 1013 / 2000,
  'Open Sans' => 1096 / 2048,
  'Roboto' => 1082 / 2048,
  'Inter' => 1118 / 2048,
  _ => 700 / 1700,
};

/// Cap height of Н at regular weight, in the bundled font's units per em.
double fontCapHeight(String? family) => switch (family) {
  'OpenGost Type A' => 1400 / 2200,
  'Fira Code' => 1377 / 2000,
  'Lato' => 1433 / 2000,
  'Open Sans' => 1462 / 2048,
  'Roboto' => 1456 / 2048,
  'Inter' => 1490 / 2048,
  _codeFamily => 730 / 1000,
  _ => 1000 / 1700,
};

/// Apply the correction after accessibility scaling, including nonlinear zoom.
class _FontScaler extends TextScaler {
  const _FontScaler(this.platform, this.factor);

  final TextScaler platform;
  final double factor;

  @override
  double scale(double fontSize) => platform.scale(fontSize) * factor;

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _FontScaler &&
      other.platform == platform &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(platform, factor);
}

/// Breakpoints and touch targets follow the device, independent of the font.
TextScaler layoutTextScalerOf(BuildContext context) {
  final current = MediaQuery.textScalerOf(context);
  return current is _FontScaler ? current.platform : current;
}

class ClientFont extends StatelessWidget {
  const ClientFont({required this.family, required this.child, super.key});

  final String family;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        // Most UI text is lowercase. Give a 17 px body label an 8 px
        // x-height even in OpenGost B, whose capitals are relatively tall.
        textScaler: _FontScaler(
          layoutTextScalerOf(context),
          (8 / 17) / _xHeight(family),
        ),
      ),
      child: _FontFamily(family: family, child: child),
    );
  }
}

class _FontFamily extends InheritedWidget {
  const _FontFamily({required this.family, required super.child});

  final String family;

  @override
  bool updateShouldNotify(_FontFamily oldWidget) => family != oldWidget.family;
}

String uiFontOf(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<_FontFamily>()?.family ??
    defaultFontFamily;

String codeFontOf(BuildContext context) {
  final family = uiFontOf(context);
  return family == defaultFontFamily ? _codeFamily : family;
}

TextScaler codeTextScalerOf(BuildContext context) {
  final platform = layoutTextScalerOf(context);
  final family = codeFontOf(context);
  if (family == _codeFamily) return platform;
  return _FontScaler(
    platform,
    fontCapHeight(_codeFamily) / fontCapHeight(family),
  );
}

Widget withCodeTextScale(BuildContext context, Widget child) => MediaQuery(
  data: MediaQuery.of(context).copyWith(textScaler: codeTextScalerOf(context)),
  child: child,
);

void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final name in const [
      'OpenGost',
      'JetBrains Mono',
      'Fira Code',
      'Lato',
      'Open Sans',
      'Roboto',
      'Inter',
    ]) {
      final file = name.replaceAll(' ', '');
      final text = await rootBundle.loadString(
        'assets/fonts/LICENSE.$file.txt',
      );
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}
