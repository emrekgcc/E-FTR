import 'dart:async';
import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'A live update refreshes unread count and the selected conversation',
    () async {
      final waiting = Completer<void>();
      final deliver = Completer<void>();
      final stopped = Completer<void>();
      final watchingAfter = Completer<void>();
      final visible = Completer<void>();
      var posted = false;
      const user = {
        'id': 'patient',
        'role': 'patient',
        'email': 'p@example.com',
        'name': 'Patient',
      };
      Map<String, dynamic> care() => {
        'id': 'care',
        'status': 'approved',
        'unread': posted ? 1 : 0,
        'messages': [
          if (posted) {'id': 'message', 'body': 'Kurmaca mesaj'},
        ],
      };
      http.StreamedResponse reply(dynamic body) => http.StreamedResponse(
        Stream.value(utf8.encode(jsonEncode(body))),
        200,
      );
      final api = Api(
        client: MockClient.streaming((request, _) async {
          switch (request.url.path) {
            case '/v1/auth/login':
              return reply({'user': user, 'token': 'synthetic'});
            case '/v1/auth/me':
              return reply(user);
            case '/v1/auth/logout':
              return reply({});
            case '/v1/clinics':
              return reply([]);
            case '/v1/relationships':
              return reply([care()]);
            case '/v1/relationships/care':
              return reply(care());
            case '/v1/message-updates':
              final cursor = request.url.queryParameters['cursor'];
              if (cursor == null) return reply({'cursor': 'before'});
              if (cursor == 'before') {
                waiting.complete();
                await deliver.future;
                return reply({'cursor': 'after'});
              }
              final abort = (request as http.AbortableRequest).abortTrigger!;
              watchingAfter.complete();
              await abort;
              stopped.complete();
              throw http.RequestAbortedException(request.url);
            default:
              fail('Unexpected request to ${request.url.path}');
          }
        }),
      );
      final workspace = Workspace(api, liveMessages: true);
      addTearDown(workspace.dispose);
      workspace.addListener(() {
        if (!visible.isCompleted &&
            workspace.selected?.messages.isNotEmpty == true) {
          visible.complete();
        }
      });
      await workspace.signIn('p@example.com', 'synthetic');
      await workspace.selectCare(workspace.relationships.single);
      await waiting.future.timeout(const Duration(seconds: 2));
      posted = true;
      deliver.complete();
      await visible.future.timeout(const Duration(seconds: 2));
      expect(workspace.relationships.single.unread, 1);
      expect(workspace.selected!.messages.single['body'], 'Kurmaca mesaj');
      await watchingAfter.future.timeout(const Duration(seconds: 2));
      await workspace.signOut();
      await stopped.future.timeout(const Duration(seconds: 2));
      expect(workspace.selected, isNull);
    },
  );
}
