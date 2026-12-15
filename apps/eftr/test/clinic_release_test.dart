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
    await tester.pumpWidget(const SizedBox());
  });
}
