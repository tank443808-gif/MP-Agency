import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mp_agency/core/widgets/time_wheel_sheet.dart';

import 'helpers/fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  test('지난 시각이면 내일, 아니면 오늘', () {
    final now = DateTime(2026, 12, 6, 15, 0);
    expect(nextOccurrence(18, 30, now: now), DateTime(2026, 12, 6, 18, 30));
    expect(nextOccurrence(9, 0, now: now), DateTime(2026, 12, 7, 9, 0));
    expect(nextOccurrence(15, 0, now: now), DateTime(2026, 12, 7, 15, 0));
  });

  testWidgets('시간 고르기 창: 빠른 버튼 → 정하기', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await showTimeWheelSheet(
                context,
                title: '픽업 시작 시간',
                initial: DateTime.now(),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();

    expect(find.text('픽업 시작 시간'), findsOneWidget);
    expect(find.text('오후'), findsOneWidget);

    final before = DateTime.now();
    await tester.tap(find.text('1시간 뒤'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('이 시간으로 정하기'));
    await tester.pumpAndSettle();

    expect(picked, isNotNull);
    final diff = picked!.difference(before).inMinutes;
    expect(diff, inInclusiveRange(59, 66));
    expect(picked!.minute % 5, 0);
  });
}
