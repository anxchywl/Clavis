import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../support.dart';
import 'screen_support.dart';

void main() {
  testWidgets('your hour is released in its sheet, which then leaves', (
    tester,
  ) async {
    usePhone(tester);
    final released = <String>[];
    final repo = testRepository(policy, seed: [testBooking(policy)]);
    await show(tester, host(repo, onReleased: released.add));
    await tapCell(tester, 9, 'yours');
    expect(find.text('Your hour'), findsOneWidget);
    expect(find.text('09:00 – 10:00'), findsOneWidget);
    expect(find.text(monday), findsOneWidget);
    expect(find.textContaining('Block D6, Room 055'), findsOneWidget);
    await tester.tap(find.text('Release'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Released'), findsOneWidget);
    expect(released, ['seed-9']);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Released'), findsNothing);
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a release that fails is said and can be tried again', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(
      testRepository(policy, seed: [testBooking(policy)]),
    )..mutationFailure = PianoRoomFailureCode.offline;
    await show(tester, host(repo));
    await tapCell(tester, 9, 'yours');
    await tester.tap(find.text('Release'));
    await tester.pumpAndSettle();
    expect(find.text('You are offline.'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('You are offline.'), findsNothing);
    expect(cell(9, 'yours'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('the sheet stays while it releases', (tester) async {
    usePhone(tester);
    final repo = SwitchableRepository(
      testRepository(policy, seed: [testBooking(policy)]),
    )..changes = Completer<void>();
    await show(tester, host(repo));
    await tapCell(tester, 9, 'yours');
    await tester.tap(find.text('Release'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Your hour'), findsOneWidget);
    repo.changes!.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Released'), findsNothing);
    await stop(tester);
  });

  for (final (status, text) in [
    (BookingStatus.confirmed, 'It can no longer be released'),
    (BookingStatus.completed, 'Completed'),
    (BookingStatus.dropped, 'Dropped, counts toward your limit'),
    (BookingStatus.noShow, 'No-show, counts toward your limit'),
  ]) {
    testWidgets('a past ${status.name} hour cannot be released', (
      tester,
    ) async {
      usePhone(tester);
      DateTime later() => policy.date(2026, 9, 21, 12);
      final repo = testRepository(
        policy,
        now: later,
        seed: [testBooking(policy, status: status)],
      );
      await show(tester, host(repo, now: later));
      await tapCell(tester, 9, 'yours');
      expect(find.text(text), findsOneWidget);
      expect(find.text('Release'), findsNothing);
      await stop(tester);
    });
  }

  testWidgets('an account change takes the open sheet with it', (tester) async {
    usePhone(tester);
    final repo = testRepository(policy, seed: [testBooking(policy)]);
    await show(tester, host(repo));
    await tapCell(tester, 9, 'yours');
    expect(find.text('Your hour'), findsOneWidget);
    const other = PianoRoomSession(
      studentId: 'student-b',
      displayName: 'Other',
    );
    await show(tester, host(testRepository(policy), session: other));
    expect(find.text('Your hour'), findsNothing);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });

  testWidgets('large Russian text fits the sheet', (tester) async {
    usePhone(tester, size: const Size(320, 720));
    final repo = testRepository(policy, seed: [testBooking(policy)]);
    await show(tester, host(repo, locale: const Locale('ru'), textScale: 2));
    await tester.tap(find.bySemanticsLabel(RegExp('ваше\$')));
    await tester.pumpAndSettle();
    expect(find.text('Освободить'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await stop(tester);
  });
}
