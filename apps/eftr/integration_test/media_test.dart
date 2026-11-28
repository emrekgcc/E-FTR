import 'dart:convert';
import 'dart:io';
import 'package:eftr/data/api.dart';
import 'package:eftr/main.dart' as app;
import 'package:eftr/ui/media_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const accountsFile = String.fromEnvironment('DEMO_ACCOUNTS_FILE');
  const videoFile = String.fromEnvironment('DEMO_VIDEO_FILE');
  testWidgets(
    'Assigned private MP4 plays in the native Windows patient view',
    (tester) async {
      if (accountsFile.isEmpty || videoFile.isEmpty) {
        fail('Yalnızca örnek hesap ve test videosu yollarını belirtin.');
      }
      final accounts = jsonDecode(await File(accountsFile).readAsString());
      final api = Api();
      final session = await api.request(
        'POST',
        '/v1/auth/login',
        body: {
          'email': accounts['expert_0']['email'],
          'password': accounts['expert_0']['password'],
        },
      );
      api.token = session['token'];
      final cares = await api.request('GET', '/v1/relationships') as List;
      final care = cares.firstWhere(
        (entry) =>
            entry['patient_name'] == 'Deniz Örnek' &&
            entry['status'] == 'approved',
      );
      final uploaded = await api.upload(
        care['clinic_id'],
        'video-check.mp4',
        await File(videoFile).readAsBytes(),
        library: true,
      );
      final title =
          'Video kontrolü ${DateTime.now().millisecondsSinceEpoch} · Örnek';
      await api.request(
        'POST',
        '/v1/relationships/${care['id']}/programs',
        body: {
          'title': title,
          'starts_on': DateFormat('yyyy-MM-dd').format(DateTime.now()),
          'weekdays': [1, 2, 3, 4, 5, 6, 7],
          'items': [
            {
              'name': 'Teknik video testi · Tedavi içeriği değildir',
              'media_id': uploaded['id'],
            },
          ],
        },
        key: mutationId(),
      );
      await api.request('POST', '/v1/auth/logout');
      api.close();
      Future<void> waitFor(Finder finder) async {
        for (int i = 0; i < 120 && finder.evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      await app.main();
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        accounts['patient_1']['email'],
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        accounts['patient_1']['password'],
      );
      await tester.tap(find.text('Giriş yap'));
      await waitFor(find.text('Denge Fizyoterapi · Örnek'));
      await tester.tap(find.text('Denge Fizyoterapi · Örnek').last);
      await waitFor(find.text(title));
      await tester.tap(find.byKey(const ValueKey('care-tab-1')));
      await tester.pumpAndSettle();
      final button = find.text('İçeriği aç').last;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await waitFor(find.byType(MediaViewer));
      for (
        int i = 0;
        i < 120 && find.byTooltip('Oynat').evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (find.byTooltip('Oynat').evaluate().isEmpty) {
        final dynamic viewerState = tester.state(find.byType(MediaViewer));
        final VideoPlayerController? failedController = viewerState.controller;
        fail(
          'Video açılamadı: ${failedController?.value.errorDescription?.replaceAll(RegExp(r"Bearer [A-Za-z0-9_-]+"), "[redacted]") ?? "Başlatma tamamlanmadı"}',
        );
      }
      final player = tester.widget<VideoPlayer>(find.byType(VideoPlayer));
      expect(player.controller.value.isInitialized, isTrue);
      expect(player.controller.value.size, const Size(320, 180));
      await tester.tap(find.byTooltip('Oynat'));
      await tester.pump(const Duration(milliseconds: 300));
      await Future<void>.delayed(const Duration(seconds: 1));
      await tester.pump();
      expect(player.controller.value.position.inMilliseconds, greaterThan(0));
      expect(player.controller.value.hasError, isFalse);
      await tester.tap(find.byTooltip('Duraklat'));
      await tester.pump();
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(find.byType(VideoPlayer), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
