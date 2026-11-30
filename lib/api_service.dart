import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Abstraction over encrypted token persistence for testability and clean separation.
abstract class TokenStorage {
  Future<String?> readAccessToken();
  Future<String?> readRefreshToken();
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });
  Future<void> clearTokens();
}

/// Default [TokenStorage] backed by [FlutterSecureStorage] with hardened platform options.
class SecureTokenStorage implements TokenStorage {
  static const _accessTokenKey = 'access_token';
  static const _refreshTokenKey = 'refresh_token';

  final FlutterSecureStorage _storage;

  SecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                resetOnError: true,
                migrateWithBackup: false,
              ),
            );

  @override
  Future<String?> readAccessToken() async {
    try {
      return await _storage.read(key: _accessTokenKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readRefreshToken() async {
    try {
      return await _storage.read(key: _refreshTokenKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _accessTokenKey, value: accessToken);
    await _storage.write(key: _refreshTokenKey, value: refreshToken);
  }

  @override
  Future<void> clearTokens() async {
    try {
      await _storage.delete(key: _accessTokenKey);
      await _storage.delete(key: _refreshTokenKey);
    } catch (_) {
      // Fall back to full wipe if individual key deletion fails.
      try {
        await _storage.deleteAll();
      } catch (_) {}
    }
  }
}

/// Pure helpers for inspecting JWT expiry without extra dependencies.
class JwtUtils {
  /// Returns `true` if [token] is a JWT whose `exp` claim has passed (or is
  /// within [leeway] of expiring). Returns `false` for opaque/non-JWT tokens
  /// so the backend remains the source of truth via HTTP 401.
  static bool isExpired(
    String token, {
    Duration leeway = const Duration(seconds: 30),
    DateTime? now,
  }) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(decoded);
      if (payload is! Map<String, dynamic>) return false;
      final exp = payload['exp'];
      if (exp is! num) return false;
      final expiry =
          DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000, isUtc: true);
      final current = (now ?? DateTime.now()).toUtc();
      return !current.add(leeway).isBefore(expiry);
    } catch (_) {
      return false;
    }
  }
}

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class SessionExpiredException extends ApiException {
  SessionExpiredException([
    super.message = 'Tu sesión ha expirado. Inicia sesión nuevamente.',
  ]) : super(statusCode: 401);
}

class NetworkException extends ApiException {
  NetworkException(super.message);
}

class ApiService {
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );
  static bool get hasConfiguredEnvUrl => _envBaseUrl.isNotEmpty;
  static const String _defaultProdBaseUrl = 'https://api.handy.co';
  static const String _defaultDebugBaseUrl = 'http://10.3.83.188:3001';

  static const Duration _defaultTimeout = Duration(seconds: 10);
  static const Duration _logoutTimeout = Duration(seconds: 5);

  final String baseUrl;
  final http.Client _client;
  final TokenStorage _storage;
  final Duration _timeout;
  final DateTime Function() _clock;

  /// Optional callback invoked when the JWT session can no longer be refreshed.
  VoidCallback? onSessionExpired;

  Future<bool>? _refreshFuture;
  bool _isLoggingOut = false;

  ApiService({
    String? baseUrl,
    http.Client? client,
    TokenStorage? storage,
    Duration? timeout,
    bool? allowInsecureHttp,
    this.onSessionExpired,
    DateTime Function()? clock,
  })  : baseUrl = _validateBaseUrl(
          baseUrl ??
              (_envBaseUrl.isNotEmpty
                  ? _envBaseUrl
                  : (kDebugMode ? _defaultDebugBaseUrl : _defaultProdBaseUrl)),
          allowInsecureHttp: allowInsecureHttp ?? kDebugMode,
        ),
        _client = client ?? http.Client(),
        _storage = storage ?? SecureTokenStorage(),
        _timeout = timeout ?? _defaultTimeout,
        _clock = clock ?? DateTime.now;

  static String _validateBaseUrl(
    String rawUrl, {
    required bool allowInsecureHttp,
  }) {
    final trimmed = rawUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw ArgumentError.value(rawUrl, 'baseUrl', 'URL de API inválida');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && !(allowInsecureHttp && scheme == 'http')) {
      throw ArgumentError.value(
        rawUrl,
        'baseUrl',
        'En producción la URL de la API debe usar HTTPS',
      );
    }
    return trimmed;
  }

  Uri _uri(String path) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$normalizedPath');
  }

  Map<String, String> _baseHeaders({String? accessToken, bool jsonBody = false}) {
    return {
      'Accept': 'application/json',
      if (jsonBody) 'Content-Type': 'application/json',
      if (accessToken != null && accessToken.isNotEmpty)
        'Authorization': 'Bearer $accessToken',
    };
  }

  Future<bool> hasSession() async {
    final accessToken = await _storage.readAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) return true;
    final refreshToken = await _storage.readRefreshToken();
    return refreshToken != null && refreshToken.isNotEmpty;
  }

  Future<void> saveTokens(String accessToken, String refreshToken) async {
    await _storage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  /// Revokes the session on the backend (best-effort) and guarantees that local
  /// credentials are always cleared even when offline or if the server fails.
  Future<void> logout() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    _refreshFuture = null;
    try {
      final accessToken = await _storage.readAccessToken();
      final refreshToken = await _storage.readRefreshToken();
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _client
            .post(
              _uri('/auth/logout'),
              headers: _baseHeaders(
                accessToken: accessToken,
                jsonBody: true,
              ),
              body: jsonEncode({'refreshToken': refreshToken}),
            )
            .timeout(_logoutTimeout);
      }
    } catch (_) {
      // Never block local logout on network/server errors.
    } finally {
      await _storage.clearTokens();
      _refreshFuture = null;
      _isLoggingOut = false;
    }
  }

  Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await _execute(
      () => _client.post(
        _uri('/auth/login'),
        headers: _baseHeaders(jsonBody: true),
        body: jsonEncode({'email': email, 'password': password}),
      ),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> register({
    required String email,
    required String password,
    required String nombre,
    required int municipioId,
    required String role,
  }) async {
    final response = await _execute(
      () => _client.post(
        _uri('/auth/register'),
        headers: _baseHeaders(jsonBody: true),
        body: jsonEncode({
          'email': email,
          'password': password,
          'nombre': nombre,
          'fullName': nombre,
          'id_municipio': municipioId,
          'role': role,
        }),
      ),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> municipios() async {
    final response = await _execute(
      () => _client.get(_uri('/municipio'), headers: _baseHeaders()),
    );
    if (response.statusCode >= 400) {
      throw ApiException(
        _extractErrorMessage(response, 'No se pudieron cargar los municipios'),
        statusCode: response.statusCode,
      );
    }
    final decoded = _tryDecodeJson(response.body);
    if (decoded is! List) {
      throw ApiException('Respuesta inválida al cargar los municipios');
    }
    return decoded
        .whereType<Map>()
        .map((item) => item.cast<String, dynamic>())
        .toList();
  }

  Future<Map<String, dynamic>> profile() async {
    final response = await _sendAuthorized(
      (token) => _client.get(
        _uri('/auth/profile'),
        headers: _baseHeaders(accessToken: token),
      ),
    );
    return _decodeMap(response);
  }

  Future<dynamic> getAuth(String path) async {
    final response = await _sendAuthorized(
      (token) => _client.get(
        _uri(path),
        headers: _baseHeaders(accessToken: token),
      ),
    );
    return _decodeAny(response);
  }

  Future<dynamic> postAuth(String path, Map<String, dynamic> body) async {
    final response = await _sendAuthorized(
      (token) => _client.post(
        _uri(path),
        headers: _baseHeaders(accessToken: token, jsonBody: true),
        body: jsonEncode(body),
      ),
    );
    return _decodeAny(response);
  }

  Future<dynamic> patchAuth(String path, Map<String, dynamic> body) async {
    final response = await _sendAuthorized(
      (token) => _client.patch(
        _uri(path),
        headers: _baseHeaders(accessToken: token, jsonBody: true),
        body: jsonEncode(body),
      ),
    );
    return _decodeAny(response);
  }

  Future<void> deleteAuth(String path) async {
    final response = await _sendAuthorized(
      (token) => _client.delete(
        _uri(path),
        headers: _baseHeaders(accessToken: token),
      ),
    );
    _decodeAny(response);
  }

  /// Refreshes the JWT pair using a single-flight lock so concurrent requests
  /// share one `/auth/refresh` call without refresh-token rotation races.
  Future<bool> refreshSession() {
    if (_isLoggingOut) return Future.value(false);
    final existing = _refreshFuture;
    if (existing != null) return existing;

    final future = _performRefresh();
    _refreshFuture = future;
    future.whenComplete(() {
      if (identical(_refreshFuture, future)) {
        _refreshFuture = null;
      }
    });
    return future;
  }

  Future<bool> _performRefresh() async {
    final refreshToken = await _storage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }

    try {
      final response = await _client
          .post(
            _uri('/auth/refresh'),
            headers: _baseHeaders(jsonBody: true),
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(_timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return false;
      }

      final decoded = _tryDecodeJson(response.body);
      if (decoded is! Map) return false;

      final newAccessToken =
          (decoded['token'] ?? decoded['accessToken'])?.toString();
      final newRefreshToken =
          decoded['refreshToken']?.toString() ?? refreshToken;

      if (newAccessToken == null || newAccessToken.isEmpty) {
        return false;
      }
      if (_isLoggingOut) return false;

      await _storage.saveTokens(
        accessToken: newAccessToken,
        refreshToken: newRefreshToken,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<http.Response> _sendAuthorized(
    Future<http.Response> Function(String accessToken) request,
  ) async {
    var accessToken = await _storage.readAccessToken();

    // Proactive refresh if access token is absent or near expiration.
    if (accessToken == null ||
        accessToken.isEmpty ||
        JwtUtils.isExpired(accessToken, now: _clock())) {
      final refreshed = await refreshSession();
      if (!refreshed) {
        await _expireSession();
        throw SessionExpiredException();
      }
      accessToken = await _storage.readAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        await _expireSession();
        throw SessionExpiredException();
      }
    }

    final firstResponse = await _execute(() => request(accessToken!));
    if (firstResponse.statusCode != 401) {
      return firstResponse;
    }

    // Reactive single-flight refresh on 401 Unauthorized, then retry once.
    final refreshed = await refreshSession();
    if (!refreshed) {
      await _expireSession();
      throw SessionExpiredException();
    }

    final renewedToken = await _storage.readAccessToken();
    if (renewedToken == null || renewedToken.isEmpty) {
      await _expireSession();
      throw SessionExpiredException();
    }

    final retryResponse = await _execute(() => request(renewedToken));
    if (retryResponse.statusCode == 401) {
      await _expireSession();
      throw SessionExpiredException();
    }
    return retryResponse;
  }

  Future<void> _expireSession() async {
    await _storage.clearTokens();
    if (!_isLoggingOut) {
      onSessionExpired?.call();
    }
  }

  Future<http.Response> _execute(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on TimeoutException {
      throw NetworkException('Tiempo de espera agotado al conectar con el servidor');
    } on http.ClientException {
      throw NetworkException('No se pudo conectar con el servidor');
    }
  }

  dynamic _tryDecodeJson(String body) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  String _extractErrorMessage(http.Response response, String fallback) {
    final decoded = _tryDecodeJson(response.body);
    if (decoded is Map) {
      final msg = decoded['message'];
      if (msg is List && msg.isNotEmpty) {
        return msg.map((e) => e.toString()).join(', ');
      }
      if (msg != null && msg.toString().trim().isNotEmpty) {
        return msg.toString();
      }
    }
    return fallback;
  }

  dynamic _decodeAny(http.Response response) {
    if (response.statusCode >= 400) {
      throw ApiException(
        _extractErrorMessage(response, 'Error del servidor'),
        statusCode: response.statusCode,
      );
    }
    if (response.body.trim().isEmpty) return null;
    final decoded = _tryDecodeJson(response.body);
    if (decoded == null) {
      throw ApiException(
        'Respuesta inválida del servidor',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  Map<String, dynamic> _decodeMap(http.Response response) {
    if (response.statusCode >= 400) {
      throw ApiException(
        _extractErrorMessage(response, 'Error del servidor'),
        statusCode: response.statusCode,
      );
    }
    if (response.body.trim().isEmpty) return <String, dynamic>{};
    final decoded = _tryDecodeJson(response.body);
    if (decoded is! Map) {
      throw ApiException(
        'Respuesta inválida del servidor',
        statusCode: response.statusCode,
      );
    }
    return decoded.cast<String, dynamic>();
  }

  void dispose() {
    _client.close();
  }
}
