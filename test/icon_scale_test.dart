import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/hive/icon_scale.dart';

void main() {
  testWidgets('registration key ink is centered within its icon square', (
    tester,
  ) async {
    await tester.runAsync(() async {
      const path = 'assets/icons/actions/key_gen.svg';
      final svg = SvgStringLoader(await rootBundle.loadString(path));
      final info = await vg.loadPicture(svg, null);
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..scale(2)
        ..drawPicture(info.picture);
      info.picture.dispose();
      final image = recorder.endRecording();
      final pixels = await image.toImage(128, 128);
      image.dispose();
      final data = (await pixels.toByteData())!;
      pixels.dispose();
      ui.Rect? ink;
      for (var y = 0; y < 128; y++) {
        for (var x = 0; x < 128; x++) {
          if (data.getUint8((y * 128 + x) * 4 + 3) <= 40) continue;
          final pixel = ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
          ink = ink?.expandToInclude(pixel) ?? pixel;
        }
      }
      expect(ink!.center, const ui.Offset(64, 64));
      expect(ink.width / 128, closeTo(menuInk / iconScaleOf(path), .01));
    });
  });

  test('one file has one size, fitted to the home menu ink', () {
    expect(iconScaleOf('assets/icons/actions/back.svg'), 1);
    expect(
      iconScaleOf('assets/icons/sections/account.svg'),
      closeTo(menuInk / 0.80, 1e-9),
    );
    expect(iconScaleOf('assets/icons/sections/instances.svg'), 1);
    expect(iconScaleOf('assets/icons/objects/users.svg'), 1);
    expect(iconScaleOf('assets/icons/objects/instance.svg'), 1);

    expect(iconScaleOf('assets/icons/actions/settings.svg'), 1.6);
    expect(iconScaleOf('assets/icons/actions/power.svg'), 1.5);
    expect(iconScaleOf('assets/icons/services/telegram.svg'), 1.2);
    expect(iconScaleOf('assets/icons/status/sight.svg'), 1.2);

    expect(
      iconScaleOf('assets/icons/actions/search.svg'),
      closeTo(menuInk / 0.66, 1e-9),
    );
    expect(
      iconScaleOf('assets/icons/actions/check.svg'),
      iconScaleOf('assets/icons/actions/ban.svg'),
    );
    expect(iconScaleOf('assets/icons/missing.svg'), 1);
  });
}
