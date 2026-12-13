import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'piano_room_localizations_en.dart';
import 'piano_room_localizations_kk.dart';
import 'piano_room_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of PianoRoomLocalizations
/// returned by `PianoRoomLocalizations.of(context)`.
///
/// Applications need to include `PianoRoomLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/piano_room_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: PianoRoomLocalizations.localizationsDelegates,
///   supportedLocales: PianoRoomLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the PianoRoomLocalizations.supportedLocales
/// property.
abstract class PianoRoomLocalizations {
  PianoRoomLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static PianoRoomLocalizations of(BuildContext context) {
    return Localizations.of<PianoRoomLocalizations>(
      context,
      PianoRoomLocalizations,
    )!;
  }

  static const LocalizationsDelegate<PianoRoomLocalizations> delegate =
      _PianoRoomLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('kk'),
    Locale('ru'),
  ];

  /// No description provided for @title.
  ///
  /// In en, this message translates to:
  /// **'Piano room'**
  String get title;

  /// No description provided for @place.
  ///
  /// In en, this message translates to:
  /// **'Block D6, Room 055\nKey at reception, leave your ID there'**
  String get place;

  /// No description provided for @thisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get thisWeek;

  /// No description provided for @nextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get nextWeek;

  /// No description provided for @opensSunday.
  ///
  /// In en, this message translates to:
  /// **'Next week opens Sunday at 21:00'**
  String get opensSunday;

  /// No description provided for @remindOpening.
  ///
  /// In en, this message translates to:
  /// **'Remind me when booking opens'**
  String get remindOpening;

  /// No description provided for @nextWeekIsOpen.
  ///
  /// In en, this message translates to:
  /// **'Next week is open'**
  String get nextWeekIsOpen;

  /// No description provided for @closed.
  ///
  /// In en, this message translates to:
  /// **'Booking is closed'**
  String get closed;

  /// No description provided for @hoursBooked.
  ///
  /// In en, this message translates to:
  /// **'{limit, plural, =0{No hours for you this week} other{{booked} of {limit} hours booked}}'**
  String hoursBooked(int booked, int limit);

  /// No description provided for @allBooked.
  ///
  /// In en, this message translates to:
  /// **'{limit, plural, =1{Your hour is booked} =2{Both hours booked} other{All hours booked}}'**
  String allBooked(int limit);

  /// No description provided for @penalty.
  ///
  /// In en, this message translates to:
  /// **'Your weekly limit is reduced'**
  String get penalty;

  /// No description provided for @available.
  ///
  /// In en, this message translates to:
  /// **'free'**
  String get available;

  /// No description provided for @otherBooking.
  ///
  /// In en, this message translates to:
  /// **'taken'**
  String get otherBooking;

  /// No description provided for @ownSlot.
  ///
  /// In en, this message translates to:
  /// **'yours'**
  String get ownSlot;

  /// No description provided for @picked.
  ///
  /// In en, this message translates to:
  /// **'picked'**
  String get picked;

  /// No description provided for @notEligible.
  ///
  /// In en, this message translates to:
  /// **'cannot be booked'**
  String get notEligible;

  /// No description provided for @slotLabel.
  ///
  /// In en, this message translates to:
  /// **'{date}, {time}, {status}'**
  String slotLabel(String date, String time, String status);

  /// No description provided for @bookOne.
  ///
  /// In en, this message translates to:
  /// **'Book {slot}'**
  String bookOne(String slot);

  /// No description provided for @bookMany.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Book {count} hours}}'**
  String bookMany(int count);

  /// No description provided for @yourHour.
  ///
  /// In en, this message translates to:
  /// **'Your hour'**
  String get yourHour;

  /// No description provided for @release.
  ///
  /// In en, this message translates to:
  /// **'Release'**
  String get release;

  /// No description provided for @released.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get released;

  /// No description provided for @releaseBlocked.
  ///
  /// In en, this message translates to:
  /// **'It can no longer be released'**
  String get releaseBlocked;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @dropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped, counts toward your limit'**
  String get dropped;

  /// No description provided for @noShow.
  ///
  /// In en, this message translates to:
  /// **'No-show, counts toward your limit'**
  String get noShow;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading the week'**
  String get loading;

  /// No description provided for @loadingHint.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loadingHint;

  /// No description provided for @stale.
  ///
  /// In en, this message translates to:
  /// **'{error} The hours may have changed.'**
  String stale(String error);

  /// No description provided for @acceptedStale.
  ///
  /// In en, this message translates to:
  /// **'Done, but the week could not be refreshed.'**
  String get acceptedStale;

  /// No description provided for @empty.
  ///
  /// In en, this message translates to:
  /// **'No schedule for this week'**
  String get empty;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'You are offline.'**
  String get offline;

  /// No description provided for @serviceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Piano room is unavailable right now.'**
  String get serviceUnavailable;

  /// No description provided for @conflict.
  ///
  /// In en, this message translates to:
  /// **'Someone else just took {slot}.'**
  String conflict(String slot);

  /// No description provided for @quotaError.
  ///
  /// In en, this message translates to:
  /// **'You have no hours left this week.'**
  String get quotaError;

  /// No description provided for @windowError.
  ///
  /// In en, this message translates to:
  /// **'Booking is closed.'**
  String get windowError;

  /// No description provided for @pastError.
  ///
  /// In en, this message translates to:
  /// **'This hour has already started.'**
  String get pastError;

  /// No description provided for @deadlineError.
  ///
  /// In en, this message translates to:
  /// **'It can no longer be released.'**
  String get deadlineError;

  /// No description provided for @campusAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Piano room is for NU students.\nSign in to NUmer with your university email (@nu.edu.kz) to use it.'**
  String get campusAccountRequired;

  /// No description provided for @genericError.
  ///
  /// In en, this message translates to:
  /// **'This did not work. Try again.'**
  String get genericError;

  /// No description provided for @developmentClosed.
  ///
  /// In en, this message translates to:
  /// **'Standalone access is available only in debug development builds.'**
  String get developmentClosed;

  /// No description provided for @developmentMisconfigured.
  ///
  /// In en, this message translates to:
  /// **'This build is missing the settings it needs to reach the booking service.'**
  String get developmentMisconfigured;

  /// No description provided for @timeRange.
  ///
  /// In en, this message translates to:
  /// **'{start} – {end}'**
  String timeRange(String start, String end);
}

class _PianoRoomLocalizationsDelegate
    extends LocalizationsDelegate<PianoRoomLocalizations> {
  const _PianoRoomLocalizationsDelegate();

  @override
  Future<PianoRoomLocalizations> load(Locale locale) {
    return SynchronousFuture<PianoRoomLocalizations>(
      lookupPianoRoomLocalizations(locale),
    );
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'kk', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_PianoRoomLocalizationsDelegate old) => false;
}

PianoRoomLocalizations lookupPianoRoomLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return PianoRoomLocalizationsEn();
    case 'kk':
      return PianoRoomLocalizationsKk();
    case 'ru':
      return PianoRoomLocalizationsRu();
  }

  throw FlutterError(
    'PianoRoomLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
