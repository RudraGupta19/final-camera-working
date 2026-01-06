class DefaultProfile {
  static const double zoom = 1.0;
  static const double sharpness = 1.0;
  static const Map<String, dynamic> colors = {
    'brightness': 50,
    'contrast': 50,
    'saturation': 50,
    'hue': 0,
  };
  static const Map<String, dynamic> exposure = {
    'isAuto': true,
    'lowLightGain': 1.0,
    'lowLightGainLimits': [1.0, 2.5],
  };
  static const Map<String, dynamic> whiteBalance = {
    'temperature': 5500,
  };
  static const double rgbGain = 1.00;
}

Future<Map<String, dynamic>?> loadPresetOverridesIfAny() async {
  return null;
}

Map<String, dynamic> merge(Map<String, dynamic> base, Map<String, dynamic> override) {
  final out = Map<String, dynamic>.from(base);
  override.forEach((k, v) => out[k] = v);
  return out;
}
