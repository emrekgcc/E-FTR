import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:eftr/data/api.dart';
import 'package:eftr/domain/models.dart';
import 'package:eftr/main.dart';
import 'package:eftr/state/workspace.dart';
import 'package:eftr/ui/care_screen.dart';
import 'package:eftr/ui/editors.dart';
import 'package:eftr/ui/nutrition_editor.dart';
import 'package:eftr/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  const fixture = String.fromEnvironment('UI_FIXTURE');
  const output = String.fromEnvironment('UI_OUTPUT');
  testWidgets(
    'Render the updated application views with synthetic clinic records',
    (tester) async {
      final fixtures = Map<String, dynamic>.from(
        jsonDecode(File(fixture).readAsStringSync()),
      );
      await (FontLoader(
        'Inter',
      )..addFont(rootBundle.load('assets/fonts/InterVariable.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      final exercises = jsonDecode(
        File('../../services/api/eftr/data/exercises.json').readAsStringSync(),
      );
      final boundary = GlobalKey();
      Future<void> capture(
        String name,
        String email,
        Size size, {
        String? section,
      }) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        final routes = Map<String, dynamic>.from(fixtures[email]);
        final state = Workspace(
          Api(
            client: MockClient((request) async {
              dynamic value = routes[request.url.path];
              if (request.url.path == '/v1/exercises') value = exercises;
              if (request.url.path.endsWith('/media')) value = [];
              return http.Response(
                jsonEncode(value ?? []),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }),
          ),
        );
        state.account = Account.fromJson(
          Map<String, dynamic>.from(routes['/v1/auth/me']),
        );
        state.relationships = records(
          routes['/v1/relationships'],
        ).map(Care.fromJson).toList();
        state.clinics = records(routes['/v1/clinics']);
        final detail = routes.entries
            .firstWhere(
              (e) => e.key.startsWith('/v1/relationships/') && e.value is Map,
            )
            .value;
        final care = Care.fromJson(Map<String, dynamic>.from(detail));
        Widget body = const EftrApp();
        if (section != null) {
          state.selected = care;
          body = MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(),
            locale: const Locale('tr'),
            supportedLocales: const [Locale('tr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: section == 'program'
                  ? ProgramEditor(care: care, program: care.programs.first)
                  : section == 'nutrition'
                  ? NutritionEditor(care: care, plan: care.nutritionPlans.first)
                  : CareScreen(
                      care: care,
                      initialTab: section == 'patient' ? 1 : 0,
                    ),
            ),
          );
        }
        if (section == 'patient') body = const EftrApp();
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: state,
            child: RepaintBoundary(key: boundary, child: body),
          ),
        );
        await tester.pumpAndSettle();
        if (section == 'patient') {
          await tester.tap(find.byTooltip('Menü'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Egzersizler').last);
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull, reason: name);
        await tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory(output).create(recursive: true);
          await File(
            '$output/$name.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await tester.pumpWidget(const SizedBox());
        state.dispose();
      }

      await capture(
        'native-expert-dashboard',
        'selin@example.com',
        const Size(1440, 800),
      );
      await capture(
        'native-exercise-assignment',
        'selin@example.com',
        const Size(1440, 800),
        section: 'program',
      );
      await capture(
        'native-nutrition-editor',
        'arda@example.com',
        const Size(1440, 800),
        section: 'nutrition',
      );
      await capture(
        'native-patient-mobile',
        'deniz@example.com',
        const Size(390, 844),
        section: 'patient',
      );
      await capture(
        'native-patient-home',
        'deniz@example.com',
        const Size(390, 844),
      );
      await capture(
        'native-dietitian-file',
        'arda@example.com',
        const Size(1440, 800),
        section: 'file',
      );
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
    skip: fixture.isEmpty || output.isEmpty,
  );
}
