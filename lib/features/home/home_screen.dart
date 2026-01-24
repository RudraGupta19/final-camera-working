import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../../services/control_service.dart';
import '../../services/app_state.dart';
import '../../services/ecurl_direct.dart';
import '../../services/settings_store.dart';
import '../../services/defaults.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _visible = false;
  late final ControlApi _api;
  WebSocketChannel? _ws;
  AppState _state = AppState.idle;
  late final DirectEcurl _direct;
  static bool _defaultsApplied = false;
  int _serviceTapCount = 0;
  Timer? _serviceTapReset;
  static const String _servicePin = '2580';
  Map<String, dynamic>? _tryParseJson(String s) {
    try {
      return s.isNotEmpty ? (jsonDecode(s) as Map<String, dynamic>?) : null;
    } catch (_) {
      return null;
    }
  }
  String _defaultBaseUrl() {
    return 'http://127.0.0.1:8084';
  }
  String _defaultEcurlPath() {
    return r'C:\Lautrec\cv40\bin\ecurl.exe';
  }
  @override
  void initState() {
    super.initState();
    _api = ControlApi(_defaultBaseUrl());
    _direct = DirectEcurl(_defaultEcurlPath());
    Future.microtask(() async {
      await _api.boot();
      try {
        _ws = _api.connectWs();
        _ws!.stream.listen((data) {
          try {
            final m = data is String ? data : data.toString();
            final json = _tryParseJson(m);
            if (json != null && json['type'] == 'state_change') {
              final s = json['state']?.toString() ?? 'IDLE';
              final next = AppStateX.fromString(s);
              if (next != _state) {
                setState(() => _state = next);
              }
            }
          } catch (_) {}
        }, onError: (_) {});
      } catch (_) {}
      setState(() => _visible = true);

      if (!_defaultsApplied) {
        // Apply only camera defaults; canvas/overlay handled by ensureBoot()
        try {
          await _direct.postAny('cv40:/0/hdmi-out/0', DefaultProfile.hdmiOut);
          await _direct.postAny('cv40:/0/camera/0/colors', DefaultProfile.colors);
          await _direct.postAny('cv40:/0/camera/0/white', DefaultProfile.white);
          await _direct.postAny('cv40:/0/camera/0/exposure', DefaultProfile.exposureMode);
          await _direct.postAny('cv40:/0/camera/0/exposure', DefaultProfile.exposure);
        } catch (_) {}
        _defaultsApplied = true;
      }
    });
  }

  void _handleServiceTap() {
    _serviceTapCount++;
    _serviceTapReset?.cancel();
    _serviceTapReset = Timer(const Duration(seconds: 1), () {
      _serviceTapCount = 0;
    });
    if (_serviceTapCount >= 5) {
      _serviceTapCount = 0;
      _serviceTapReset?.cancel();
      _serviceTapReset = null;
      _showServicePinDialog();
    }
  }

  ({String scriptPath, String exeDir})? _resolveKioskPaths() {
    if (!Platform.isWindows) return null;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final inExeDir = File('$exeDir\\start_all.ps1');
    if (inExeDir.existsSync()) {
      return (scriptPath: inExeDir.path, exeDir: exeDir);
    }
    final parentDir = Directory(exeDir).parent.path;
    final inParent = File('$parentDir\\start_all.ps1');
    if (inParent.existsSync()) {
      return (scriptPath: inParent.path, exeDir: exeDir);
    }
    return null;
  }

  Future<void> _setWindowsShell(String shellValue) async {
    if (!Platform.isWindows) return;
    await Process.run('reg', [
      'add',
      r'HKCU\Software\Microsoft\Windows NT\CurrentVersion\Winlogon',
      '/v',
      'Shell',
      '/t',
      'REG_SZ',
      '/d',
      shellValue,
      '/f',
    ]);
  }

  Future<void> _logoff() async {
    if (!Platform.isWindows) return;
    await Process.run('shutdown', ['/l']);
  }

  Future<void> _enterServiceMode() async {
    if (!Platform.isWindows) return;
    await Process.start('explorer.exe', []);
  }

  Future<void> _exitServiceMode() async {
    if (!Platform.isWindows) return;
    await Process.run('taskkill', ['/F', '/IM', 'explorer.exe']);
  }

  Future<void> _enableKioskShell() async {
    final paths = _resolveKioskPaths();
    if (paths == null) return;
    final shell = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "${paths.scriptPath}" -NoBuild -Watchdog -RunBinary -ExeDir "${paths.exeDir}"';
    await _setWindowsShell(shell);
    await _logoff();
  }

  Future<void> _disableKioskShell() async {
    await _setWindowsShell('explorer.exe');
    await _logoff();
  }

  Future<void> _showServiceMenu() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Service Mode'),
          content: const Text('Technician actions'),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _enterServiceMode();
              },
              child: const Text('Launch Explorer'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _exitServiceMode();
              },
              child: const Text('Close Explorer'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _enableKioskShell();
              },
              child: const Text('Enable Kiosk'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await _disableKioskShell();
              },
              child: const Text('Disable Kiosk'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showServicePinDialog() async {
    if (!Platform.isWindows) return;
    if (!mounted) return;
    final c = TextEditingController();
    bool ok = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Service PIN'),
          content: TextField(
            controller: c,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => Navigator.of(ctx).pop(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                ok = c.text.trim() == _servicePin;
                Navigator.of(ctx).pop();
              },
              child: const Text('Enter'),
            ),
          ],
        );
      },
    );
    c.dispose();
    if (!mounted) return;
    if (ok) {
      await _showServiceMenu();
    }
  }
  Future<void> _applyDefaultsOnStartup() async {
    try {
      await _direct.postAny('cv40:/0/hdmi-out/0', DefaultProfile.hdmiOut);
      final hdmi = await _direct.getJson(_direct.hdmiOutPath);
      final size = (hdmi['video'] is Map<String, dynamic>) ? (hdmi['video'] as Map<String, dynamic>)['size'] as List<dynamic>? : null;
      final w = (size != null && size.length >= 2) ? (size[0] as num).toInt() : 3840;
      final h = (size != null && size.length >= 2) ? (size[1] as num).toInt() : 2160;
      await _direct.post('cv40:/canvas/${_direct.canvasId}/init', {
        'color': '0,0,0,0',
        'size': '$w,$h',
        'framerate': '60',
      });

      await _direct.postAny('cv40:/0/camera/0/colors', DefaultProfile.colors);
      await _direct.postAny('cv40:/0/camera/0/white', DefaultProfile.white);
      await _direct.postAny('cv40:/0/camera/0/exposure', DefaultProfile.exposureMode);
      await _direct.postAny('cv40:/0/camera/0/exposure', DefaultProfile.exposure);

    } catch (_) {}
  }
  @override
  void dispose() {
    _ws?.sink.close();
    _serviceTapReset?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _DesignCanvas(
        child: Column(
          children: [
            SizedBox(
              height: 129.33,
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: _handleServiceTap,
                    child: Container(
                      width: 824.89,
                      height: 113.83,
                      padding: const EdgeInsets.fromLTRB(36.8125, 8.234375, 67.328125, 8.234375),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text('Arthroscopy', style: Theme.of(context).textTheme.displayLarge),
                          const SizedBox(width: 14.046875),
                          SvgPicture.asset('assets/icons/pencil.svg', width: 72.66, height: 72.66),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: 167.11,
                    height: 113.83,
                    padding: const EdgeInsets.fromLTRB(35.359375, 4.84375, 36.8125, 4.84375),
                    child: GestureDetector(
                      onTap: () => context.go('/primary'),
                      child: Center(
                        child: SvgPicture.asset('assets/icons/gear.svg', width: 77.5, height: 77.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                color: const Color(0xFF000000),
                child: Center(
                  child: AnimatedOpacity(
                    opacity: _visible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  child: _FigmaButtonsRow(api: _api, state: _state, direct: _direct),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final String iconPath;
  final VoidCallback onTap;
  const _RoundButton({required this.iconPath, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SvgPicture.asset(iconPath, width: 290.63, height: 290.63),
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
            child: SizedBox(
              width: 992,
              height: 744,
              child: child,
            ),
          ),
        );
      },
    );
  }
}
class _WhiteBalanceButton extends StatefulWidget {
  const _WhiteBalanceButton({super.key});
  @override
  State<_WhiteBalanceButton> createState() => _WhiteBalanceButtonState();
}

class _WhiteBalanceButtonState extends State<_WhiteBalanceButton> {
  bool _active = false;
  bool _busy = false;
  DirectEcurl? _direct;
  @override
  void initState() {
    super.initState();
    _direct = DirectEcurl(r'C:\Lautrec\cv40\bin\ecurl.exe');
  }
  Future<void> _press() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _active = true;
    });
    await _direct!.drawTopLeftToastNeutral('White balance...');
    try {
      final result = await _direct!.autoWhiteBalance();
      final temp = (result['temperature'] is num) ? (result['temperature'] as num).toInt() : null;
      List<num>? gains;
      if (result['balance'] is List) {
        final b = (result['balance'] as List);
        if (b.length >= 3 && b[0] is num && b[1] is num && b[2] is num) {
          gains = [b[0] as num, b[1] as num, b[2] as num];
        }
      }
      if (temp == null) {
        await _direct!.drawTopLeftToastNeutral('White balance failed — try again');
        _direct!.restartTopLeftToastHide(1500);
      } else {
        await _direct!.setWhiteBalance(balance: gains, temperature: temp);
        SettingsStore.instance.setTemperature(temp);
        await _direct!.drawTopLeftToastGreen('White balance complete — ${temp}K');
        _direct!.restartTopLeftToastHide(1500);
      }
    } catch (_) {}
    setState(() {
      _busy = false;
      _active = false;
    });
  }
  @override
  Widget build(BuildContext context) {
    const size = 290.63;
    return GestureDetector(
      onTap: _press,
      child: SizedBox(
        width: size,
        height: size,
        child: SvgPicture.asset(
          _active ? 'assets/icons/white_balance_component_active.svg' : 'assets/icons/white_balance_component.svg',
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class _StartRecButton extends StatelessWidget {
  final ValueChanged<bool>? onExpandedChanged;
  const _StartRecButton({this.onExpandedChanged});
  @override
  Widget build(BuildContext context) {
    const size = 290.63;
    return GestureDetector(
      onTap: () => onExpandedChanged?.call(true),
      child: SizedBox(
        width: size,
        height: size,
        child: SvgPicture.asset('assets/icons/start_rec_default.svg', fit: BoxFit.contain),
      ),
    );
  }
}

class _PhotoButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const _PhotoButton({required this.busy, required this.onPressed});
  @override
  Widget build(BuildContext context) {
    const size = 290.63;
    return GestureDetector(
      onTap: busy ? null : onPressed,
      child: SizedBox(
        width: size,
        height: size,
        child: SvgPicture.asset(
          busy ? 'assets/icons/screenshot_component_active.svg' : 'assets/icons/screenshot_component.svg',
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class _FigmaButtonsRow extends StatefulWidget {
  final ControlApi api;
  final AppState state;
  final DirectEcurl direct;
  const _FigmaButtonsRow({required this.api, required this.state, required this.direct});
  @override
  State<_FigmaButtonsRow> createState() => _FigmaButtonsRowState();
}

class _FigmaButtonsRowState extends State<_FigmaButtonsRow> {
  bool _expanded = false;
  bool _bottomPauseVariant = false;
  bool _photoBusy = false;
  bool _recBusy = false;
  bool _paused = false;
  final FocusNode _kbFocus = FocusNode();
  final GlobalKey<_WhiteBalanceButtonState> _wbKey = GlobalKey<_WhiteBalanceButtonState>();
  String _mode = 'brightness';
  double _zoom = SettingsStore.instance.zoom.value;
  int _brightness = SettingsStore.instance.brightness.value;
  bool _overlayReady = false;
  Future<void> _ensureOverlayReady() async {
    if (_overlayReady) return;
    try {
      final ok = await widget.direct.ensureBoot();
      if (ok) _overlayReady = true;
    } catch (_) {}
  }
  void _setExpanded(bool v) => setState(() {
        _expanded = v;
        _bottomPauseVariant = false;
      });
  Future<void> _start() async {
    if (_recBusy || widget.direct.isRecording) return;
    setState(() => _recBusy = true);
    try {
      final ok = await widget.direct.startRecording(localDir: r'C:\ProgramData\Enciris\Videos');
      if (ok) {
        await widget.direct.showREC();
        await widget.direct.drawTopLeftLane1Neutral('Recording started');
        Future.delayed(const Duration(milliseconds: 1500), () async {
          if (!mounted) return;
          if (widget.direct.isRecording) {
            await widget.direct.drawTopLeftLane1Red('REC');
          }
        });
        _setExpanded(true);
      } else {
        await widget.direct.drawTopLeftLane2Neutral('Record failed');
        widget.direct.restartLane2Hide(1500);
      }
    } finally {
      setState(() => _recBusy = false);
    }
  }
  Future<void> _stop() async {
    if (_recBusy || !widget.direct.isRecording) {
      _setExpanded(false);
      return;
    }
    setState(() => _recBusy = true);
    String? finalPath;
    try {
      finalPath = await widget.direct.stopRecordingAndGetPath();
      await widget.direct.hideREC();
      await widget.direct.clearTopLeftLane1();
      await widget.direct.drawTopLeftLane2Green('Recording saved');
      widget.direct.restartLane2Hide(1500);
      _setExpanded(false);
    } finally {
      setState(() => _recBusy = false);
    }
    // Fire-and-forget USB copy to keep UI responsive
    // Toast will be shown on completion without blocking UI
    // Safe to run even if path is null (will noop)
    (() async {
      final path = finalPath;
      if (path != null) {
        await widget.direct.drawTopLeftLane2Neutral('Copying to USB…');
        widget.direct.restartLane2Hide(1500);
        final usbPath = await widget.direct.copyVideoToUsbIfPresent(path);
        if (usbPath != null) {
          await widget.direct.drawTopLeftLane2Green('Copied to USB');
          widget.direct.restartLane2Hide(1500);
        }
      }
    })();
  }

  Future<void> _togglePause() async {
    if (_recBusy || !widget.direct.isRecording) return;
    setState(() => _recBusy = true);
    try {
      if (!_paused) {
        final ok = await widget.direct.pauseRecording();
        if (ok) {
          setState(() {
            _paused = true;
            _bottomPauseVariant = true;
          });
          await widget.direct.drawTopLeftLane1Red('PAUSED');
        }
      } else {
        final ok = await widget.direct.resumeRecording();
        if (ok) {
          setState(() {
            _paused = false;
            _bottomPauseVariant = false;
          });
          await widget.direct.drawTopLeftLane1Red('REC');
        }
      }
    } finally {
      setState(() => _recBusy = false);
    }
  }
  @override
  void initState() {
    super.initState();
    _expanded = widget.direct.isRecording;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_kbFocus.hasFocus) _kbFocus.requestFocus();
    });
    SettingsStore.instance.zoom.addListener(() {
      _zoom = SettingsStore.instance.zoom.value;
    });
    SettingsStore.instance.brightness.addListener(() {
      _brightness = SettingsStore.instance.brightness.value;
    });
  }
  Future<void> _onPhotoPress() async {
    if (_photoBusy) return;
    setState(() => _photoBusy = true);
    try {
      await widget.direct.drawTopLeftLane2Neutral('Capturing photo…');
      final localPath = await widget.direct.capturePhotoJpeg(localDir: r'C:\ProgramData\Enciris\Photos');
      if (localPath == null) {
        await widget.direct.drawTopLeftLane2Neutral('Capture failed');
        widget.direct.restartLane2Hide(1500);
        return;
      }
      await widget.direct.drawTopLeftLane2Green('Image captured');
      widget.direct.restartLane2Hide(1500);
      final usbPath = await widget.direct.copyFileToUsbIfPresent(localPath);
      if (usbPath != null) {
        await widget.direct.drawTopLeftLane2Green('Copied to USB');
        widget.direct.restartLane2Hide(1500);
      }
    } catch (_) {
      await widget.direct.drawTopLeftLane2Neutral('Capture failed');
      widget.direct.restartLane2Hide(1500);
    } finally {
      setState(() => _photoBusy = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    const horizontalPadding = 46.015625;
    return RawKeyboardListener(
      focusNode: _kbFocus,
      autofocus: true,
      onKey: _onKey,
      child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: (_) {
        if (!_kbFocus.hasFocus) _kbFocus.requestFocus();
      },
      child: SizedBox(
      width: 992,
      height: 630,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 82.828125),
            child: Row(
              mainAxisSize: MainAxisSize.max,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _PhotoButton(busy: _photoBusy, onPressed: _onPhotoPress),
                GestureDetector(
                  onTap: _expanded || _recBusy ? null : _start,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      AnimatedOpacity(
                        opacity: _expanded ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                        child: SizedBox(
                          width: 290.63,
                          height: 290.63,
                          child: SvgPicture.asset('assets/icons/start_rec_default.svg', fit: BoxFit.contain),
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: _expanded ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                        child: SizedBox(
                          width: 290.63,
                          height: 439.34,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: SvgPicture.asset(
                                  'assets/icons/expanded_background_recording_rectangle.svg',
                                  fit: BoxFit.contain,
                                ),
                              ),
                              Align(
                                alignment: Alignment.topCenter,
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 32.45),
                                  child: GestureDetector(
                                    onTap: _recBusy ? null : _stop,
                                    child: SizedBox(
                                      width: 163.72,
                                      height: 163.72,
                                      child: SvgPicture.asset('assets/icons/pause.svg', fit: BoxFit.contain),
                                    ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 32.45),
                                  child: GestureDetector(
                                    onTap: _togglePause,
                                    child: SizedBox(
                                      width: 163.72,
                                      height: 163.72,
                                      child: Stack(
                                        children: [
                                          AnimatedOpacity(
                                            opacity: _bottomPauseVariant ? 0.0 : 1.0,
                                            duration: const Duration(milliseconds: 300),
                                            curve: Curves.easeInOut,
                                            child: SvgPicture.asset('assets/icons/Property 1=PAUSE.svg', fit: BoxFit.contain),
                                          ),
                                          AnimatedOpacity(
                                            opacity: _bottomPauseVariant ? 1.0 : 0.0,
                                            duration: const Duration(milliseconds: 300),
                                            curve: Curves.easeInOut,
                                            child: SvgPicture.asset('assets/icons/Property 1=Variant2 (2).svg', fit: BoxFit.contain),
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
                    ],
                  ),
                ),
                _WhiteBalanceButton(key: _wbKey),
              ],
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }

  KeyEventResult _onKey(RawKeyEvent e) {
    if (e is! RawKeyDownEvent) return KeyEventResult.ignored;
    final bool shift = e.isShiftPressed;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.f6) {
      if (shift) {
        (() async {
          await _ensureOverlayReady();
          _wbKey.currentState?._press();
        })();
      } else {
        (() async {
          await _ensureOverlayReady();
          await _onPhotoPress();
        })();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.f7) {
      if (shift) {
        if (!widget.direct.isRecording) {
          _start();
        } else {
          _stop();
        }
      } else {
        if (widget.direct.isRecording) {
          _togglePause();
        } else {
          (() async {
            await _ensureOverlayReady();
            await widget.direct.drawTopLeftLane2Neutral('Ready');
            widget.direct.restartLane2Hide(1000);
          })();
        }
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.f8) {
      if (shift) {
        _mode = 'zoom';
        (() async {
          await _ensureOverlayReady();
          try {
            final visuals = await widget.direct.getJson('cv40:/0/camera/0/visuals');
            final cur = (visuals['zoom'] is num) ? (visuals['zoom'] as num).toDouble() : _zoom;
            _zoom = cur.clamp(1.0, 4.0).toDouble();
          } catch (_) {}
          SettingsStore.instance.setZoom(_zoom);
          await widget.direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
          widget.direct.restartToastHide('zoom', 1500);
        })();
      } else {
        if (_mode == 'zoom') {
          _zoom = (_zoom + 0.1).clamp(1.0, 4.0).toDouble();
          (() async {
            await _ensureOverlayReady();
            await widget.direct.setZoom(_zoom);
            SettingsStore.instance.setZoom(_zoom);
            await widget.direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
            widget.direct.restartToastHide('zoom', 1500);
          })();
        } else if (_mode == 'brightness') {
          _brightness = (_brightness + 5).clamp(0, 100).toInt();
          (() async {
            await _ensureOverlayReady();
            await widget.direct.setBrightness(_brightness);
            SettingsStore.instance.setBrightness(_brightness);
            await widget.direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
            widget.direct.restartToastHide('brightness', 1500);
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
            final colors = await widget.direct.getJson('cv40:/0/camera/0/colors');
            final curB = (colors['brightness'] is num) ? (colors['brightness'] as num).toInt() : _brightness;
            _brightness = curB.clamp(0, 100).toInt();
          } catch (_) {}
          SettingsStore.instance.setBrightness(_brightness);
          await widget.direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
          widget.direct.restartToastHide('brightness', 1500);
        })();
      } else {
        if (_mode == 'zoom') {
          _zoom = (_zoom - 0.1).clamp(1.0, 4.0).toDouble();
          (() async {
            await _ensureOverlayReady();
            await widget.direct.setZoom(_zoom);
            SettingsStore.instance.setZoom(_zoom);
            await widget.direct.showOwnerToast('zoom', 'Zoom:', '${_zoom.toStringAsFixed(1)}x');
            widget.direct.restartToastHide('zoom', 1500);
          })();
        } else if (_mode == 'brightness') {
          _brightness = (_brightness - 5).clamp(0, 100).toInt();
          (() async {
            await _ensureOverlayReady();
            await widget.direct.setBrightness(_brightness);
            SettingsStore.instance.setBrightness(_brightness);
            await widget.direct.showOwnerToast('brightness', 'Brightness:', '$_brightness%');
            widget.direct.restartToastHide('brightness', 1500);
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
}
