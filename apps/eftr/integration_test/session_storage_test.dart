import 'package:eftr/data/session_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('The device store keeps and removes a synthetic session', (
    _,
  ) async {
    final suffix = DateTime.now().microsecondsSinceEpoch;
    final endpoint = 'https://eftr-qa-$suffix.example.invalid';
    final otherEndpoint = 'https://eftr-other-$suffix.example.invalid';
    final store = DeviceSessionStorage.forEndpoint(endpoint)!;
    final other = DeviceSessionStorage.forEndpoint(otherEndpoint)!;
    try {
      expect(await store.read(), isNull);
      await store.write('kurmaca-oturum');
      final reopened = DeviceSessionStorage.forEndpoint(endpoint)!;
      expect(await reopened.read(), 'kurmaca-oturum');
      expect(await other.read(), isNull);
      await reopened.clear();
      expect(await store.read(), isNull);
    } finally {
      await store.clear();
    }
  });
}
