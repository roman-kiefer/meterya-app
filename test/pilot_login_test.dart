import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meterya_app/l10n/app_localizations.dart';
import 'package:meterya_app/pilot_login_service.dart';
import 'package:meterya_app/pilot_login_view.dart';

void main() {
  testWidgets('existing member invitation requires a passkey', (tester) async {
    final client = MockClient(
      (_) async => http.Response(
        '{"stage":"enroll","passkey":true,"passkey_only":true,"csrf":"bound"}',
        200,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PilotLoginView(
          service: PilotLoginService(client, Uri.parse('https://meterya.test')),
          createPasskey: (_) async => {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create passkey'), findsOneWidget);
    expect(find.text('Use an authenticator app instead'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets(
    'migration offers passkey first, preserves TOTP choice and requires login',
    (tester) async {
      final redirects = <String>[];
      final client = MockClient((request) async {
        if (request.url.path == '/auth/pilot/state') {
          return http.Response(
            '{"stage":"enroll","passkey":true,"csrf":"bound","seed":"ALTERNATIVE"}',
            200,
          );
        }
        expect(request.headers['X-CSRF-Token'], 'bound');
        if (request.url.path == '/auth/pilot/passkeys/enroll/options') {
          expect(jsonDecode(request.body), {
            'password': 'unique password for test',
          });
          return http.Response('{"publicKey":{"challenge":"challenge"}}', 200);
        }
        expect(request.url.path, '/auth/pilot/passkeys/enroll/finish');
        expect(jsonDecode(request.body), {'id': 'credential'});
        return http.Response('{"stage":"login","notice":"enrolled"}', 200);
      });
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PilotLoginView(
            service: PilotLoginService(
              client,
              Uri.parse('https://meterya.test'),
            ),
            redirect: redirects.add,
            createPasskey: (options) async {
              expect(options['challenge'], 'challenge');
              return {'id': 'credential'};
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ALTERNATIVE'), findsNothing);
      await tester.enterText(
        find.byType(TextField),
        'unique password for test',
      );
      await tester.tap(find.text('Use an authenticator app instead'));
      await tester.pumpAndSettle();
      expect(find.text('ALTERNATIVE'), findsOneWidget);
      await tester.tap(find.text('Use passkey'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create passkey'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Local sign-in is ready'), findsOneWidget);
      expect(redirects, isEmpty);
    },
  );
  testWidgets('invitation requires confirmed enrollment and a separate login', (
    tester,
  ) async {
    final redirects = <String>[];
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/auth/pilot/invitation':
          expect(request.bodyFields['token'], 'invite-test');
          return http.Response('{"stage":"refresh"}', 200);
        case '/auth/pilot/state':
          return http.Response(
            '{"stage":"enroll","seed":"TESTSETUPKEY","csrf":"setup"}',
            200,
          );
        case '/auth/pilot/enroll':
          expect(request.bodyFields['csrf'], 'setup');
          return request.bodyFields['code'] == '123456'
              ? http.Response('{"stage":"login","notice":"enrolled"}', 200)
              : http.Response('', 400);
        default:
          fail('Unexpected request');
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PilotLoginView(
          service: PilotLoginService(client, Uri.parse('https://meterya.test')),
          inviteToken: 'invite-test',
          redirect: redirects.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accept invitation'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'new test password');
    for (final code in ['000000', '123456']) {
      expect(find.text('TESTSETUPKEY'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, code);
      await tester.tap(find.text('Activate local sign-in'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Local sign-in is ready'), findsOneWidget);
    expect(redirects, isEmpty);
  });
  testWidgets(
    'password reset requires MFA and returns to sign-in without opening the app',
    (tester) async {
      final redirects = <String>[];
      final client = MockClient((request) async {
        expect(request.url.hasQuery, false);
        switch (request.url.path) {
          case '/auth/pilot/reset/start':
            expect(request.bodyFields['token'], 'link-test');
            expect(request.bodyFields['password'], 'new test password');
            return http.Response(
              jsonEncode({
                'stage': 'factor',
                'reset': true,
                'csrf': 'reset-csrf',
              }),
              200,
            );
          case '/auth/pilot/factor':
            expect(request.bodyFields['csrf'], 'reset-csrf');
            return request.bodyFields['code'] == '123456'
                ? http.Response('{"stage":"resetDone"}', 200)
                : http.Response('', 401);
          default:
            fail('Unexpected request');
        }
      });
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: PilotLoginView(
            service: PilotLoginService(
              client,
              Uri.parse('https://meterya.test'),
            ),
            resetToken: 'link-test',
            redirect: redirects.add,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'new test password');
      await tester.tap(find.text('Set new password'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Confirm the password reset'), findsOneWidget);
      for (final code in ['000000', '123456']) {
        expect(redirects, isEmpty);
        await tester.enterText(find.byType(TextField), code);
        await tester.tap(find.text('Verify authenticator code'));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('All sessions ended'), findsOneWidget);
      expect(redirects, isEmpty);
      await tester.tap(find.text('Sign in'));
      expect(redirects, ['/pilot']);
    },
  );
  testWidgets('recovery opens the app only after confirming the new TOTP', (
    tester,
  ) async {
    final redirects = <String>[];
    var awaitingReplacement = false;
    http.Response json(Map<String, Object> body) =>
        http.Response(jsonEncode(body), 200);
    final client = MockClient((request) async {
      expect(request.headers['accept'], 'application/json');
      switch (request.url.path) {
        case '/auth/pilot/state':
          return awaitingReplacement
              ? json({
                  'stage': 'recover',
                  'csrf': 'recovery-csrf',
                  'seed': 'TESTSETUPKEY',
                })
              : json({'stage': 'login'});
        case '/auth/pilot/login':
          expect(request.bodyFields['password'], 'test password');
          return json({
            'stage': 'factor',
            'csrf': 'password-csrf',
            'recovery_count': 1,
          });
        case '/auth/pilot/recover/start':
          expect(request.bodyFields['csrf'], 'password-csrf');
          expect(request.bodyFields['recovery_code'], 'one-time-code');
          awaitingReplacement = true;
          return json({'stage': 'refresh'});
        case '/auth/pilot/recover':
          expect(request.bodyFields['csrf'], 'recovery-csrf');
          return request.bodyFields['code'] == '654321'
              ? json({'stage': 'complete'})
              : http.Response('', 401);
        default:
          fail('Unexpected request ${request.url.path}');
      }
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PilotLoginView(
          service: PilotLoginService(client, Uri.parse('https://meterya.test')),
          redirect: redirects.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'user@example.test');
    await tester.enterText(find.byType(TextField).at(1), 'test password');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(redirects, isEmpty);
    await tester.tap(find.text('Use a recovery code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'one-time-code');
    await tester.tap(find.text('Start recovery'));
    await tester.pumpAndSettle();
    expect(find.text('TESTSETUPKEY'), findsOneWidget);
    expect(find.text('Continue to Meterya'), findsNothing);
    expect(redirects, isEmpty);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Confirm new factor'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a valid code from the new authenticator.'),
      findsOneWidget,
    );
    expect(redirects, isEmpty);

    await tester.enterText(find.byType(TextField), '654321');
    await tester.tap(find.text('Confirm new factor'));
    await tester.pumpAndSettle();
    expect(redirects, ['/']);
  });
}
