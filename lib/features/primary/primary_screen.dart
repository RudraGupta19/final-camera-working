import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../widgets/styled_slider.dart';
import '../../services/ecurl_direct.dart';
import '../../services/zoom_toast_controller.dart';
import '../../services/value_toast_controller.dart';
import '../../services/low_light_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import '../../services/settings_store.dart';

class PrimaryScreen extends StatefulWidget {
  const PrimaryScreen({super.key});
  @override
  State<PrimaryScreen> createState() => _PrimaryScreenState();
}

class _PrimaryScreenState extends State<PrimaryScreen> {
  final FocusNode _kbFocus = FocusNode();
  final GlobalKey<_SliderRowState> _brightnessKey = GlobalKey<_SliderRowState>();
  final GlobalKey<_SliderRowState> _zoomKey = GlobalKey<_SliderRowState>();
  late final DirectEcurl _direct;
  bool _overlayReady = false;
  String _mode = 'brightness';
  double _zoom = 1.0;
  int _brightness = 50;
  @override
  void initState() {
    super.initState();
    _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
    _zoom = SettingsStore.instance.zoom.value;
    _brightness = SettingsStore.instance.brightness.value;
    SettingsStore.instance.zoom.addListener(() {
      _zoom = SettingsStore.instance.zoom.value;
    });
    SettingsStore.instance.brightness.addListener(() {
      _brightness = SettingsStore.instance.brightness.value;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_kbFocus.hasFocus) _kbFocus.requestFocus();
    });
  }
  Future<void> _ensureOverlayReady() async {
    if (_overlayReady) return;
    try {
      final ok = await _direct.ensureBoot();
      if (ok) _overlayReady = true;
    } catch (_) {}
  }
  KeyEventResult _onKey(RawKeyEvent e) {
    if (e is! RawKeyDownEvent) return KeyEventResult.ignored;
    final bool shift = e.isShiftPressed;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.f8) {
      if (shift) {
        _mode = 'zoom';
        (() async {
          await _ensureOverlayReady();
          try {
            final visuals = await _direct.getJson('cv40:/0/camera/0/visuals');
            final cur = (visuals['zoom'] is num) ? (visuals['zoom'] as num).toDouble() : _zoom;
            _zoom = cur.clamp(1.0, 4.0).toDouble();
          } catch (_) {}
          SettingsStore.instance.setZoom(_zoom);
          await _direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
          _direct.restartToastHide('zoom', 1500);
        })();
      } else {
        if (_mode == 'zoom') {
          _zoom = (_zoom + 0.1).clamp(1.0, 4.0).toDouble();
          SettingsStore.instance.setZoom(_zoom);
          (() async {
            await _ensureOverlayReady();
            await _direct.setZoom(_zoom);
            await _direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
            _direct.restartToastHide('zoom', 1500);
          })();
        } else if (_mode == 'brightness') {
          _brightness = (_brightness + 5).clamp(0, 100).toInt();
          SettingsStore.instance.setBrightness(_brightness);
          (() async {
            await _ensureOverlayReady();
            await _direct.setBrightness(_brightness);
            await _direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
            _direct.restartToastHide('brightness', 1500);
          })();
        }
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.f9) {
      if (shift) {
        _mode = 'brightness';
        (() async {
          await _ensureOverlayReady();
          try {
            final colors = await _direct.getJson('cv40:/0/camera/0/colors');
            final curB = (colors['brightness'] is num) ? (colors['brightness'] as num).toInt() : _brightness;
            _brightness = curB.clamp(0, 100).toInt();
          } catch (_) {}
          SettingsStore.instance.setBrightness(_brightness);
          await _direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
          _direct.restartToastHide('brightness', 1500);
        })();
      } else {
        if (_mode == 'zoom') {
          _zoom = (_zoom - 0.1).clamp(1.0, 4.0).toDouble();
          SettingsStore.instance.setZoom(_zoom);
          (() async {
            await _ensureOverlayReady();
            await _direct.setZoom(_zoom);
            await _direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
            _direct.restartToastHide('zoom', 1500);
          })();
        } else if (_mode == 'brightness') {
          _brightness = (_brightness - 5).clamp(0, 100).toInt();
          SettingsStore.instance.setBrightness(_brightness);
          (() async {
            await _ensureOverlayReady();
            await _direct.setBrightness(_brightness);
            await _direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
            _direct.restartToastHide('brightness', 1500);
          })();
        }
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
  @override
  void dispose() {
    _kbFocus.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RawKeyboardListener(
        focusNode: _kbFocus,
        autofocus: true,
        onKey: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapDown: (_) {
            if (!_kbFocus.hasFocus) _kbFocus.requestFocus();
          },
          child: _DesignCanvas(
            child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: SizedBox(
                  width: 992,
                  height: 129.33,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 824.89,
                        height: 113.83,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(36.81, 8.23, 67.33, 8.23),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text('Settings', style: Theme.of(context).textTheme.displayLarge),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 167.11,
                        height: 113.83,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(35.36, 4.84, 36.81, 4.84),
                          child: GestureDetector(
                            onTap: () => context.go('/home'),
                            child: Center(
                              child: SvgPicture.asset('assets/icons/settings_box.svg', width: 77.5, height: 77.5),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 114,
                child: SizedBox(
                  width: 992,
                  height: 500,
                  child: Column(
                    children: [
                      _SliderRow(
                        key: _brightnessKey,
                        label: 'Brightness',
                        sliderAsset: 'assets/icons/brightness_slider.svg',
                      ),
                      _SliderRow(
                        key: _zoomKey,
                        label: 'Zoom',
                        sliderAsset: 'assets/icons/zoom_slider.svg',
                      ),
                      const _SliderRow(
                        label: 'Contrast',
                        sliderAsset: 'assets/icons/contrast_slider.svg',
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 294, vertical: 15),
                        child: _LowLightButton(),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 616,
                child: SizedBox(
                  width: 992,
                  height: 128,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 112, vertical: 18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: () {},
                            child: const Text(
                              'Primary',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 64,
                                fontWeight: FontWeight.w700,
                                height: 1.193359375,
                                fontFamily: 'SF Pro',
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          SvgPicture.asset('assets/icons/frame34_vector1.svg', width: 5, height: 70.5),
                          const SizedBox(width: 20),
                          GestureDetector(
                            onTap: () => context.go('/colour'),
                            child: const Opacity(
                              opacity: 0.5,
                              child: Text(
                                'Colour',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 64,
                                  fontWeight: FontWeight.w700,
                                  height: 1.193359375,
                                  fontFamily: 'SF Pro',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 20),
                          SvgPicture.asset('assets/icons/frame34_vector2.svg', width: 5, height: 70.5),
                          const SizedBox(width: 20),
                          GestureDetector(
                            onTap: () => context.go('/advanced'),
                            child: const Opacity(
                              opacity: 0.5,
                              child: Text(
                                'Advanced',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 64,
                                  fontWeight: FontWeight.w700,
                                  height: 1.193359375,
                                  fontFamily: 'SF Pro',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesignCanvas extends StatelessWidget {
  final Widget child;
  const _DesignCanvas({required this.child});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          alignment: Alignment.center,
          color: const Color(0xFF000000),
          child: FittedBox(
            fit: BoxFit.contain,
            alignment: Alignment.center,
            child: SizedBox(width: 992, height: 744, child: child),
          ),
        );
      },
    );
  }
}

class _SliderRow extends StatefulWidget {
  final String label;
  final String sliderAsset;
  const _SliderRow({super.key, required this.label, required this.sliderAsset});
  @override
  State<_SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<_SliderRow> {
  double _value = 50;
  late double _min;
  late double _max;
  int? _divisions;
  late String Function(double) _format;
  double? _lastZoomSent;
  ZoomToastController? _zoomToast;
  DirectEcurl? _direct;
  ValueToastController? _brightnessToast;
  ValueToastController? _contrastToast;
  int? _lastBrightnessShown;
  int? _lastContrastShown;
  Timer? _sendTimer;
  double? _pendingSend;

  @override
  void initState() {
    super.initState();
    if (widget.label.toLowerCase() == 'zoom') {
      _min = 1.0;
      _max = 4.0;
      _divisions = 30;
      _format = (v) => '${v.toStringAsFixed(1)}x';
      _value = SettingsStore.instance.zoom.value;
      _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
      _zoomToast = ZoomToastController(_direct!);
      _brightnessToast = ValueToastController(direct: _direct!, kind: 'brightness');
      _contrastToast = ValueToastController(direct: _direct!, kind: 'contrast');
      SettingsStore.instance.zoom.addListener(() {
        setState(() => _value = SettingsStore.instance.zoom.value);
      });
    } else if (widget.label.toLowerCase() == 'sharpness') {
      _min = 0.5;
      _max = 3.0;
      _divisions = 25;
      _format = (v) => v.toStringAsFixed(2);
      _value = 1.0;
    } else if (widget.label.toLowerCase() == 'temperature') {
      _min = 2000.0;
      _max = 8000.0;
      _divisions = 60;
      _format = (v) => '${v.round()}K';
      _value = 5500.0;
    } else if (widget.label.toLowerCase() == 'red' || widget.label.toLowerCase() == 'green' || widget.label.toLowerCase() == 'blue') {
      _min = 0.5;
      _max = 4.0;
      _divisions = 35;
      _format = (v) => v.toStringAsFixed(2);
      _value = 1.00;
    } else {
      _min = 0.0;
      _max = 100.0;
      _divisions = 100;
      _format = (v) => v.round().toString();
      _value = widget.label.toLowerCase() == 'brightness'
          ? SettingsStore.instance.brightness.value.toDouble()
          : 50.0;
      if (widget.label.toLowerCase() == 'brightness') {
        _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
        _brightnessToast = ValueToastController(direct: _direct!, kind: 'brightness');
        SettingsStore.instance.brightness.addListener(() {
          setState(() => _value = SettingsStore.instance.brightness.value.toDouble());
        });
      } else if (widget.label.toLowerCase() == 'contrast') {
        _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
        _contrastToast = ValueToastController(direct: _direct!, kind: 'contrast');
      }
    }
  }
  @override
  void dispose() {
    _zoomToast?.dispose();
    _brightnessToast?.dispose();
    _contrastToast?.dispose();
    _sendTimer?.cancel();
    super.dispose();
  }

  void _scheduleSend(double v) {
    _pendingSend = v;
    if (_sendTimer != null) return;
    _sendTimer = Timer(const Duration(milliseconds: 40), () {
      _sendTimer = null;
      final x = _pendingSend;
      _pendingSend = null;
      if (x != null) _applyValue(x);
      if (_pendingSend != null) _scheduleSend(_pendingSend!);
    });
  }

  void _flushSend(double v) {
    _sendTimer?.cancel();
    _sendTimer = null;
    _pendingSend = null;
    _applyValue(v);
  }

  void _applyValue(double v) {
    _direct ??= DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
    final d = _direct!;
    final label = widget.label.toLowerCase();
    if (label == 'zoom') {
      if (_lastZoomSent == null || (v - _lastZoomSent!).abs() >= 0.03) {
        _lastZoomSent = v;
        d.setZoom(v);
        SettingsStore.instance.setZoom(v);
        _zoomToast?.onZoomChanged(v);
      }
    } else if (label == 'brightness') {
      final val = v.round();
      d.setBrightness(val);
      SettingsStore.instance.setBrightness(val);
      if (_brightnessToast != null) {
        if ((_lastBrightnessShown ?? -1) != val) {
          _lastBrightnessShown = val;
          _brightnessToast!.onChangedNum(val);
        } else {
          _brightnessToast!.onUpdateNum(val);
        }
      }
    } else if (label == 'contrast') {
      final val = v.round();
      d.setContrast(val);
      if (_contrastToast != null) {
        if ((_lastContrastShown ?? -1) != val) {
          _lastContrastShown = val;
          _contrastToast!.onChangedNum(val);
        } else {
          _contrastToast!.onUpdateNum(val);
        }
      }
    } else if (label == 'sharpness') {
      d.setSharpness(v);
    } else if (label == 'saturation') {
      d.setSaturation(v.round());
    } else if (label == 'hue') {
      d.setHue(v.round());
    } else if (label == 'temperature') {
      d.setTemperature(v.round());
    } else if (label == 'red') {
      d.setRedGain(v);
    } else if (label == 'green') {
      d.setGreenGain(v);
    } else if (label == 'blue') {
      d.setBlueGain(v);
    }
  }
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 992,
      height: 128.75,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 1,
            child: SizedBox(
              width: 320,
              height: 129,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 45, vertical: 36),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(widget.label, style: Theme.of(context).textTheme.headlineMedium),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 320,
            top: 1,
            child: SizedBox(
              width: 672,
              height: 130,
              child: StyledSlider(
                value: _value,
                min: _min,
                max: _max,
                divisions: _divisions,
                formatLabel: _format,
                onChanged: (v) {
                  setState(() => _value = v);
                  _scheduleSend(v);
                },
                onChangeEnd: _flushSend,
              ),
            ),
          ),
        ],
      ),
    );
  }
  void setExternalValue(double v) {
    setState(() => _value = v);
  }
}

class _LowLightButton extends StatefulWidget {
  const _LowLightButton();
  @override
  State<_LowLightButton> createState() => _LowLightButtonState();
}

class _LowLightButtonState extends State<_LowLightButton> {
  bool _active = false;
  bool _enabled = true;
  DirectEcurl? _direct;
  LowLightController? _llc;
  void _toggle() {
    if (!_enabled) return;
    _llc?.toggle();
  }

  @override
  void initState() {
    super.initState();
    _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
    _llc = LowLightController(
      direct: _direct!,
      setUiActive: (a) => setState(() {
        _active = a;
        _enabled = true; // remains enabled unless unsupported detected
      }),
    );
    _llc!.initSupport().then((_) {
      setState(() {
        _enabled = _llc!.supported;
        _active = _llc!.active;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _toggle,
      child: SizedBox(
        width: 404,
        height: 83,
        child: _active
            ? SvgPicture.asset('assets/icons/low_light_button_active.svg', width: 404, height: 83, fit: BoxFit.contain)
            : SvgPicture.asset('assets/icons/low_light_button.svg', width: 404, height: 83, fit: BoxFit.contain),
      ),
    );
  }
}
