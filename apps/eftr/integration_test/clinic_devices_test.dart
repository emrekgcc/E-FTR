import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:eftr/data/api.dart';
import 'package:eftr/data/session_storage.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/workspace_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

class _DiagnosticClient extends IOClient {
  _DiagnosticClient(super.inner);

  @override
  Future<IOStreamedResponse> send(http.BaseRequest request) async {
    try {
      return await super.send(request);
    } on http.ClientException catch (error) {
      debugPrint('QA transport ${request.method}: ${error.message}');
      rethrow;
    }
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  const role = String.fromEnvironment('CLINIC_TEST_ROLE');
  const email = String.fromEnvironment('CLINIC_TEST_EMAIL');
  const password = String.fromEnvironment('CLINIC_TEST_PASSWORD');
  const code = String.fromEnvironment('CLINIC_TEST_JOIN_CODE');
  const endpoint = String.fromEnvironment('API_BASE_URL');
  const patientName = 'Kurmaca Cihaz Hastası';
  const ready = 'Kurmaca uzman cihazı hazır';
  const patientMessage = 'Kurmaca hasta cihazından mesaj';
  const expertReply = 'Kurmaca uzman cihazından yanıt';
  const filename = 'Kurmaca-cihaz-raporu.pdf';

  testWidgets(
    'Both native devices complete clinic approval and live chat',
    (tester) async {
      // Use Flutter's test keyboard for deterministic text entry on both
      // native applications while keeping the real UI and HTTPS requests.
      tester.testTextInput.register();
      addTearDown(tester.testTextInput.unregister);
      final uri = Uri.parse(endpoint);
      expect(uri.scheme, 'https');
      expect(uri.host, isNotEmpty);
      expect(['expert', 'patient'], contains(role));
      expect(email, endsWith('@example.com'));
      // Local acceptance uses a temporary CA; the remote clinic test uses
      // the operating system's normal trusted certificates.
      const ca = String.fromEnvironment('CLINIC_TEST_CA');
      expect(ca.isNotEmpty, uri.host == '127.0.0.1');
      final trusted = ca.isEmpty
          ? null
          : (SecurityContext()..setTrustedCertificatesBytes(base64Decode(ca)));
      final client = _DiagnosticClient(
        HttpClient(context: trusted)..idleTimeout = const Duration(seconds: 3),
      );
      addTearDown(client.close);
      final health = await client.get(Uri.parse('$endpoint/health'));
      expect(health.statusCode, 200);
      debugPrint('$role: TLS connection verified');

      Future<void> waitFor(
        Finder finder, {
        Duration limit = const Duration(minutes: 6),
      }) async {
        final deadline = DateTime.now().add(limit);
        var nextStatus = DateTime.now().add(const Duration(seconds: 20));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          await Future<void>.delayed(const Duration(milliseconds: 150));
          if (DateTime.now().isAfter(nextStatus)) {
            final root = find.byType(EftrApp);
            if (root.evaluate().isNotEmpty) {
              final state = tester.element(root).read<Workspace>();
              debugPrint(
                '$role: waiting for ${finder.describeMatch(Plurality.many)}, '
                'relationships=${state.relationships.map((care) => care.status).toList()}, '
                'error=${state.error ?? "none"}',
              );
            }
            nextStatus = DateTime.now().add(const Duration(seconds: 20));
          }
        }
        expect(finder, findsWidgets);
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pump();
      }

      Future<void> enter(Finder finder, String value) async {
        await waitFor(finder);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.enterText(finder, value);
        await tester.pump();
      }

      Future<void> submitAccount(Finder submit, Finder next) async {
        for (var attempt = 0; attempt < 3; attempt++) {
          await tap(submit);
          final deadline = DateTime.now().add(const Duration(seconds: 25));
          while (next.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
            await tester.pump(const Duration(milliseconds: 200));
            await Future<void>.delayed(const Duration(milliseconds: 150));
            final state = tester
                .element(find.byType(EftrApp))
                .read<Workspace>();
            final error = state.error ?? '';
            if (state.account == null && !state.busy && error.isNotEmpty) {
              final connectionFailed =
                  error.startsWith('Sunucu bağlantısı') ||
                  error.startsWith('Sunucuya ulaşılamadı');
              if (!connectionFailed) fail('QA account action failed: $error');
              debugPrint(
                '$role: retrying account action after transport interruption',
              );
              break;
            }
          }
          if (next.evaluate().isNotEmpty) return;
        }
        expect(next, findsWidgets);
      }

      Finder conversationMessage(String body) => find.byWidgetPredicate(
        (widget) => widget is SelectableText && widget.data == body,
        description: body,
      );

      Future<void> send(String body) async {
        final field = find.byKey(const ValueKey('message-composer'));
        await waitFor(find.text('Gönder'));
        await enter(field, body);
        expect(tester.widget<TextField>(field).controller?.text, body);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(tester.widget<TextField>(field).controller?.text, body);
        await tap(find.text('Gönder'));
        await waitFor(conversationMessage(body));
      }

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => Workspace(
            Api(client: client, baseUrl: endpoint),
            liveMessages: true,
            ftrOnly: true,
            sessionStorage: DeviceSessionStorage.forEndpoint(endpoint),
          )..restoreSession(),
          child: const EftrApp(),
        ),
      );
      await waitFor(find.byType(TextFormField));
      if (role == 'patient') {
        await tap(find.widgetWithText(TextButton, 'Hasta hesabı oluştur'));
        await waitFor(find.text('Ad soyad'));
        await enter(find.byType(TextFormField).at(0), patientName);
        await enter(find.byType(TextFormField).at(1), email);
        await enter(find.byType(TextFormField).at(2), password);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await submitAccount(
          find.widgetWithText(FilledButton, 'Hasta hesabı oluştur'),
          find.text('Kod ile katıl'),
        );
        await tap(find.text('Kod ile katıl'));
        debugPrint('patient: account created');
        await enter(find.byType(TextFormField).last, code);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tap(find.text('Katılım isteği gönder'));
        debugPrint('patient: join submitted');
        final card = find.byType(PatientClinicCard);
        await waitFor(card);
        debugPrint('patient: approval received');
        await tap(
          find.descendant(of: card, matching: find.byType(OutlinedButton)),
        );
        await waitFor(conversationMessage(ready));
        final state = tester.element(find.byType(EftrApp)).read<Workspace>();
        await state.api.upload(
          state.selected!.id,
          filename,
          Uint8List.fromList(utf8.encode('%PDF-1.7\nKurmaca cihaz raporu')),
        );
        await send(patientMessage);
        await waitFor(conversationMessage(expertReply));
        debugPrint('patient: expert reply appeared');
      } else {
        await enter(find.byType(TextFormField).at(0), email);
        await enter(find.byType(TextFormField).at(1), password);
        await submitAccount(
          find.text('Giriş yap'),
          find.text('Katılım İstekleri'),
        );
        await tap(find.text('Katılım İstekleri'));
        debugPrint('expert: signed in');
        await tap(find.text('Onayla'));
        await tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'Onayla'),
          ),
        );
        await tap(find.byKey(const ValueKey('workspace-section-6')));
        await tap(find.text(patientName));
        debugPrint('expert: patient approved');
        await tap(find.byKey(const ValueKey('care-tab-3')));
        await send(ready);
        await waitFor(find.text(filename));
        await waitFor(conversationMessage(patientMessage));
        debugPrint('expert: patient message appeared');
        await send(expertReply);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    timeout: const Timeout(Duration(minutes: 14)),
  );
}
