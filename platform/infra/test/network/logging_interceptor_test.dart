import 'package:flutter_test/flutter_test.dart';
import 'package:platform_infra/platform_infra.dart';

/// Logs land in a shared console and get pasted into bug reports, so the
/// interceptor masks credentials before `DynamicLogger` ever sees them. These
/// pin the masking itself — the part that decides what leaks.
void main() {
  const redacted = '***REDACTED***';

  group('LoggingInterceptor.redactHeaders', () {
    test('masks Authorization and Cookie, whatever their case', () {
      final out = LoggingInterceptor.redactHeaders({
        'Authorization': 'Bearer secret-jwt',
        'cookie': 'session=abc',
        'Set-Cookie': 'session=def',
        'Proxy-Authorization': 'Basic xyz',
      });
      expect(out.values, everyElement(redacted));
    });

    test('keeps every other header as it was', () {
      final out = LoggingInterceptor.redactHeaders({
        'content-type': 'application/json',
        NetworkConstants.LANGUAGE_HEADER: 'VI',
      });
      expect(out, {'content-type': 'application/json', 'language': 'VI'});
    });

    test('never mutates the request\'s own headers', () {
      final headers = <String, dynamic>{'Authorization': 'Bearer t'};
      LoggingInterceptor.redactHeaders(headers);
      expect(headers['Authorization'], 'Bearer t');
    });
  });

  group('LoggingInterceptor.redactBody', () {
    test('masks password, token and access_token fields', () {
      final out = LoggingInterceptor.redactBody({
        'email': 'a@b.c',
        'password': 'hunter2',
        'token': 't',
        'access_token': 'at',
      });
      expect(out, {
        'email': 'a@b.c',
        'password': redacted,
        'token': redacted,
        'access_token': redacted,
      });
    });

    test('matches ignoring case, `_` and `-`', () {
      final out = LoggingInterceptor.redactBody({
        'refreshToken': 'r',
        'ID-TOKEN': 'i',
        'client_secret': 's',
      }) as Map;
      expect(out.values, everyElement(redacted));
    });

    test('masks at any depth, inside maps and lists', () {
      final out = LoggingInterceptor.redactBody({
        'data': {
          'user': {'id': '1', 'accessToken': 'deep'},
          'sessions': [
            {'token': 'x', 'device': 'phone'},
          ],
        },
      });
      expect(out, {
        'data': {
          'user': {'id': '1', 'accessToken': redacted},
          'sessions': [
            {'token': redacted, 'device': 'phone'},
          ],
        },
      });
    });

    test('leaves non-map bodies alone', () {
      expect(LoggingInterceptor.redactBody('password=plain'), 'password=plain');
      expect(LoggingInterceptor.redactBody(null), isNull);
      expect(LoggingInterceptor.redactBody([1, 2]), [1, 2]);
    });

    test('does not match a key that merely contains a secret word', () {
      final out = LoggingInterceptor.redactBody({
        'password_hint': 'pet name',
        'tokenType': 'Bearer',
      });
      expect(out, {'password_hint': 'pet name', 'tokenType': 'Bearer'});
    });

    test('masks the other credential names a real API uses, in any case', () {
      final out = LoggingInterceptor.redactBody({
        'newPassword': 'a',
        'OLD_PASSWORD': 'b',
        'confirmPassword': 'c',
        'otp': '123456',
        'OTP': '123456',
        'pin': '1234',
        'newPin': '5678',
        'cvv': '123',
        'cardCvv': '123',
        'apiKey': 'k',
        'X-Api-Key': 'k',
        'authorization': 'Bearer x',
        'csrfToken': 't',
        'privateKey': 'p',
        'card number': '4111111111111111',
        'passcode': 'z',
      }) as Map;

      expect(out.keys, hasLength(16));
      expect(out.values, everyElement(redacted));
    });

    test('does not mask names that only contain a short credential word', () {
      final out = LoggingInterceptor.redactBody({
        'shipping': 'standard',
        'mapping': 'x',
        'pinned': true,
        'spinner': 'on',
        'otpExpiresIn': 60,
        'keyboard': 'qwerty',
        'tokenType': 'Bearer',
      });

      expect(out, {
        'shipping': 'standard',
        'mapping': 'x',
        'pinned': true,
        'spinner': 'on',
        'otpExpiresIn': 60,
        'keyboard': 'qwerty',
        'tokenType': 'Bearer',
      });
    });
  });

  group('LoggingInterceptor.redactUri', () {
    test('masks every query value and keeps the keys', () {
      expect(
        LoggingInterceptor.redactUri(
          Uri.parse('https://api.test/v1/reset?token=abc123&email=a%40b.c'),
        ),
        'https://api.test/v1/reset?token=***&email=***',
      );
    });

    test('a repeated key shows once per use, never its value', () {
      final out = LoggingInterceptor.redactUri(
        Uri.parse('https://api.test/items?tab=1&tab=2'),
      );

      expect(out, 'https://api.test/items?tab=***');
      expect(out, isNot(contains('1')));
    });

    test('drops user-info and the fragment, keeps host, port and path', () {
      expect(
        LoggingInterceptor.redactUri(
          Uri.parse('https://user:pw@api.test:8443/a/b#frag'),
        ),
        'https://api.test:8443/a/b',
      );
    });

    test('a URL with no query is printed as it is', () {
      expect(
        LoggingInterceptor.redactUri(Uri.parse('https://api.test/me')),
        'https://api.test/me',
      );
      expect(
        LoggingInterceptor.redactUri(Uri.parse('https://api.test/me?')),
        'https://api.test/me',
      );
    });
  });
}
