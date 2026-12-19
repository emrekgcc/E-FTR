import 'dart:convert';
import 'dart:io';

import 'package:eftr/data/api.dart';
import 'package:eftr/data/firebase_phone_notifications.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/io_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const endpoint = String.fromEnvironment('API_BASE_URL');
  const email = String.fromEnvironment('CLINIC_TEST_EMAIL');
  const password = String.fromEnvironment('CLINIC_TEST_PASSWORD');
  const message = 'Kurmaca Firebase arka plan mesajı';
  const filePush = bool.fromEnvironment('CLINIC_TEST_FILE_PUSH');

  testWidgets(
    'Firebase message arrives while the patient app is backgrounded',
    (tester) async {
      final uri = Uri.parse(endpoint);
      expect(uri.host, isNotEmpty);
      expect(uri.scheme, 'https');
      expect(email, endsWith('@example.com'));
      const ca = String.fromEnvironment('CLINIC_TEST_CA');
      expect(ca.isNotEmpty, uri.host == '127.0.0.1');
      final trusted = ca.isEmpty
          ? null
          : (SecurityContext()..setTrustedCertificatesBytes(base64Decode(ca)));
      final client = IOClient(
        HttpClient(context: trusted)..idleTimeout = const Duration(seconds: 3),
      );
      final phone = FirebasePhoneNotifications.forEndpoint(endpoint);
      expect(
        phone,
        isNotNull,
        reason: 'Real Firebase client config is required.',
      );
      final state = Workspace(
        Api(client: client, baseUrl: endpoint),
        liveMessages: true,
        ftrOnly: true,
        phoneNotifications: phone,
      );
      addTearDown(() async {
        if (state.account != null) await state.signOut();
        state.dispose();
      });
      await tester.pumpWidget(
        ChangeNotifierProvider.value(value: state, child: const EftrApp()),
      );
      await state.signIn(email, password);
      expect(state.account, isNotNull, reason: state.error);
      expect(state.relationships.single.status, 'approved');
      expect(state.unreadMessages, 0);

      Future<void> waitUntil(
        bool Function() condition, {
        Duration limit = const Duration(minutes: 2),
      }) async {
        final end = DateTime.now().add(limit);
        while (!condition() && DateTime.now().isBefore(end)) {
          await tester.pump(const Duration(milliseconds: 150));
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
        expect(
          condition(),
          isTrue,
          reason: state.notificationError ?? state.error,
        );
      }

      await waitUntil(
        () => state.notificationAvailable && !state.notificationBusy,
      );
      await tester.tap(find.byTooltip('Menü'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<int>, 'Profil'));
      await tester.pumpAndSettle();
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Telefon bildirimleri',
      );
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await waitUntil(
        () => !state.notificationBusy && state.notificationActive,
      );
      final registered = await state.api.request('GET', '/v1/push-device');
      expect(registered['registered'], isTrue);
      debugPrint('QA FCM: patient registered; background the application now');

      final binding = WidgetsBinding.instance;
      var paused = false;
      await waitUntil(() {
        if (binding.lifecycleState == AppLifecycleState.paused ||
            binding.lifecycleState == AppLifecycleState.hidden) {
          paused = true;
        }
        return paused &&
            binding.lifecycleState == AppLifecycleState.resumed &&
            state.unreadMessages > 0;
      }, limit: const Duration(minutes: 5));

      await state.selectCare(state.relationships.single);
      final care = state.selected!;
      if (filePush) {
        final file = care.attachments.singleWhere(
          (entry) => entry['filename'] == 'Kurmaca-bildirim.pdf',
        );
        expect(
          care.messages.any((entry) => entry['attachment_id'] == file['id']),
          isTrue,
        );
      } else {
        expect(care.messages.any((entry) => entry['body'] == message), isTrue);
      }
      debugPrint(
        'QA FCM: message present after background notification and resume',
      );
      await state.signOut();
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
