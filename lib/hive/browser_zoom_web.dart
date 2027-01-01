import 'dart:js_interop';
import 'dart:ui';

import 'package:web/web.dart' as web;

VoidCallback allowBrowserZoom(bool Function(Offset) handlesZoom) {
  // Flutter Web converts Ctrl+wheel into a scale signal and cancels browser
  // zoom even if no widget consumes the signal. Keep native zoom elsewhere.
  final listener = ((web.WheelEvent event) {
    if (!event.ctrlKey) return;
    final position = Offset(event.clientX.toDouble(), event.clientY.toDouble());
    if (!handlesZoom(position)) event.stopPropagation();
  }).toJS;
  web.window.addEventListener(
    'wheel',
    listener,
    web.AddEventListenerOptions(capture: true, passive: true),
  );
  return () => web.window.removeEventListener('wheel', listener, true.toJS);
}
