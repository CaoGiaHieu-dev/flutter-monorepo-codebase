import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:platform_ui/platform_ui.dart';
import 'package:splash/src/feature/app/splash_screen_impl.dart';
import 'package:splash/src/feature/pages/splash_page.dart';

/// The splash is shown by `MainScope` before the router exists, so it is
/// pumped here with no `GoRouter`, no `Provider` and no `getIt` — if the page
/// ever reached for one of them this test would throw.
void main() {
  testWidgets('SplashScreenImpl hands the shell a page with a spinner', (
    tester,
  ) async {
    await tester.pumpWidget(
      ResponsiveInit(child: MaterialApp(home: SplashScreenImpl().build())),
    );

    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('the spinner tells a screen reader it is loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      ResponsiveInit(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SplashScreenImpl().build(),
        ),
      ),
    );

    final page = tester.element(find.byType(SplashPage));
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .semanticsLabel,
      AppLocalizations.of(page)!.loading,
    );
  });
}
