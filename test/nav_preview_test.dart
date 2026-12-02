import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sari_app/l10n/app_localizations.dart';
import 'package:sari_app/widgets/app_bottom_nav.dart';

/// Structural nav checks (golden PNGs need bundled Outfit fonts offline).
/// To refresh goldens locally with network: flutter test --update-goldens test/nav_preview_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  Widget wrap(Widget child) {
    return MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        backgroundColor: const Color(0xFF0E241C),
        body: const SizedBox.expand(),
        bottomNavigationBar: child,
      ),
    );
  }

  Future<void> pumpNav(WidgetTester tester, int index) async {
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('google_fonts') || text.contains('Failed to load font')) {
        return;
      }
      oldOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = oldOnError);

    await tester.binding.setSurfaceSize(const Size(412, 220));
    tester.view.physicalSize = const Size(412, 220);
    tester.view.devicePixelRatio = 2.0;

    await tester.pumpWidget(
      wrap(
        AppBottomNav(
          currentIndex: index,
          onTap: (_) {},
        ),
      ),
    );
    await tester.pump();
    // Drain async google_fonts load failures from the test binding.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      while (tester.takeException() != null) {}
    }
  }

  testWidgets('nav preview - home selected', (tester) async {
    await pumpNav(tester, 0);

    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsNothing);
  });

  testWidgets('nav preview - dashboard selected', (tester) async {
    await pumpNav(tester, 3);

    expect(find.byType(AppBottomNav), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.byIcon(Icons.shopping_cart_outlined), findsNothing);
  });
}
