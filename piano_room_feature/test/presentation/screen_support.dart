import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numer_ui/numer_ui.dart';
import 'package:piano_room_feature/piano_room_feature.dart';

import '../support.dart';

final policy = testPolicy();
final openingTime = policy.date(2026, 9, 20, 21, 15);

const monday = 'Monday, September 21';

// answers what the test asks for, and waits where the test holds it
class SwitchableRepository implements PianoRoomRepository {
  SwitchableRepository(this.inner);

  final PianoRoomRepository inner;
  PianoRoomFailureCode? loadFailure;
  PianoRoomFailureCode? mutationFailure;
  bool failLoadsAfterBook = false;
  Completer<void>? changes;
  int loadCount = 0;
  final List<String> bookRequestIds = [];

  @override
  Future<PianoRoomWeek> loadWeek(DateTime monday) async {
    loadCount++;
    final failure = loadFailure;
    if (failure != null) throw PianoRoomFailure(failure);
    return inner.loadWeek(monday);
  }

  @override
  Future<PianoRoomBooking> book({
    required String slotId,
    required String requestId,
  }) async {
    bookRequestIds.add(requestId);
    await _change();
    final booking = await inner.book(slotId: slotId, requestId: requestId);
    if (failLoadsAfterBook) loadFailure = PianoRoomFailureCode.offline;
    return booking;
  }

  @override
  Future<void> release(String bookingId) async {
    await _change();
    await inner.release(bookingId);
  }

  Future<void> _change() async {
    await changes?.future;
    final failure = mutationFailure;
    if (failure != null) throw PianoRoomFailure(failure);
  }
}

Widget host(
  PianoRoomRepository repository, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  bool isStill = false,
  PianoRoomSession session = student,
  DateTime Function()? now,
  void Function(PianoRoomBooking booking)? onBooked,
  void Function(String bookingId)? onReleased,
  ValueListenable<bool>? isReminding,
  ValueChanged<bool>? onRemindChanged,
}) => MaterialApp(
  theme: NumerTheme.build(seed: Colors.indigo, brightness: brightness),
  locale: locale,
  supportedLocales: PianoRoomLocalizations.supportedLocales,
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: isStill,
    ),
    child: child!,
  ),
  home: PianoRoomFeature(
    session: session,
    repository: repository,
    policy: policy,
    now: now ?? () => openingTime,
    onBooked: onBooked,
    onReleased: onReleased,
    isOpeningReminderOn: isReminding,
    onOpeningReminderChanged: onRemindChanged,
  ),
);

void usePhone(WidgetTester tester, {Size size = const Size(390, 844)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> show(WidgetTester tester, Widget app) async {
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
}

// the feature refreshes on a timer, which must end with the test
Future<void> stop(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

Finder cell(int hour, String status, {String day = monday}) {
  final from = '$hour'.padLeft(2, '0');
  final to = '${hour + 1}'.padLeft(2, '0');
  return find.bySemanticsLabel('$day, $from:00 – $to:00, $status');
}

Future<void> tapCell(
  WidgetTester tester,
  int hour,
  String status, {
  String day = monday,
}) async {
  await tester.tap(cell(hour, status, day: day));
  await tester.pumpAndSettle();
}

List<String> recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return haptics;
}
