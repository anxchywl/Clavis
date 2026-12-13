import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/application/piano_room_controller.dart';
import 'package:piano_room_feature/src/data/mock_piano_room_repository.dart';

import '../support.dart';

// the server answers at once, the answer arrives when the test lets it through
class LateAnswerRepository implements PianoRoomRepository {
  LateAnswerRepository(this.inner);
  final MockPianoRoomRepository inner;
  Completer<void>? answers;
  bool isReleaseAnswerLost = false;
  int loadCount = 0;

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    loadCount++;
    final answer = answers;
    final week = await inner.loadWeek(monday);
    await answer?.future;
    return week;
  }

  @override
  Future<PianoRoomBooking> book({
    required String slotId,
    required String requestId,
  }) => inner.book(slotId: slotId, requestId: requestId);

  @override
  Future<void> release(String bookingId) async {
    await inner.release(bookingId);
    if (isReleaseAnswerLost) {
      throw const PianoRoomFailure(PianoRoomFailureCode.offline);
    }
  }
}

void main() {
  final p = testPolicy();
  final now = p.date(2026, 9, 20, 21, 15);
  late LateAnswerRepository repo;
  late List<PianoRoomWeek> loaded;
  late List<String> booked;
  late List<String> released;

  PianoRoomController controller({List<PianoRoomBooking> seed = const []}) {
    repo = LateAnswerRepository(testRepository(p, seed: seed));
    loaded = [];
    booked = [];
    released = [];
    return PianoRoomController(
      repository: repo,
      policy: p,
      session: student,
      now: () => now,
      onBooked: (booking) => booked.add(booking.slotId),
      onReleased: released.add,
      onWeekLoaded: loaded.add,
    );
  }

  List<String> confirmed(PianoRoomWeek week) => [
    for (final booking in week.bookings)
      if (booking.status == BookingStatus.confirmed) booking.slotId,
  ];

  test('a booking whose answer got lost arrives with the week', () async {
    final c = controller();
    await c.load();
    final slot = c.week!.days.first.slots.first;
    repo.inner.failAfterNextCommit = true;
    expect(await c.book([slot]), isFalse);
    expect(booked, isEmpty);
    expect(confirmed(loaded.last), [slot.id]);
    c.dispose();
  });

  test('a release whose answer got lost arrives with the week', () async {
    final c = controller(seed: [testBooking(p)]);
    await c.load();
    expect(confirmed(loaded.last), hasLength(1));
    repo.isReleaseAnswerLost = true;
    expect(await c.release(c.week!.bookings.single), isFalse);
    expect(released, isEmpty);
    expect(confirmed(loaded.last), isEmpty);
    c.dispose();
  });

  test('a failed or empty load is not reported', () async {
    final c = controller();
    repo.inner.offline = true;
    await c.load();
    expect(c.phase, SchedulePhase.failed);
    repo.inner
      ..offline = false
      ..emptySchedule = true;
    await c.load();
    expect(c.phase, SchedulePhase.empty);
    expect(loaded, isEmpty);
    c.dispose();
  });

  test('a load that ends after the account left is not reported', () async {
    for (final leave in [
      (PianoRoomController c) => c.retireAccount(),
      (PianoRoomController c) => c.dispose(),
    ]) {
      final c = controller();
      repo.answers = Completer<void>();
      final pending = c.load();
      leave(c);
      repo.answers!.complete();
      await pending;
      expect(loaded, isEmpty);
    }
  });

  test('an answer from before a booking gives way to a new one', () async {
    final c = controller();
    await c.load();
    loaded.clear();
    final slot = c.week!.days.first.slots.first;
    final answer = repo.answers = Completer<void>();
    final refresh = c.load();
    await pumpEventQueue();
    final booking = c.book([slot]);
    await pumpEventQueue();
    expect(booked, [slot.id]);
    repo.answers = null;
    answer.complete();
    await Future.wait([refresh, booking]);
    expect(loaded.map(confirmed), [
      [slot.id],
    ]);
    expect(c.week!.quota.booked, 1);
    expect(repo.loadCount, 3);
    c.dispose();
  });
}
