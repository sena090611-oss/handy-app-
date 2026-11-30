import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:handy_app/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class InMemoryTokenStorage implements TokenStorage {
  String? accessToken;
  String? refreshToken;

  InMemoryTokenStorage({this.accessToken, this.refreshToken});

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    accessToken = null;
    refreshToken = null;
  }
}

String _makeJwt({required DateTime exp}) {
  final header = base64Url.encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})));
  final payload = base64Url.encode(
    utf8.encode(jsonEncode({'sub': 1, 'exp': exp.toUtc().millisecondsSinceEpoch ~/ 1000})),
  );
  return '$header.$payload.sig';
}

void main() {
  group('ApiService URL security', () {
    test('rejects cleartext HTTP when allowInsecureHttp is false', () {
      expect(
        () => ApiService(
          baseUrl: 'http://10.3.83.188:3001',
          allowInsecureHttp: false,
          storage: InMemoryTokenStorage(),
        ),
        throwsArgumentError,
      );
    });

    test('accepts HTTPS and strips trailing slashes', () {
      final api = ApiService(
        baseUrl: 'https://api.handy.co///',
        allowInsecureHttp: false,
        storage: InMemoryTokenStorage(),
      );
      expect(api.baseUrl, 'https://api.handy.co');
      api.dispose();
    });
  });

  group('JwtUtils', () {
    test('detects expired and near-expiry JWTs while accepting valid ones', () {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
      final expired = _makeJwt(exp: now.subtract(const Duration(seconds: 5)));
      final nearExpiry = _makeJwt(exp: now.add(const Duration(seconds: 15)));
      final valid = _makeJwt(exp: now.add(const Duration(minutes: 10)));

      expect(JwtUtils.isExpired(expired, now: now), isTrue);
      expect(JwtUtils.isExpired(nearExpiry, now: now), isTrue);
      expect(JwtUtils.isExpired(valid, now: now), isFalse);
      expect(JwtUtils.isExpired('opaque-token', now: now), isFalse);
    });
  });

  group('Automatic JWT refresh', () {
    test('proactively refreshes expired JWT before calling protected endpoint', () async {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
      final expiredToken = _makeJwt(exp: now.subtract(const Duration(minutes: 1)));
      final freshToken = _makeJwt(exp: now.add(const Duration(minutes: 15)));

      final storage = InMemoryTokenStorage(
        accessToken: expiredToken,
        refreshToken: 'refresh-old',
      );
      final calls = <String>[];

      final client = MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.url.path == '/auth/refresh') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['refreshToken'], 'refresh-old');
          return http.Response(
            jsonEncode({'token': freshToken, 'refreshToken': 'refresh-new'}),
            200,
          );
        }
        if (request.url.path == '/auth/profile') {
          expect(request.headers['Authorization'], 'Bearer $freshToken');
          return http.Response(
            jsonEncode({'user': {'id': 1, 'role': 'cliente'}}),
            200,
          );
        }
        return http.Response('Not found', 404);
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
        clock: () => now,
      );

      final result = await api.profile();
      expect(result['user']['id'], 1);
      expect(calls, ['POST /auth/refresh', 'GET /auth/profile']);
      expect(storage.accessToken, freshToken);
      expect(storage.refreshToken, 'refresh-new');
      api.dispose();
    });

    test('concurrent 401 responses share a single /auth/refresh call', () async {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
      final initialToken = _makeJwt(exp: now.add(const Duration(minutes: 10)));
      final renewedToken = _makeJwt(exp: now.add(const Duration(minutes: 30)));
      final storage = InMemoryTokenStorage(
        accessToken: initialToken,
        refreshToken: 'refresh-1',
      );

      var refreshCount = 0;

      final client = MockClient((request) async {
        if (request.url.path == '/auth/refresh') {
          refreshCount++;
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return http.Response(
            jsonEncode({'accessToken': renewedToken, 'refreshToken': 'refresh-2'}),
            200,
          );
        }
        if (request.headers['Authorization'] == 'Bearer $initialToken') {
          return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
        }
        expect(request.headers['Authorization'], 'Bearer $renewedToken');
        return http.Response(jsonEncode([{'path': request.url.path}]), 200);
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
        clock: () => now,
      );

      final results = await Future.wait([
        api.getAuth('/users'),
        api.getAuth('/trabajadores'),
        api.getAuth('/solicitudes'),
        api.getAuth('/zona'),
        api.getAuth('/portafolio'),
      ]);

      expect(refreshCount, 1);
      expect(results.length, 5);
      expect(storage.accessToken, renewedToken);
      expect(storage.refreshToken, 'refresh-2');
      api.dispose();
    });

    test('clears tokens and triggers onSessionExpired when refresh fails', () async {
      final now = DateTime.utc(2026, 11, 30, 12, 0, 0);
      final initialToken = _makeJwt(exp: now.add(const Duration(minutes: 10)));
      final storage = InMemoryTokenStorage(
        accessToken: initialToken,
        refreshToken: 'revoked-refresh',
      );
      var expiredCallbacks = 0;

      final client = MockClient((request) async {
        if (request.url.path == '/auth/refresh') {
          return http.Response(jsonEncode({'message': 'Token revocado'}), 401);
        }
        return http.Response(jsonEncode({'message': 'Unauthorized'}), 401);
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
        clock: () => now,
        onSessionExpired: () => expiredCallbacks++,
      );

      await expectLater(api.getAuth('/users'), throwsA(isA<SessionExpiredException>()));
      expect(storage.accessToken, isNull);
      expect(storage.refreshToken, isNull);
      expect(expiredCallbacks, 1);
      api.dispose();
    });
  });

  group('Logout and error resilience', () {
    test('logout sends Authorization + refreshToken and clears local storage', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'access-123',
        refreshToken: 'refresh-456',
      );
      var logoutCalled = false;

      final client = MockClient((request) async {
        expect(request.url.path, '/auth/logout');
        expect(request.headers['Authorization'], 'Bearer access-123');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['refreshToken'], 'refresh-456');
        logoutCalled = true;
        return http.Response('', 204);
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
      );

      await api.logout();
      expect(logoutCalled, isTrue);
      expect(storage.accessToken, isNull);
      expect(storage.refreshToken, isNull);
      api.dispose();
    });

    test('logout still clears local tokens even if server is unreachable', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'access-123',
        refreshToken: 'refresh-456',
      );

      final client = MockClient((_) async {
        throw http.ClientException('No internet');
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
      );

      await api.logout();
      expect(storage.accessToken, isNull);
      expect(storage.refreshToken, isNull);
      api.dispose();
    });

    test('handles non-JSON 502 error response cleanly as ApiException', () async {
      final storage = InMemoryTokenStorage(
        accessToken: 'opaque-valid',
        refreshToken: 'refresh-1',
      );

      final client = MockClient((_) async {
        return http.Response('<html>502 Bad Gateway</html>', 502);
      });

      final api = ApiService(
        baseUrl: 'https://api.handy.co',
        allowInsecureHttp: false,
        client: client,
        storage: storage,
      );

      await expectLater(api.getAuth('/users'), throwsA(isA<ApiException>()));
      api.dispose();
    });
  });
}
