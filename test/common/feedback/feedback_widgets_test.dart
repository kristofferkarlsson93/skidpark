import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_email_sender_method_channel/flutter_email_sender_method_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:skidpark/common/feedback/feedback_fallback_dialog.dart';
import 'package:skidpark/features/more_page/screens/more_page.dart';

void main() {
  testWidgets(
    'fallback remains readable and actionable on small screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      bool? exportChosen;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => exportChosen =
                    await showFeedbackFallback(context, hasAttachment: true),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
        isTrue,
      );
      expect(find.text('Exportera test').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Exportera test'));
      await tester.pumpAndSettle();
      expect(exportChosen, isTrue);
    },
  );

  for (final width in [320.0, 360.0, 390.0, 430.0, 600.0]) {
    testWidgets('More page fits $width logical pixels and large text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: const MorePage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Frågor eller synpunkter?'), findsOneWidget);
      expect(find.text('Om mätningarna'), findsOneWidget);
      expect(find.text('Skicka feedback').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.text('Kopiera adress'));
      await tester.pumpAndSettle();
      expect(find.text('Kopiera adress').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.text('Integritetspolicy'));
      await tester.pumpAndSettle();
      expect(find.text('Integritetspolicy').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('contact actions stay reachable after rotation', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    tester.view.physicalSize = const Size(800, 360);
    await tester.pumpWidget(const MaterialApp(home: MorePage()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final size in [const Size(360, 800), const Size(800, 360)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Kopiera adress'));
      await tester.pumpAndSettle();
      expect(find.text('Kopiera adress').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.text('Skicka feedback'));
      await tester.pumpAndSettle();
      expect(find.text('Skicka feedback').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
    'general feedback prevents duplicate composers and recovers after cancellation',
    (tester) async {
      PackageInfo.setMockInitialValues(
        appName: 'Glidlabbet',
        packageName: 'skidpark',
        version: '1.0.0',
        buildNumber: '7',
        buildSignature: '',
      );
      MethodChannelFlutterEmailSender.registerWith();
      const channel = MethodChannel('flutter_email_sender');
      final composer = Completer<String>();
      var composeCount = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'getCapabilities') return {'canSend': true};
        composeCount++;
        return composer.future;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(const MaterialApp(home: MorePage()));
      await tester.tap(find.text('Skicka feedback'));
      await tester.pumpAndSettle();
      expect(composeCount, 1);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Skicka feedback'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Skicka feedback'));
      await tester.pump();
      expect(composeCount, 1);
      composer.complete('cancelled');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Skicka feedback'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );
}
