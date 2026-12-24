import 'package:flutter_test/flutter_test.dart';
import 'package:digwarn/main.dart';

void main() {
  testWidgets('Role select screen displays Civilian and Ambulance buttons', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DigwarnApp());

    expect(find.text('Civilian'), findsOneWidget);
    expect(find.text('Ambulance'), findsOneWidget);
  });
}
