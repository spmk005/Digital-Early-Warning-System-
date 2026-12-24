import 'package:flutter/material.dart';
import 'screens/role_select_screen.dart';

void main() => runApp(const DigwarnApp());

class DigwarnApp extends StatelessWidget {
  const DigwarnApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'V2X Early Warning MVP',
      home: RoleSelectScreen(),
    );
  }
}
