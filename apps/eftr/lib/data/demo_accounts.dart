import 'dart:convert';
import 'dart:io';

class DemoAccount {
  const DemoAccount({
    required this.name,
    required this.email,
    required this.password,
    required this.role,
  });
  final String name, email, password, role;
}

class DemoScenario {
  const DemoScenario({
    required this.title,
    required this.summary,
    required this.accounts,
  });
  final String title, summary;
  final List<DemoAccount> accounts;
}

class LocalOptions {
  const LocalOptions({this.apiUrl, this.scenarios = const []});
  final String? apiUrl;
  final List<DemoScenario> scenarios;

  static Future<LocalOptions> read(List<String> arguments) async {
    String? manifest, apiUrl;
    for (final argument in arguments) {
      if (argument.startsWith('--local-api-port=')) {
        final port = int.tryParse(argument.split('=').last);
        if (port == null || port < 1024 || port > 65535) {
          throw const FormatException('Yerel servis portu geçersiz.');
        }
        apiUrl = 'http://127.0.0.1:$port';
      }
      if (argument.startsWith('--demo-accounts=')) {
        manifest = argument.substring('--demo-accounts='.length);
      }
    }
    if (manifest == null) return LocalOptions(apiUrl: apiUrl);
    // Örnek parolalar yalnızca yerel serviste kullanılabilir.
    if (apiUrl == null) {
      throw const FormatException('Örnek ortam yerel servis gerektirir.');
    }
    final file = File(manifest);
    if (await file.length() > 64 * 1024) {
      throw const FormatException('Örnek hesap dosyası çok büyük.');
    }
    final content =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    if (![
      'clinical-workbench-v1',
      'clinical-workbench-v2',
    ].contains(content['dataset'])) {
      throw const FormatException('Örnek ortam sürümü desteklenmiyor.');
    }
    final scenarios = <DemoScenario>[];
    for (final scenario in content['scenarios'] as List) {
      final accounts = <DemoAccount>[];
      for (final entry in scenario['accounts'] as List) {
        final email = entry['email'] as String;
        if (!email.endsWith('@example.com')) {
          throw const FormatException(
            'Yalnızca örnek hesaplar kullanılabilir.',
          );
        }
        accounts.add(
          DemoAccount(
            name: entry['name'],
            email: email,
            password: entry['password'],
            role: entry['role'],
          ),
        );
      }
      scenarios.add(
        DemoScenario(
          title: scenario['title'],
          summary: scenario['summary'],
          accounts: accounts,
        ),
      );
    }
    return LocalOptions(apiUrl: apiUrl, scenarios: scenarios);
  }
}
