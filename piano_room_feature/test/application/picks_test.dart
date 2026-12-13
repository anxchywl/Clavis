import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/application/piano_room_controller.dart';
import 'package:piano_room_feature/src/data/mock_piano_room_repository.dart';

import '../support.dart';

// refuses the hours it is told to, and can go offline after a booking
class _PickyRepository implements PianoRoomRepository {
  _PickyRepository(this.inner);

  final PianoRoomRepository inner;
  final Map<String, PianoRoomFailureCode> refusals = {};
  final List<String> requestIds = [];
  bool isOffline = false;
  bool isOfflineAfterBooking = false;

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    if (isOffline) {
      throw const PianoRoomFailure(PianoRoomFailureCode.offline);
    }
    return inner.loadWeek(monday);
  }

  @override
  Future<PianoRoomBooking> book({
    required String slotId,
    required String requestId,
  }) async {
    requestIds.add(requestId);
    final refusal = refusals[slotId];
    if (refusal != null) throw PianoRoomFailure(refusal);
    final booking = await inner.book(slotId: slotId, requestId: requestId);
    isOffline = isOfflineAfterBooking;
    return booking;
  }

  @override
  Future<void> release(String bookingId) => inner.release(bookingId);
}

void main() {
  final p = testPolicy();
  late DateTime now;
  late MockPianoRoomRepository inner;
  late _PickyRepository repo;
  late List<String> booked;
  late PianoRoomController c;

  Future<void> open({int? limit, List<PianoRoomBooking> seed = const []}) {
    inner = testRepository(p, now: () => now, limit: limit, seed: seed);
    repo = _PickyRepository(inner);
    c = PianoRoomController(
      repository: repo,
      policy: p,
      session: student,
      now: () => now,
      onBooked: (booking) => booked.add(booking.slotId),
    );
    return c.load();
  }

  setUp(() {
    now = p.date(2026, 9, 20, 21, 15);
    booked = [];
  });
  tearDown(() => c.dispose());

  PianoRoomSlot slot(int hour) => c.week!.days.first.slots[hour];
  List<String> picks() => [for (final slot in c.pickedSlots) slot.id];

  test('a third pick replaces the oldest', () async {
    await open();
    final ids = [for (var hour = 0; hour < 3; hour++) slot(hour).id];
    for (var hour = 0; hour < 3; hour++) {
      c.togglePick(slot(hour));
    }
    expect(picks(), ids.skip(1));
    c.togglePick(slot(1));
    expect(picks(), [ids[2]]);
  });

  test('picks stop at what is left of the limit', () async {
    await open(seed: [testBooking(p)]);
    c.togglePick(slot(1));
    c.togglePick(slot(2));
    expect(picks(), [slot(2).id]);
    c.togglePick(slot(0));
    expect(picks(), [slot(2).id]);
  });

  test('nothing can be picked without hours left', () async {
    await open(limit: 0);
    c.togglePick(slot(1));
    expect(picks(), isEmpty);
  });

  test('two picked hours are booked and reported each', () async {
    await open();
    c.togglePick(slot(1));
    c.togglePick(slot(0));
    final ids = picks();
    expect(await c.book(c.pickedSlots), isTrue);
    expect(booked, ids);
    expect(picks(), isEmpty);
    expect(c.week!.quota.remaining, 0);
    expect(repo.requestIds.toSet(), hasLength(2));
  });

  test('an hour that was lost does not stop the other one', () async {
    await open();
    c.togglePick(slot(0));
    c.togglePick(slot(1));
    final [lost, kept] = picks();
    repo.refusals[lost] = PianoRoomFailureCode.conflict;
    expect(await c.book(c.pickedSlots), isFalse);
    expect(booked, [kept]);
    expect(c.mutationFailure, PianoRoomFailureCode.conflict);
    expect(c.takenSlots.single.id, lost);
    expect(c.wasChanged, isTrue);
    expect(picks(), isEmpty);
  });

  test('an outage keeps the hour for a retry of the same request', () async {
    await open();
    c.togglePick(slot(0));
    final id = picks().single;
    repo.refusals[id] = PianoRoomFailureCode.offline;
    expect(await c.book(c.pickedSlots), isFalse);
    expect(picks(), [id]);
    repo.refusals.clear();
    expect(await c.book(c.pickedSlots), isTrue);
    expect(repo.requestIds.toSet(), hasLength(1));
  });

  test('a booked hour stays yours when the refresh fails', () async {
    await open();
    repo.isOfflineAfterBooking = true;
    c.togglePick(slot(0));
    expect(await c.book(c.pickedSlots), isTrue);
    expect(c.hasStaleData, isTrue);
    expect(c.isOwn(slot(0)), isTrue);
    expect(c.isFree(slot(0)), isFalse);
    expect(c.bookingOf(slot(0))?.slotId, slot(0).id);
    expect(picks(), isEmpty);
  });

  test('a refresh drops a pick that someone else took', () async {
    await open();
    c.togglePick(slot(0));
    inner.conflictOnNextBooking = true;
    // another device of the same week
    await expectLater(
      inner.book(slotId: slot(0).id, requestId: 'other'),
      throwsA(isA<PianoRoomFailure>()),
    );
    await c.load();
    expect(picks(), isEmpty);
  });

  test('picks leave with the booking hour and with the week', () async {
    await open();
    c.togglePick(slot(0));
    now = p.date(2026, 9, 20, 22);
    c.timeChanged();
    expect(picks(), isEmpty);
    now = p.date(2026, 9, 20, 21, 30);
    c.togglePick(slot(0));
    expect(picks(), hasLength(1));
    await c.showWeek(isNext: false);
    await c.showWeek(isNext: true);
    expect(picks(), isEmpty);
  });

  test('midnight turns the next week into this one', () async {
    await open();
    final shown = c.selectedWeek;
    expect(c.isNextWeek, isTrue);
    now = p.date(2026, 9, 21, 0, 1);
    c.timeChanged();
    expect(c.isNextWeek, isFalse);
    expect(c.selectedWeek, shown);
  });

  test('a week that ended gives way to the current one', () async {
    await open();
    await c.showWeek(isNext: false);
    now = p.date(2026, 9, 21, 0, 1);
    c.timeChanged();
    await pumpEventQueue();
    expect(c.selectedWeek, p.mondayOf(now));
    expect(c.week!.monday, c.selectedWeek);
  });
}
