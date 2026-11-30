import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:handy_app/main.dart';

void main() {
  testWidgets('Muestra los controles de autenticacion', (tester) async {
    await tester.pumpWidget(const HandyApp());

    expect(find.bySemanticsLabel('Handy'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsNWidgets(2));
    expect(find.text('Registrarse'), findsOneWidget);
    expect(find.text('Correo electrónico'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
  });

  testWidgets('PreviewFrameShell alterna entre Cliente, Trabajador, Admin y Login',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const HandyApp(enablePreviewFrame: true));
    await tester.pumpAndSettle();

    expect(find.text('Inicio / Login'), findsOneWidget);
    expect(find.text('Vista Cliente'), findsOneWidget);
    expect(find.text('Vista Trabajador'), findsOneWidget);
    expect(find.text('Vista Administrador'), findsOneWidget);

    await tester.tap(find.text('Vista Cliente'));
    await tester.pumpAndSettle();
    expect(find.text('Oficios disponibles'), findsOneWidget);

    await tester.tap(find.text('Vista Trabajador'));
    await tester.pumpAndSettle();
    expect(find.text('Disponible para solicitudes'), findsOneWidget);

    await tester.tap(find.text('Vista Administrador'));
    await tester.pumpAndSettle();
    expect(find.text('Panel Administrador'), findsOneWidget);

    await tester.tap(find.text('Inicio / Login'));
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsNWidgets(2));
  });
}
