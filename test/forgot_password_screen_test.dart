import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sari_app/core/theme/app_theme.dart';
import 'package:sari_app/screens/auth/forgot_password_screen.dart';

void main() {
  testWidgets('forgot password form scrolls and shows inline validation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: const ColorScheme.light(
            primary: Color(0xFF2D5E4A),
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: Color(0xFF0F2A20),
          ),
          extensions: <ThemeExtension<dynamic>>[SariColors.light],
        ),
        home: const ForgotPasswordScreen(),
      ),
    );

    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), 'invalid-email');
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'invalid-email',
    );
    await tester.ensureVisible(find.byType(ElevatedButton));
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();

    expect(find.text('Please enter a valid email address.'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
