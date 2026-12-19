import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/data/mock_piano_room_repository.dart';

import '../support.dart';
import 'screen_support.dart';

final _opens = policy.date(2026, 9, 20, 21);

class _HeldRepository extends SwitchableRepository {
  _HeldRepository(super.inner);
  Completer<void>? answers;

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    final answer = answers;
    final week = await super.loadWeek(monday);
    await answer?.future;
    return week;
  }
}

void main() {
  late DateTime Function() now;
  late Duration skew;
  late _HeldRepository repo;

  // the server clock runs with the test, the device may drift from it
  Future<void> open(WidgetTester tester, Duration before) async {
    usePhone(tester);
    skew = Duration.zero;
    final started = tester.binding.clock.now();
    now = () => policy.local(
      _opens
          .subtract(before)
          .add(tester.binding.clock.now().difference(started))
          .add(skew),
    );
    final MockPianoRoomRepository inner = testRepository(
      policy,
      now: () => now(),
    );
    repo = _HeldRepository(inner);
    await tester.pumpWidget(host(repo, now: () => now()));
    await tester.pump();
    await tester.pump();
  }

  Future<void> showNextWeek(WidgetTester tester) async {
    await tester.tap(find.text('Next week'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  void changeState(WidgetTester tester, AppLifecycleState state) =>
      tester.binding.handleAppLifecycleStateChanged(state);

  testWidgets('free hours appear within a second of the opening', (
    tester,
  ) async {
    await open(tester, const Duration(seconds: 40));
    await showNextWeek(tester);
    final loads = repo.loadCount;
    // the poll has just passed and the next one is far
    await tester.pump(const Duration(seconds: 39));
    expect(cell(9, 'free'), findsNothing);
    expect(repo.loadCount, loads);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(cell(9, 'free'), findsOneWidget);
    expect(repo.loadCount, loads + 1);
    await stop(tester);
  });

  testWidgets('this week says that the next one is open without a request', (
    tester,
  ) async {
    await open(tester, const Duration(seconds: 10));
    final loads = repo.loadCount;
    expect(find.text('Next week opens Sunday at 21:00'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(find.text('Next week opens Sunday at 21:00'), findsNothing);
    expect(repo.loadCount, loads);
    await stop(tester);
  });

  testWidgets('a corrected clock moves the opening', (tester) async {
    await open(tester, const Duration(seconds: 40));
    // the answer brings the server's time
    skew = const Duration(seconds: 20);
    await showNextWeek(tester);
    await tester.pump(const Duration(seconds: 19));
    expect(cell(9, 'free'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump();
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an answer from before the opening is asked for again', (
    tester,
  ) async {
    await open(tester, const Duration(seconds: 10));
    final answer = repo.answers = Completer<void>();
    await tester.tap(find.text('Next week'));
    await tester.pump(const Duration(milliseconds: 9500));
    final loads = repo.loadCount;
    await tester.pump(const Duration(milliseconds: 1600));
    repo.answers = null;
    answer.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cell(9, 'free'), findsOneWidget);
    expect(repo.loadCount, loads + 1);
    await stop(tester);
  });

  testWidgets('a phone that slept over the opening loads as it wakes', (
    tester,
  ) async {
    await open(tester, const Duration(seconds: 10));
    await showNextWeek(tester);
    final loads = repo.loadCount;
    changeState(tester, AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 5));
    expect(repo.loadCount, loads);
    changeState(tester, AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(cell(9, 'free'), findsOneWidget);
    expect(repo.loadCount, loads + 1);
    await stop(tester);
  });

  testWidgets('a phone that wakes before the opening still waits for it', (
    tester,
  ) async {
    await open(tester, const Duration(minutes: 5));
    await showNextWeek(tester);
    changeState(tester, AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 4, seconds: 50));
    changeState(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(cell(9, 'free'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(cell(9, 'free'), findsOneWidget);
    await stop(tester);
  });
}
