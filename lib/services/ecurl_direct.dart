import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'serial_queue.dart';

class _RunResult {
  final int exitCode;
  final String out;
  final String err;
  _RunResult(this.exitCode, this.out, this.err);
  String get combined => ('$out\n$err').trim();
}

class _LatestSlot {
  Future<void> Function()? action;
  bool scheduled = false;
  final List<Completer<void>> waiters = [];
}

class DirectEcurl {
  final String ecurlPath;
  final String hdmiOutPath;
  final String bridgeBaseUrl;
  final int canvasId;
  final double framerate;
  Process? _proc;
  bool rampColorEnabled = true;
  int rampThreshold = 8;
  final Map<String, int> _lastColorVal = {};
  String? _toastOwner;
  Timer? _toastHide;
  final SerialQueue _overlayQ = SerialQueue();
  final SerialQueue _cmdQ = SerialQueue();
  final Map<String, _LatestSlot> _latest = {};
  int? lastLocalRequestMs;
  int? lastEcurlRequestMs;
  int _toastGen = 0;
  Timer? _topLeftHide;
  Timer? _lane1Hide;
  Timer? _lane2Hide;
  bool _overlayAttached = false;
  bool _settingVisible = false;
  bool _topLeftVisible = false;
  bool _lane1Visible = false;
  bool _lane2Visible = false;
  bool _recVisible = false;
  DateTime? _recStartedAt;
  String? _recDir;
  String? _directRecPath;
  String? _directRecUrl;
  String? _recordWorkerUrl;
  bool _recPaused = false;
  bool get isRecording => _recordWorkerUrl != null;
  bool get isPaused => _recPaused;
  DirectEcurl(this.ecurlPath, {this.hdmiOutPath = 'cv40:/0/hdmi-out/0', this.canvasId = 0, this.framerate = 59.94, this.bridgeBaseUrl = 'http://127.0.0.1:8083'});

  void _scheduleLatestDrain(String key, _LatestSlot slot) {
    if (slot.scheduled) return;
    slot.scheduled = true;
    _cmdQ.enqueue(() async {
      while (true) {
        final a = slot.action;
        if (a == null) break;
        slot.action = null;
        await a();
      }
      final toComplete = List<Completer<void>>.from(slot.waiters);
      slot.waiters.clear();
      for (final w in toComplete) {
        if (!w.isCompleted) w.complete();
      }
      slot.scheduled = false;
      if (slot.action != null || slot.waiters.isNotEmpty) {
        _scheduleLatestDrain(key, slot);
      }
    });
  }

  Future<void> _enqueueLatest(String key, Future<void> Function() action) {
    final slot = _latest.putIfAbsent(key, () => _LatestSlot());
    slot.action = action;
    final c = Completer<void>();
    slot.waiters.add(c);
    _scheduleLatestDrain(key, slot);
    return c.future;
  }

  Future<bool> _postLocalJson(String path, Map<String, dynamic> body) async {
    try {
      final sw = Stopwatch()..start();
      final uri = Uri.parse('$bridgeBaseUrl$path');
      final r = await http
          .post(uri, headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(milliseconds: 800));
      sw.stop();
      lastLocalRequestMs = sw.elapsedMilliseconds;
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> ensureBoot() async {
    final info = await _getHdmiInfo();
    final size = info['video'] is Map<String, dynamic>
        ? (info['video'] as Map<String, dynamic>)['size'] as List<dynamic>?
        : null;
    int w = (size != null && size.length >= 2) ? (size[0] as num).toInt() : 3840;
    int h = (size != null && size.length >= 2) ? (size[1] as num).toInt() : 2160;
    if (w <= 0 || h <= 0) {
      w = 3840;
      h = 2160;
    }
    final canvasPath = 'cv40:/canvas/$canvasId';
    final ok1 = await _run(['post', '$canvasPath/init', '-d', 'size=$w,$h', '-d', 'framerate=${framerate.toStringAsFixed(2)}', '-d', 'color=0,0,0,0']);
    final ok2 = ok1 || await _run(['post', '$canvasPath/op', '-d', 'op=clear', '-d', 'color=0,0,0,0']);
    return ok2;
  }

  Future<void> ensureOverlayNone() async {
    _overlayAttached = false;
    await _run(['post', hdmiOutPath, '-d', 'overlay=none']);
  }

  Future<void> _ensureOverlayAttached() async {
    if (_overlayAttached) return;
    final ok = await ensureBoot();
    if (!ok) return;
    await _run(['post', 'cv40:/canvas/$canvasId/op', '-d', 'op=clear', '-d', 'color=0,0,0,0']);
    await _run(['post', hdmiOutPath, '-d', 'overlayMode=performance']);
    await _run(['post', hdmiOutPath, '-d', 'overlay=canvas/$canvasId']);
    _overlayAttached = true;
  }

  Future<void> _maybeDetachOverlay() async {
    if (isRecording) return;
    if (_recVisible) return;
    if (_settingVisible) return;
    if (_topLeftVisible) return;
    if (_lane1Visible) return;
    if (_lane2Visible) return;
    if (!_overlayAttached) return;
    await ensureOverlayNone();
  }

  Future<void> clear() async {
    final canvasPath = 'cv40:/canvas/$canvasId';
    await _run(['post', '$canvasPath/op', '-d', 'op=clear', '-d', 'color=0,0,0,0']);
  }

  Future<void> showREC() async {
    _recVisible = true;
    await _ensureOverlayAttached();
    final canvasPath = 'cv40:/canvas/$canvasId';
    await _run(['post', '$canvasPath/op', '-d', 'op=clear', '-d', 'position=40,24', '-d', 'size=220,90', '-d', 'color=0,0,0,0']);
    await _run(['post', '$canvasPath/ellipse', '-d', 'position=48,48', '-d', 'size=24,24', '-d', 'fill=255,0,0,255']);
    await _run(['post', '$canvasPath/text', '-d', 'text=REC', '-d', 'position=80,34', '-d', 'size=180,60', '-d', 'align=top-left', '-d', 'fontSize=36', '-d', 'color=255,0,0,255', '-d', 'bold=true']);
  }
  Future<void> hideREC() async {
    _recVisible = false;
    final canvasPath = 'cv40:/canvas/$canvasId';
    await _run(['post', '$canvasPath/op', '-d', 'op=clear', '-d', 'position=40,24', '-d', 'size=220,90', '-d', 'color=0,0,0,0']);
    await _maybeDetachOverlay();
  }

  Future<void> canvasOp(String op, Map<String, String> d) async {
    if (op != 'clear') {
      await _ensureOverlayAttached();
    }
    final canvasPath = 'cv40:/canvas/$canvasId/op';
    final args = <String>['post', canvasPath, '-d', 'op=$op'];
    d.forEach((k, v) {
      args.addAll(['-d', '$k=$v']);
    });
    await _run(args);
  }

  Future<void> drawZoomToast(double shown) async {
    const label = 'Zoom:';
    final val = '${shown.toStringAsFixed(1)}x';
    await canvasOp('clear', {
      'position': '100,1888',
      'size': '960,240',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '140,1920',
      'size': '900,180',
      'fill': '0,0,0,160',
      'rounded': '28',
    });
    await canvasOp('text', {
      'text': label,
      'align': 'left',
      'position': '180,1958',
      'size': '300,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
    await canvasOp('text', {
      'text': val,
      'align': 'left',
      'position': '600,1958',
      'size': '380,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
  }

  Future<void> clearZoomToast() async {
    await canvasOp('clear', {
      'position': '100,1888',
      'size': '960,240',
      'color': '0,0,0,0',
    });
  }

  Future<void> updateZoomText(double shown) async {
    final txt = '${shown.toStringAsFixed(1)}x';
    await canvasOp('rectangle', {
      'position': '600,1958',
      'size': '380,110',
      'fill': '0,0,0,160',
      'rounded': '0',
    });
    await canvasOp('text', {
      'text': txt,
      'align': 'left',
      'position': '600,1958',
      'size': '380,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
  }

  // Generic single-area setting toast (shared position with Zoom toast)
  Future<void> drawSettingToast(String label, String value) async {
    _settingVisible = true;
    await canvasOp('clear', {
      'position': '100,1888',
      'size': '960,240',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '140,1920',
      'size': '900,180',
      'fill': '0,0,0,160',
      'rounded': '28',
    });
    await canvasOp('text', {
      'text': label,
      'align': 'left',
      'position': '180,1958',
      'size': '300,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
    await canvasOp('text', {
      'text': value,
      'align': 'left',
      'position': '600,1958',
      'size': '380,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
  }

  Future<void> updateSettingValue(String value) async {
    await canvasOp('rectangle', {
      'position': '600,1958',
      'size': '380,110',
      'fill': '0,0,0,160',
      'rounded': '0',
    });
    await canvasOp('text', {
      'text': value,
      'align': 'left',
      'position': '600,1958',
      'size': '380,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
  }

  Future<void> clearSettingToast() async {
    await canvasOp('clear', {
      'position': '100,1888',
      'size': '960,240',
      'color': '0,0,0,0',
    });
    _settingVisible = false;
    await _maybeDetachOverlay();
  }

  Future<void> showOwnerToast(String owner, String label, String value) async {
    _toastHide?.cancel();
    _toastOwner = owner;
    final gen = ++_toastGen;
    _overlayQ.enqueue(() async {
      if (gen != _toastGen) return;
      await drawSettingToast(label, value);
    });
  }

  Future<void> updateOwnerValue(String owner, String value) async {
    if (_toastOwner != owner) {
      _toastOwner = owner;
      final gen2 = ++_toastGen;
      _overlayQ.enqueue(() async {
        if (gen2 != _toastGen) return;
        await drawSettingToast(owner, value);
      });
      return;
    }
    final gen = _toastGen;
    _overlayQ.enqueue(() async {
      if (gen != _toastGen) return;
      await updateSettingValue(value);
    });
  }

  void restartToastHide(String owner, int ms) {
    _toastHide?.cancel();
    final gen = _toastGen;
    _toastHide = Timer(Duration(milliseconds: ms), () async {
      if (_toastOwner == owner && gen == _toastGen) {
        _overlayQ.enqueue(() async {
          if (_toastOwner == owner && gen == _toastGen) {
            await clearSettingToast();
            _toastOwner = null;
          }
        });
      }
    });
  }

  // Crossfade removed per UX request; using rectangle repaint + text update for stability

  Future<void> setZoom(double v) async {
    double z = v;
    if (z < 1.0) z = 1.0;
    if (z > 4.0) z = 4.0;
    final s = z.toStringAsFixed(2);
    await _enqueueLatest('visuals.zoom', () async {
      final okLocal = await _postLocalJson('/api/camera/visuals', {'zoom': z});
      if (okLocal) return;
      final ok = await _run(['post', 'cv40:/0/camera/0/visuals', '-d', 'zoom=$s']);
      if (!ok) {
        await _run(['post', 'cv40:/0/camera/0', '-d', 'visuals.zoom=$s']);
      }
    });
  }
  Future<void> setSharpness(double v) async {
    final s = v.toStringAsFixed(2);
    await _enqueueLatest('visuals.sharpness', () async {
      final okLocal = await _postLocalJson('/api/camera/visuals', {'sharpness': v});
      if (okLocal) return;
      await _run(['post', 'cv40:/0/camera/0/visuals', '-d', 'sharpness=$s']);
    });
  }
  Future<void> setBrightness(int v) async {
    await _postColor('brightness', v.toString());
  }
  Future<void> setContrast(int v) async {
    await _postColor('contrast', v.toString());
  }
  Future<void> setSaturation(int v) async {
    await _postColor('saturation', v.toString());
  }
  Future<void> setHue(int v) async {
    await _postColor('hue', v.toString());
  }
  Future<void> setTemperature(int k) async {
    await _enqueueLatest('white.temperature', () async {
      final okLocal = await _postLocalJson('/api/camera/white', {'temperature': k});
      if (okLocal) return;
      await _run(['post', 'cv40:/0/camera/0/white', '-d', 'temperature=$k']);
    });
  }
  Future<void> setRedGain(double v) async {
    final white = await getJson('cv40:/0/camera/0/white');
    final bal = (white['balance'] is List) ? List<num>.from(white['balance'] as List) : [1.0, 1.0, 1.0];
    bal[0] = v;
    await postAny('cv40:/0/camera/0/white', {'balance': bal});
  }
  Future<void> setGreenGain(double v) async {
    final white = await getJson('cv40:/0/camera/0/white');
    final bal = (white['balance'] is List) ? List<num>.from(white['balance'] as List) : [1.0, 1.0, 1.0];
    bal[1] = v;
    await postAny('cv40:/0/camera/0/white', {'balance': bal});
  }
  Future<void> setBlueGain(double v) async {
    final white = await getJson('cv40:/0/camera/0/white');
    final bal = (white['balance'] is List) ? List<num>.from(white['balance'] as List) : [1.0, 1.0, 1.0];
    bal[2] = v;
    await postAny('cv40:/0/camera/0/white', {'balance': bal});
  }
  Future<void> setRgbGain(double v) async {
    final s = v.toStringAsFixed(2);
    await _enqueueLatest('rgb_gains', () async {
      final okLocal = await _postLocalJson('/api/camera/rgb', {'gain': v});
      if (okLocal) return;
      await _run(['post', 'cv40:/0/camera/0', '-d', 'rgb_gains=[$s,$s,$s]']);
    });
  }

  Future<void> _postColor(String field, String val) async {
    final int newVal = int.tryParse(val) ?? 0;
    await _enqueueLatest('colors.$field', () async {
      final int last = _lastColorVal[field] ?? newVal;
      final int diff = newVal - last;
      if (rampColorEnabled && diff.abs() > rampThreshold) {
        final int mid = last + (diff ~/ 2);
        final okLocalMid = await _postLocalJson('/api/camera/colors', {field: mid});
        if (!okLocalMid) {
          await _run(['post', 'cv40:/0/camera/0/colors', '-d', '$field=$mid']);
        }
        _lastColorVal[field] = mid;
      }
      final okLocal = await _postLocalJson('/api/camera/colors', {field: newVal});
      if (!okLocal) {
        await _run(['post', 'cv40:/0/camera/0/colors', '-d', '$field=$newVal']);
      }
      _lastColorVal[field] = newVal;
    });
  }

  Future<Map<String, dynamic>> _getHdmiInfo() async {
    final out = await _runOut(['get', hdmiOutPath]);
    try {
      return jsonDecode(out) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, dynamic>> getJson(String path) async {
    final out = await _runOut(['get', path]);
    return _parseJsonLoose(out);
  }

  Future<bool> post(String path, Map<String, String> data) async {
    final args = <String>['post', path];
    data.forEach((k, v) => args.addAll(['-d', '$k=$v']));
    return await _run(args);
  }

  Future<bool> postAny(String path, Map<String, dynamic> data) async {
    final args = <String>['post', path];
    data.forEach((k, v) {
      if (v is List) {
        args.addAll(['-d', '$k=[${v.join(',')}]']);
      } else {
        args.addAll(['-d', '$k=${v.toString()}']);
      }
    });
    return await _run(args);
  }

  Future<Map<String, dynamic>> postOut(String path, {Map<String, dynamic>? data}) async {
    final args = <String>['post', path];
    if (data != null) {
      data.forEach((k, v) {
        if (v is List) {
          args.addAll(['-d', '$k=[${v.join(',')}]']);
        } else {
          args.addAll(['-d', '$k=${v.toString()}']);
        }
      });
    }
    final out = await _runOut(args);
    return _parseJsonLoose(out);
  }

  Future<Map<String, dynamic>> autoWhiteBalance() async {
    return await postOut('cv40:/0/camera/0/white');
  }
  Future<void> setWhiteBalance({List<num>? balance, int? temperature}) async {
    final body = <String, dynamic>{};
    if (balance != null) {
      final clamped = balance.map((e) {
        final d = e.toDouble();
        if (d < 0.0) return 0.0;
        if (d > 2.0) return 2.0;
        return d;
      }).toList();
      body['balance'] = clamped;
    }
    if (temperature != null) {
      int t = temperature;
      if (t < 3500) t = 3500;
      if (t > 7500) t = 7500;
      body['temperature'] = t;
    }
    await postAny('cv40:/0/camera/0/white', body);
  }

  Future<void> drawTopLeftToastGreen(String text) async {
    _topLeftVisible = true;
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,180',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,140',
      'size': '920,140',
      'fill': '0,180,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,160',
      'size': '860,110',
      'color': '255,255,255,255',
      'fontSize': '54',
      'bold': 'true',
    });
  }
  Future<void> drawTopLeftToastNeutral(String text) async {
    _topLeftVisible = true;
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,180',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,140',
      'size': '920,140',
      'fill': '0,0,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,160',
      'size': '860,110',
      'color': '255,255,255,255',
      'fontSize': '54',
      'bold': 'true',
    });
  }
  Future<void> clearTopLeftToast() async {
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,180',
      'color': '0,0,0,0',
    });
    _topLeftVisible = false;
    await _maybeDetachOverlay();
  }
  void restartTopLeftToastHide(int ms) {
    _topLeftHide?.cancel();
    _topLeftHide = Timer(Duration(milliseconds: ms), () async {
      await clearTopLeftToast();
    });
  }

  // Lane 1 (top-left, first row) for recording status
  Future<void> drawTopLeftLane1Neutral(String text) async {
    _lane1Visible = true;
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,140',
      'size': '920,100',
      'fill': '0,0,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,150',
      'size': '860,80',
      'color': '255,255,255,255',
      'fontSize': '48',
      'bold': 'true',
    });
  }
  Future<void> drawTopLeftLane1Red(String text) async {
    _lane1Visible = true;
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,140',
      'size': '920,100',
      'fill': '0,0,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,150',
      'size': '860,80',
      'color': '255,0,0,255',
      'fontSize': '48',
      'bold': 'true',
    });
  }
  Future<void> clearTopLeftLane1() async {
    await canvasOp('clear', {
      'position': '100,120',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    _lane1Visible = false;
    await _maybeDetachOverlay();
  }

  // Lane 2 (top-left, second row) for photo/copy messages
  Future<void> drawTopLeftLane2Neutral(String text) async {
    _lane2Visible = true;
    await canvasOp('clear', {
      'position': '100,270',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,290',
      'size': '920,100',
      'fill': '0,0,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,300',
      'size': '860,80',
      'color': '255,255,255,255',
      'fontSize': '48',
      'bold': 'true',
    });
  }
  Future<void> drawTopLeftLane2Green(String text) async {
    _lane2Visible = true;
    await canvasOp('clear', {
      'position': '100,270',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '120,290',
      'size': '920,100',
      'fill': '0,180,0,160',
      'rounded': '24',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '160,300',
      'size': '860,80',
      'color': '255,255,255,255',
      'fontSize': '48',
      'bold': 'true',
    });
  }
  Future<void> clearTopLeftLane2() async {
    await canvasOp('clear', {
      'position': '100,270',
      'size': '960,140',
      'color': '0,0,0,0',
    });
    _lane2Visible = false;
    await _maybeDetachOverlay();
  }
  void restartLane2Hide(int ms) {
    _lane2Hide?.cancel();
    _lane2Hide = Timer(Duration(milliseconds: ms), () async {
      await clearTopLeftLane2();
    });
  }

  Future<String?> capturePhotoJpeg({required String localDir, String? source}) async {
    final d = Directory(localDir);
    if (!await d.exists()) await d.create(recursive: true);
    final ts = DateTime.now();
    final name = 'IMG_${ts.year}${ts.month.toString().padLeft(2, '0')}${ts.day.toString().padLeft(2, '0')}_'
        '${ts.hour.toString().padLeft(2, '0')}${ts.minute.toString().padLeft(2, '0')}${ts.second.toString().padLeft(2, '0')}.jpg';
    final create = await postOut('cv40:/0/camera/0/file', data: {
      'media': 'image/jpeg',
      'location': localDir,
    });
    final doneNow = _extractFinalPath(create);
    if (doneNow != null) return doneNow;
    String workerUrl = ((create['location'] as String?)?.trim() ?? '');
    if (create['error'] == 'redirect' && (create['location'] is String)) {
      workerUrl = (create['location'] as String).trim();
    }
    if (workerUrl.isEmpty) return null;
    // Poll workerUrl until completed, then use extract to get final path
    final deadline = DateTime.now().add(const Duration(seconds: 8));
    while (DateTime.now().isBefore(deadline)) {
      final w = await getJson(workerUrl);
      if ((w['error'] == 'redirect') && w['location'] is String) {
        workerUrl = (w['location'] as String).trim();
        await Future.delayed(const Duration(milliseconds: 120));
        continue;
      }
      final done = _extractFinalPath(w);
      if (done != null) return done;
      await Future.delayed(const Duration(milliseconds: 150));
    }
    return null;
  }

  Future<String?> detectUsbPhotosDir() async {
    try {
      final p = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        r"Get-Volume | Where-Object DriveType -eq 'Removable' | Select-Object -ExpandProperty DriveLetter"
      ], runInShell: true);
      final letters = (p.stdout?.toString() ?? '')
          .split(RegExp(r'\r?\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (letters.isEmpty) return null;
      final letter = letters.first;
      return '$letter:\\Absolute Medical Devices\\camera';
    } catch (_) {
      return null;
    }
  }

  Future<String?> copyFileToUsbIfPresent(String localPath) async {
    final usbDir = await detectUsbPhotosDir();
    if (usbDir == null) return null;
    final src = File(localPath);
    if (!await src.exists()) return null;
    final dstD = Directory(usbDir);
    if (!await dstD.exists()) await dstD.create(recursive: true);
    final fileName = src.uri.pathSegments.isNotEmpty ? src.uri.pathSegments.last : 'capture.jpg';
    final dstPath = '$usbDir\\$fileName';
    await src.copy(dstPath);
    return dstPath;
  }

  Future<String?> detectUsbVideosDir() async {
    try {
      final p = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        r"Get-Volume | Where-Object DriveType -eq 'Removable' | Select-Object -ExpandProperty DriveLetter"
      ], runInShell: true);
      final letters = (p.stdout?.toString() ?? '')
          .split(RegExp(r'\r?\n'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (letters.isEmpty) return null;
      final letter = letters.first;
      return '$letter:\\Absolute Medical Devices\\video';
    } catch (_) {
      return null;
    }
  }
  Future<String?> copyVideoToUsbIfPresent(String localPath) async {
    final usbDir = await detectUsbVideosDir();
    if (usbDir == null) return null;
    final src = File(localPath);
    if (!await src.exists()) return null;
    final dstD = Directory(usbDir);
    if (!await dstD.exists()) await dstD.create(recursive: true);
    final fileName = src.uri.pathSegments.isNotEmpty ? src.uri.pathSegments.last : 'recording.mp4';
    final dstPath = '$usbDir\\$fileName';
    await src.copy(dstPath);
    return dstPath;
  }

  Future<bool> startRecording({required String localDir, String? source}) async {
    if (_recordWorkerUrl != null) return false;
    final d = Directory(localDir);
    if (!await d.exists()) await d.create(recursive: true);
    _recStartedAt = DateTime.now();
    _recDir = localDir;
    final ok = await ensureBoot();
    if (!ok) return false;
    final createBody = jsonEncode({
      'media': 'video/mp4',
      'location': localDir,
    });
    final r = await http.post(Uri.parse('$bridgeBaseUrl/workers/file'), headers: {'content-type': 'application/json'}, body: createBody);
    if (r.statusCode != 200) {
      return false;
    }
    final m = _parseJsonLoose(r.body);
    final jobUrl = (m['jobUrl'] as String?)?.trim();
    print('[rec] jobUrl=${jobUrl ?? ''}');
    if (jobUrl == null || !jobUrl.startsWith('cv40:/client/jobs/')) return false;
    final rStart = await http.post(Uri.parse('$bridgeBaseUrl/jobs/start'), headers: {'content-type': 'application/json'}, body: jsonEncode({'jobUrl': jobUrl}));
    final okStart = rStart.statusCode == 200;
    print('[rec] start ok=$okStart');
    if (!okStart) return false;
    _recordWorkerUrl = jobUrl;
    _recPaused = false;
    await showREC();
    return true;
  }

  Future<String?> stopRecordingAndGetPath() async {
    final url = _recordWorkerUrl;
    if (url == null || !url.startsWith('cv40:/client/jobs/')) {
      _recordWorkerUrl = null;
      return null;
    }
    final rStop = await http.post(Uri.parse('$bridgeBaseUrl/jobs/stop'), headers: {'content-type': 'application/json'}, body: jsonEncode({'jobUrl': url}));
    print('[rec] stop sent rc=${rStop.statusCode}');
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    var jobUrl = url;
    while (DateTime.now().isBefore(deadline)) {
      final rs = await http.get(Uri.parse('$bridgeBaseUrl/jobs/state?jobUrl=${Uri.encodeComponent(jobUrl)}'));
      if (rs.statusCode != 200) {
        await Future.delayed(const Duration(milliseconds: 250));
        continue;
      }
      final w = _parseJsonLoose(rs.body);
      if ((w['error'] == 'redirect') && w['location'] is String) {
        jobUrl = (w['location'] as String).trim();
        await Future.delayed(const Duration(milliseconds: 120));
        continue;
      }
      final done = _extractFinalPath(w);
      if (done != null) {
        _recordWorkerUrl = null;
        _recPaused = false;
        await hideREC();
        print('[rec] completed path=$done');
        return done;
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    _recordWorkerUrl = null;
    await hideREC();
    return null;
  }

  // file endpoint polling unsupported on this firmware; rely on job URL only

  Future<bool> pauseRecording() async {
    final url = _recordWorkerUrl;
    if (url == null || url == 'direct' || !url.startsWith('cv40:/client/jobs/')) return false;
    final r = await http.post(Uri.parse('$bridgeBaseUrl/jobs/pause'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'jobUrl': url}));
    final ok = r.statusCode == 200;
    if (ok) _recPaused = true;
    return ok;
  }

  Future<bool> resumeRecording() async {
    final url = _recordWorkerUrl;
    if (url == null || url == 'direct' || !url.startsWith('cv40:/client/jobs/')) return false;
    final r = await http.post(Uri.parse('$bridgeBaseUrl/jobs/start'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({'jobUrl': url}));
    final ok = r.statusCode == 200;
    if (ok) _recPaused = false;
    return ok;
  }

  Future<String?> _pollJobUntilCompleted(String jobUrl, {required Duration timeout}) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final w = await getJson(jobUrl);
      final done = _extractFinalPath(w);
      if (done != null) return done;
      await Future.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  Future<void> setLowLightGain(double v) async {
    final s = v.toStringAsFixed(2);
    await _enqueueLatest('exposure.lowLightGain', () async {
      final okLocal = await _postLocalJson('/api/camera/exposure', {'lowLightGain': v});
      if (okLocal) return;
      await _run(['post', 'cv40:/0/camera/0/exposure', '-d', 'lowLightGain=$s']);
    });
  }

  Future<void> showMessageToast(String text) async {
    await canvasOp('clear', {
      'position': '100,1888',
      'size': '960,240',
      'color': '0,0,0,0',
    });
    await canvasOp('rectangle', {
      'position': '140,1920',
      'size': '900,180',
      'fill': '0,0,0,160',
      'rounded': '28',
    });
    await canvasOp('text', {
      'text': text,
      'align': 'left',
      'position': '180,1958',
      'size': '800,110',
      'color': '255,255,255,255',
      'fontSize': '60',
      'bold': 'true',
    });
  }

  Future<bool> _run(List<String> args) async {
    try {
      final sw = Stopwatch()..start();
      final p = await Process.run(ecurlPath, args, runInShell: false);
      sw.stop();
      lastEcurlRequestMs = sw.elapsedMilliseconds;
      return p.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<String> _runOut(List<String> args) async {
    try {
      final p = await Process.run(ecurlPath, args, runInShell: false);
      final out = (p.stdout is String) ? (p.stdout as String) : p.stdout.toString();
      if (out.isNotEmpty) return out;
      // Even on error, some CV40 commands print JSON to stdout; ensure we return something
      final err = (p.stderr is String) ? (p.stderr as String) : p.stderr.toString();
      return err;
    } catch (e) {
      return '';
    }
  }

  Future<void> _waitForFileStable(String path, {Duration timeout = const Duration(seconds: 8)}) async {
    final f = File(path);
    final deadline = DateTime.now().add(timeout);
    int? lastSize;
    int stableCount = 0;
    while (DateTime.now().isBefore(deadline)) {
      if (await f.exists()) {
        final s = await f.length();
        if (lastSize != null && s == lastSize && s > 0) {
          stableCount++;
          if (stableCount >= 3) return;
        } else {
          stableCount = 0;
          lastSize = s;
        }
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<_RunResult> _runAll(List<String> args) async {
    try {
      final p = await Process.run(ecurlPath, args, runInShell: false);
      final out = (p.stdout ?? '').toString();
      final err = (p.stderr ?? '').toString();
      return _RunResult(p.exitCode, out, err);
    } catch (_) {
      return _RunResult(1, '', '');
    }
  }

  

  Map<String, dynamic> _parseJsonLoose(String s) {
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      final start = s.indexOf('{');
      final end = s.lastIndexOf('}');
      if (start >= 0 && end > start) {
        final sub = s.substring(start, end + 1);
        try {
          return jsonDecode(sub) as Map<String, dynamic>;
        } catch (_) {}
      }
      return {};
    }
  }

  String? _extractJobUrlFromRaw(String raw) {
    final re = RegExp(r'''cv40:/client/jobs/[^\s"'\}]+''');
    final m = re.firstMatch(raw);
    return m?.group(0);
  }

  

  String _joinWin(String dir, String name) {
    if (dir.endsWith(r'\') || dir.endsWith('/')) return '$dir$name';
    return '$dir\\$name';
  }
  String? _extractFinalPath(Map<String, dynamic> w) {
    final status = ((w['status'] as String?)?.trim() ?? '');
    final loc = ((w['location'] as String?)?.trim() ?? '');
    final name = ((w['name'] as String?)?.trim() ?? '');
    bool looksLikePath(String s) => s.contains(r':\') || s.contains(':/');
  bool looksLikeMedia(String s) {
      final t = s.toLowerCase();
      return t.endsWith('.jpg') || t.endsWith('.jpeg') || t.endsWith('.png') || t.endsWith('.bmp') || t.endsWith('.mp4') || t.endsWith('.mov') || t.endsWith('.mkv');
    }
    if (status == 'completed' && loc.isNotEmpty && name.isNotEmpty && !loc.startsWith('cv40:')) {
      return _joinWin(loc, name);
    }
    if (looksLikePath(loc) && looksLikeMedia(loc)) return loc;
    final file = ((w['file'] as String?)?.trim() ?? '');
    if (looksLikePath(file) && file.isNotEmpty) return file;
    final path = ((w['path'] as String?)?.trim() ?? '');
    if (looksLikePath(path) && path.isNotEmpty) return path;
    return null;
  }
}
