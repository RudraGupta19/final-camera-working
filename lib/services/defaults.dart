class DefaultProfile {
  static const Map<String, dynamic> colors = {
    'brightness': 40,
    'contrast': 50,
    'saturation': 60,
    'gamma': 2.2,
  };
  static const Map<String, dynamic> exposure = {
    'shutter': 180,
    'gain': 1.9,
    'binning': 1,
    'lowLightGain': 1.4,
  };
  static const Map<String, dynamic> exposureMode = {
    'isAuto': false,
  };
  static const Map<String, dynamic> white = {
    'temperature': 6500,
  };
  static const Map<String, dynamic> hdmiOut = {
    'link': 'fhd',
    'overlay': 'none',
    'overlayMode': 'performance',
  };
}

Future<Map<String, dynamic>?> loadPresetOverridesIfAny() async {
  return null;
}

Map<String, dynamic> merge(Map<String, dynamic> base, Map<String, dynamic> override) {
  final out = Map<String, dynamic>.from(base);
  override.forEach((k, v) => out[k] = v);
  return out;
}
