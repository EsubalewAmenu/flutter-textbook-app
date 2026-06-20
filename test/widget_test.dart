import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Flutter widget tree renders', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Text('1-12 textbooks'),
        ),
      ),
    );

    expect(find.text('1-12 textbooks'), findsOneWidget);
  });
}
