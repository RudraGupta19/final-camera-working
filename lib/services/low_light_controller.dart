import 'dart:async';
import 'serial_queue.dart';
import 'ecurl_direct.dart';

class LowLightController {
  LowLightController({required this.direct, required this.setUiActive});
  final DirectEcurl direct;
  final void Function(bool active) setUiActive;

  bool supported = true;
  double maxLimit = 2.45;
  bool active = false;
  double defaultMin = 1.0;
  double defaultMax = 1.0;
  bool wasAuto = true;

  final SerialQueue _q = SerialQueue();
  Timer? _hideTimer;

  Future<void> initSupport() async {
    final exp = await direct.getJson('cv40:/0/camera/0/exposure');
    final limits = exp['lowLightGainLimits'];
    double max = 1.0;
    double min = 1.0;
    if (limits is List && limits.length >= 2) {
      final n = limits[1];
      if (n is num) max = n.toDouble();
      final m = limits[0];
      if (m is num) min = m.toDouble();
    }
    final ia = exp['isAuto'];
    if (ia is bool) {
      wasAuto = ia;
    }
    supported = max > 1.0;
    maxLimit = supported ? max : 1.0;
    defaultMin = min;
    defaultMax = max;
    if (!supported) {
      active = false;
      setUiActive(false);
    }
  }

  void toggle() {
    if (!supported) return;
    final next = !active;
    active = next;
    setUiActive(next);
    if (next) {
      final onVal = _clamp(2.1, 1.0, maxLimit);
      final v = onVal.toStringAsFixed(2);
      _q.enqueue(() async {
        final ok = await direct.post('cv40:/0/camera/0/exposure', {
          'isAuto': 'false',
          'lowLightGainLimits': '$v,$v',
          'lowLightGain': v,
        });
        if (!ok) {
          active = false;
          setUiActive(false);
        }
        _showMessage('Low light gain activated');
      });
    } else {
      final mn = defaultMin.toStringAsFixed(2);
      final mx = defaultMax.toStringAsFixed(2);
      _q.enqueue(() async {
        await direct.post('cv40:/0/camera/0/exposure', {
          'isAuto': wasAuto ? 'true' : 'false',
          'lowLightGainLimits': '$mn,$mx',
          'lowLightGain': '1.00',
        });
        _showMessage('Low light gain disabled');
      });
    }
  }

  void _showMessage(String text) {
    _q.enqueue(() async {
      await direct.showMessageToast(text);
    });
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 1500), () {
      _q.enqueue(() async {
        await direct.clearSettingToast();
      });
    });
  }

  double _clamp(double v, double min, double max) {
    if (v < min) return min;
    if (v > max) return max;
    return v;
  }

  void dispose() {
    _hideTimer?.cancel();
  }
}
