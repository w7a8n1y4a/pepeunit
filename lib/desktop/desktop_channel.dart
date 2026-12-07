import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get isNativeDesktop =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };

const desktopChannel = MethodChannel('pepeunit/desktop');

Future<void> quitDesktop() => desktopChannel.invokeMethod<void>('quit');
