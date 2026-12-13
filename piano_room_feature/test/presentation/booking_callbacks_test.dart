import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../support.dart';
import 'screen_support.dart';

void main() {
  Future<SwitchableRepository> startBooking(
    WidgetTester tester,
    void Function(PianoRoomBooking booking) onBooked,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy))
      ..changes = Completer<void>();
    await show(tester, host(repo, onBooked: onBooked));
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pump();
    return repo;
  }

  testWidgets('a booking that outlives the closed feature is reported', (
    tester,
  ) async {
    final booked = <PianoRoomBooking>[];
    final repo = await startBooking(tester, booked.add);
    await stop(tester);
    expect(booked, isEmpty);
    repo.changes!.complete();
    await tester.pumpAndSettle();
    expect(booked, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a booking of a replaced account is not reported', (
    tester,
  ) async {
    final booked = <PianoRoomBooking>[];
    final repo = await startBooking(tester, booked.add);
    const other = PianoRoomSession(
      studentId: 'student-b',
      displayName: 'Other',
    );
    await tester.pumpWidget(
      host(testRepository(policy), session: other, onBooked: booked.add),
    );
    repo.changes!.complete();
    await tester.pumpAndSettle();
    expect(booked, isEmpty);
    await stop(tester);
  });

  testWidgets('a rebuilt host callback hears the booking without a reload', (
    tester,
  ) async {
    usePhone(tester);
    final repo = SwitchableRepository(testRepository(policy));
    final first = <String>[];
    final second = <String>[];
    await show(tester, host(repo, onBooked: (b) => first.add(b.id)));
    final loads = repo.loadCount;
    await show(tester, host(repo, onBooked: (b) => second.add(b.id)));
    expect(repo.loadCount, loads);
    await tapCell(tester, 9, 'free');
    await tester.tap(find.text('Book Mon, 09:00'));
    await tester.pumpAndSettle();
    expect(first, isEmpty);
    expect(second, hasLength(1));
    await stop(tester);
  });

  testWidgets('a throwing host callback leaves the week usable', (
    tester,
  ) async {
    usePhone(tester);
    await show(
      tester,
      host(testRepository(policy), onBooked: (_) => throw StateError('host')),
    );
    await tapCell(tester, 9, 'free');
    // the screen does not handle the host error, so the zone receives it
    final errors = <Object>[];
    await runZonedGuarded(() async {
      await tester.tap(find.text('Book Mon, 09:00'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }, (error, _) => errors.add(error));
    expect(errors.single, isStateError);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(cell(9, 'yours'), findsOneWidget);
    await stop(tester);
  });
}
