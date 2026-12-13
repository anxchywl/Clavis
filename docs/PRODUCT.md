# Product rules

## Schedule and booking

The Piano Room is in Block D6, Room 055. It is open from 09:00 to 22:00 in the Asia/Almaty timezone. Each day has thirteen one-hour slots. The normal weekly limit is two bookings per student.

A week runs from Monday to Sunday. Booking for the next week opens on Sunday at 21:00 and closes at 22:00. Exactly 21:00 is open. Exactly 22:00 is closed. The current week can be viewed, but it cannot be booked. Other weeks are not shown.

The app opens on the current week before Sunday at 21:00. From 21:00, it opens on the next week. Quota belongs to the week of the booked slot.

Past slots cannot be booked. A reduced quota can only come from the repository. The client cannot restore it.

## Releasing a booking

A student can release their own confirmed booking until exactly ten minutes before it starts. Release reduces that week’s booked count by one. It is allowed even after the weekly booking window closes.

Confirmed, completed, dropped, and no-show bookings count toward quota. Released bookings do not. Penalties and attendance changes require an administrator. Operators record attendance after a slot starts and set a student's weekly limit through the backend. The client never guesses attendance.

## Deleted accounts

When a NUmer account is deleted, confirmed bookings with a start at or after server time are released. Their slots become free, subject to the normal booking rules. All booking rows are anonymized, and past attendance is retained. The account's weekly limit and remembered booking requests are deleted. A disabled-account event is recorded without changing booking data.

## Access and room rules

Room rules require students to be on the access list and use a university email address. The booking app and backend currently leave both checks to the room.

Collect the key at reception and leave your ID card. Switch off the lights, lock the door, and leave the room clean. Do not move the piano close to heaters. Report damage to the Piano Room group.

If you cannot attend, release the slot in the app at least ten minutes before it starts. Booking and cancelling do not go through the Piano Room group.

## User experience

The schedule shows seven days by thirteen slots at once, and one line with the hours booked or the next opening. A tap picks a free slot, up to the remaining quota; one more replaces the oldest pick. One button books all picks. A tap on the student's own slot shows where the key is and releases it while that is allowed. Another student's booking appears only as taken. Their name, ID, booking ID, and history are never shown.

Booking success appears only after repository confirmation. A conflict refreshes the selected week and names the lost slot; the other pick is still booked. If a request may have committed before the connection failed, retry uses the same request ID.

All visible and semantic text is available in English, Russian, and Kazakh. Dates and times always use the room timezone.

## Demo and backend limits

The normal sample uses 20 September 2026 at 21:15 in Almaty. The upcoming, closed, dropped, and no-show scenarios use different fixed times. It also includes offline, conflict, empty, closed, upcoming, penalty, dropped, and no-show scenarios. Its quota and penalties are only fixtures.

The backend stores bookings, attendance, and limits. It enforces booking and release rules with server time. NUmer signs students in with Firebase, and its adapter requires a verified email. Room eligibility remains a separate room rule. Operator actions use the API, and the app has no operator screen or group notification.
