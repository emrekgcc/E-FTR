import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/care_dialog_guard.dart';
import 'package:eftr/ui/care_transfer_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

const _account = Account(
  id: 'patient',
  name: 'Örnek Hasta',
  email: 'p@example.com',
  role: 'patient',
);

http.Response jsonResponse(Object value) => http.Response(
  jsonEncode(value),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUpAll(() => initializeDateFormatting('tr'));

  testWidgets('Patient confirms transfer, which then awaits the new expert', (
    tester,
  ) async {
    var approved = false;
    final state = Workspace(
      Api(
        client: MockClient((request) async {
          switch (request.url.path) {
            case '/v1/care-transfers':
              return jsonResponse([
                {
                  'id': 'transfer',
                  'clinic_name': 'Örnek Klinik',
                  'source_name': 'Önceki Uzman',
                  'target_name': 'Yeni Uzman',
                  'patient_name': 'Örnek Hasta',
                  'care_closed': true,
                  'created_at': '2026-12-01T10:00:00Z',
                  'status': approved ? 'pending_expert' : 'pending_patient',
                  'actions': approved ? ['reject'] : ['accept', 'reject'],
                },
              ]);
            case '/v1/care-transfers/transfer/decision':
              expect(jsonDecode(request.body), {'decision': 'accept'});
              approved = true;
              return jsonResponse({'status': 'pending_expert'});
            case '/v1/auth/me':
              return jsonResponse({
                'id': _account.id,
                'name': _account.name,
                'email': _account.email,
                'role': _account.role,
              });
            default:
              return jsonResponse([]);
          }
        }),
      ),
    )..account = _account;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showTransferInbox(context),
                child: const Text('Devirleri aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Devirleri aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hasta onayı bekleniyor'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Onayla'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Yeni Uzman devri de onaylarsa'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Takip kapalı ve salt okunur kalacak.'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Onayla'));
    await tester.pumpAndSettle();
    expect(approved, isTrue);
    expect(find.textContaining('Yeni uzman onayı bekleniyor'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });

  testWidgets('A patient record dialog closes when the follow-up disappears', (
    tester,
  ) async {
    final state = Workspace(
      Api(
        client: MockClient(
          (request) async => jsonResponse(
            request.url.path == '/v1/auth/me'
                ? {
                    'id': _account.id,
                    'name': _account.name,
                    'email': _account.email,
                    'role': _account.role,
                  }
                : [],
          ),
        ),
      ),
    )..account = _account;
    state.relationships = [
      Care.fromJson({'id': 'care', 'status': 'approved'}),
    ];
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => const CareDialogGuard(
                    careId: 'care',
                    child: AlertDialog(content: Text('Kurmaca kayıt')),
                  ),
                ),
                child: const Text('Kaydı aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Kaydı aç'));
    await tester.pumpAndSettle();
    expect(find.text('Kurmaca kayıt'), findsOneWidget);
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Kurmaca kayıt'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    state.dispose();
  });
}
