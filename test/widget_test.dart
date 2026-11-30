import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arcademinigames/home_screen.dart';

void main() {
  testWidgets('Home screen shows the game title and play button',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    await tester.pumpWidget(
      const MaterialApp(home: HomeScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('2048 Classic'), findsWidgets);
    expect(find.text('Play 2048'), findsOneWidget);
  });
}
