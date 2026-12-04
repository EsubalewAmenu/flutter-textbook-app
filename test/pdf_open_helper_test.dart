import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ebook_app/src/common/presentation/ui/screens/pdf_reader_screen.dart';
import 'package:flutter_ebook_app/src/common/presentation/ui/widgets/pdf_open_helper.dart';
import 'package:flutter_test/flutter_test.dart';

class _ReaderObserver extends NavigatorObserver {
  Route<dynamic>? lastRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    lastRoute = route;
  }
}

void main() {
  const channel = MethodChannel('ethio_digital_library/pdf_renderer');
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('$platform prepares encrypted books before opening the reader',
        (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return '/cache/decrypted.pdf';
      });
      final navigator = GlobalKey<NavigatorState>();
      final observer = _ReaderObserver();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [observer],
          home: const Scaffold(),
        ),
      );
      await openPdfForReading(
        context: navigator.currentContext!,
        path: '/downloads/encrypted.pdf',
        title: 'Grade 1',
        originalFileName: 'Grade 1.pdf',
        quiz: 'chapter-quiz',
      );
      expect(calls, hasLength(1));
      expect(calls.single.method, 'preparePdf');
      expect(calls.single.arguments, {
        'path': '/downloads/encrypted.pdf',
        'originalFileName': 'Grade 1.pdf',
      });
      // Inspect navigation without mounting PDFium in a host-only widget test.
      final route = observer.lastRoute! as MaterialPageRoute<dynamic>;
      final reader =
          route.builder(navigator.currentContext!) as PdfReaderScreen;
      expect(reader.filePath, '/cache/decrypted.pdf');
      expect(reader.storageKey, 'Grade 1.pdf');
      expect(reader.quiz, 'chapter-quiz');
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('a failed iOS preparation does not open the encrypted download',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => '');
    final navigator = GlobalKey<NavigatorState>();
    final observer = _ReaderObserver();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [observer],
        home: const Scaffold(),
      ),
    );
    final initialRoute = observer.lastRoute;
    await expectLater(
      openPdfForReading(
        context: navigator.currentContext!,
        path: '/downloads/encrypted.pdf',
        title: 'Grade 1',
        originalFileName: 'Grade 1.pdf',
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(observer.lastRoute, same(initialRoute));
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });
}
