import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'http_client_io.dart' if (dart.library.js_interop) 'http_client_web.dart';

class ApiException implements Exception {
  final int statusCode;
  final String message;
  const ApiException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// Extracts `mg_rt` cookie value from a raw `set-cookie` header.
/// Returns `''` when explicitly cleared (`mg_rt=;`), or `null` if absent.
String? extractRefreshCookie(String? setCookie) {
  if (setCookie == null || setCookie.isEmpty) return null;
  final match = RegExp(r'(?:^|[,;\s])mg_rt=([^;,\s]*)').firstMatch(setCookie);
  if (match == null) return null;
  return Uri.decodeComponent(match.group(1) ?? '');
}

Map<String, dynamic> cleanBody(Map<String, dynamic> raw) {
  final out = <String, dynamic>{};
  raw.forEach((k, v) {
    if (v != null) out[k] = v;
  });
  return out;
}

class ApiClient {
  final http.Client _http;
  SharedPreferences? _prefs;
  String _baseUrl;
  String? _accessToken;
  String? _refreshCookie;
  Future<bool>? _refreshing;
  void Function(String token, Map<String, dynamic> user)? onSessionIssued;
  VoidCallback? onSessionCleared;

  ApiClient({http.Client? httpClient, String? initialBaseUrl})
      : _http = httpClient ?? createPlatformHttpClient(),
        _baseUrl = initialBaseUrl ?? defaultBaseUrl();

  static String defaultBaseUrl() {
    const envUrl = String.fromEnvironment('API_URL');
    if (envUrl.isNotEmpty) return _normalizeUrl(envUrl);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }

  String get baseUrl => _baseUrl;
  String? get accessToken => _accessToken;
  bool get hasRefreshCookie => (_refreshCookie ?? '').isNotEmpty;

  Future<void> init(SharedPreferences prefs) async {
    _prefs = prefs;
    final savedUrl = prefs.getString('mg-api-url');
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      _baseUrl = _normalizeUrl(savedUrl);
    }
    // shortcut: stored in SharedPreferences so desktop/mobile works without native keychain setup; upgrade to flutter_secure_storage for production builds.
    _refreshCookie = prefs.getString('mg-rt');
  }

  Future<void> setBaseUrl(String url) async {
    _baseUrl = _normalizeUrl(url);
    await _prefs?.setString('mg-api-url', _baseUrl);
  }

  static String _normalizeUrl(String url) {
    var s = url.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (!s.endsWith('/api/v1')) {
      s = '$s/api/v1';
    }
    return s;
  }

  void setAccessToken(String? token) {
    _accessToken = token;
  }

  Future<void> _saveRefreshCookie(String? cookieVal) async {
    if (cookieVal == null) return;
    if (cookieVal.isEmpty) {
      _refreshCookie = null;
      await _prefs?.remove('mg-rt');
    } else {
      _refreshCookie = cookieVal;
      await _prefs?.setString('mg-rt', cookieVal);
    }
  }

  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshCookie = null;
    await _prefs?.remove('mg-rt');
  }

  Uri _buildUri(String path, [Map<String, dynamic>? query]) {
    final p = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$_baseUrl$p');
    if (query == null || query.isEmpty) return uri;
    final qp = <String, String>{};
    query.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) qp[k] = v.toString();
    });
    return qp.isEmpty ? uri : uri.replace(queryParameters: qp);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query, bool rawText = false}) =>
      _send('GET', path, query: query, rawText: rawText);

  Future<dynamic> post(String path, {Map<String, dynamic>? body, Map<String, dynamic>? query}) =>
      _send('POST', path, body: body ?? const {}, query: query);

  Future<dynamic> put(String path, {Map<String, dynamic>? body}) =>
      _send('PUT', path, body: body ?? const {});

  Future<dynamic> patch(String path, {Map<String, dynamic>? body}) =>
      _send('PATCH', path, body: body ?? const {});

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    bool isRetry = false,
    bool rawText = false,
  }) async {
    final uri = _buildUri(path, query);
    final isAuthRoute = path.startsWith('/auth/');
    final headers = <String, String>{
      'Accept': rawText ? 'text/csv, text/plain, */*' : 'application/json',
    };
    if (body != null && method != 'GET' && method != 'DELETE') {
      headers['Content-Type'] = 'application/json';
    }
    if (_accessToken != null && !path.startsWith('/auth/login') && !path.startsWith('/auth/refresh')) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    if (!kIsWeb && isAuthRoute && (_refreshCookie ?? '').isNotEmpty) {
      headers['Cookie'] = 'mg_rt=$_refreshCookie';
    }

    http.Response res;
    try {
      final encoded = body != null ? jsonEncode(body) : null;
      res = await switch (method) {
        'GET' => _http.get(uri, headers: headers),
        'POST' => _http.post(uri, headers: headers, body: encoded),
        'PUT' => _http.put(uri, headers: headers, body: encoded),
        'PATCH' => _http.patch(uri, headers: headers, body: encoded),
        'DELETE' => _http.delete(uri, headers: headers),
        _ => throw ArgumentError('Unsupported HTTP method $method'),
      }.timeout(const Duration(seconds: 20));
    } catch (_) {
      throw const ApiException(
        0,
        'Cannot reach the Mindgeek server. Check your server URL and connection.',
      );
    }

    final parsedCookie = extractRefreshCookie(res.headers['set-cookie']);
    if (parsedCookie != null) {
      await _saveRefreshCookie(parsedCookie);
    }

    if (res.statusCode == 401 && !isRetry && !isAuthRoute) {
      final ok = await refreshSession();
      if (ok) {
        return _send(method, path, query: query, body: body, isRetry: true, rawText: rawText);
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (rawText) return res.body;
      if (res.statusCode == 204 || res.body.trim().isEmpty) return null;
      return jsonDecode(res.body);
    }

    throw _parseError(res);
  }

  ApiException _parseError(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final details = decoded['details'];
        if (details is List && details.isNotEmpty) {
          return ApiException(res.statusCode, details.first.toString());
        }
        final msg = decoded['message'];
        if (msg is List && msg.isNotEmpty) {
          return ApiException(res.statusCode, msg.first.toString());
        }
        if (msg is String && msg.isNotEmpty) {
          return ApiException(res.statusCode, msg);
        }
      }
    } catch (_) {}
    return ApiException(res.statusCode, 'Request failed (HTTP ${res.statusCode})');
  }

  /// Exchanges the `mg_rt` refresh cookie for a fresh access token.
  Future<bool> refreshSession() {
    if (!kIsWeb && (_refreshCookie ?? '').isEmpty) return Future.value(false);
    _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);
    return _refreshing!;
  }

  Future<bool> _doRefresh() async {
    Future<dynamic> attempt() => _send('POST', '/auth/refresh', body: const {}, isRetry: true);
    try {
      Map<String, dynamic> data;
      try {
        data = Map<String, dynamic>.from(await attempt() as Map);
      } on ApiException catch (e) {
        if (e.message == 'Session was just refreshed') {
          await Future<void>.delayed(const Duration(milliseconds: 400));
          data = Map<String, dynamic>.from(await attempt() as Map);
        } else {
          rethrow;
        }
      }
      if (data['status'] == 'ok') {
        final token = data['accessToken'] as String;
        final user = Map<String, dynamic>.from(data['user'] as Map);
        _accessToken = token;
        onSessionIssued?.call(token, user);
        return true;
      }
    } catch (_) {
      await clearTokens();
      onSessionCleared?.call();
    }
    return false;
  }
}
