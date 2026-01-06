import 'dart:async';
import 'serial_queue.dart';
import 'ecurl_direct.dart';

class ValueToastController {
  ValueToastController({required this.direct, required this.kind, String? labelText, String Function(num)? format})
      : label = labelText ?? (kind == 'brightness' ? 'Brightness:' : (kind == 'contrast' ? 'Contrast:' : kind)),
        formatValue = format ?? ((num v) => '${v.round()}%');

  final DirectEcurl direct;
  final String kind;
  final String label;
  final String Function(num) formatValue;
  final SerialQueue _q = SerialQueue();

  Timer? _hideTimer;
  DateTime _lastDraw = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastShown;
  bool _pillVisible = false;

  static const int drawEveryMs = 25;
  static const int hideAfterMs = 1500;
  bool _busy = false;
  String? _latest;

  void onChangedNum(num v) {
    final shownStr = formatValue(v);
    final now = DateTime.now();
    if (!_pillVisible) {
      _lastShown = shownStr;
      _lastDraw = now;
      _q.enqueue(() async {
        _pillVisible = true;
        await direct.drawSettingToast(label, shownStr);
      });
      _restartHide();
      return;
    }
    if (_lastShown == shownStr) {
      _restartHide();
      return;
    }
    if (now.difference(_lastDraw).inMilliseconds < drawEveryMs) return;

    _lastShown = shownStr;
    _lastDraw = now;
    _enqueueLatest(shownStr);
  }

  void onUpdateNum(num v) {
    _enqueueLatest(formatValue(v));
    _restartHide();
  }

  void _restartHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: hideAfterMs), () {
      _q.enqueue(() async {
        await direct.clearSettingToast();
        _pillVisible = false;
      });
    });
  }

  void _enqueueLatest(String s) {
    _latest = s;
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
        await direct.showOwnerToast(label, label, target);
      } else {
        await direct.updateOwnerValue(label, target);
      }
      direct.restartToastHide(label, hideAfterMs);
      _busy = false;
      if (_latest != null) {
        _processLatest();
      }
    });
  }

  void dispose() {}
}
