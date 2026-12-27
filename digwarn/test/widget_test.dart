import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digwarn/main.dart';
import 'package:digwarn/screens/ambulance_screen.dart';
import 'package:digwarn/screens/civilian_screen.dart';

void main() {
  testWidgets('Role select screen displays Civilian and Ambulance buttons', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const DigwarnApp());

    expect(find.text('Civilian'), findsOneWidget);
    expect(find.text('Ambulance'), findsOneWidget);
  });

  testWidgets('Ambulance screen displays GPS bar, search, dropdown, and tabs', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: AmbulanceScreen(enableLiveRouting: false)),
    );

    expect(find.text('Current GPS Location'), findsOneWidget);
    expect(find.text('Search nearby hospitals...'), findsOneWidget);
    expect(find.text('Live Sharing Off'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Nearby'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    await tester.tap(find.text('Nearby'));
    await tester.pump();
    expect(find.text('Nearby Hospitals'), findsOneWidget);
    expect(find.text('Mercy General Hospital'), findsOneWidget);
  });

  testWidgets('Civilian dashboard shows Emergency Alert only inside 300m zone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final alertController = StreamController<Map<String, dynamic>>(sync: true);
    addTearDown(alertController.close);

    await tester.pumpWidget(
      MaterialApp(
        home: CivilianScreen(
          autoConnect: false,
          initialAlertStream: alertController.stream,
        ),
      ),
    );

    // Default state: clean full map, no status card, no switcher, no alert banner
    expect(find.text('Your GPS Location'), findsOneWidget);
    expect(find.text('Alert Zone: 300 m'), findsOneWidget);
    expect(find.text('Emergency Alert!'), findsNothing);
    expect(find.text('Ambulance Status: Standby'), findsNothing);
    expect(find.text('450 m'), findsNothing);
    expect(find.text('240 m'), findsNothing);
    expect(find.text('Exited'), findsNothing);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Outside 300m zone (450 m): alert stays hidden
    alertController.add({
      'type': 'EV_NEARBY',
      'ambulance_id': 'amb_1',
      'distance_m': 450,
      'approaching': true,
    });
    await tester.pump();
    expect(find.text('Emergency Alert!'), findsNothing);

    // Inside 300m zone (240 m) & approaching: Emergency Alert appears
    alertController.add({
      'type': 'EV_NEARBY',
      'ambulance_id': 'amb_1',
      'distance_m': 240,
      'approaching': true,
    });
    await tester.pump();
    expect(find.text('Emergency Alert!'), findsOneWidget);

    // Dismiss button hides banner
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(find.text('Emergency Alert!'), findsNothing);

    // Clear event resets state cleanly
    alertController.add({
      'type': 'EV_CLEAR',
      'ambulance_id': 'amb_1',
      'distance_m': 600,
    });
    await tester.pump();
    expect(find.text('Emergency Alert!'), findsNothing);

    // Notifications tab shows logged event
    await tester.tap(find.text('Notifications'));
    await tester.pump();
    expect(find.text('Alert Log'), findsOneWidget);
    expect(find.text('AMB_1'), findsOneWidget);
  });
}
