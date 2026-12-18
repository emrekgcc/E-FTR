import 'dart:async';
import 'dart:convert';

import 'package:eftr/data/api.dart';
import 'package:eftr/data/phone_notifications.dart';
import 'package:eftr/state/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Phone implements PhoneNotifications {
  final preferences = <String, bool>{};
  final rotations = StreamController<String>.broadcast();
  String? token = 'synthetic-device-token';
  Completer<String?>? pendingToken;
  int deactivations = 0;
  int permissionRequests = 0;

  @override
  Future<bool> optedIn(String accountId) async =>
      preferences[accountId] ?? false;

  @override
  Future<void> setOptIn(String accountId, bool enabled) async {
    preferences[accountId] = enabled;
  }

  @override
  Future<String?> registrationId({required bool requestPermission}) async {
    if (requestPermission) permissionRequests++;
    if (pendingToken != null) return pendingToken!.future;
    return token;
  }

  @override
  Stream<String> get registrationChanges => rotations.stream;

  @override
  Future<void> deactivate() async {
    deactivations++;
  }
}

class _SessionServer {
  String currentId = 'first';
  int sessionNumber = 0;
  final registrations = <String, String>{};
  final requests = <(String, String)>[];

  Map<String, String> get account => {
    'id': currentId,
    'name': 'Kurmaca Hasta',
    'email': '$currentId@example.com',
    'role': 'patient',
  };

  http.Response response(Object value) =>
      http.Response.bytes(utf8.encode(jsonEncode(value)), 200);

  http.Client get client => MockClient((request) async {
    final auth = request.headers['Authorization'] ?? '';
    switch (request.url.path) {
      case '/v1/auth/login':
        currentId = (jsonDecode(request.body)['email'] as String).split('@')[0];
        return response({
          'token': 'session-${++sessionNumber}',
          'user': account,
        });
      case '/v1/auth/me':
        return response(account);
      case '/v1/auth/logout':
        registrations.remove(auth);
        return response({'ok': true});
      case '/v1/relationships':
      case '/v1/clinics':
        return response([]);
      case '/v1/push-device':
        if (request.method == 'PUT') {
          final token = jsonDecode(request.body)['installation_id'] as String;
          requests.add((auth, token));
          registrations[auth] = token;
        } else if (request.method == 'DELETE') {
          registrations.remove(auth);
        }
        return response({
          'available': true,
          'registered': registrations.containsKey(auth),
        });
      default:
        fail('Unexpected path: ${request.url.path}');
    }
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempt = 0; attempt < 200 && !condition(); attempt++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(condition(), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Phone permission, token rotation, logout and opt-out are scoped to the session',
    () async {
      final phone = _Phone();
      final server = _SessionServer();
      final state = Workspace(
        Api(client: server.client),
        phoneNotifications: phone,
      );
      addTearDown(() async {
        state.dispose();
        await phone.rotations.close();
      });
      await state.signIn('first@example.com', 'synthetic');
      await _waitFor(
        () => state.notificationAvailable && !state.notificationBusy,
      );
      expect(state.notificationActive, isFalse);
      expect(phone.permissionRequests, 0);

      await state.setPhoneNotifications(true);
      expect(state.notificationActive, isTrue);
      expect(phone.preferences['first'], isTrue);
      expect(phone.permissionRequests, 1);
      expect(server.registrations['Bearer session-1'], phone.token);

      phone.rotations.add('new-synthetic-token');
      await _waitFor(
        () => server.registrations['Bearer session-1'] == 'new-synthetic-token',
      );
      await state.signOut();
      await _waitFor(() => phone.deactivations == 1);
      expect(server.registrations, isEmpty);
      expect(state.notificationActive, isFalse);
      expect(phone.preferences['first'], isTrue);

      await state.signIn('first@example.com', 'synthetic');
      await _waitFor(() => state.notificationActive && !state.notificationBusy);
      expect(server.registrations['Bearer session-2'], phone.token);
      expect(phone.permissionRequests, 1);

      await state.setPhoneNotifications(false);
      expect(state.notificationActive, isFalse);
      expect(phone.preferences['first'], isFalse);
      expect(server.registrations, isEmpty);
    },
  );

  test(
    'A token obtained after logout cannot register with another account',
    () async {
      final phone = _Phone();
      final server = _SessionServer();
      final state = Workspace(
        Api(client: server.client),
        phoneNotifications: phone,
      );
      addTearDown(() async {
        state.dispose();
        await phone.rotations.close();
      });
      await state.signIn('first@example.com', 'synthetic');
      await _waitFor(
        () => state.notificationAvailable && !state.notificationBusy,
      );
      phone.pendingToken = Completer<String?>();
      final enable = state.setPhoneNotifications(true);
      await _waitFor(() => phone.permissionRequests == 1);
      await state.signOut();
      await state.signIn('second@example.com', 'synthetic');
      phone.pendingToken!.complete('old-account-token');
      await enable;
      await _waitFor(
        () => state.notificationAvailable && !state.notificationBusy,
      );
      expect(state.account?.id, 'second');
      expect(server.requests, isEmpty);
      expect(state.notificationActive, isFalse);
      expect(phone.deactivations, 1);
    },
  );

  test(
    'Only reads and keyed message sends retry a transport disconnect',
    () async {
      final attempts = <String, int>{};
      final received = <http.Request>[];
      final api = Api(
        client: MockClient((request) async {
          received.add(request);
          final path = request.url.path;
          attempts[path] = (attempts[path] ?? 0) + 1;
          if (attempts[path] == 1) {
            throw http.ClientException('synthetic disconnect');
          }
          return http.Response('{}', 200);
        }),
      );
      addTearDown(api.close);
      api.token = 'synthetic-session';
      await api.request('GET', '/v1/relationships');
      await api.request(
        'POST',
        '/v1/relationships/one/messages',
        body: {'body': 'Kurmaca mesaj'},
        key: 'same-key',
      );
      await expectLater(
        api.request('POST', '/v1/auth/register', body: {'name': 'Kurmaca'}),
        throwsA(isA<ApiFailure>()),
      );
      expect(attempts, {
        '/v1/relationships': 2,
        '/v1/relationships/one/messages': 2,
        '/v1/auth/register': 1,
      });
      final messageRequests = received
          .where((r) => r.url.path.endsWith('/messages'))
          .toList();
      expect(messageRequests[0].headers, messageRequests[1].headers);
      expect(messageRequests[0].body, messageRequests[1].body);
    },
  );
}
