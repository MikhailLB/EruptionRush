import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/theme.dart';
import 'screens/loading_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Loading screen supports any orientation; the game locks to portrait later.
  SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  runApp(const EruptionRushApp());
}

class EruptionRushApp extends StatelessWidget {
  const EruptionRushApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Eruption Rush',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const LoadingScreen(),
    );
  }
}
