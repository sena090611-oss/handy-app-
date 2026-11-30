import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';

/// In-memory [TokenStorage] used in web preview mode when no external backend
/// URL is configured.
class InMemoryTokenStorage implements TokenStorage {
  String? _access;
  String? _refresh;

  @override
  Future<String?> readAccessToken() async => _access;

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    _access = accessToken;
    _refresh = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    _access = null;
    _refresh = null;
  }
}

/// Stateful in-memory [http.BaseClient] that implements Handy's REST endpoints
/// so the real Flutter Web UI can be explored end-to-end across Cliente,
/// Trabajador, and Administrador without an external server.
class DemoHttpClient extends http.BaseClient {
  static const _cordobaMunicipios = <String>[
    'Montería',
    'Cereté',
    'Sahagún',
    'Lorica',
    'Montelíbano',
    'Planeta Rica',
    'Tierralta',
    'Chinú',
    'Ciénaga de Oro',
    'San Pelayo',
    'Ayapel',
    'Buenavista',
    'Canalete',
    'Chimá',
    'Cotorra',
    'La Apartada',
    'Los Córdobas',
    'Momil',
    'Moñitos',
    'Pueblo Nuevo',
    'Puerto Escondido',
    'Puerto Libertador',
    'Purísima',
    'San Andrés de Sotavento',
    'San Antero',
    'San Bernardo del Viento',
    'San Carlos',
    'San José de Uré',
    'Tuchín',
    'Valencia',
  ];

  late final List<Map<String, dynamic>> _municipios;
  late final List<Map<String, dynamic>> _portafolio;
  late final List<Map<String, dynamic>> _zonas;
  late final List<Map<String, dynamic>> _users;
  late final List<Map<String, dynamic>> _trabajadores;
  late final List<Map<String, dynamic>> _solicitudes;
  late final List<Map<String, dynamic>> _incidentes;
  late final List<Map<String, dynamic>> _notificaciones;

  final Map<String, Map<String, dynamic>> _refreshSessions = {};

  DemoHttpClient() {
    _municipios = List.generate(
      _cordobaMunicipios.length,
      (i) => {'id': i + 1, 'nombre': _cordobaMunicipios[i]},
    );

    _portafolio = [
      {
        'id': 1,
        'nombreOficio': 'Plomería',
        'categoria': 'Mantenimiento del hogar',
        'fechaHora': '2026-11-20',
        'estado': 'activo',
        'descripcion': 'Reparación de fugas, tuberías, griferías y desagües.',
      },
      {
        'id': 2,
        'nombreOficio': 'Electricidad',
        'categoria': 'Instalaciones',
        'fechaHora': '2026-11-20',
        'estado': 'activo',
        'descripcion': 'Tomas, tableros eléctricos, iluminación y diagnóstico.',
      },
      {
        'id': 3,
        'nombreOficio': 'Carpintería',
        'categoria': 'Mobiliario y madera',
        'fechaHora': '2026-11-21',
        'estado': 'activo',
        'descripcion': 'Puertas, closets, repisas y restauración de muebles.',
      },
      {
        'id': 4,
        'nombreOficio': 'Cerrajería',
        'categoria': 'Seguridad',
        'fechaHora': '2026-11-21',
        'estado': 'activo',
        'descripcion': 'Apertura de puertas, cambio de guardas y chapas.',
      },
      {
        'id': 5,
        'nombreOficio': 'Pintura',
        'categoria': 'Acabados',
        'fechaHora': '2026-11-22',
        'estado': 'activo',
        'descripcion': 'Pintura interior, exterior, estuco y resanes.',
      },
    ];

    _zonas = [
      {
        'id': 1,
        'nombre': 'La Castellana',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 2,
        'nombre': 'El Recreo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 3,
        'nombre': 'Centro Histórico',
        'municipio': {'id': 2, 'nombre': 'Cereté'},
      },
      {
        'id': 4,
        'nombre': 'San Roque',
        'municipio': {'id': 3, 'nombre': 'Sahagún'},
      },
    ];

    _users = [
      {
        'id': 1,
        'fullName': 'Carlos Méndez',
        'email': 'admin@handy.co',
        'role': 'admin',
        'isActive': 'activo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 2,
        'fullName': 'María Gómez',
        'email': 'maria@handy.co',
        'role': 'cliente',
        'isActive': 'activo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 3,
        'fullName': 'Luis Fernando Pérez',
        'email': 'luis.plomero@handy.co',
        'role': 'trabajador',
        'isActive': 'activo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 4,
        'fullName': 'Andrés Felipe Ramos',
        'email': 'andres.elec@handy.co',
        'role': 'trabajador',
        'isActive': 'pendiente',
        'municipio': {'id': 3, 'nombre': 'Sahagún'},
      },
      {
        'id': 5,
        'fullName': 'Sofía Martínez',
        'email': 'sofia.pintura@handy.co',
        'role': 'trabajador',
        'isActive': 'pendiente',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      },
      {
        'id': 6,
        'fullName': 'Jorge Iván Salgado',
        'email': 'jorge.salgado@correo.co',
        'role': 'cliente',
        'isActive': 'suspendido',
        'municipio': {'id': 2, 'nombre': 'Cereté'},
      },
    ];

    _trabajadores = [
      {
        'id': 1,
        'userId': 3,
        'nombre': 'Luis Fernando Pérez',
        'ocupacion': 'Plomería',
        'descripcion':
            'Especialista en tuberías, fugas, griferías y gasodomésticos.',
        'calificacionPromedio': '4.9',
        'estado': 'ACTIVO',
        'disponible': true,
        'municipioId': 1,
        'user': {
          'id': 3,
          'fullName': 'Luis Fernando Pérez',
          'email': 'luis.plomero@handy.co',
        },
      },
      {
        'id': 2,
        'userId': 7,
        'nombre': 'Diana Carolina Ortiz',
        'ocupacion': 'Electricidad',
        'descripcion':
            'Instalaciones residenciales, tableros, luminarias y diagnóstico.',
        'calificacionPromedio': '4.8',
        'estado': 'ACTIVO',
        'disponible': true,
        'municipioId': 1,
      },
      {
        'id': 3,
        'userId': 8,
        'nombre': 'Héctor Julio Navarro',
        'ocupacion': 'Carpintería',
        'descripcion':
            'Puertas, closets a medida, bisagras y restauración en madera.',
        'calificacionPromedio': '5.0',
        'estado': 'ACTIVO',
        'disponible': true,
        'municipioId': 2,
      },
      {
        'id': 4,
        'userId': 9,
        'nombre': 'Camilo Andrés Díaz',
        'ocupacion': 'Cerrajería',
        'descripcion':
            'Apertura de emergencia 24/7, guardas y cerraduras de seguridad.',
        'calificacionPromedio': '4.7',
        'estado': 'ACTIVO',
        'disponible': false,
        'municipioId': 1,
      },
      {
        'id': 5,
        'userId': 4,
        'nombre': 'Andrés Felipe Ramos',
        'ocupacion': 'Electricidad',
        'descripcion':
            'Mantenimiento preventivo y reparación de cortos circuitos.',
        'calificacionPromedio': '4.6',
        'estado': 'PENDIENTE',
        'disponible': true,
        'municipioId': 3,
      },
      {
        'id': 6,
        'userId': 5,
        'nombre': 'Sofía Martínez',
        'ocupacion': 'Pintura',
        'descripcion':
            'Acabados interiores, exteriores, estuco veneciano y resanes.',
        'calificacionPromedio': '4.9',
        'estado': 'PENDIENTE',
        'disponible': true,
        'municipioId': 1,
      },
    ];

    _solicitudes = [
      {
        'id': 101,
        'oficio': 'Plomería',
        'descripcion': 'Reparar fuga en la tubería del lavaplatos de la cocina',
        'direccion': 'Calle 25 # 10-15, La Castellana',
        'estado': 'En proceso',
        'id_municipio': 1,
        'trabajadorId': 1,
        'trabajadorNombre': 'Luis Fernando Pérez',
      },
      {
        'id': 102,
        'oficio': 'Electricidad',
        'descripcion': 'Instalación de dos tomas dobles y revisión de breker',
        'direccion': 'Carrera 8 # 41-22, El Recreo',
        'estado': 'Pendiente',
        'id_municipio': 1,
        'trabajadorId': null,
        'trabajadorNombre': null,
      },
      {
        'id': 103,
        'oficio': 'Carpintería',
        'descripcion': 'Ajuste de bisagras en puerta principal de madera',
        'direccion': 'Calle 14 # 5-30, Centro',
        'estado': 'Completada',
        'id_municipio': 2,
        'trabajadorId': 3,
        'trabajadorNombre': 'Héctor Julio Navarro',
      },
    ];

    _incidentes = [
      {
        'id': 21,
        'solicitudId': 101,
        'estado': 'Abierto',
        'descripcion': 'Retraso de 40 minutos en la llegada al servicio #101',
      },
      {
        'id': 22,
        'solicitudId': 102,
        'estado': 'En revisión',
        'descripcion': 'Solicitud de ajuste en presupuesto de materiales',
      },
    ];

    _notificaciones = [
      {
        'id': 1,
        'titulo': 'Técnico en camino',
        'mensaje':
            'Luis Fernando Pérez aceptó tu solicitud de plomería en Montería.',
        'leida': false,
      },
      {
        'id': 2,
        'titulo': 'Bienvenido a Handy Córdoba',
        'mensaje':
            'Explora profesionales verificados en los 30 municipios del departamento.',
        'leida': false,
      },
    ];
  }

  /// Issues a valid JWT session pair for quick role switching in preview mode.
  Map<String, dynamic> issueSessionForRole(String role) {
    final user = _users.firstWhere(
      (u) => u['role'] == role,
      orElse: () => _users[1],
    );
    final tokens = _mintTokens(user);
    return {
      'user': Map<String, dynamic>.from(user),
      'token': tokens['token'],
      'refreshToken': tokens['refreshToken'],
    };
  }

  Map<String, String> _mintTokens(Map<String, dynamic> user) {
    final exp =
        DateTime.now().toUtc().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/
            1000;
    final header = base64Url
        .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
        .replaceAll('=', '');
    final payload = base64Url
        .encode(utf8.encode(jsonEncode({
          'sub': user['id'],
          'email': user['email'],
          'role': user['role'],
          'exp': exp,
        })))
        .replaceAll('=', '');
    final accessToken = '$header.$payload.preview_sig';
    final refreshToken =
        'refresh_${user['id']}_${DateTime.now().microsecondsSinceEpoch}';
    _refreshSessions[refreshToken] = Map<String, dynamic>.from(user);
    return {'token': accessToken, 'refreshToken': refreshToken};
  }

  Map<String, dynamic>? _userFromAuthHeader(Map<String, String> headers) {
    final auth = headers['Authorization'] ?? headers['authorization'];
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    final token = auth.substring(7).trim();
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload =
          jsonDecode(utf8.decode(base64Url.decode(normalized))) as Map;
      final sub = payload['sub'];
      final email = payload['email']?.toString().toLowerCase();
      for (final u in _users) {
        if (u['id'] == sub ||
            (email != null && u['email']?.toString().toLowerCase() == email)) {
          return u;
        }
      }
      return {
        'id': sub ?? 99,
        'fullName': email?.split('@').first ?? 'Usuario',
        'email': email ?? 'usuario@handy.co',
        'role': payload['role']?.toString() ?? 'cliente',
        'isActive': 'activo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      };
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _workerForUser(Map<String, dynamic>? user) {
    final userId = user?['id'];
    final name = user?['fullName']?.toString().toLowerCase();
    for (final t in _trabajadores) {
      if (t['userId'] == userId ||
          (name != null && t['nombre']?.toString().toLowerCase() == name)) {
        return t;
      }
    }
    return _trabajadores.first;
  }

  int _nextId(List<Map<String, dynamic>> items, {int minBase = 0}) {
    var maxId = minBase;
    for (final item in items) {
      final id = item['id'];
      if (id is int && id > maxId) maxId = id;
    }
    return maxId + 1;
  }

  void _pushNotification(String titulo, String mensaje) {
    _notificaciones.insert(0, {
      'id': _nextId(_notificaciones),
      'titulo': titulo,
      'mensaje': mensaje,
      'leida': false,
    });
  }

  http.StreamedResponse _json(int status, dynamic body) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream<List<int>>.value(bytes),
      status,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final method = request.method.toUpperCase();
    final path = request.url.path;
    final bodyStr = request is http.Request ? request.body : '';
    Map<String, dynamic> body = {};
    if (bodyStr.trim().isNotEmpty) {
      final decoded = jsonDecode(bodyStr);
      if (decoded is Map) {
        body = decoded.cast<String, dynamic>();
      }
    }

    // Public endpoints
    if (method == 'GET' && path == '/municipio') {
      return _json(200, _municipios);
    }

    if (method == 'POST' && path == '/auth/login') {
      final email = body['email']?.toString().trim().toLowerCase() ?? '';
      if (email.isEmpty) {
        return _json(400, {'message': 'Correo inválido'});
      }
      Map<String, dynamic>? matched;
      for (final u in _users) {
        if (u['email']?.toString().toLowerCase() == email) {
          matched = u;
          break;
        }
      }
      matched ??= {
        'id': _nextId(_users),
        'fullName': email.split('@').first,
        'email': email,
        'role': email.contains('admin')
            ? 'admin'
            : (email.contains('plomero') || email.contains('trabajador'))
                ? 'trabajador'
                : 'cliente',
        'isActive': 'activo',
        'municipio': {'id': 1, 'nombre': 'Montería'},
      };
      final tokens = _mintTokens(matched);
      return _json(200, {
        'token': tokens['token'],
        'refreshToken': tokens['refreshToken'],
        'user': matched,
      });
    }

    if (method == 'POST' && path == '/auth/register') {
      final email = body['email']?.toString().trim() ?? '';
      final fullName =
          (body['fullName'] ?? body['nombre'] ?? 'Nuevo usuario').toString();
      final role = body['role']?.toString() ?? 'cliente';
      final munId = body['id_municipio'] as int? ?? 1;
      final mun = _municipios.firstWhere(
        (m) => m['id'] == munId,
        orElse: () => _municipios.first,
      );
      final userId = _nextId(_users);
      final newUser = {
        'id': userId,
        'fullName': fullName,
        'email': email,
        'role': role,
        'isActive': role == 'trabajador' ? 'pendiente' : 'activo',
        'municipio': mun,
      };
      _users.insert(0, newUser);
      if (role == 'trabajador') {
        _trabajadores.insert(0, {
          'id': _nextId(_trabajadores),
          'userId': userId,
          'nombre': fullName,
          'ocupacion': 'Servicios generales',
          'descripcion': 'Profesional registrado en Handy Córdoba.',
          'calificacionPromedio': '5.0',
          'estado': 'PENDIENTE',
          'disponible': true,
          'municipioId': munId,
        });
      }
      return _json(201, {
        'message': role == 'trabajador'
            ? 'Registro enviado. Pendiente de aprobación del administrador.'
            : 'Cuenta creada correctamente. Ya puedes iniciar sesión.',
        'user': newUser,
      });
    }

    if (method == 'POST' && path == '/auth/refresh') {
      final refreshToken = body['refreshToken']?.toString() ?? '';
      final sessionUser = _refreshSessions.remove(refreshToken);
      if (sessionUser == null) {
        return _json(401, {'message': 'Refresh token inválido'});
      }
      final tokens = _mintTokens(sessionUser);
      return _json(200, tokens);
    }

    if (method == 'POST' && path == '/auth/logout') {
      final refreshToken = body['refreshToken']?.toString();
      if (refreshToken != null) {
        _refreshSessions.remove(refreshToken);
      }
      return _json(200, {'ok': true});
    }

    // Authenticated endpoints
    final currentUser = _userFromAuthHeader(request.headers);
    if (currentUser == null) {
      return _json(401, {'message': 'No autorizado'});
    }

    if (method == 'GET' && path == '/auth/profile') {
      return _json(200, {'user': currentUser});
    }

    // Catalogs
    if (method == 'POST' && path == '/municipio') {
      final nombre = body['nombre']?.toString().trim() ?? '';
      final created = {'id': _nextId(_municipios), 'nombre': nombre};
      _municipios.add(created);
      return _json(201, created);
    }

    if (method == 'GET' && path == '/portafolio') {
      return _json(200, _portafolio);
    }
    if (method == 'POST' && path == '/portafolio') {
      final created = {
        'id': _nextId(_portafolio),
        'nombreOficio': body['nombreOficio']?.toString() ?? '',
        'categoria': body['categoria']?.toString() ?? '',
        'fechaHora': body['fechaHora']?.toString() ?? '',
        'estado': body['estado']?.toString() ?? 'activo',
        'descripcion': body['descripcion']?.toString() ?? '',
      };
      _portafolio.add(created);
      return _json(201, created);
    }
    if (method == 'DELETE' && path.startsWith('/portafolio/')) {
      final id = int.tryParse(path.split('/').last);
      _portafolio.removeWhere((p) => p['id'] == id);
      return _json(200, {'ok': true});
    }

    if (method == 'GET' && path == '/zona') {
      return _json(200, _zonas);
    }
    if (method == 'POST' && path == '/zona') {
      final munId = body['municipioId'] as int? ?? 1;
      final mun = _municipios.firstWhere(
        (m) => m['id'] == munId,
        orElse: () => _municipios.first,
      );
      final created = {
        'id': _nextId(_zonas),
        'nombre': body['nombre']?.toString() ?? '',
        'municipio': mun,
      };
      _zonas.add(created);
      return _json(201, created);
    }
    if (method == 'DELETE' && path.startsWith('/zona/')) {
      final id = int.tryParse(path.split('/').last);
      _zonas.removeWhere((z) => z['id'] == id);
      return _json(200, {'ok': true});
    }

    // Users
    if (method == 'GET' && path == '/users') {
      return _json(200, _users);
    }
    if (method == 'PATCH' && path.startsWith('/users/')) {
      final id = int.tryParse(path.split('/').last);
      final idx = _users.indexWhere((u) => u['id'] == id);
      if (idx == -1) return _json(404, {'message': 'Usuario no encontrado'});
      if (body.containsKey('isActive')) {
        _users[idx]['isActive'] = body['isActive'];
      }
      return _json(200, _users[idx]);
    }
    if (method == 'DELETE' && path.startsWith('/users/')) {
      final id = int.tryParse(path.split('/').last);
      _users.removeWhere((u) => u['id'] == id);
      return _json(200, {'ok': true});
    }

    // Trabajadores
    if (method == 'GET' &&
        (path == '/trabajadores' || path == '/trabajadores/buscar')) {
      return _json(200, _trabajadores);
    }
    if (method == 'GET' && path == '/trabajadores/me') {
      return _json(200, _workerForUser(currentUser));
    }
    if (method == 'PATCH' && path.startsWith('/trabajadores/')) {
      final segments = path.split('/').where((s) => s.isNotEmpty).toList();
      final target = segments.length >= 2 && segments[1] == 'me'
          ? _workerForUser(currentUser)
          : _trabajadores.firstWhere(
              (t) => t['id'] == int.tryParse(segments[1]),
              orElse: () => _trabajadores.first,
            );
      if (segments.length == 3 && segments[2] == 'estado') {
        target['estado'] = body['estado']?.toString() ?? target['estado'];
      } else if (segments.length == 3 && segments[2] == 'disponibilidad') {
        if (body['disponible'] is bool) {
          target['disponible'] = body['disponible'];
        }
      } else {
        if (body['ocupacion'] != null) target['ocupacion'] = body['ocupacion'];
        if (body['descripcion'] != null) {
          target['descripcion'] = body['descripcion'];
        }
      }
      return _json(200, target);
    }

    // Solicitudes
    if (method == 'GET' &&
        (path == '/solicitudes' || path == '/solicitudes/mias')) {
      return _json(200, _solicitudes);
    }
    if (method == 'GET' && path == '/solicitudes/disponibles') {
      final open = _solicitudes.where((s) {
        final estado = s['estado']?.toString().toLowerCase() ?? '';
        return s['trabajadorId'] == null &&
            (estado == 'pendiente' || estado == 'abierta' || estado.isEmpty);
      }).toList();
      return _json(200, open);
    }
    if (method == 'GET' && path == '/solicitudes/trabajador') {
      final worker = _workerForUser(currentUser);
      final mine =
          _solicitudes.where((s) => s['trabajadorId'] == worker['id']).toList();
      return _json(200, mine);
    }
    if (method == 'POST' && path == '/solicitudes') {
      final workerId = body['trabajadorId'] as int?;
      Map<String, dynamic>? assignedWorker;
      if (workerId != null) {
        for (final t in _trabajadores) {
          if (t['id'] == workerId) {
            assignedWorker = t;
            break;
          }
        }
      }
      final created = {
        'id': _nextId(_solicitudes, minBase: 100),
        'oficio': body['oficio']?.toString() ?? 'General',
        'descripcion': body['descripcion']?.toString() ?? '',
        'direccion': body['direccion']?.toString() ?? '',
        'estado': assignedWorker != null ? 'En proceso' : 'Pendiente',
        'id_municipio': body['id_municipio'] ?? 1,
        'trabajadorId': assignedWorker?['id'],
        'trabajadorNombre': assignedWorker?['nombre'],
      };
      _solicitudes.insert(0, created);
      if (assignedWorker != null) {
        _pushNotification(
          'Solicitud enviada al técnico',
          'Tu solicitud #${created['id']} fue asignada a ${assignedWorker['nombre']}.',
        );
      }
      return _json(201, created);
    }
    if (method == 'PATCH' && path.startsWith('/solicitudes/')) {
      final segments = path.split('/').where((s) => s.isNotEmpty).toList();
      final id = int.tryParse(segments[1]);
      final idx = _solicitudes.indexWhere((s) => s['id'] == id);
      if (idx == -1) return _json(404, {'message': 'Solicitud no encontrada'});
      final sol = _solicitudes[idx];
      final action = segments.length >= 3 ? segments[2] : '';

      if (action == 'aceptar') {
        final worker = _workerForUser(currentUser);
        sol['estado'] = 'En proceso';
        sol['trabajadorId'] = worker['id'];
        sol['trabajadorNombre'] = worker['nombre'];
        _pushNotification(
          'Solicitud aceptada',
          '${worker['nombre']} aceptó tu solicitud #${sol['id']}.',
        );
      } else if (action == 'asignar') {
        final workerId = body['trabajadorId'] as int?;
        final worker = _trabajadores.firstWhere(
          (t) => t['id'] == workerId,
          orElse: () => _trabajadores.first,
        );
        sol['trabajadorId'] = worker['id'];
        sol['trabajadorNombre'] = worker['nombre'];
        sol['estado'] = 'En proceso';
        _pushNotification(
          'Técnico asignado',
          '${worker['nombre']} fue asignado a tu solicitud #${sol['id']}.',
        );
      } else if (action == 'estado') {
        final newEstado = body['estado']?.toString() ?? sol['estado'];
        sol['estado'] = newEstado;
        if (newEstado.toString().toLowerCase() == 'completada') {
          _pushNotification(
            'Servicio completado',
            'Tu solicitud #${sol['id']} fue completada. Ya puedes calificar el servicio.',
          );
        }
      }
      return _json(200, sol);
    }

    // Calificaciones
    if (method == 'POST' && path == '/calificaciones') {
      final solId = body['solicitudId'] as int?;
      final score = (body['puntuacion'] as num?)?.toDouble() ?? 5.0;
      final idx = _solicitudes.indexWhere((s) => s['id'] == solId);
      if (idx != -1) {
        final sol = _solicitudes[idx];
        sol['calificacion'] = score.round();
        final workerId = sol['trabajadorId'];
        if (workerId != null) {
          for (final t in _trabajadores) {
            if (t['id'] == workerId) {
              final current =
                  double.tryParse(t['calificacionPromedio']?.toString() ?? '') ??
                      5.0;
              t['calificacionPromedio'] =
                  ((current * 4 + score.clamp(1.0, 5.0)) / 5)
                      .toStringAsFixed(1);
              break;
            }
          }
        }
      }
      return _json(201, {'ok': true});
    }

    // Incidentes
    if (method == 'GET' && path == '/reporte-incidente') {
      return _json(200, _incidentes);
    }
    if (method == 'POST' && path == '/reporte-incidente') {
      final solId = body['solicitudId'];
      final desc = (body['descripcion'] ?? body['motivo'] ?? '').toString();
      final created = {
        'id': _nextId(_incidentes, minBase: 20),
        'solicitudId': solId,
        'estado': 'Abierto',
        'descripcion': solId != null ? 'Solicitud #$solId: $desc' : desc,
      };
      _incidentes.insert(0, created);
      return _json(201, created);
    }
    if (method == 'PATCH' && path.startsWith('/reporte-incidente/')) {
      final id = int.tryParse(path.split('/').last);
      final idx = _incidentes.indexWhere((i) => i['id'] == id);
      if (idx == -1) return _json(404, {'message': 'Incidente no encontrado'});
      if (body['estado'] != null) {
        _incidentes[idx]['estado'] = body['estado'].toString();
      }
      return _json(200, _incidentes[idx]);
    }

    // Notificaciones
    if (method == 'GET' && path == '/notificaciones') {
      return _json(200, _notificaciones);
    }
    if (method == 'GET' && path == '/notificaciones/no-leidas/conteo') {
      final unread = _notificaciones.where((n) => n['leida'] != true).length;
      return _json(200, {'total': unread});
    }
    if (method == 'PATCH' && path == '/notificaciones/leer-todas') {
      for (final n in _notificaciones) {
        n['leida'] = true;
      }
      return _json(200, {'ok': true});
    }

    return _json(404, {'message': 'Ruta no encontrada: $method $path'});
  }
}
