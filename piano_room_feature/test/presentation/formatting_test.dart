import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:piano_room_feature/piano_room_feature.dart';
import 'package:piano_room_feature/src/presentation/piano_room_formatting.dart';

void main() {
  test('every failure has words in every language', () async {
    for (final locale in PianoRoomLocalizations.supportedLocales) {
      await initializeDateFormatting(locale.languageCode);
      final s = await PianoRoomLocalizations.delegate.load(locale);
      for (final code in PianoRoomFailureCode.values) {
        expect(failureMessage(s, code), isNotEmpty);
      }
    }
  });

  test('Russian counts hours', () async {
    final s = await PianoRoomLocalizations.delegate.load(const Locale('ru'));
    expect(s.bookMany(2), 'Забронировать 2 часа');
    expect(s.bookMany(5), 'Забронировать 5 часов');
    expect(s.allBooked(1), 'Ваш час забронирован');
    expect(s.allBooked(2), 'Оба часа забронированы');
  });
}
