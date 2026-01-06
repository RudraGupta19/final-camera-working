import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

class ControlApi {
  final String baseUrl;
  ControlApi(this.baseUrl);

  Future<bool> boot() async {
    try {
      final r = await http.post(Uri.parse('$baseUrl/api/app/boot'));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<(bool,String?)> start() async {
    try {
      final r = await http.post(Uri.parse('$baseUrl/api/record/start'));
      if (r.statusCode == 200) {
        final m = json.decode(r.body) as Map<String, dynamic>;
        return (true, m['sessionId'] as String?);
      }
      return (false, null);
    } catch (_) {
      return (false, null);
    }
  }

  Future<bool> stop() async {
    try {
      final r = await http.post(Uri.parse('$baseUrl/api/record/stop'));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  WebSocketChannel connectWs() {
    final uri = Uri.parse(baseUrl.replaceFirst('http', 'ws') + '/ws');
    return WebSocketChannel.connect(uri);
  }
}

