import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'data/api.dart';
import 'data/demo_accounts.dart';
import 'data/firebase_phone_notifications.dart';
import 'data/session_storage.dart';
import 'state/workspace.dart';
import 'ui/auth_screen.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main([List<String> arguments = const []]) async {
  WidgetsFlutterBinding.ensureInitialized();
  final LocalOptions options;
  try {
    options = await LocalOptions.read(arguments);
  } on FormatException catch (error) {
    runApp(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: Center(child: Text(error.message))),
      ),
    );
    return;
  }
  runApp(
    ChangeNotifierProvider(
      create: (_) {
        final api = Api(baseUrl: options.apiUrl);
        return Workspace(
          api,
          liveMessages: true,
          ftrOnly: options.clinicRelease,
          phoneNotifications: options.clinicRelease
              ? FirebasePhoneNotifications.forEndpoint(api.baseUrl)
              : null,
          scenarios: options.scenarios,
          sessionStorage: options.scenarios.isEmpty
              ? DeviceSessionStorage.forEndpoint(api.baseUrl)
              : null,
        )..restoreSession();
      },
      child: const EftrApp(),
    ),
  );
}

class EftrApp extends StatefulWidget {
  const EftrApp({super.key});

  @override
  State<EftrApp> createState() => _EftrAppState();
}

class _EftrAppState extends State<EftrApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<Workspace>().onResume();
    }
  }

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
