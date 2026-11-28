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
}
