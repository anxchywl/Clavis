import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numer_ui/compat.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../application/piano_room_controller_callbacks_test.dart'
    show GatedRepository;
import '../support.dart';

void main() {
  final p = testPolicy();
  final now = p.date(2026, 9, 20, 21, 15);
  Widget host(
    PianoRoomRepository repo, {
    PianoRoomSession session = student,
    void Function(PianoRoomBooking booking)? onBooked,
  }) => MaterialApp(
    theme: NumerTheme.build(seed: Colors.indigo, brightness: Brightness.light),
    home: PianoRoomFeature(
      session: session,
      repository: repo,
      policy: p,
      now: () => now,
      onBooked: onBooked,
    ),
  );
  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.tap(find.text('09:00 - 10:00'));
    await tester.pumpAndSettle();
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  testWidgets('a booking that outlives the closed feature is reported', (
    tester,
  ) async {
    final repo = GatedRepository(testRepository(p));
    final booked = <PianoRoomBooking>[];
    await tester.pumpWidget(host(repo, onBooked: booked.add));
    await openSheet(tester);
    repo.changes = Completer<void>();
    await tester.tap(find.text('Book this slot'));
    await tester.pump();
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
    final repo = GatedRepository(testRepository(p));
    final booked = <PianoRoomBooking>[];
    await tester.pumpWidget(host(repo, onBooked: booked.add));
    await openSheet(tester);
    repo.changes = Completer<void>();
    await tester.tap(find.text('Book this slot'));
    await tester.pump();
    const other = PianoRoomSession(
      studentId: 'student-b',
      displayName: 'Other',
    );
    await tester.pumpWidget(
      host(
        GatedRepository(testRepository(p)),
        session: other,
        onBooked: booked.add,
      ),
    );
    repo.changes!.complete();
    await tester.pumpAndSettle();
    expect(booked, isEmpty);
    await stop(tester);
  });

  testWidgets('a throwing host callback leaves the sheet usable', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(testRepository(p), onBooked: (_) => throw StateError('host')),
    );
    await openSheet(tester);
    // the sheet does not handle the host error, so the zone receives it
    final errors = <Object>[];
    await runZonedGuarded(() async {
      await tester.tap(find.text('Book this slot'));
      // a locked sheet never settles, so step a fixed time instead
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }, (error, _) => errors.add(error));
    expect(errors.single, isStateError);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm booking'), findsNothing);
    await stop(tester);
  });
}
