import 'dart:async';
import 'serial_queue.dart';
import 'ecurl_direct.dart';

class ZoomToastController {
  ZoomToastController(this.direct);

  final DirectEcurl direct;
  final SerialQueue _q = SerialQueue();

  Timer? _hideTimer;
  DateTime _lastDraw = DateTime.fromMillisecondsSinceEpoch(0);
  double? _lastShown;
  bool _pillVisible = false;

  static const int drawEveryMs = 25; // ~40 Hz
  bool _busy = false;
  double? _latest;
  static const int hideAfterMs = 1500; // 1.5s

  void onZoomChanged(double zoom) {
    final shown = (zoom * 10).round() / 10.0;
    final now = DateTime.now();

    if (_lastShown == shown) {
      _restartHide();
      return;
    }
    if (now.difference(_lastDraw).inMilliseconds < drawEveryMs) return;

    _lastShown = shown;
    _lastDraw = now;

    _enqueueLatest(shown);
  }

  void _enqueueLatest(double v) {
    _latest = v;
    if (_busy) return;
    _processLatest();
  }

  void _processLatest() {
    final target = _latest;
    if (target == null) return;
    _latest = null;
    _busy = true;
    _q.enqueue(() async {
      if (!_pillVisible) {
        _pillVisible = true;
        await direct.showOwnerToast('zoom', 'Zoom:', '${target.toStringAsFixed(1)}x');
      } else {
        await direct.updateOwnerValue('zoom', '${target.toStringAsFixed(1)}x');
      }
      direct.restartToastHide('zoom', hideAfterMs);
      _busy = false;
      if (_latest != null) {
        _processLatest();
      }
    });
  }

  void _restartHide() {}

  void dispose() {
    _hideTimer?.cancel();
  }
}
