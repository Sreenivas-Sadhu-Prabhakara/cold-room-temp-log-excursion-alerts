import 'package:cold_room_log/data/book_repository.dart';
import 'package:cold_room_log/data/book_store.dart';
import 'package:cold_room_log/domain/analysis.dart';
import 'package:cold_room_log/domain/audit.dart';
import 'package:cold_room_log/domain/clock.dart';
import 'package:cold_room_log/domain/model.dart';
import 'package:cold_room_log/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures.dart' as fx;

/// Runs the real widget tree over a log held in memory, with a clock the
/// test moves by hand.
int clock = parseStamp('2026-12-08 10:00')!;

Future<BookStore> pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  clock = parseStamp('2026-12-08 10:00')!;
  final store = BookStore(
    BookRepository.unavailable(),
    Book.empty,
    () => clock,
  );
  await tester.pumpWidget(ColdRoomLogApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

Future<void> see(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      f,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
  expect(f, findsOneWidget);
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final f = find.widgetWithText(TextField, label);
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
  await tester.enterText(f.last, value);
  await tester.pumpAndSettle();
}

Future<void> addChamber(WidgetTester tester) async {
  await tapText(tester, 'Add chamber');
  await enter(tester, 'Chamber name *', 'Cold room 1');
  expect(find.text('4.0'), findsOneWidget); // chiller defaults
  await tapText(tester, 'Add chamber');
}

void main() {
  testWidgets('an empty log explains the first step', (tester) async {
    await pumpApp(tester);
    expect(find.text('Cold-room log'), findsOneWidget);
    expect(find.text('No chambers yet.'), findsOneWidget);
    expect(find.textContaining('gave the app no storage'), findsOneWidget);
  });

  testWidgets(
    'chamber → reading in range → reading out of range → alert → action',
    (tester) async {
      final store = await pumpApp(tester);
      await addChamber(tester);
      expect(find.text('NO READINGS'), findsOneWidget);

      await tapText(tester, 'Log reading · Cold room 1');
      await enter(tester, 'Temperature °C *', '3.5');
      await tapText(tester, 'Save reading');
      expect(find.text('OK'), findsOneWidget);
      expect(
        find.textContaining('Last 3.5 °C at 2026-12-08 10:00'),
        findsOneWidget,
      );

      clock += 40;
      await tapText(tester, 'Log reading · Cold room 1');
      await enter(tester, 'Read at *', '2026-12-08 10:25');
      await enter(tester, 'Temperature °C *', '6.5');
      expect(
        find.text('OUT OF RANGE: 6.5 °C is 2.5 °C above the limit of 4.0 °C'),
        findsOneWidget,
      );
      await tapText(tester, 'Save reading');
      expect(find.text('OUT OF RANGE — Cold room 1'), findsOneWidget);
      await tapText(tester, 'Record action now');
      await enter(tester, 'What was done *', 'Door was open. Closed it.');
      await tapText(tester, 'Save action');

      expect(
        find.textContaining('ALERT: Cold room 1 is out of range'),
        findsOneWidget,
      );
      expect(find.text('OUT OF RANGE'), findsOneWidget);

      final b = store.book;
      expect(b.readings.length, 2);
      expect(b.readings.last.centi, 650);
      expect(b.actions.single.excursionStart, parseStamp('2026-12-08 10:25'));
      expect(verifyChain(b.log).ok, isTrue);
      expect(verifyBook(b), isEmpty);

      await tapText(tester, 'Cold room 1');
      expect(find.text('CHECK'), findsOneWidget);
      await see(tester, find.text('POSSIBLE EXCURSION'));
      await see(
        tester,
        find.textContaining('Action 2026-12-08 10:40: Door was open'),
      );
    },
  );

  testWidgets('import a logger CSV, void a reading, audit stays intact', (
    tester,
  ) async {
    final store = await pumpApp(tester);
    await addChamber(tester);
    await tapText(tester, 'Cold room 1');
    await tapText(tester, 'Import data-logger CSV');
    await enter(
      tester,
      'Logger CSV *',
      'Time,Temp\n2026-12-08 08:00,3.0\n2026-12-08 08:15,3.2\n2026-12-08 08:30,3.1\n',
    );
    expect(find.text('3 readings found'), findsOneWidget);
    expect(find.text('Line 1 skipped: no date and time'), findsOneWidget);
    await tapText(tester, 'Import 3 readings');
    expect(store.book.readings.length, 3);
    expect(find.text('IN CONTROL'), findsOneWidget);
    expect(
      store.book.readings.every((r) => r.source == ReadingSource.sensor),
      isTrue,
    );

    await see(tester, find.text('Readings (3)'));
    await tester.ensureVisible(find.byTooltip('Void this reading').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Void this reading').first);
    await tester.pumpAndSettle();
    await enter(tester, 'Reason *', 'Probe in the door');
    await tapText(tester, 'Void reading');
    expect(
      store.book.readings.where((r) => r.isVoid).single.voidReason,
      'Probe in the door',
    );

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Audit log'));
    await tester.pumpAndSettle();
    expect(find.text('RECORD INTACT'), findsOneWidget);
    expect(find.text(store.book.log.last.hash), findsOneWidget);
    expect(
      review(
        store.book,
        store.book.chambers.single.id,
        0,
        clock + 1,
        clock,
      ).stats.count,
      2,
    );
  });

  testWidgets('the worked example: chart, excursions and an intact audit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    clock = parseStamp('2026-12-07 12:00')!;
    final store = BookStore(
      BookRepository.unavailable(),
      fx.exampleBook(),
      () => clock,
    );
    await tester.pumpWidget(ColdRoomLogApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('READING OVERDUE'), findsOneWidget); // cold room, 06:00
    expect(find.text('OUT OF RANGE'), findsNothing);

    await tapText(tester, 'Cold room 1');
    expect(find.text('EXCURSION'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'25 readings, 9 out of range')),
      findsOneWidget,
    );
    await see(tester, find.text('BRIEF, WITHIN TOLERANCE'));
    await see(tester, find.textContaining('Action 2026-12-07 06:20 by Ravi'));

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Audit log'));
    await tester.pumpAndSettle();
    expect(find.text('RECORD INTACT'), findsOneWidget);
    expect(
      find.text(
        '33 entries. Every reading, void, corrective action '
        'and limit change is chained to the one before by SHA-256.',
      ),
      findsOneWidget,
    );
  });
}
