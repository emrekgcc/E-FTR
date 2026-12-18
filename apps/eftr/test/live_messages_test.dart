import 'dart:async';
import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Sending preserves a newly typed draft and allows identical later messages',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final firstResponse = Completer<void>();
      final messages = <Json>[];
      final keys = <String>[];
      const account = {
        'id': 'expert',
        'name': 'Kurmaca Uzman',
        'email': 'expert@example.com',
        'role': 'expert',
      };
      Json care() => {
        'id': 'care',
        'status': 'approved',
        'clinic_id': 'clinic',
        'clinic_name': 'Kurmaca FTR',
        'specialty': 'physiotherapy',
        'patient_id': 'patient',
        'patient_name': 'Kurmaca Hasta',
        'expert_id': 'expert',
        'expert_name': 'Kurmaca Uzman',
        'messages': messages,
      };
      http.Response response(Object value) =>
          http.Response.bytes(utf8.encode(jsonEncode(value)), 200);
      final state = Workspace(
        Api(
          client: MockClient((request) async {
            switch (request.url.path) {
              case '/v1/relationships/care/messages':
                final body = jsonDecode(request.body)['body'] as String;
                keys.add(request.headers['Idempotency-Key']!);
                if (keys.length == 1) await firstResponse.future;
                messages.add({
                  'id': 'message-${keys.length}',
                  'sender_id': 'expert',
                  'sender_name': 'Kurmaca Uzman',
                  'body': body,
                  'created_at': '2026-12-18T12:00:00Z',
                });
                return response(messages.last);
              case '/v1/relationships':
                return response([care()]);
              case '/v1/relationships/care':
                return response(care());
              case '/v1/clinics':
                return response([]);
              case '/v1/auth/me':
                return response(account);
              default:
                fail(request.url.path);
            }
          }),
        ),
      );
      state.account = Account.fromJson(account);
      state.relationships = [Care.fromJson(care())];
      state.selected = Care.fromJson(care());
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('care-tab-3')));
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'Mesajınızı yazın…',
      );
      Future<void> send() async {
        await tester.ensureVisible(find.text('Gönder'));
        await tester.tap(find.text('Gönder'));
        await tester.pump();
      }

      await tester.enterText(field, 'İlk mesaj');
      await send();
      expect(keys, hasLength(1));
      await tester.enterText(field, 'İkinci mesaj');
      firstResponse.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, 'İkinci mesaj');
      await send();
      await tester.pumpAndSettle();
      await tester.enterText(field, 'İkinci mesaj');
      await send();
      await tester.pumpAndSettle();
      expect(messages.map((message) => message['body']), [
        'İlk mesaj',
        'İkinci mesaj',
        'İkinci mesaj',
      ]);
      expect(keys.toSet(), hasLength(3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    },
  );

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
