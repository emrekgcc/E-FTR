import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/data/demo_accounts.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  test(
    'A clinic package uses the configured HTTPS host and ignores demo inputs',
    () async {
      final options = await LocalOptions.read(
        ['--local-api-port=8765', '--demo-accounts=missing-example.json'],
        clinicRelease: true,
        configuredApiUrl: 'https://ftr.example.com/',
      );
      expect(options.apiUrl, 'https://ftr.example.com');
      expect(options.clinicRelease, isTrue);
      expect(options.scenarios, isEmpty);
      for (final invalid in [
        '',
        'http://localhost:8765',
        'https://ftr.example.com/subpath',
      ]) {
        await expectLater(
          LocalOptions.read([], clinicRelease: true, configuredApiUrl: invalid),
          throwsFormatException,
        );
      }
    },
  );

  testWidgets('The clinic desktop menu exposes exercise and messages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final state =
        Workspace(
            Api(client: MockClient((_) async => http.Response('[]', 200))),
            ftrOnly: true,
          )
          ..account = const Account(
            id: 'expert',
            name: 'Kurmaca Fizyoterapist',
            email: 'ornek@example.com',
            role: 'expert',
          );
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const EftrApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Egzersiz Atama'), findsWidgets);
    expect(find.text('Mesajlar'), findsWidgets);
    expect(find.text('Öğün Planları'), findsNothing);
    expect(find.byTooltip('Örnek hesabı değiştir'), findsNothing);
    for (final (index, emptyTitle) in [
      (2, 'Egzersiz takibi açılmadı'),
      (3, 'Muayene ve ölçüm kaydı yok'),
      (4, 'Henüz konuşma yok'),
      (8, 'Henüz dosya takibi yok'),
    ]) {
      await tester.tap(find.byKey(ValueKey('workspace-section-$index')));
      await tester.pumpAndSettle();
      expect(find.text(emptyTitle), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Clinic sections are distinct and new files trigger alerts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const user = {
      'id': 'expert',
      'name': 'Kurmaca Fizyoterapist',
      'email': 'expert@example.com',
      'role': 'expert',
    };
    var fileShared = false;
    var fileSeen = false;
    Json care() => {
      'id': 'care',
      'status': 'approved',
      'clinic_id': 'clinic',
      'clinic_name': 'Kurmaca Klinik',
      'specialty': 'physiotherapy',
      'patient_id': 'patient',
      'patient_name': 'Kurmaca Hasta',
      'expert_id': 'expert',
      'expert_name': user['name'],
      'current_exercise_count': 0,
      'attachment_count': fileShared ? 1 : 0,
      'unread': fileShared && !fileSeen ? 1 : 0,
      if (fileShared) ...{
        'last_message_kind': 'file',
        'last_message_at': '2026-12-19T10:00:00Z',
        'last_message_from_self': false,
      },
    };
    final state =
        Workspace(
            Api(
              client: MockClient((request) async {
                if (request.url.path == '/v1/relationships/care/seen') {
                  expect(
                    jsonDecode(request.body)['message_id'],
                    'file-message',
                  );
                  fileSeen = true;
                  return http.Response('{}', 200);
                }
                final Object value = switch (request.url.path) {
                  '/v1/relationships' => [care()],
                  '/v1/relationships/care' => {
                    ...care(),
                    'messages': [
                      if (fileShared)
                        {
                          'id': 'file-message',
                          'sender_id': 'patient',
                          'body': '',
                          'attachment_id': 'file',
                          'created_at': '2026-12-19T10:00:00Z',
                        },
                    ],
                    'attachments': [
                      if (fileShared)
                        {
                          'id': 'file',
                          'filename': 'Kurmaca-rapor.pdf',
                          'mime_type': 'application/pdf',
                          'size': 100,
                          'uploader_id': 'patient',
                        },
                    ],
                  },
                  '/v1/clinics' => [],
                  '/v1/auth/me' => user,
                  _ => throw StateError(request.url.path),
                };
                return http.Response.bytes(utf8.encode(jsonEncode(value)), 200);
              }),
            ),
            ftrOnly: true,
          )
          ..account = Account.fromJson(user)
          ..relationships = [Care.fromJson(care())];
    addTearDown(state.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: state, child: const EftrApp()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Klinik çalışma alanı'), findsOneWidget);
    expect(find.text('Hasta dosyasını aç'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clinic-filter-unread')));
    await tester.pumpAndSettle();
    expect(find.text('Bu listede takip yok'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clinic-filter-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('clinic-queue-care')), findsOneWidget);
    Future<void> section(int index, String title) async {
      await tester.tap(find.byKey(ValueKey('workspace-section-$index')));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await section(6, 'HASTA');
    expect(find.byKey(const ValueKey('patient-row-care')), findsOneWidget);
    await section(2, 'Program bekleyen');
    await tester.tap(find.byKey(const ValueKey('module-row-care')));
    await tester.pumpAndSettle();
    expect(find.text('Program hazırla'), findsOneWidget);
    expect(find.text('Program bekleyen'), findsOneWidget);
    await section(3, 'İlk muayenesi bekleyen');
    await tester.tap(find.byKey(const ValueKey('module-row-care')));
    await tester.pumpAndSettle();
    expect(find.text('Ölçüt ekle'), findsOneWidget);
    expect(find.text('İlk muayenesi bekleyen'), findsOneWidget);
    await section(4, 'Konuşmalar');
    await tester.tap(find.byKey(const ValueKey('module-row-care')));
    await tester.pumpAndSettle();
    expect(state.selected?.id, 'care');
    expect(find.byKey(const ValueKey('module-row-care')), findsOneWidget);
    expect(find.byKey(const ValueKey('message-composer')), findsOneWidget);
    expect(find.text('Hasta dosyası'), findsOneWidget);
    await section(8, 'Henüz dosyası olmayan takipler');
    await section(5, 'Bekleyen katılım isteği yok');

    fileShared = true;
    await state.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Yeni dosya paylaşıldı.'), findsOneWidget);
    await tester.tap(find.byTooltip('Bildirimler (1 yeni)'));
    await tester.pumpAndSettle();
    expect(find.text('Dosya paylaşıldı'), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    await section(8, 'Dosya bulunan takipler');
    expect(find.text('1 paylaşılan dosya'), findsOneWidget);
    await section(4, 'Dosya paylaşıldı');
    await tester.tap(find.byKey(const ValueKey('module-row-care')));
    await tester.pumpAndSettle();
    expect(find.text('Kurmaca-rapor.pdf'), findsOneWidget);
    expect(find.byKey(const ValueKey('message-composer')), findsOneWidget);
    expect(fileSeen, isTrue);
    expect(state.unreadMessages, 0);

    tester.view.physicalSize = const Size(920, 760);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    await tester.pumpAndSettle();
    await section(0, 'Klinik çalışma alanı');
    await section(2, 'Program bekleyen');
    tester.view.physicalSize = const Size(360, 760);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
