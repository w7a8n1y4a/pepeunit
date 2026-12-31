import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pepeunit_client/account/icon_file.dart';
import 'package:pepeunit_client/features/workspace/avatar_crop.dart';
import 'package:pepeunit_client/features/workspace/avatar_editor.dart';

import 'support/avatar.dart';

final _zoom = find.byKey(const ValueKey('avatar-crop-zoom'));
final _reset = find.byKey(const ValueKey('avatar-crop-reset'));

Future<BuildContext> _host(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(const MaterialApp(home: Scaffold()));
  return tester.element(find.byType(Scaffold));
}

Future<void> _open(
  WidgetTester tester,
  ValueChanged<Rect?> onDone, {
  Size viewport = const Size(1024, 840),
  int width = 768,
  int height = 384,
}) async {
  final context = await _host(tester, viewport);
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.blue, BlendMode.src);
  final picture = recorder.endRecording();
  final image = (await tester.runAsync(() => picture.toImage(width, height)))!;
  picture.dispose();
  addTearDown(image.dispose);
  showAvatarCrop(context, image, 'en').then(onDone);
  await tester.pumpAndSettle();
  expect(avatarCropFrame, findsOneWidget);
}

void main() {
  testWidgets('slider and drag select a pixel-aligned corner without padding', (
    tester,
  ) async {
    Rect? result;
    await _open(tester, (rect) => result = rect);
    await tester.drag(_zoom, const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('200%'), findsOneWidget);
    await tester.dragFrom(
      tester.getCenter(avatarCropFrame),
      const Offset(-1400, 900),
    );
    await tester.pumpAndSettle();
    await tester.tap(avatarCropApply);
    await tester.pumpAndSettle();
    expect(result, const Rect.fromLTWH(576, 0, 192, 192));
  });

  testWidgets(
    'wheel zoom stays under the pointer and stops at 192 source pixels',
    (tester) async {
      Rect? result;
      await _open(tester, (rect) => result = rect);
      final frame = tester.getRect(avatarCropFrame);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: frame.topLeft + Offset(frame.width / 4, frame.height / 2),
          scrollDelta: const Offset(0, -1400),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(avatarCropApply);
      await tester.pumpAndSettle();
      expect(result, const Rect.fromLTWH(240, 96, 192, 192));
    },
  );

  testWidgets('pinch zoom, reset and keyboard adjustment on a narrow phone', (
    tester,
  ) async {
    Rect? result;
    await _open(
      tester,
      (rect) => result = rect,
      width: 384,
      height: 768,
      viewport: const Size(320, 640),
    );
    final center = tester.getCenter(avatarCropFrame);
    final first = await tester.startGesture(center - const Offset(20, 0));
    final second = await tester.startGesture(center + const Offset(20, 0));
    await first.moveTo(center - const Offset(70, 0));
    await second.moveTo(center + const Offset(70, 0));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(_zoom).value, greaterThan(0));
    await tester.tap(_reset);
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    await tester.tapAt(center);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.tap(avatarCropApply);
    await tester.pumpAndSettle();
    expect(result, const Rect.fromLTWH(0, 193, 384, 384));
  });

  testWidgets('Escape dismisses the editor without returning a crop', (
    tester,
  ) async {
    var cancelled = false;
    await _open(tester, (rect) => cancelled = rect == null);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(cancelled, isTrue);
    expect(avatarCropFrame, findsNothing);
    expect(find.byType(Scaffold), findsOneWidget);
  });

  testWidgets(
    'rotating a phone keeps the selection and zoom controls visible',
    (tester) async {
      Rect? result;
      await _open(
        tester,
        (rect) => result = rect,
        viewport: const Size(355, 690),
      );
      await tester.drag(_zoom, const Offset(500, 0));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(690, 355);
      await tester.pumpAndSettle();
      expect(_zoom.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(avatarCropFrame).right,
        lessThan(tester.getRect(_zoom).left),
      );
      await tester.tap(avatarCropApply);
      await tester.pumpAndSettle();
      expect(result, const Rect.fromLTWH(288, 96, 192, 192));
    },
  );

  testWidgets(
    'a 192 high screenshot can pan and uploads only the selected pixels',
    (tester) async {
      final context = await _host(tester, const Size(390, 740));
      Uint8List? png;
      editAvatar(
        context,
        'ru',
        () async => base64Decode(widePngAvatar),
        current: () => true,
      ).then((bytes) => png = bytes);
      await waitForAvatarCrop(tester);
      expect(_zoom, findsNothing);
      await tester.dragFrom(
        tester.getCenter(avatarCropFrame),
        const Offset(-310, 0),
      );
      await tester.tap(avatarCropApply);
      await waitForAvatar(tester, () => png != null);
      expect(iconProblem(png!), isNull);
      await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png!);
        final output = (await codec.getNextFrame()).image;
        final pixels = (await output.toByteData())!;
        output.dispose();
        codec.dispose();
        // The original changes from red to blue at x=128. Panning all the
        // way to the right moves that boundary to x=64 in the saved image.
        expect(pixels.getUint8(63 * 4), greaterThan(180));
        expect(pixels.getUint8(64 * 4 + 2), greaterThan(180));
      });
    },
  );
}
