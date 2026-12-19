import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:numer_ui/numer_ui.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/presentation/slot_cell.dart';

import '../support.dart';
import 'screen_support.dart';

Widget _waiting(double textScale) => MaterialApp(
  theme: NumerTheme.build(seed: Colors.indigo, brightness: Brightness.light),
  supportedLocales: PianoRoomLocalizations.supportedLocales,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: const PianoRoomWaiting(),
);

List<Rect> _cells(WidgetTester tester) => [
  for (final cell in find.byType(SlotCell).evaluate().indexed)
    tester.getRect(find.byType(SlotCell).at(cell.$1)),
];

void main() {
  for (final size in [const Size(390, 844), const Size(320, 640)]) {
    for (final textScale in [1.0, 2.0]) {
      testWidgets('nothing moves at ${size.width} and text x$textScale', (
        tester,
      ) async {
        usePhone(tester, size: size);
        await tester.pumpWidget(_waiting(textScale));
        await tester.pump(const Duration(seconds: 1));
        final cells = {for (final rect in _cells(tester)) rect};
        final choice = tester.getRect(find.byType(NumerModeSwitch));
        final title = tester.getRect(find.byType(NumerFittedTitle));
        final hour = tester.getRect(find.text('09:00'));
        expect(cells, hasLength(7 * 13));

        await show(tester, host(testRepository(policy), textScale: textScale));
        expect({for (final rect in _cells(tester)) rect}, cells);
        expect(tester.getRect(find.byType(NumerModeSwitch)), choice);
        expect(tester.getRect(find.byType(NumerFittedTitle)), title);
        expect(tester.getRect(find.text('09:00')), hour);
        expect(tester.takeException(), isNull);
        await stop(tester);
      });
    }
  }

  testWidgets('the days are not guessed before the clock is known', (
    tester,
  ) async {
    usePhone(tester);
    await tester.pumpWidget(_waiting(1));
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('Mon'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
