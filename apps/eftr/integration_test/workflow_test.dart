import 'dart:convert';
import 'dart:io';
import 'package:eftr/data/api.dart';
import 'package:eftr/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  const accountFile = String.fromEnvironment('DEMO_ACCOUNTS_FILE');

  testWidgets(
    'Expert and patient complete a real local API workflow',
    (tester) async {
      if (accountFile.isEmpty) {
        fail(
          'DEMO_ACCOUNTS_FILE ile yalnızca örnek kurulum dosyasını belirtin.',
        );
      }
      final accounts =
          jsonDecode(await File(accountFile).readAsString()) as Map;
      Future<void> waitFor(Finder finder) async {
        for (int i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> login(Map account) async {
        await waitFor(find.text('Giriş yap'));
        await tester.enterText(
          find.byType(TextFormField).at(0),
          account['email'],
        );
        await tester.enterText(
          find.byType(TextFormField).at(1),
          account['password'],
        );
        await tester.tap(find.text('Giriş yap'));
        await waitFor(
          find.text('Hastalar').evaluate().isNotEmpty
              ? find.text('Hastalar')
              : find.byTooltip('Kayıtları yenile'),
        );
      }

      await app.main();
      await login(accounts['expert_0']);
      await waitFor(find.text('Deniz Örnek'));
      await tester.tap(find.text('Deniz Örnek').last);
      await waitFor(find.text('Ev programı · Örnek'));
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ölçümler'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Boyun sağ rotasyonu · °'));
      await tester.pumpAndSettle();
      expect(find.text('Muayene geçmişi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final patientApi = Api();
      final session = await patientApi.request(
        'POST',
        '/v1/auth/login',
        body: {
          'email': accounts['patient_1']['email'],
          'password': accounts['patient_1']['password'],
        },
      );
      patientApi.token = session['token'];
      final relationships =
          await patientApi.request('GET', '/v1/relationships') as List;
      final care = relationships.firstWhere(
        (row) => row['specialty'] == 'physiotherapy',
      );
      final message =
          'Cihazlar arası örnek kontrol ${DateTime.now().millisecondsSinceEpoch}';
      await patientApi.request(
        'POST',
        '/v1/relationships/${care['id']}/messages',
        body: {'body': message},
        key: mutationId(),
      );
      final messagesTab = find.byKey(const ValueKey('care-tab-3'));
      await tester.ensureVisible(messagesTab);
      await tester.pumpAndSettle();
      await tester.tap(messagesTab);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Takibi yenile'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Takibi yenile'));
      await waitFor(find.text(message));
      expect(tester.takeException(), isNull);
      await patientApi.request('POST', '/v1/auth/logout');
      patientApi.close();

      await tester.tap(find.text('Çıkış yap'));
      await waitFor(find.text('Giriş yap'));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        accounts['patient_1']['email'],
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        accounts['patient_1']['password'],
      );
      await tester.tap(find.text('Giriş yap'));
      await waitFor(find.text('Takiplerim'));
      await waitFor(find.text('Denge Fizyoterapi · Örnek'));
      await tester.tap(find.text('Denge Fizyoterapi · Örnek').last);
      await waitFor(find.text('Ev programı · Örnek'));
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      final feedbackButton = find.textContaining(
        RegExp('Geri bildirim ekle|Düzenle'),
      );
      await tester.ensureVisible(feedbackButton.first);
      await tester.pumpAndSettle();
      await tester.tap(feedbackButton.first);
      await waitFor(find.text('Uygulama geri bildirimi'));
      final five = find.widgetWithText(ChoiceChip, '5');
      await tester.ensureVisible(five);
      await tester.pumpAndSettle();
      await tester.tap(five);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(five).selected, isTrue);
      final zero = find.widgetWithText(ChoiceChip, '0');
      await tester.tap(zero);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(zero).selected, isTrue);
      await tester.tap(find.text('Kaydet'));
      await waitFor(find.text('Ağrı: 0/10 · Program sürümü 1'));
      expect(tester.takeException(), isNull);
      const reviewSeconds = int.fromEnvironment('REVIEW_SECONDS');
      if (reviewSeconds > 0) {
        await tester.ensureVisible(find.text('Uygulama sonrası ağrı'));
        await tester.pumpAndSettle();
        await Future<void>.delayed(Duration(seconds: reviewSeconds));
      }
      await tester.pumpWidget(const SizedBox());
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
