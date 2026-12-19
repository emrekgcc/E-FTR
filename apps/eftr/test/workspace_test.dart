import 'dart:async';
import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'A late response cannot restore another clinic or a signed-out record',
    () async {
      final first = Completer<http.Response>();
      final second = Completer<http.Response>();
      int aRequests = 0;
      final api = Api(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/a')) {
            return ++aRequests == 1 ? first.future : second.future;
          }
          if (request.url.path.endsWith('/b')) {
            return http.Response('{"id":"b","status":"approved"}', 200);
          }
          return http.Response('{}', 200);
        }),
      );
      api.token = 'synthetic-test-session';
      final workspace = Workspace(api)
        ..account = const Account(
          id: 'p',
          name: 'Örnek',
          email: 'p@example.com',
          role: 'patient',
        );
      final a = Care.fromJson({'id': 'a', 'status': 'approved'});
      final b = Care.fromJson({'id': 'b', 'status': 'approved'});
      final lateA = workspace.selectCare(a);
      await Future<void>.delayed(Duration.zero);
      expect(workspace.busy, isTrue);
      await workspace.selectCare(null);
      expect(workspace.busy, isFalse);
      expect(workspace.selected, isNull);
      await workspace.selectCare(b);
      expect(workspace.selected?.id, 'b');
      first.complete(http.Response('{"id":"a","status":"approved"}', 200));
      await lateA;
      expect(workspace.selected?.id, 'b');
      final afterSignOut = workspace.selectCare(a);
      await Future<void>.delayed(Duration.zero);
      await workspace.signOut();
      second.complete(http.Response('{"id":"a","status":"approved"}', 200));
      await afterSignOut;
      expect(workspace.account, isNull);
      expect(workspace.selected, isNull);
      expect(workspace.relationships, isEmpty);
      expect(api.token, isNull);
      workspace.dispose();
    },
  );

  test(
    'A failed background refresh preserves records and reports stale data',
    () async {
      var disconnected = false;
      const user =
          '{"id":"p","name":"Kurmaca Hasta","role":"patient","email":"p@example.com"}';
      const care =
          '{"id":"care","status":"approved","clinic_id":"clinic","clinic_name":"Kurmaca Klinik","patient_name":"Kurmaca Hasta","expert_name":"Kurmaca Uzman","specialty":"physiotherapy"}';
      final state =
          Workspace(
              Api(
                client: MockClient((request) async {
                  if (disconnected) {
                    return http.Response('<html>Gateway</html>', 200);
                  }
                  return http.Response(switch (request.url.path) {
                    '/v1/auth/me' => user,
                    '/v1/relationships' => '[$care]',
                    '/v1/clinics' => '[]',
                    _ => '{}',
                  }, 200);
                }),
              ),
            )
            ..account = const Account(
              id: 'p',
              name: 'Kurmaca Hasta',
              email: 'p@example.com',
              role: 'patient',
            );
      addTearDown(state.dispose);
      await state.refresh();
      expect(state.relationships.single.id, 'care');
      final previous = state.refreshedAt;
      disconnected = true;
      await state.refresh(silent: true);
      expect(state.relationships.single.id, 'care');
      expect(state.refreshedAt, previous);
      expect(state.syncError, isNotNull);
      expect(state.error, isNull);
      disconnected = false;
      await state.refresh();
      expect(state.syncError, isNull);
      expect(state.relationships.single.id, 'care');
    },
  );

  test('An HTML gateway response cannot be saved as a medical file', () async {
    var gateway = true;
    final api = Api(
      client: MockClient(
        (_) async => gateway
            ? http.Response(
                '<html>Gateway</html>',
                200,
                headers: {'content-type': 'text/html'},
              )
            : http.Response(
                '%PDF-1.7\nKurmaca',
                200,
                headers: {'content-type': 'application/pdf'},
              ),
      ),
    );
    addTearDown(api.close);
    await expectLater(api.download('file'), throwsA(isA<ApiFailure>()));
    await expectLater(
      api.request('POST', '/v1/relationships/care/export', asBytes: true),
      throwsA(isA<ApiFailure>()),
    );
    gateway = false;
    expect(await api.download('file'), isNotEmpty);
  });

  test(
    'A stalled refresh from a signed-out account cannot delay or replace a new session',
    () async {
      final previous = Completer<void>();
      String account(String id) =>
          '{"id":"$id","name":"Kurmaca Hasta","role":"patient","email":"$id@example.com"}';
      String rows(String id) =>
          '[{"id":"care-$id","status":"approved","specialty":"physiotherapy"}]';
      final api = Api(
        client: MockClient((request) async {
          final path = request.url.path;
          if (path == '/v1/auth/login') {
            return http.Response(
              '{"token":"new","user":${account('new')}}',
              200,
            );
          }
          if (path == '/v1/auth/logout') return http.Response('{}', 200);
          final old = request.headers['Authorization'] == 'Bearer old';
          if (old) await previous.future;
          final id = old ? 'old' : 'new';
          return http.Response(switch (path) {
            '/v1/auth/me' => account(id),
            '/v1/relationships' => rows(id),
            '/v1/clinics' => '[]',
            _ => '{}',
          }, 200);
        }),
      )..token = 'old';
      final state = Workspace(api)
        ..account = const Account(
          id: 'old',
          name: 'Kurmaca Hasta',
          email: 'old@example.com',
          role: 'patient',
        );
      addTearDown(state.dispose);
      final stalled = state.refresh();
      await state.signOut();
      await state
          .signIn('new@example.com', 'synthetic')
          .timeout(const Duration(seconds: 2));
      expect(state.account?.id, 'new');
      expect(state.relationships.single.id, 'care-new');
      previous.complete();
      await stalled;
      expect(state.account?.id, 'new');
      expect(state.relationships.single.id, 'care-new');
    },
  );
}
