import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Error from the EduConnect API with a message that can be shown to the user.
class ApiError implements Exception {
  ApiError(this.status, this.message);
  final int status;
  final String message;
  bool get offline => status == 0;
  @override
  String toString() => message;
}

/// Thin client for the EduConnect Python API (see /api in the repo).
class Remote {
  Remote(String baseUrl, {http.Client? client})
      : base = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl,
        _http = client ?? http.Client();

  final String base;
  final http.Client _http;
  String? token;
  http.Client? _liveClient;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final uri = Uri.parse('$base/$path');
    http.Response res;
    try {
      final req = http.Request(method, uri)..headers.addAll(_headers);
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await _http.send(req).timeout(const Duration(seconds: 12)));
    } on TimeoutException {
      throw ApiError(0, "Can't reach the school server ($base)");
    } catch (e) {
      if (e is ApiError) rethrow;
      throw ApiError(0, "Can't reach the school server ($base)");
    }
    final text = utf8.decode(res.bodyBytes);
    final data = text.isEmpty ? null : jsonDecode(text);
    if (res.statusCode >= 400) throw ApiError(res.statusCode, _detail(data) ?? 'Request failed (${res.statusCode})');
    return data;
  }

  static String? _detail(dynamic data) {
    if (data is! Map || data['detail'] == null) return null;
    final d = data['detail'];
    if (d is String) return d;
    if (d is List && d.isNotEmpty && d.first is Map) {
      final e = d.first as Map;
      final loc = (e['loc'] as List?)?.last?.toString().replaceAll('_', ' ');
      return loc == null ? '${e['msg']}' : '${loc[0].toUpperCase()}${loc.substring(1)}: ${e['msg']}';
    }
    return '$d';
  }

  Future<dynamic> get(String path) => _send('GET', path);
  Future<dynamic> post(String path, [Object? body]) => _send('POST', path, body ?? {});
  Future<dynamic> put(String path, Object body) => _send('PUT', path, body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<Map<String, dynamic>> login(String id, String password) async {
    final r = await post('auth/login', {'login': id.trim(), 'password': password}) as Map<String, dynamic>;
    token = r['token'] as String;
    return r;
  }

  Future<void> logout() async {
    stopLive();
    try {
      await post('auth/logout');
    } on ApiError {
      // already signed out or offline
    }
    token = null;
  }

  /// Checks the server. Returns its /health info plus the round-trip time in ms.
  Future<Map<String, dynamic>> health() async {
    final sw = Stopwatch()..start();
    final r = await get('health') as Map<String, dynamic>;
    return {...r, 'ms': sw.elapsedMilliseconds};
  }

  /// Live updates by long-polling GET /changes (works on serverless hosts such as Vercel).
  /// Each request waits up to 25 s for new changes; reconnects automatically after errors.
  void startLive(void Function(Map<String, dynamic> event) onEvent) {
    stopLive();
    var stopped = false;
    final client = http.Client();
    _liveClient = client;
    Future<void> loop() async {
      int? last;
      while (!stopped && token != null && identical(_liveClient, client)) {
        try {
          final path = last == null ? 'changes' : 'changes?since=$last&wait=25';
          final req = http.Request('GET', Uri.parse('$base/$path'))..headers.addAll(_headers);
          final res = await http.Response.fromStream(await client.send(req).timeout(const Duration(seconds: 45)));
          if (res.statusCode != 200) throw ApiError(res.statusCode, 'live updates refused');
          final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
          if (last != null && !stopped) {
            for (final e in d['events'] as List) {
              onEvent(e as Map<String, dynamic>);
            }
          }
          last = d['last'] as int;
          continue;
        } catch (_) {
          // offline or server restarting: retry below
        }
        if (stopped || !identical(_liveClient, client)) break;
        await Future.delayed(const Duration(seconds: 3));
      }
    }

    _stopFlag = () => stopped = true;
    loop();
  }

  void Function()? _stopFlag;

  void stopLive() {
    _stopFlag?.call();
    _stopFlag = null;
    _liveClient?.close();
    _liveClient = null;
  }
}
