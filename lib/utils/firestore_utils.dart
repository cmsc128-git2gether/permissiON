import 'package:cloud_firestore/cloud_firestore.dart';

// safe DateTime? parsing
// reading from firestore field value
DateTime? parseTimestamp(dynamic db) {
  if (db == null) return null; // missing field
  if (db is Timestamp) return db.toDate(); // fs Timestamp to dart DateTime
  if (db is DateTime) return db; // dart DateTime, no conversion
  if (db is String) {
    return DateTime.tryParse(db); // stored as string in fs to dart DateTime
  }
  return null; // fail safely with null
}

// write to firestore
Timestamp? toTimestamp(DateTime? date) =>
    // returns Timestamp conversion unless null
    date == null ? null : Timestamp.fromDate(date);

/// Manila is UTC+8 with no daylight saving.
const Duration manilaOffset = Duration(hours: 8);

/// Returns today's 12:00 AM in Asia/Manila as a real instant (UTC DateTime).
DateTime manilaDayStart(DateTime now) {
  final manilaNow = now.toUtc().add(manilaOffset);
  final manilaMidnight = DateTime.utc(
    manilaNow.year,
    manilaNow.month,
    manilaNow.day,
  );
  return manilaMidnight.subtract(manilaOffset);
}

/// The hour of day (0-23) in Asia/Manila.
int manilaHour(DateTime now) => now.toUtc().add(manilaOffset).hour;
