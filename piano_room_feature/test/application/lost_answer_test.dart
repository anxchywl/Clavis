import 'package:flutter_test/flutter_test.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/application/piano_room_controller.dart';
import 'package:piano_room_feature/src/data/mock_piano_room_repository.dart';

import '../support.dart';

const _offline = PianoRoomFailure(PianoRoomFailureCode.offline);

// the server does what it is asked, some of its answers never arrive
class _WeakNetwork implements PianoRoomRepository {
  _WeakNetwork(this.server);
  final MockPianoRoomRepository server;
  final List<String> requestIds = [];
  bool losesReleases = false;
  bool losesWeeks = false;

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    if (losesWeeks) throw _offline;
    return server.loadWeek(monday);
  }

  @override
  Future<PianoRoomBooking> book({
    required String slotId,
    required String requestId,
  }) {
    requestIds.add(requestId);
    return server.book(slotId: slotId, requestId: requestId);
  }

  @override
  Future<void> release(String bookingId) async {
    await server.release(bookingId);
    if (losesReleases) throw _offline;
  }
}

void main() {
  final p = testPolicy();
  final now = p.date(2026, 9, 20, 21, 15);
  late _WeakNetwork repo;
  late List<PianoRoomBooking> booked;
  late PianoRoomController c;

  setUp(() async {
    repo = _WeakNetwork(testRepository(p, now: () => now));
    booked = [];
    c = PianoRoomController(
      repository: repo,
      policy: p,
      session: student,
      now: () => now,
      onBooked: booked.add,
    );
    await c.load();
  });
  tearDown(() => c.dispose());

  PianoRoomSlot slot() => c.week!.days.first.slots.first;
  Iterable<PianoRoomBooking> confirmed() =>
      c.week!.bookings.where((b) => b.status == BookingStatus.confirmed);

  void expectBookedAnew(String oldId) {
    expect(c.isOwn(slot()), isTrue);
    expect(confirmed().single.id, isNot(oldId));
    expect(booked.last.id, confirmed().single.id);
    expect(booked.last.status, BookingStatus.confirmed);
    expect(c.week!.quota.booked, 1);
  }

  test('an hour is booked anew after a release with a lost answer', () async {
    expect(await c.book([slot()]), isTrue);
    final old = booked.single;
    repo.losesReleases = true;
    expect(await c.release(old), isFalse);
    expect(c.isFree(slot()), isTrue);

    expect(await c.book([slot()]), isTrue);
    expectBookedAnew(old.id);
  });

  test('an hour is booked anew after its lost booking was freed', () async {
    repo.server.failAfterNextCommit = true;
    expect(await c.book([slot()]), isFalse);
    final old = confirmed().single;
    // on another phone, so this one never asked for it
    await repo.server.release(old.id);
    await c.load();

    expect(await c.book([slot()]), isTrue);
    expectBookedAnew(old.id);
  });

  test('a retry of a lost booking is the same request', () async {
    repo
      ..server.failAfterNextCommit = true
      ..losesWeeks = true;
    final wanted = slot();
    expect(await c.book([wanted]), isFalse);
    repo.losesWeeks = false;
    expect(await c.book([wanted]), isTrue);

    expect(repo.requestIds, hasLength(2));
    expect(repo.requestIds.toSet(), hasLength(1));
    expect(confirmed(), hasLength(1));
    expect(booked.single.id, confirmed().single.id);
  });

  test('a new request that gets lost too is retried as itself', () async {
    expect(await c.book([slot()]), isTrue);
    final old = booked.single;
    repo.losesReleases = true;
    await c.release(old);
    final wanted = slot();
    repo
      ..server.failAfterNextCommit = true
      ..losesWeeks = true;
    expect(await c.book([wanted]), isFalse);
    final renewed = repo.requestIds.last;
    repo.losesWeeks = false;
    expect(await c.book([wanted]), isTrue);

    expect(repo.requestIds.last, renewed);
    expectBookedAnew(old.id);
  });
}
