import 'dart:async';

import 'package:aurora_music/core/online_status.dart';
import 'package:aurora_music/features/online/presentation/online_settings.dart';
import 'package:aurora_music/shared/theme/atelier_theme.dart';
import 'package:aurora_music/shared/theme/brasa_theme.dart';
import 'package:aurora_music/shared/theme/modern_theme.dart';
import 'package:aurora_music/shared/theme/slush_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final (name, build) in [
    ('Atelier', auroraTheme),
    ('Modern', modernTheme),
    ('Brasa', brasaTheme),
    ('Slush', slushTheme),
  ]) {
    testWidgets('$name checks once, reports failure and permits retry', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      var request = Completer<bool>();
      var calls = 0;
      final status = OnlineStatus(
        preferences: await SharedPreferences.getInstance(),
        enabled: true,
        probe: (_) {
          calls++;
          return request.future;
        },
      );
      addTearDown(status.dispose);
      final button = find.byKey(const ValueKey('online-check'));
      const accent = Color(0xffe86927);
      for (final still in [false, true]) {
        final dark = name == 'Brasa' || !still;
        await tester.pumpWidget(
          MaterialApp(
            theme: build(dark ? Brightness.dark : Brightness.light, accent),
            home: MediaQuery(
              data: MediaQueryData(
                disableAnimations: still,
                textScaler: TextScaler.linear(still ? 1.5 : 1),
              ),
              child: Scaffold(
                body: SizedBox(
                  width: 320,
                  child: ListView(children: [OnlineSettings(status: status)]),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(button);
        await tester.pump();
        expect(button.hitTestable(), findsOneWidget);
        final width = tester.getSize(button).width;
        expect(find.text('Comprobar ahora'), findsOneWidget);
        final probeCount = calls;
        request = Completer<bool>();
        final gesture = await tester.startGesture(tester.getCenter(button));
        await tester.pump(const Duration(milliseconds: 130));
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.getRect(button).width, still ? width : lessThan(width));
        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.text('Comprobando…'), findsOneWidget);
        expect(
          find.byType(CircularProgressIndicator),
          still ? findsNothing : findsOneWidget,
        );
        expect(tester.getSize(button).width, width);
        expect(tester.widget<TextButton>(button).onPressed, isNull);
        await tester.tap(button);
        expect(calls, probeCount + 1);
        request.complete(false);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Sin respuesta'), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('Reintentar'), findsOneWidget);
        request = Completer<bool>();
        await tester.ensureVisible(button);
        await tester.pump();
        await tester.tap(button);
        await tester.pump();
        request.complete(true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Servidor en línea'), findsOneWidget);
        expect(calls, probeCount + 2);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('Comprobar ahora'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets(
    'el interruptor pasa a modo local y «comprobar» detecta el servidor',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      var up = false;
      final status = OnlineStatus(
        preferences: prefs,
        enabled: true,
        probe: (_) async => up,
      );
      addTearDown(status.dispose);
      String statusText() => tester
          .widget<Text>(find.byKey(const ValueKey('online-status')))
          .data!;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: OnlineSettings(status: status)),
        ),
      );
      await tester.runAsync(() => status.available());
      await tester.pump();
      expect(statusText(), contains('no responde'));

      up = true;
      await tester.tap(find.byKey(const ValueKey('online-check')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      expect(statusText(), contains('El servidor responde'));

      await tester.tap(find.byKey(const ValueKey('online-switch')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      expect(status.mode, OnlineMode.off);
      expect(statusText(), contains('Modo local'));
      expect(find.byKey(const ValueKey('online-check')), findsNothing);
    },
  );
}
