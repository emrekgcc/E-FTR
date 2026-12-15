import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/data/session_storage.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MemorySessionStorage implements SessionStorage {
  MemorySessionStorage([this.token]);
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const account = {
    'id': 'kurmaca',
    'name': 'Örnek Hasta',
    'email': 'kurmaca@example.com',
    'role': 'patient',
  };

  test(
    'Remembering is optional and restored access still requires the server',
    () async {
      final storage = MemorySessionStorage();
      var verified = 0;
      var logouts = 0;

      Workspace open() => Workspace(
        Api(
          client: MockClient((request) async {
            switch (request.url.path) {
              case '/v1/auth/login':
                return http.Response.bytes(
                  utf8.encode(
                    jsonEncode({'token': 'kurmaca-oturum', 'user': account}),
                  ),
                  200,
                );
              case '/v1/auth/me':
                expect(
                  request.headers['Authorization'],
                  'Bearer kurmaca-oturum',
                );
                verified++;
                return http.Response.bytes(
                  utf8.encode(jsonEncode(account)),
                  200,
                );
              case '/v1/auth/logout':
                logouts++;
                return http.Response('{"ok":true}', 200);
              case '/v1/relationships':
              case '/v1/clinics':
                return http.Response('[]', 200);
              default:
                fail('Unexpected request to ${request.url.path}');
            }
          }),
        ),
        sessionStorage: storage,
      );

      final first = open();
      await first.signIn('kurmaca@example.com', 'kurmaca parola');
      expect(first.account?.id, 'kurmaca', reason: first.error);
      expect(storage.token, isNull);
      await first.signOut();
      await first.signIn(
        'kurmaca@example.com',
        'kurmaca parola',
        rememberSession: true,
      );
      expect(storage.token, 'kurmaca-oturum');
      first.dispose();

      final beforeRestore = verified;
      final reopened = open();
      expect(reopened.account, isNull);
      await reopened.restoreSession();
      expect(verified, greaterThan(beforeRestore));
      expect(reopened.account?.id, 'kurmaca');
      await reopened.signOut();
      expect(logouts, 2);
      expect(storage.token, isNull);
      expect(reopened.account, isNull);
      reopened.dispose();
    },
  );

  test('A revoked remembered token is erased and opens no account', () async {
    final storage = MemorySessionStorage('kurmaca-iptal-oturumu');
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          expect(request.url.path, '/v1/auth/me');
          return http.Response('{"detail":"Oturum sona erdi."}', 401);
        }),
      ),
      sessionStorage: storage,
    );

    await state.restoreSession();
    expect(state.account, isNull);
    expect(state.api.token, isNull);
    expect(storage.token, isNull);
    state.dispose();
  });
}
