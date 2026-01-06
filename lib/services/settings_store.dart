import 'package:flutter/foundation.dart';

class SettingsStore {
  SettingsStore._();
  static final SettingsStore instance = SettingsStore._();

  final ValueNotifier<int> brightness = ValueNotifier<int>(50);
  final ValueNotifier<double> zoom = ValueNotifier<double>(1.0);
  final ValueNotifier<int> temperature = ValueNotifier<int>(5500);

  void setBrightness(int v) {
    brightness.value = v.clamp(0, 100);
  }
  void setZoom(double v) {
    final z = v.clamp(1.0, 4.0);
    zoom.value = z;
  }
  void setTemperature(int k) {
    temperature.value = k;
  }
}
