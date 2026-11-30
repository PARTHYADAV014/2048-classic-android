import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'home_screen.dart';
import 'system_guard.dart';

/// Navigator used by the focus handler to return to the home screen.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await SystemGuard.attach();
  await SystemGuard.enableSecure();

  // When the game window genuinely loses focus, fall back to the home screen.
  SystemGuard.focusLostEvents.listen((_) {
    final navigator = appNavigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    }
  });

  runApp(const ArcadeGameApp());
}

class ArcadeGameApp extends StatelessWidget {
  const ArcadeGameApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '2048 Classic',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF8F7A66),
        scaffoldBackgroundColor: const Color(0xFFFAF8EF),
      ),
      home: const HomeScreen(),
    );
  }
}
