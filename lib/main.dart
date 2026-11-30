import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/account_service.dart';

Future<void> main() async {
  // needed before reading files when the app starts
  WidgetsFlutterBinding.ensureInitialized();
  // also loads the tasks, events and settings of that account
  final user = await restoreSession();
  runApp(ChronoApp(loggedIn: user != null));
}

class ChronoApp extends StatelessWidget {
  // still logged in from last time, then the login is skipped
  final bool loggedIn;

  const ChronoApp({super.key, this.loggedIn = false});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chrono',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.red),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          surfaceTintColor: Colors.white,
        ),
      ),
      home: loggedIn ? const HomeScreen() : const OnboardingScreen(),
    );
  }
}
