import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/piano_room_remote.dart';

import '../support.dart';

typedef Handler = FutureOr<http.Response> Function(http.Request request);

class FakeHostAuthException implements Exception {
  const FakeHostAuthException(this.code);

  final String code;
}

// answers each request from a handler and keeps what it was sent
class FakeClient extends http.BaseClient {
  FakeClient(this.handler);
  Handler handler;
  final List<http.Request> sent = [];
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final captured = request as http.Request;
    sent.add(captured);
    final response = await handler(captured);
    return http.StreamedResponse(
      Stream.value(utf8.encode(response.body)),
      response.statusCode,
    );
  }
}

Matcher failure(PianoRoomFailureCode code) =>
    isA<PianoRoomFailure>().having((e) => e.code, 'code', code);

String instant(DateTime value) =>
    value.toUtc().toIso8601String().replaceAll('.000Z', 'Z');

String day(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

const serverTime = '2026-09-20T16:15:00Z';

http.Response ok(Object data, {int status = 200}) => http.Response(
  jsonEncode({
    'data': data,
    'meta': {'request_id': 'r', 'server_time': serverTime},
  }),
  status,
);

http.Response error(int status, String code) => http.Response(
  jsonEncode({
    'error': {'code': code, 'message': 'internal text', 'request_id': 'r'},
  }),
  status,
);

Map<String, Object?> bookingWire(PianoRoomBooking booking) => {
  'id': booking.id,
  'slotId': booking.slotId,
  'start': instant(booking.start),
  'end': instant(booking.end),
  'status': switch (booking.status) {
    BookingStatus.noShow => 'no_show',
    final other => other.name,
  },
};

// the shape the service sends, built from the same rules the client checks
Map<String, Object?> weekWire(PianoRoomWeek week, {String? timezone}) => {
  'monday': day(week.monday),
  'timezone': timezone ?? 'Asia/Almaty',
  'window': week.window.name,
  'quota': {
    'booked': week.quota.booked,
    'limit': week.quota.limit,
    'defaultLimit': week.quota.defaultLimit,
  },
  'days': [
    for (final d in week.days)
      {
        'date': day(d.date),
        'slots': [
          for (final slot in d.slots)
            {
              'id': slot.id,
              'start': instant(slot.start),
              'end': instant(slot.end),
              'availability': slot.availability.name,
              'eligible': slot.isEligible,
              'bookingId': slot.bookingId,
            },
        ],
      },
  ],
  'bookings': [for (final b in week.bookings) bookingWire(b)],
};

void main() {
  final p = testPolicy();
  final monday = p.date(2026, 9, 21);
  final now = p.date(2026, 9, 20, 21, 15);
  String slot(int hour) => p.date(2026, 9, 21, hour).toUtc().toIso8601String();

  PianoRoomWeek sampleWeek({List<PianoRoomBooking> bookings = const []}) =>
      p.schedule(
        monday: monday,
        now: now,
        studentId: student.studentId,
        bookings: bookings,
        effectiveLimit: 2,
      );

  late FakeClient client;
  late DateTime device;
  HttpPianoRoomRepository repository({
    PianoRoomIdToken? idToken,
    Future<bool> Function()? onSessionExpired,
  }) => HttpPianoRoomRepository(
    baseUri: Uri.parse('https://api.example.edu/'),
    idToken: idToken ?? ({forceRefresh = false}) async => 'token-value',
    onSessionExpired: onSessionExpired ?? () async => false,
    policy: p,
    session: student,
    client: client,
    deviceNow: () => device,
    timeout: const Duration(milliseconds: 50),
  );

  setUp(() {
    client = FakeClient((_) => ok(weekWire(sampleWeek())));
    device = DateTime.utc(2026, 9, 23, 8);
  });

  test('a week is read, checked and owned by the session', () async {
    final own = testBooking(p, hour: 10);
    final other = testBooking(p, hour: 12, owner: 'someone-else');
    final wire = weekWire(sampleWeek(bookings: [own, other]))
      ..['bookings'] = [bookingWire(own)];
    client.handler = (_) => ok(wire);

    final week = await repository().loadWeek(p.date(2026, 9, 23));

    final request = client.sent.single;
    expect(request.method, 'GET');
    expect(request.url.path, '/api/v1/weeks/2026-09-21');
    expect(request.headers['Authorization'], 'Bearer token-value');
    expect(week.monday, monday);
    expect(week.window, BookingWindowStatus.open);
    expect(week.quota.booked, 1);
    expect(week.bookings.single.studentId, student.studentId);
    final slots = week.days.first.slots;
    expect(slots[1].availability, SlotAvailability.own);
    expect(slots[1].bookingId, own.id);
    expect(slots[3].availability, SlotAvailability.unavailable);
    expect(slots.first.start, p.date(2026, 9, 21, 9));
  });

  test('the ui clock follows the server, not the device', () async {
    final repo = repository();
    expect(repo.now(), p.local(device));
    await repo.synchronizeClock();
    expect(client.sent.single.url.path, '/api/v1/clock');
    expect(repo.now(), p.local(DateTime.parse(serverTime)));
    device = device.add(const Duration(minutes: 5));
    expect(
      repo.now(),
      p.local(DateTime.parse(serverTime)).add(const Duration(minutes: 5)),
    );
  });

  test('booking sends the slot and keeps the request id for retries', () async {
    final booking = testBooking(p, hour: 10);
    client.handler = (_) => ok(bookingWire(booking), status: 201);

    final result = await repository().book(
      slotId: booking.slotId,
      requestId: 'request-key-0001',
    );

    final request = client.sent.single;
    expect(request.url.path, '/api/v1/bookings');
    expect(request.headers['Idempotency-Key'], 'request-key-0001');
    expect(jsonDecode(request.body), {'slotId': booking.slotId});
    expect(result.id, booking.id);
    expect(result.status, BookingStatus.confirmed);
  });

  test('a booking for a slot that was not asked for is refused', () async {
    client.handler = (_) => ok(bookingWire(testBooking(p, hour: 11)));
    await expectLater(
      repository().book(slotId: slot(10), requestId: 'request-key-0001'),
      throwsA(failure(PianoRoomFailureCode.invalidRequest)),
    );
  });

  test('release posts to the booking and escapes its id', () async {
    client.handler = (_) =>
        ok(bookingWire(testBooking(p, status: BookingStatus.released)));
    await repository().release('a/b');
    expect(
      client.sent.single.url.toString(),
      'https://api.example.edu/api/v1/bookings/a%2Fb/release',
    );
  });

  test(
    'server error codes become localized failures, never raw text',
    () async {
      final cases = {
        error(409, 'slot_taken'): PianoRoomFailureCode.conflict,
        error(409, 'quota_exceeded'): PianoRoomFailureCode.quota,
        error(409, 'booking_window_closed'): PianoRoomFailureCode.windowClosed,
        error(409, 'slot_in_past'): PianoRoomFailureCode.past,
        error(409, 'release_deadline_passed'):
            PianoRoomFailureCode.releaseDeadline,
        error(422, 'idempotency_key_reused'):
            PianoRoomFailureCode.invalidRequest,
        error(404, 'booking_not_found'): PianoRoomFailureCode.unavailable,
        error(401, 'token_invalid'): PianoRoomFailureCode.unavailable,
        error(403, 'operator_required'): PianoRoomFailureCode.unavailable,
        error(500, 'internal_error'): PianoRoomFailureCode.serviceUnavailable,
        http.Response('<html>bad gateway</html>', 502):
            PianoRoomFailureCode.serviceUnavailable,
        error(503, 'keys_unavailable'): PianoRoomFailureCode.serviceUnavailable,
        error(503, 'identity_unavailable'):
            PianoRoomFailureCode.serviceUnavailable,
        http.Response('', 504): PianoRoomFailureCode.serviceUnavailable,
      };
      for (final entry in cases.entries) {
        client.handler = (_) => entry.key;
        await expectLater(
          repository().book(slotId: slot(10), requestId: 'request-key-0001'),
          throwsA(failure(entry.value)),
          reason: entry.key.body,
        );
      }
    },
  );

  test('a lost connection reads as offline', () async {
    client.handler = (_) => throw http.ClientException('connection reset');
    await expectLater(
      repository().loadWeek(monday),
      throwsA(failure(PianoRoomFailureCode.offline)),
    );
  });

  test('a request timeout reads as offline', () async {
    client.handler = (_) => Completer<http.Response>().future;
    await expectLater(
      repository().loadWeek(monday),
      throwsA(failure(PianoRoomFailureCode.offline)),
    );
  });

  test('a response that does not hold together is rejected', () async {
    final leaking = weekWire(
      sampleWeek(bookings: [testBooking(p, hour: 12, owner: 'someone-else')]),
    );
    ((leaking['days'] as List).first['slots'] as List)[3]['bookingId'] =
        'their-booking';
    final responses = {
      http.Response('not json', 200): PianoRoomFailureCode.unavailable,
      ok({'timezone': 'Asia/Almaty', 'monday': 7}):
          PianoRoomFailureCode.unavailable,
      ok(weekWire(sampleWeek(), timezone: 'UTC')):
          PianoRoomFailureCode.invalidRequest,
      ok(leaking): PianoRoomFailureCode.invalidRequest,
    };
    for (final entry in responses.entries) {
      client.handler = (_) => entry.key;
      await expectLater(
        repository().loadWeek(monday),
        throwsA(failure(entry.value)),
      );
    }
    final unknownStatus = bookingWire(testBooking(p, hour: 10))
      ..['status'] = 'teleported';
    client.handler = (_) => ok(unknownStatus);
    await expectLater(
      repository().book(slotId: slot(10), requestId: 'request-key-0001'),
      throwsA(failure(PianoRoomFailureCode.invalidRequest)),
    );
  });

  test('statuses from attendance are read back', () async {
    for (final status in BookingStatus.values) {
      final booking = testBooking(p, hour: 10, status: status);
      client.handler = (_) => ok(bookingWire(booking));
      final result = await repository().book(
        slotId: booking.slotId,
        requestId: 'request-key-0001',
      );
      expect(result.status, status);
    }
  });

  group('session', () {
    late int tokens;
    late int expiries;
    Future<String> nextToken({bool forceRefresh = false}) async =>
        'token-${++tokens}';
    HttpPianoRoomRepository renewing({required bool renewed}) => repository(
      idToken: nextToken,
      onSessionExpired: () async {
        expiries++;
        return renewed;
      },
    );
    Future<PianoRoomBooking> book(HttpPianoRoomRepository repo) =>
        repo.book(slotId: slot(10), requestId: 'request-key-0001');
    List<String?> bearers() => [
      for (final request in client.sent) request.headers['Authorization'],
    ];

    setUp(() {
      tokens = 0;
      expiries = 0;
    });

    test('every request asks for a token and sends it as the bearer', () async {
      final repo = renewing(renewed: true);
      await repo.loadWeek(monday);
      await repo.loadWeek(monday);
      expect(tokens, 2);
      expect(bearers(), ['Bearer token-1', 'Bearer token-2']);
      expect(expiries, 0);
    });

    for (final error in [
      const FakeHostAuthException('network-request-failed'),
      const SocketException('connection lost'),
      TimeoutException('token request timed out'),
      http.ClientException('connection reset'),
    ]) {
      test(
        'a host token network failure reads as offline (${error.runtimeType})',
        () async {
          final repo = repository(
            idToken: ({forceRefresh = false}) async => throw error,
          );

          await expectLater(
            repo.loadWeek(monday),
            throwsA(failure(PianoRoomFailureCode.offline)),
          );
          expect(client.sent, isEmpty);
        },
      );
    }

    test('other token provider failures are preserved', () async {
      for (final error in [
        const FakeHostAuthException('user-disabled'),
        Exception('session ended'),
      ]) {
        final repo = repository(
          idToken: ({forceRefresh = false}) async => throw error,
        );
        await expectLater(repo.loadWeek(monday), throwsA(same(error)));
        expect(client.sent, isEmpty);
      }
    });

    testWidgets('a stalled initial token lookup is offline', (tester) async {
      final token = Completer<String>();
      final repo = repository(
        idToken: ({forceRefresh = false}) => token.future,
      );
      final result = expectLater(
        repo.loadWeek(monday),
        throwsA(failure(PianoRoomFailureCode.offline)),
      );

      await tester.pump(const Duration(seconds: 10));
      token.complete('late-token');
      await result;
      expect(client.sent, isEmpty);
    });

    test('a renewed session repeats the same request once', () async {
      client.handler = (_) => client.sent.length == 1
          ? error(401, 'token_invalid')
          : ok(bookingWire(testBooking(p, hour: 10)), status: 201);
      final booking = await book(renewing(renewed: true));
      expect(booking.slotId, slot(10));
      expect(expiries, 1);
      expect(bearers(), ['Bearer token-1', 'Bearer token-2']);
      expect(
        [for (final r in client.sent) r.headers['Idempotency-Key']],
        ['request-key-0001', 'request-key-0001'],
      );
      expect(client.sent.last.body, client.sent.first.body);
      expect(client.sent.last.url, client.sent.first.url);
    });

    test('a session that cannot be renewed fails after one request', () async {
      client.handler = (_) => error(401, 'token_invalid');
      await expectLater(
        book(renewing(renewed: false)),
        throwsA(failure(PianoRoomFailureCode.unavailable)),
      );
      expect(client.sent, hasLength(1));
      expect(expiries, 1);
    });

    testWidgets('a stalled session renewal is offline', (tester) async {
      client.handler = (_) => error(401, 'token_invalid');
      final renewal = Completer<bool>();
      final repo = repository(onSessionExpired: () => renewal.future);
      final result = expectLater(
        repo.loadWeek(monday),
        throwsA(failure(PianoRoomFailureCode.offline)),
      );

      await tester.pump(const Duration(seconds: 10));
      renewal.complete(true);
      await result;
      expect(client.sent, hasLength(1));
    });

    testWidgets('a stalled retry token lookup is offline', (tester) async {
      client.handler = (_) => error(401, 'token_invalid');
      final retryToken = Completer<String>();
      final repo = repository(
        idToken: ({forceRefresh = false}) =>
            ++tokens == 1 ? Future.value('initial-token') : retryToken.future,
        onSessionExpired: () async {
          expiries++;
          return true;
        },
      );
      final result = expectLater(
        repo.loadWeek(monday),
        throwsA(failure(PianoRoomFailureCode.offline)),
      );

      await tester.pump();
      expect(tokens, 2);
      await tester.pump(const Duration(seconds: 10));
      retryToken.complete('late-token');
      await result;
      expect(bearers(), ['Bearer initial-token']);
      expect(expiries, 1);
    });

    test(
      'losing the connection while obtaining a retry token is offline',
      () async {
        client.handler = (_) => error(401, 'token_invalid');
        final repo = repository(
          idToken: ({forceRefresh = false}) async {
            if (tokens > 0) {
              throw const FakeHostAuthException('network-request-failed');
            }
            return nextToken();
          },
          onSessionExpired: () async {
            expiries++;
            return true;
          },
        );

        await expectLater(
          book(repo),
          throwsA(failure(PianoRoomFailureCode.offline)),
        );
        expect(client.sent, hasLength(1));
        expect(expiries, 1);
      },
    );

    test('a campus account refusal does not renew the session', () async {
      client.handler = (_) => error(403, 'campus_account_required');
      await expectLater(
        renewing(renewed: true).loadWeek(monday),
        throwsA(failure(PianoRoomFailureCode.campusAccountRequired)),
      );
      expect(tokens, 1);
      expect(client.sent, hasLength(1));
      expect(expiries, 0);
    });

    test('a second refusal fails without asking again', () async {
      client.handler = (_) => error(401, 'token_invalid');
      await expectLater(
        book(renewing(renewed: true)),
        throwsA(failure(PianoRoomFailureCode.unavailable)),
      );
      expect(client.sent, hasLength(2));
      expect(expiries, 1);
    });
  });

  group('remote dependencies', () {
    Future<String> idToken({bool forceRefresh = false}) async => 'token-value';
    Future<bool> expired() async => false;

    test('refuse plain http unless it is this machine in debug', () {
      expect(
        () => PianoRoomRemote(
          baseUri: Uri.parse('http://api.example.edu/'),
          idToken: idToken,
          onSessionExpired: expired,
          studentId: 's',
          allowInsecure: true,
        ),
        throwsArgumentError,
      );
      expect(
        () => PianoRoomRemote(
          baseUri: Uri.parse('http://127.0.0.1:8000'),
          idToken: idToken,
          onSessionExpired: expired,
          studentId: 's',
        ),
        throwsArgumentError,
      );
      expect(
        () => PianoRoomRemote(
          baseUri: Uri.parse('https://api.example.edu/'),
          idToken: idToken,
          onSessionExpired: expired,
          studentId: '',
        ),
        throwsArgumentError,
      );
    });

    test('mount against the service under a path prefix', () async {
      final remote = PianoRoomRemote(
        baseUri: Uri.parse('http://127.0.0.1:8000/clavis'),
        idToken: idToken,
        onSessionExpired: expired,
        studentId: 'student-a',
        allowInsecure: true,
        client: client,
        deviceNow: () => device,
      );
      await remote.repository.synchronizeClock();
      expect(
        client.sent.single.url.toString(),
        'http://127.0.0.1:8000/clavis/api/v1/clock',
      );
      expect(remote.session.studentId, 'student-a');
      expect(remote.policy.timezone, 'Asia/Almaty');
      expect(remote.now(), p.local(DateTime.parse(serverTime)));
    });
  });
}
