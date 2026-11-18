import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/application/piano_room_controller.dart';

import '../support.dart';

// holds each change or reload until the test lets it through
class GatedRepository implements PianoRoomRepository {
  GatedRepository(this.inner);
  final PianoRoomRepository inner;
  Completer<void>? changes;
  Completer<void>? loads;

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    await loads?.future;
    return inner.loadWeek(monday);
  }

  @override
  Future<PianoRoomBooking> book({
    required String slotId,
    required String requestId,
  }) async {
    await changes?.future;
    return inner.book(slotId: slotId, requestId: requestId);
  }

  @override
  Future<void> release(String bookingId) async {
    await changes?.future;
    return inner.release(bookingId);
  }
}

void main() {
  final p = testPolicy();
  final now = p.date(2026, 9, 20, 21, 15);
  late GatedRepository repo;
  late List<String> booked;
  late List<String> released;
  late PianoRoomController c;

  setUp(() async {
    repo = GatedRepository(testRepository(p, seed: [testBooking(p)]));
    booked = [];
    released = [];
    c = PianoRoomController(
      repository: repo,
      policy: p,
      session: student,
      now: () => now,
      onBooked: (booking) => booked.add(booking.slotId),
      onReleased: released.add,
    );
    await c.load();
  });

  PianoRoomSlot freeSlot() => c.week!.days[1].slots.first;

  test('a booking is reported before the schedule reloads', () async {
    final slot = freeSlot();
    repo.loads = Completer<void>();
    final pending = c.book(slot);
    await pumpEventQueue();
    expect(booked, [slot.id]);
    expect(c.confirmedBooking?.slotId, slot.id);
    repo.loads!.complete();
    expect(await pending, isTrue);
    expect(booked, hasLength(1));
    c.dispose();
  });

  test('a booking that finishes after disposal is still reported', () async {
    final slot = freeSlot();
    repo.changes = Completer<void>();
    final pending = c.book(slot);
    c.dispose();
    repo.changes!.complete();
    expect(await pending, isFalse);
    expect(booked, [slot.id]);
  });

  test('a release that finishes after disposal is still reported', () async {
    final booking = c.week!.bookings.single;
    repo.changes = Completer<void>();
    final pending = c.release(booking);
    c.dispose();
    repo.changes!.complete();
    expect(await pending, isFalse);
    expect(released, [booking.id]);
  });

  test('a booking that finishes in another week is still reported', () async {
    final slot = freeSlot();
    repo.changes = Completer<void>();
    final pending = c.book(slot);
    await c.moveWeek(1);
    repo.changes!.complete();
    expect(await pending, isFalse);
    expect(booked, [slot.id]);
    expect(c.confirmedBooking, isNull);
    c.dispose();
  });

  test('a retired account hears nothing', () async {
    repo.changes = Completer<void>();
    final pending = c.book(freeSlot());
    c.retireAccount();
    c.dispose();
    repo.changes!.complete();
    expect(await pending, isFalse);
    expect(booked, isEmpty);
  });

  test('a change refused after disposal is not reported', () async {
    final slot = freeSlot();
    repo.changes = Completer<void>();
    final pending = c.book(slot);
    c.dispose();
    repo.changes!.completeError(
      const PianoRoomFailure(PianoRoomFailureCode.conflict),
    );
    expect(await pending, isFalse);
    expect(booked, isEmpty);
  });
}
