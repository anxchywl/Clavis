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
  /// **'Piano Room'**
  String get title;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Block D6, Room 055'**
  String get location;

  /// No description provided for @previousWeek.
  ///
  /// In en, this message translates to:
  /// **'Previous week'**
  String get previousWeek;

  /// No description provided for @nextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next week'**
  String get nextWeek;

  /// No description provided for @upcoming.
  ///
  /// In en, this message translates to:
  /// **'Booking has not opened yet'**
  String get upcoming;

  /// No description provided for @open.
  ///
  /// In en, this message translates to:
  /// **'Booking is open'**
  String get open;

  /// No description provided for @closed.
  ///
  /// In en, this message translates to:
  /// **'Booking is closed'**
  String get closed;

  /// No description provided for @unavailable.
  ///
  /// In en, this message translates to:
  /// **'Booking status is unavailable'**
  String get unavailable;

  /// No description provided for @quota.
  ///
  /// In en, this message translates to:
  /// **'{booked} of {limit} weekly slots used'**
  String quota(int booked, int limit);

  /// No description provided for @remaining.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No bookings remaining} one{{count} booking remaining} other{{count} bookings remaining}}'**
  String remaining(int count);

  /// No description provided for @penalty.
  ///
  /// In en, this message translates to:
  /// **'Your weekly limit has been reduced. Only an administrator can restore it.'**
  String get penalty;

  /// No description provided for @available.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get available;

  /// No description provided for @otherBooking.
  ///
  /// In en, this message translates to:
  /// **'Unavailable'**
  String get otherBooking;

  /// No description provided for @ownSlot.
  ///
  /// In en, this message translates to:
  /// **'Your booking'**
  String get ownSlot;

  /// No description provided for @notEligible.
  ///
  /// In en, this message translates to:
  /// **'Not open for booking'**
  String get notEligible;

  /// No description provided for @bookSlot.
  ///
  /// In en, this message translates to:
  /// **'Book'**
  String get bookSlot;

  /// No description provided for @availableCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No free slots} one{{count} free slot} other{{count} free slots}}'**
  String availableCount(int count);

  /// No description provided for @slotLabel.
  ///
  /// In en, this message translates to:
  /// **'{date}, {time}, {status}'**
  String slotLabel(String date, String time, String status);

  /// No description provided for @myBookings.
  ///
  /// In en, this message translates to:
  /// **'My bookings'**
  String get myBookings;

  /// No description provided for @noBookings.
  ///
  /// In en, this message translates to:
  /// **'You have no bookings for this week.'**
  String get noBookings;

  /// No description provided for @release.
  ///
  /// In en, this message translates to:
  /// **'Release slot'**
  String get release;

  /// No description provided for @releaseBlocked.
  ///
  /// In en, this message translates to:
  /// **'Release is unavailable within 10 minutes of the start or after the booking ends.'**
  String get releaseBlocked;

  /// No description provided for @confirmed.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get confirmed;

  /// No description provided for @released.
  ///
  /// In en, this message translates to:
  /// **'Released'**
  String get released;

  /// No description provided for @completed.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get completed;

  /// No description provided for @dropped.
  ///
  /// In en, this message translates to:
  /// **'Dropped, counts toward your quota'**
  String get dropped;

  /// No description provided for @noShow.
  ///
  /// In en, this message translates to:
  /// **'No-show, counts toward your quota'**
  String get noShow;

  /// No description provided for @confirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm booking'**
  String get confirmTitle;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Book this slot'**
  String get confirm;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @done.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get done;

  /// No description provided for @success.
  ///
  /// In en, this message translates to:
  /// **'Booking confirmed'**
  String get success;

  /// No description provided for @quotaImpact.
  ///
  /// In en, this message translates to:
  /// **'After booking: {count} of {limit} weekly slots used.'**
  String quotaImpact(int count, int limit);

  /// No description provided for @reminder.
  ///
  /// In en, this message translates to:
  /// **'Collect the key at reception and leave your ID card. If you cannot come, release the slot at least 10 minutes before it starts.'**
  String get reminder;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading the weekly schedule'**
  String get loading;

  /// No description provided for @loadingHint.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loadingHint;

  /// No description provided for @stale.
  ///
  /// In en, this message translates to:
  /// **'The schedule may be out of date. {error}'**
  String stale(String error);

  /// No description provided for @mutationAcceptedStale.
  ///
  /// In en, this message translates to:
  /// **'Your change was accepted, but the schedule could not be refreshed. The displayed schedule may be out of date.'**
  String get mutationAcceptedStale;

  /// No description provided for @submitting.
  ///
  /// In en, this message translates to:
  /// **'Saving your booking'**
  String get submitting;

  /// No description provided for @empty.
  ///
  /// In en, this message translates to:
  /// **'No schedule is available for this week.'**
  String get empty;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'You are offline. Reconnect and try again. Availability has not been verified.'**
  String get offline;

  /// No description provided for @serviceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Piano room is unavailable right now, try again later.'**
  String get serviceUnavailable;

  /// No description provided for @conflict.
  ///
  /// In en, this message translates to:
  /// **'Someone else booked this slot. The schedule has been refreshed; choose another time.'**
  String get conflict;

  /// No description provided for @conflictUnverified.
  ///
  /// In en, this message translates to:
  /// **'Someone else booked this slot. Reconnect to refresh the schedule.'**
  String get conflictUnverified;

  /// No description provided for @quotaError.
  ///
  /// In en, this message translates to:
  /// **'You have reached your weekly booking limit.'**
  String get quotaError;

  /// No description provided for @windowError.
  ///
  /// In en, this message translates to:
  /// **'The booking window is closed.'**
  String get windowError;

  /// No description provided for @pastError.
  ///
  /// In en, this message translates to:
  /// **'This slot has already started.'**
  String get pastError;

  /// No description provided for @deadlineError.
  ///
  /// In en, this message translates to:
  /// **'The release deadline has passed.'**
  String get deadlineError;

  /// No description provided for @campusAccountRequired.
  ///
  /// In en, this message translates to:
  /// **'Piano room is for NU students.\nSign in to NUmer with your university email (@nu.edu.kz) to use it.'**
  String get campusAccountRequired;

  /// No description provided for @genericError.
  ///
  /// In en, this message translates to:
  /// **'This action is unavailable. Refresh the schedule and try again.'**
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

  /// No description provided for @releaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Release this slot?'**
  String get releaseTitle;

  /// No description provided for @releaseSuccess.
  ///
  /// In en, this message translates to:
  /// **'Slot released'**
  String get releaseSuccess;

  /// No description provided for @weekLabel.
  ///
  /// In en, this message translates to:
  /// **'{start} - {end}'**
  String weekLabel(String start, String end);

  /// No description provided for @timeRange.
  ///
  /// In en, this message translates to:
  /// **'{start} - {end}'**
  String timeRange(String start, String end);

  /// No description provided for @nextWeekOpensAt.
  ///
  /// In en, this message translates to:
  /// **'Next week opens {date} at 21:00'**
  String nextWeekOpensAt(String date);

  /// No description provided for @opensAt.
  ///
  /// In en, this message translates to:
  /// **'Opens {date} at 21:00'**
  String opensAt(String date);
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
