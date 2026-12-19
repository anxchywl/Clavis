import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../support.dart';
import 'screen_support.dart';

void main() {
  testWidgets('the whole week is on one screen of a phone', (tester) async {
    usePhone(tester);
    await show(tester, host(testRepository(policy)));
    expect(find.text('Piano room'), findsOneWidget);
    expect(find.text('0 of 2 hours booked'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('free\$')), findsNWidgets(7 * 13));
    final last = cell(21, 'free', day: 'Sunday, September 27');
    expect(tester.getBottomRight(last).dy, lessThan(844));
    expect(tester.getBottomRight(last).dx, lessThanOrEqualTo(390));
    await stop(tester);
  });

  testWidgets('each hour says whose it is', (tester) async {
    usePhone(tester);
    final repo = testRepository(
      policy,
      seed: [
        testBooking(policy),
        testBooking(policy, owner: 'student-b', hour: 12),
      ],
    );
    await show(tester, host(repo));
    expect(cell(9, 'yours'), findsOneWidget);
    expect(cell(12, 'taken'), findsOneWidget);
    expect(cell(13, 'free'), findsOneWidget);
    expect(find.text('1 of 2 hours booked'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('this week can be seen but not booked', (tester) async {
    usePhone(tester);
    await show(tester, host(testRepository(policy)));
    await tester.tap(find.text('This week'));
    await tester.pumpAndSettle();
    expect(
      cell(9, 'cannot be booked', day: 'Monday, September 14'),
      findsOneWidget,
    );
    expect(find.text('Next week is open'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a swipe turns the week and stops at both ends', (tester) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy));
    await show(tester, host(repo));
    final grid = find.text('12:00');
    await tester.fling(grid, const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(cell(9, 'free'), findsOneWidget);
    await tester.fling(grid, const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(cell(9, 'free'), findsNothing);
    final loads = repo.loadCount;
    await tester.fling(grid, const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(repo.loadCount, loads);
    await tester.fling(grid, const Offset(-200, 0), 1000);
    await tester.pumpAndSettle();
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('the bell stands in the header and tells the host', (
    tester,
  ) async {
    usePhone(tester);
    final isReminding = ValueNotifier(false);
    addTearDown(isReminding.dispose);
    var now = policy.date(2026, 9, 20, 20);
    Widget app() => host(
      testRepository(policy, now: () => now),
      now: () => now,
      isReminding: isReminding,
      onRemindChanged: (isOn) => isReminding.value = isOn,
    );
    await show(tester, app());
    expect(find.text('Next week opens Sunday at 21:00'), findsOneWidget);
    final bell = find.bySemanticsLabel('Remind me when booking opens');
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(isReminding.value, isTrue);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);
    await tester.tap(bell);
    await tester.pumpAndSettle();
    expect(isReminding.value, isFalse);

    now = openingTime;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(bell, findsOneWidget);
    await stop(tester);
  });

  testWidgets('without a host that reminds there is no bell', (tester) async {
    usePhone(tester);
    await show(
      tester,
      host(
        testRepository(policy),
        now: () => policy.date(2026, 9, 16, 12),
        isStill: true,
      ),
    );
    expect(find.text('Next week opens Sunday at 21:00'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none_rounded), findsNothing);
    await stop(tester);
  });

  testWidgets('a reduced limit is said', (tester) async {
    usePhone(tester);
    await show(tester, host(testRepository(policy, limit: 1)));
    expect(find.text('0 of 1 hours booked'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('0 of 1 hours booked')).dy,
      greaterThan(tester.getBottomLeft(find.text('21:00')).dy),
    );
    expect(find.text('Your weekly limit is reduced'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an outage offers a retry that brings the week', (tester) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..loadFailure = PianoRoomFailureCode.serviceUnavailable;
    await show(tester, host(repo));
    expect(find.text('Piano room is unavailable right now.'), findsOneWidget);
    repo.loadFailure = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a failed refresh keeps the week and says so', (tester) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy));
    await show(tester, host(repo));
    repo.loadFailure = PianoRoomFailureCode.offline;
    await tester.fling(find.text('12:00'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(
      find.text('You are offline. The hours may have changed.'),
      findsOneWidget,
    );
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an open week goes on refreshing after a failure', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy));
    var now = openingTime;
    await show(tester, host(repo, now: () => now));
    final stale = find.text('You are offline. The hours may have changed.');
    Future<void> tick() async {
      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
    }

    repo.loadFailure = PianoRoomFailureCode.offline;
    await tick();
    await tester.pump();
    expect(stale, findsOneWidget);

    // the next try does not blink the line away
    await tick();
    expect(stale, findsOneWidget);
    await tester.pump();

    repo.loadFailure = null;
    await tick();
    await tester.pump();
    expect(stale, findsNothing);
    expect(repo.loadCount, 4);
    await stop(tester);
  });

  testWidgets('a refused campus account gets no retry and no week', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..loadFailure = PianoRoomFailureCode.campusAccountRequired;
    await show(tester, host(repo));
    expect(find.textContaining('for NU students'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Next week'), findsNothing);
    await stop(tester);
  });

  testWidgets('an empty schedule can be asked for again', (tester) async {
    usePhone(tester);
    final repo = testRepository(policy)..emptySchedule = true;
    await show(tester, host(repo));
    expect(find.text('No schedule for this week'), findsOneWidget);
    repo.emptySchedule = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  for (final (locale, size) in [
    ('ru', const Size(320, 720)),
    ('kk', const Size(320, 720)),
    ('kk', const Size(720, 320)),
  ]) {
    testWidgets('large $locale text fits ${size.width.round()} wide', (
      tester,
    ) async {
      usePhone(tester, size: size);
      final isReminding = ValueNotifier(true);
      addTearDown(isReminding.dispose);
      for (final now in [openingTime, policy.date(2026, 9, 16, 12)]) {
        await show(
          tester,
          host(
            testRepository(policy, now: () => now, limit: 1),
            now: () => now,
            locale: Locale(locale),
            brightness: Brightness.dark,
            textScale: 2,
            isReminding: isReminding,
            onRemindChanged: (_) {},
          ),
        );
        expect(tester.takeException(), isNull);
        await stop(tester);
      }
    });
  }
}
