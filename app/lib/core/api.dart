import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline/sync.dart';

SupabaseClient get db => Supabase.instance.client;

/// A message that is safe and useful to show to the person using the app.
class AppError implements Exception {
  AppError(this.message, {this.code});
  final String message;

  /// CONFLICT or NOT_ENOUGH_STOCK when the server asks for a manager override.
  final String? code;
  @override
  String toString() => message;
}

AppError toAppError(Object e) {
  if (e is AppError) return e;
  if (e is NotSavedOffline || e is NeedsInternet) return AppError(e.toString());
  if (e is TimeoutException && e.message != null) return AppError(e.message!);
  if (e is PostgrestException) {
    var m = e.message;
    String? code;
    for (final c in const ['CONFLICT', 'NOT_ENOUGH_STOCK']) {
      if (m.startsWith('$c: ')) {
        code = c;
        m = m.substring(c.length + 2);
      }
    }
    if (m.contains('row-level security')) {
      m = 'You do not have permission to do this, or the account is blocked.';
    } else if (e.code == '23505') {
      m = 'This record already exists.';
    } else if (e.code == 'PGRST301' || m.contains('JWT expired')) {
      m = 'Your session has expired. Please sign in again.';
    }
    return AppError(m, code: code);
  }
  if (e is AuthException) {
    if (e.message.contains('Invalid login credentials')) {
      return AppError('The email or password is wrong. Try again.');
    }
    if (e.message.contains('Email not confirmed')) {
      return AppError('Confirm your email first. Open the link we sent you, then sign in.');
    }
    return AppError(e.message);
  }
  if (e is SocketException || e is TimeoutException || e.toString().contains('ClientException')) {
    return AppError('No connection to the server. Check the internet and try again.');
  }
  return AppError('Something went wrong: $e');
}

/// Calls a database function and turns failures into [AppError].
Future<T> rpc<T>(String fn, [Map<String, dynamic>? params]) async {
  try {
    final r = await db.rpc(fn, params: params).timeout(const Duration(seconds: 30));
    return r as T;
  } catch (e) {
    throw toAppError(e);
  }
}

/// Runs any Supabase query and turns failures into [AppError].
Future<T> run<T>(Future<T> Function() body) async {
  try {
    return await body().timeout(const Duration(seconds: 30));
  } catch (e) {
    throw toAppError(e);
  }
}

typedef Json = Map<String, dynamic>;

List<Json> rows(dynamic v) => (v as List? ?? const []).cast<Json>();

double n(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? 0;
}

String s(dynamic v) => v == null ? '' : '$v';

/// Day bounds in the salon's time zone (Asia/Colombo, UTC+5:30, no DST).
DateTime dayStartUtc(DateTime localDay) =>
    DateTime.utc(localDay.year, localDay.month, localDay.day).subtract(const Duration(hours: 5, minutes: 30));

/// Converts a server timestamp to salon wall-clock time.
DateTime salonTime(dynamic iso) => toSalon(DateTime.parse('$iso'));

/// Builds an ISO timestamp from a salon wall-clock date and time.
String salonIso(DateTime day, int minutesOfDay) => DateTime.utc(day.year, day.month, day.day)
    .add(Duration(minutes: minutesOfDay))
    .subtract(const Duration(hours: 5, minutes: 30))
    .toIso8601String();

/// Sri Lanka time (Asia/Colombo, UTC+5:30), whatever the computer's own
/// time zone is set to.
const salonOffset = Duration(hours: 5, minutes: 30);

/// Any moment shown as Sri Lanka wall-clock time.
DateTime toSalon(DateTime t) {
  final u = t.toUtc().add(salonOffset);
  return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second);
}

/// The current Sri Lanka time.
DateTime salonNow() => toSalon(DateTime.now());

DateTime salonToday() {
  final t = salonNow();
  return DateTime(t.year, t.month, t.day);
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
