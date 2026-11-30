import 'package:flutter_test/flutter_test.dart';
import 'package:handy_app/api_service.dart';
import 'package:handy_app/demo_http_client.dart';

void main() {
  group('DemoHttpClient unified 3-way workflows', () {
    test('client creates solicitud, worker accepts & completes, client rates', () async {
      final demo = DemoHttpClient();
      final storage = InMemoryTokenStorage();
      final api = ApiService(
        baseUrl: 'https://preview.handy.co',
        client: demo,
        storage: storage,
      );

      // 1. Load 30 Córdoba municipios
      final municipios = await api.municipios();
      expect(municipios.length, 30);
      expect(municipios.first['nombre'], 'Montería');

      // 2. Client logs in and creates an open solicitud
      final clientLogin = await api.login('maria@handy.co', 'Secret123');
      await api.saveTokens(
        clientLogin['token'] as String,
        clientLogin['refreshToken'] as String,
      );
      final created = await api.postAuth('/solicitudes', {
        'oficio': 'Plomería',
        'descripcion': 'Instalar llave de paso en patio',
        'direccion': 'Calle 30 # 12-40',
        'id_municipio': 1,
      }) as Map<String, dynamic>;
      final solId = created['id'] as int;
      expect(created['estado'], 'Pendiente');

      // 3. Worker logs in, sees the open solicitud, accepts and completes it
      final workerLogin = await api.login('luis.plomero@handy.co', 'Secret123');
      await api.saveTokens(
        workerLogin['token'] as String,
        workerLogin['refreshToken'] as String,
      );
      final disponibles = await api.getAuth('/solicitudes/disponibles') as List;
      expect(disponibles.any((s) => (s as Map)['id'] == solId), isTrue);

      await api.patchAuth('/solicitudes/$solId/aceptar', {});
      final misTrabajos = await api.getAuth('/solicitudes/trabajador') as List;
      expect(misTrabajos.any((s) => (s as Map)['id'] == solId), isTrue);

      await api.patchAuth('/solicitudes/$solId/estado', {'estado': 'Completada'});

      // 4. Client logs back in, sees unread notification and rates 5 stars
      final clientSession = demo.issueSessionForRole('cliente');
      await api.saveTokens(
        clientSession['token'] as String,
        clientSession['refreshToken'] as String,
      );
      final unread = await api.getAuth('/notificaciones/no-leidas/conteo') as Map;
      expect((unread['total'] as int) >= 1, isTrue);

      await api.postAuth('/calificaciones', {
        'solicitudId': solId,
        'puntuacion': 5,
        'comentario': 'Excelente trabajo',
      });
      await api.patchAuth('/notificaciones/leer-todas', {});
      final unreadAfter =
          await api.getAuth('/notificaciones/no-leidas/conteo') as Map;
      expect(unreadAfter['total'], 0);

      // 5. Admin assigns/resolves an incident and logs out cleanly
      final adminSession = demo.issueSessionForRole('admin');
      await api.saveTokens(
        adminSession['token'] as String,
        adminSession['refreshToken'] as String,
      );
      await api.patchAuth('/reporte-incidente/21', {'estado': 'Resuelto'});
      final incidentes = await api.getAuth('/reporte-incidente') as List;
      final resolved = incidentes
          .cast<Map>()
          .firstWhere((item) => item['id'] == 21);
      expect(resolved['estado'], 'Resuelto');

      await api.logout();
      expect(await api.hasSession(), isFalse);
      api.dispose();
    });
  });
}
