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
  const baseUrl = String.fromEnvironment('API_BASE_URL');

  testWidgets(
    'Four demo identities use isolated FTR and nutrition records',
    (tester) async {
      if (accountFile.isEmpty || baseUrl.isEmpty) {
        fail('Bağımsız senaryo ortamı belirtilmeli.');
      }
      final manifest = jsonDecode(await File(accountFile).readAsString());
      Future<void> waitFor(Finder finder) async {
        for (int i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> choose(String email) async {
        await waitFor(find.byKey(ValueKey('demo-$email')));
        await tester.tap(find.byKey(ValueKey('demo-$email')));
        await waitFor(find.byTooltip('Örnek hesabı değiştir'));
      }

      Future<void> switchAccount() async {
        await tester.tap(find.byTooltip('Örnek hesabı değiştir'));
        await waitFor(find.text('Örnek senaryolar'));
        expect(find.text('Özel uzman notu'), findsNothing);
      }

      await app.main([
        '--local-api-port=${Uri.parse(baseUrl).port}',
        '--demo-accounts=$accountFile',
      ]);
      await choose('selin@example.com');
      await tester.tap(find.text('Deniz Yılmaz').last);
      await waitFor(find.text('Son muayene'));
      expect(find.text('Özel uzman notu'), findsOneWidget);
      expect(find.text('Boyun sağ rotasyonu'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('care-tab-2')));
      await tester.pumpAndSettle();
      expect(find.text('Muayene geçmişi'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await switchAccount();
      await choose('deniz@example.com');
      expect(find.text('Rota Beslenme'), findsWidgets);
      await tester.tap(find.text('Denge Fizyoterapi').last);
      await waitFor(find.text('Son muayene'));
      expect(find.text('Özel uzman notu'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      expect(find.text('Geri bildirim ekle'), findsWidgets);
      expect(tester.takeException(), isNull);
      await switchAccount();
      await choose('arda@example.com');
      await tester.tap(find.text('Elif Demir').last);
      await waitFor(find.text('Son muayene'));
      expect(find.text('Vücut ağırlığı'), findsOneWidget);
      expect(find.text('Kas kütlesi'), findsOneWidget);
      expect(find.text('Özel uzman notu'), findsOneWidget);
      await switchAccount();
      await choose('elif@example.com');
      await tester.tap(find.text('Rota Beslenme').last);
      await waitFor(find.text('Son muayene'));
      expect(find.text('Özel uzman notu'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      final feedback = find.text('Geri bildirim ekle').first;
      await tester.ensureVisible(feedback);
      await tester.pumpAndSettle();
      await tester.tap(feedback);
      await waitFor(find.text('Uygulama geri bildirimi'));
      expect(find.text('Ağrı şiddeti'), findsNothing);
      await tester.tap(find.text('Kaydet').last);
      await waitFor(find.text('Tamamlandı · Düzenle'));
      expect(tester.takeException(), isNull);
      final api = Api(baseUrl: baseUrl);
      final account = manifest['scenarios'][1]['accounts'][1];
      final session = await api.request(
        'POST',
        '/v1/auth/login',
        body: {'email': account['email'], 'password': account['password']},
      );
      api.token = session['token'];
      final relationships =
          await api.request('GET', '/v1/relationships') as List;
      final care = await api.request(
        'GET',
        '/v1/relationships/${relationships.first['id']}',
      );
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final saved = (care['completions'] as List)
          .where((row) => row['scheduled_on'] == today)
          .toList();
      expect(saved.length, 1);
      expect(saved.first['pain'], isNull);
      await api.request('POST', '/v1/auth/logout');
      api.close();
      await tester.pumpWidget(const SizedBox());
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
