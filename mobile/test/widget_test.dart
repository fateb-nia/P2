import 'package:flutter_test/flutter_test.dart';
import 'package:biblioteca_nia/main.dart';

void main() {
  testWidgets('Renderiza tela inicial de teste', (WidgetTester tester) async {
    await tester.pumpWidget(const BibliotecaNiaApp());
    expect(find.text('Biblioteca Virtual NIA'), findsOneWidget);
  });
}