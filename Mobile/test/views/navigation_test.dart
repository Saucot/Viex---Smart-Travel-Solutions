import 'package:flutter_test/flutter_test.dart';
import 'package:viex/main.dart';

void main() {
  testWidgets('La bienvenida permite abrir el registro', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Descubre experiencias auténticas cerca de ti'), findsOneWidget);
    await tester.tap(find.text('Crear Cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Nombre Completo'), findsOneWidget);
    expect(find.text('Correo Electrónico'), findsOneWidget);
  });

  testWidgets('Inicio de sesión no promete autenticación real', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Iniciar Sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Validar formulario (sin autenticar)'), findsOneWidget);
  });
}
