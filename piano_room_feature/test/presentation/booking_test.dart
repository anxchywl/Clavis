import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../support.dart';
import 'screen_support.dart';

// presses are lighter
const _booked = 'HapticFeedbackType.mediumImpact';

void main() {
  testWidgets('the button stands where the tab bar of the host does', (
    tester,
  ) async {
    usePhone(tester);
    tester.view.padding = const FakeViewPadding(bottom: 34);
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    addTearDown(tester.view.reset);
    await show(tester, host(testRepository(policy)));
    await tapCell(tester, 9, 'free');
    final page = tester.getBottomLeft(find.byType(Scaffold).first).dy;
    expect(page - tester.getBottomLeft(find.byType(FilledButton)).dy, 24);
  });

  testWidgets('one picked hour is named on the button and booked', (
    tester,
  ) async {
    usePhone(tester);
    final haptics = recordHaptics(tester);
    final booked = <PianoRoomBooking>[];
    await show(tester, host(testRepository(policy), onBooked: booked.add));
    expect(find.byType(FilledButton), findsNothing);
    await tapCell(tester, 9, 'free');
    expect(cell(9, 'picked'), findsOneWidget);
    expect(haptics, isNot(contains(_booked)));
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(cell(9, 'yours'), findsOneWidget);
    expect(booked.single.start, policy.date(2026, 9, 21, 9));
    expect(find.text('1 of 2 hours booked'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(haptics.last, _booked);
    await stop(tester);
  });

  testWidgets('two picked hours are booked with one tap', (tester) async {
    usePhone(tester);
    final booked = <PianoRoomBooking>[];
    await show(tester, host(testRepository(policy), onBooked: booked.add));
    await tapCell(tester, 9, 'free');
    await tapCell(tester, 11, 'free');
    await tester.tap(find.text('Book 2 hours'));
    await tester.pumpAndSettle();
    expect(booked, hasLength(2));
    expect(find.text('Both hours booked'), findsOneWidget);
    expect(cell(10, 'cannot be booked'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a second tap takes the pick back', (tester) async {
    usePhone(tester);
    await show(tester, host(testRepository(policy)));
    await tapCell(tester, 9, 'free');
    await tapCell(tester, 9, 'picked');
    expect(cell(9, 'free'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    await stop(tester);
  });

  testWidgets('only a spinner shows while it books, a tap is not repeated', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..changes = Completer<void>();
    await show(tester, host(repo));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await tester.pump();
    expect(repo.bookRequestIds, hasLength(1));
    repo.changes!.complete();
    await tester.pumpAndSettle();
    expect(cell(9, 'yours'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an hour someone else took is named and shown as taken', (
    tester,
  ) async {
    usePhone(tester);
    final haptics = recordHaptics(tester);
    final repo = testRepository(policy)..conflictOnNextBooking = true;
    await show(tester, host(repo));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(find.text('Someone else just took Mon, 09:00.'), findsOneWidget);
    expect(cell(9, 'taken'), findsOneWidget);
    expect(haptics, isNot(contains(_booked)));
    await tapCell(tester, 10, 'free');
    expect(find.textContaining('Someone else'), findsNothing);
    expect(find.text('Book Mon, 10:00'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a lost connection keeps the pick for another try', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..mutationFailure = PianoRoomFailureCode.offline;
    await show(tester, host(repo));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(find.text('You are offline.'), findsOneWidget);
    repo.mutationFailure = null;
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(cell(9, 'yours'), findsOneWidget);
    expect(repo.bookRequestIds.toSet(), hasLength(1));
    await stop(tester);
  });

  testWidgets('a booking whose refresh failed still shows as yours', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..failLoadsAfterBook = true;
    await show(tester, host(repo));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(cell(9, 'yours'), findsOneWidget);
    expect(
      find.text('Done, but the week could not be refreshed.'),
      findsOneWidget,
    );
    await stop(tester);
  });

  testWidgets('a booking the campus refuses closes the week', (tester) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..mutationFailure = PianoRoomFailureCode.campusAccountRequired;
    await show(tester, host(repo));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(find.textContaining('for NU students'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    await stop(tester);
  });
}
