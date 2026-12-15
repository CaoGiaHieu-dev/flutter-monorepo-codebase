import 'dart:async';

import 'package:auth/src/domain/entities/user_entity.dart';
import 'package:auth/src/domain/params/login_params.dart';
import 'package:auth/src/domain/usecases/login_usecase.dart';
import 'package:auth/src/feature/extensions/l10n_auth_extension.dart';
import 'package:auth/src/feature/gen/language/app_localizations.dart';
import 'package:auth/src/feature/pages/login_page.dart';
import 'package:auth/src/feature/provider/auth_provider.dart';
import 'package:auth/src/feature/session/auth_status_stream_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:platform_core/platform_core.dart';
import 'package:platform_ui/platform_ui.dart';

import 'auth_fakes.dart';

class _LightThemeStorage implements IThemeStorage {
  @override
  ThemeMode getThemeMode() => ThemeMode.light;

  @override
  void saveThemeMode(ThemeMode mode) {}
}

/// The login screen on the smallest phone window, with the keyboard open, at
/// the largest text size the shell allows (RULE-38): it must lay out without
/// overflow, validate with translated messages, and clear a rejected password.
void main() {
  late FakeAuthRepository repository;

  setUp(() => repository = FakeAuthRepository());

  Future<void> pumpLogin(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..viewInsets = const FakeViewPadding(bottom: 280)
      ..devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final stream = AuthStatusStreamImpl();
    final auth = AuthProvider(LoginUseCase(repository), repository, stream);
    final theme = ThemeProvider(_LightThemeStorage());
    addTearDown(auth.dispose);
    addTearDown(stream.dispose);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      ResponsiveInit(
        designSize: const Size(375, 812),
        splitScreenMode: true,
        child: Builder(
          builder: (context) => MaterialApp(
            theme: theme.lightTheme(context),
            localizationsDelegates: [
              ...FeatureAuthLocalizations.localizationsDelegates,
              ...AppLocalizations.localizationsDelegates,
            ],
            supportedLocales: FeatureAuthLocalizations.supportedLocales,
            home: ChangeNotifierProvider<AuthProvider>.value(
              value: auth,
              child: const LoginPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  FeatureAuthLocalizations l10nOf(WidgetTester tester) =>
      FeatureAuthLocalizations.of(tester.element(find.byType(LoginPage)))!;

  Future<void> submit(
    WidgetTester tester,
    String email,
    String password,
  ) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, email);
    await tester.enterText(fields.last, password);
    final button = find.text(l10nOf(tester).signIn);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('an empty form asks for both fields and signs nobody in', (
    tester,
  ) async {
    await pumpLogin(tester);

    await submit(tester, '', '');

    expect(find.text(l10nOf(tester).fieldRequired), findsNWidgets(2));
    expect(repository.logins, isEmpty);
    expect(tester.takeException(), isNull);
    // The OS text size reaches the page: nothing opted out of it.
    final title = tester.element(find.text(l10nOf(tester).welcomeBack));
    expect(MediaQuery.textScalerOf(title).scale(10), 20);
    // Autofill knows what each field holds; the password is never shown.
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.map((field) => field.autofillHints), [
      [AutofillHints.email],
      [AutofillHints.password],
    ]);
    expect(fields.last.obscureText, isTrue);
  });

  testWidgets('a rejected password is cleared; the email is sent trimmed', (
    tester,
  ) async {
    repository.loginResult = const Result.failure(
      AuthFailure(message: 'Unauthorized', code: 401),
    );
    await pumpLogin(tester);

    await submit(tester, ' ada@example.com ', 'wrong-password');

    expect(repository.logins, [
      const LoginParams(email: 'ada@example.com', password: 'wrong-password'),
    ]);
    expect(find.text(' ada@example.com '), findsOneWidget);
    expect(find.text('wrong-password'), findsNothing);
    expect(find.text(l10nOf(tester).fieldRequired), findsNothing);
  });

  testWidgets('Done on the keyboard signs in; while it runs the button is a '
      'disabled spinner with a spoken label', (tester) async {
    final pending = Completer<Result<UserEntity>>();
    repository.pendingLogin = pending.future;
    await pumpLogin(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'ada@example.com');
    await tester.enterText(fields.last, 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(repository.logins, hasLength(1));
    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    final page = tester.element(find.byType(LoginPage));
    expect(spinner.semanticsLabel, AppLocalizations.of(page)!.loading);
    expect(
      tester.widget<CustomButton>(find.byType(CustomButton)).disable,
      isTrue,
    );

    pending.complete(const Result.success(ada));
    await tester.pumpAndSettle();
  });
}
