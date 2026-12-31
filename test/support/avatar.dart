import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic red and blue patches. All are 192 × 192, or 256 × 192 for wide
// variants. The extended WebP has a transparent left half.
const losslessWebpAvatar =
    'UklGRi4AAABXRUJQVlA4TCIAAAAvv8AvAA9QkdN0fyZz/qMCkbbN/JseGz96RP8ngGy+/4YG';
const jpegAvatar =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAUDBAQEAwUEBAQFBQUGBwwIBwcHBw8LCwkMEQ8S'
    'EhEPERETFhwXExQaFRERGCEYGh0dHx8fExciJCIeJBweHx7/2wBDAQUFBQcGBw4ICA4eFBEU'
    'Hh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh7/wAAR'
    'CADAAMADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAA'
    'AAAAAAAA/8QAFgEBAQEAAAAAAAAAAAAAAAAAAAgG/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/a'
    'AAwDAQACEQMRAD8AhQGaUmAAAAAAAAAAmQFQIxAAAAAAAAAAUwCX1nAAAAAAAAAAJkBUCMQA'
    'AAAAAAAAFMAl9ZwAAAAAAAAACZAVAjEAAAAAAAAABTAJfWcAAAAAAAAAAmQFQIxAAAAAAAAA'
    'AUwCX1nAAAAAAAAAAJkBUCMQAAAAAAAAAFMAl9ZwAAAAAAAAACZAVAjEAAAAAAAAABTAJfWc'
    'AAAAAAAAAAmQFQIxAAAAAAAAAAUwCX1nAAAAAAAAAAJkBUCMQAAAAAAAAAFMAl9ZwAAAAAAA'
    'AACZAVAjEAAAAAAAAABTAJfWcAAAAAAAAAAmQFQIxAAAAAAAAAAUwCX1nAAAAAAAAAAJkBUC'
    'MQAAAAAAAAAFMAl9ZwAAAAAAAAACZAVAjEAAAAAAAAAB/9k=';
const pngAvatar =
    'iVBORw0KGgoAAAANSUhEUgAAAMAAAADAAQMAAABoEv5EAAAABlBMVEXdIjMRRMxJe1DIAAAA'
    'J0lEQVRYw+3JoQEAAAwCIP9/eqt+YIFKUq5ECCGEEEIIIYQQQoh9PNKG93luvcmVAAAAAElF'
    'TkSuQmCC';
const lossyWebpAvatar =
    'UklGRr4AAABXRUJQVlA4ILIAAADwDACdASrAAMAAPpFIoUwlpCMiIvJ4ALASCWdu4XVREYAG'
    'gAAAeLtnC5kf/nyPcj8mNupCO6R93HK1nxAxytdR9CdG3UhSNLSSP/z5EsQMcrXUfQnRt1IU'
    'jS0kj/8+RLEDHK11H0J0bdSFI0tJI9gAAP7+gxfr/FpRr/9QZ/5Bn/kGfqH13O/vBf/84l/o'
    'n9y+h/9amRj595wQrPnSeb55vnm+eb55vnm+eb55vnm+eAAA';
const transparentWebpAvatar =
    'UklGRuwAAABXRUJQVlA4WAoAAAAQAAAAvwAAvwAAQUxQSBkAAAABDzD/ERGCSNtm/k2PjR89'
    'ov8TQDbff0MDAFZQOCCsAAAA0AwAnQEqwADAAD6RSKBMJaQjIiL+uACwEglnbuF1UQJcAAJM'
    'vduiU4+R/+UR6Y26kKK072iY5Ws8avkP+fIlGr5D/nyJRq+Q/58iUavkP+fIlGr5D/nyJRq+'
    'Q/58iUavkP+fIlGr5D/nyJRq+QsAAP7/eBrL/yWC//+cS/kj9AvSD/8bzea2ShYb3UIcGbSG'
    'CLCld2WNI2I6csaRsR05Y0jYjpyxpGxHTliAAA==';
const wideJpegAvatar =
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAUDBAQEAwUEBAQFBQUGBwwIBwcHBw8LCwkMEQ8S'
    'EhEPERETFhwXExQaFRERGCEYGh0dHx8fExciJCIeJBweHx7/2wBDAQUFBQcGBw4ICA4eFBEU'
    'Hh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh7/wAAR'
    'CADAAQADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAA'
    'AAAAAAAA/8QAFgEBAQEAAAAAAAAAAAAAAAAAAAgG/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/a'
    'AAwDAQACEQMRAD8AhQGaUmAAAAAAAAAAAAAAmQFQIxAAAAAAAAAAAAAAUwCX1nAAAAAAAAAA'
    'AAAAJkBUCMQAAAAAAAAAAAAAFMAl9ZwAAAAAAAAAAAAACZAVAjEAAAAAAAAAAAAABTAJfWcA'
    'AAAAAAAAAAAAAmQFQIxAAAAAAAAAAAAAAUwCX1nAAAAAAAAAAAAAAJkBUCMQAAAAAAAAAAAA'
    'AFMAl9ZwAAAAAAAAAAAAACZAVAjEAAAAAAAAAAAAABTAJfWcAAAAAAAAAAAAAAmQFQIxAAAA'
    'AAAAAAAAAAUwCX1nAAAAAAAAAAAAAAJkBUCMQAAAAAAAAAAAAAFMAl9ZwAAAAAAAAAAAAACZ'
    'AVAjEAAAAAAAAAAAAABTAJfWcAAAAAAAAAAAAAAmQFQIxAAAAAAAAAAAAAAUwCX1nAAAAAAA'
    'AAAAAAAJkBUCMQAAAAAAAAAAAAAFMAl9ZwAAAAAAAAAAAAACZAVAjEAAAAAAAAAAAAAB/9k=';
const wideWebpAvatar =
    'UklGRi4AAABXRUJQVlA4TCIAAAAv/8AvAA9QkdN0fyZz/qMCmbRN/ZvuWQVjEf2fALL5/ht4';
const widePngAvatar =
    'iVBORw0KGgoAAAANSUhEUgAAAQAAAADAAQMAAADRIy8lAAAABlBMVEXdIjMRRMxJe1DIAAAA'
    'LklEQVRYw+3KoQEAAAwCIP9/euseYIJMUq5EEARBEARBEARBEARBEARBEARhGx6ebPSmemXV'
    'jQAAAABJRU5ErkJggg==';

Finder get avatarCropFrame => find.byKey(const ValueKey('avatar-crop-frame'));
Finder get avatarCropApply => find.byKey(const ValueKey('avatar-crop-apply'));
Finder get avatarCropCancel => find.byKey(const ValueKey('avatar-crop-cancel'));

Future<void> waitForAvatarCrop(WidgetTester tester) async {
  await waitForAvatar(
    tester,
    () => avatarCropFrame.evaluate().isNotEmpty,
    settle: false,
  );
  // The editor opens while the upload indicator is still animating.
  await tester.pump(const Duration(milliseconds: 350));
  final frame = tester.getSize(avatarCropFrame);
  expect(frame.width, greaterThan(0));
  expect(frame.width, closeTo(frame.height, .01));
  expect(avatarCropApply.hitTestable(), findsOneWidget);
  expect(avatarCropCancel.hitTestable(), findsOneWidget);
}

/// Let the engine finish decoding between frames while the busy indicator runs.
Future<void> waitForAvatar(
  WidgetTester tester,
  bool Function() ready, {
  bool settle = true,
}) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (ready()) {
      if (settle) await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  fail('Avatar processing timed out');
}
