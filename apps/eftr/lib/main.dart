import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'data/api.dart';
import 'data/demo_accounts.dart';
import 'state/workspace.dart';
import 'ui/auth_screen.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main([List<String> arguments = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  final options = await LocalOptions.read(arguments);
  runApp(
    ChangeNotifierProvider(
      create: (_) =>
          Workspace(Api(baseUrl: options.apiUrl), scenarios: options.scenarios),
      child: const EftrApp(),
    ),
  );
}

class EftrApp extends StatelessWidget {
  const EftrApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    key: ValueKey(context.watch<Workspace>().account?.id ?? 'anonymous'),
    title: 'E-FTR',
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    locale: const Locale('tr'),
    supportedLocales: const [Locale('tr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: context.watch<Workspace>().account == null
        ? const AuthScreen()
        : const HomeScreen(),
  );
}
