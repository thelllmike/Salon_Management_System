import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'overlay.dart';
import 'store.dart';

/// How often changes made on this computer are sent to the server.
enum SyncEvery {
  instant('Straight away', null),
  m5('Every 5 minutes', Duration(minutes: 5)),
  m15('Every 15 minutes', Duration(minutes: 15)),
  m30('Every 30 minutes', Duration(minutes: 30)),
  h1('Every hour', Duration(hours: 1)),
  h6('Every 6 hours', Duration(hours: 6)),
  daily('Once a day', Duration(days: 1));

  const SyncEvery(this.label, this.every);
  final String label;
  final Duration? every;
}

/// Thrown when the computer is offline and this screen was never opened
/// while online, so there is no saved copy to show.
class NotSavedOffline implements Exception {
  @override
  String toString() => 'You are offline and this screen has not been saved on this computer yet. '
      'Open it once while connected to the internet so it is available offline.';
}

/// Thrown for actions that only the server can do (sign-up, payroll).
class NeedsInternet implements Exception {
  NeedsInternet(this.what);
  final String what;
  @override
  String toString() => '$what needs an internet connection. Connect and try again.';
}

/// Read-only server functions: their answers are saved for offline use.
const readRpcs = {'cp_my_session', 'cp_dashboard', 'cp_daily_report', 'cp_sales_report', 'cp_my_payslip', 'cp_today'};

/// Server functions that cannot be queued.
const onlineOnlyRpcs = {
  'cp_start_trial': 'Creating a salon',
  'cp_generate_payroll': 'Generating payroll',
  'cp_set_payroll_status': 'Approving or locking payroll',
  'cp_card_tap': 'Tapping an attendance card',
};

/// Server functions that create a record and return its id.
const _idRpcs = {'cp_save_appointment', 'cp_create_invoice'};

/// Server functions that return a summary object.
const _objectRpcs = {'cp_complete_service', 'cp_record_payment'};

/// The offline engine: online status, outbox, sync timer and settings.
class Sync extends ChangeNotifier {
  Sync._();
  static final instance = Sync._();

  final store = OfflineStore.instance;
  late http.Client _inner;
  String _restBase = '';
  String _apiKey = '';

  /// Current access token and user id (from the signed-in session).
  String? Function() tokenOf = () => null;
  Future<void> Function() refreshToken = () async {};

  bool online = true;
  bool syncing = false;
  DateTime? lastSync, lastServerContact;
  String? lastError;
  SyncEvery every = SyncEvery.instant;
  DateTime? lastQueuedAt;

  Timer? _tick;
  DateTime _lastProbe = DateTime.fromMillisecondsSinceEpoch(0);

  /// Screens show the saved copy at once and check the server in the
  /// background; a saved copy younger than this is not even re-checked.
  Duration freshFor = const Duration(seconds: 20);

  /// Right after a change, screens read from the server first so the change
  /// shows immediately instead of the older saved copy.
  static const afterWrite = Duration(seconds: 8);
  DateTime _lastWrite = DateTime.fromMillisecondsSinceEpoch(0);
  bool get recentWrite => DateTime.now().difference(_lastWrite) < afterWrite;
  void noteWrite() => _lastWrite = DateTime.now();

  /// Goes up when the server sent newer data than the saved copy on screen.
  /// Loaders listen and refresh quietly.
  final dataVersion = ValueNotifier<int>(0);
  Timer? _bump;
  void dataChanged() {
    _bump?.cancel();
    _bump = Timer(const Duration(milliseconds: 250), () => dataVersion.value++);
  }

  /// The app keeps working offline for this long; after that it asks to
  /// connect once so the licence can be checked.
  static const offlineLimit = Duration(days: 7);

  // ------------------------------------------------------------------ setup
  Future<void> init({required String url, required String anonKey, http.Client? inner, Directory? dir, bool timer = true}) async {
    _inner = inner ?? http.Client();
    _restBase = url.endsWith('/') ? url.substring(0, url.length - 1) : url;
    _apiKey = anonKey;
    await store.init(dir: dir);
    try {
      final p = await SharedPreferences.getInstance();
      every = SyncEvery.values.firstWhere((e) => e.name == p.getString('cp_sync_every'), orElse: () => SyncEvery.instant);
      final ls = p.getString('cp_last_sync'), lc = p.getString('cp_last_contact');
      lastSync = ls == null ? null : DateTime.tryParse(ls);
      lastServerContact = lc == null ? null : DateTime.tryParse(lc);
    } catch (_) {}
    _tick?.cancel();
    if (timer) _tick = Timer.periodic(const Duration(seconds: 20), (_) => _onTick());
  }

  /// The HTTP client handed to Supabase.
  http.Client get client => OfflineClient(this);

  Future<void> setEvery(SyncEvery e) async {
    every = e;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('cp_sync_every', e.name);
    } catch (_) {}
    if (e == SyncEvery.instant) unawaited(syncNow());
  }

  String? get user => _userFromToken(tokenOf());

  List<OutboxItem> get mine => store.items.where((i) => i.user == user).toList();
  int get waiting => mine.where((i) => i.status == 'pending').length;
  int get failed => mine.where((i) => i.status == 'failed').length;

  /// Signed in, offline, and the licence has not been checked for too long.
  bool get offlineTooLong =>
      !online && lastServerContact != null && DateTime.now().difference(lastServerContact!) > offlineLimit;

  /// When the next automatic sync is due (null: straight away or nothing waiting).
  DateTime? get nextSync {
    final d = every.every;
    if (d == null || waiting == 0) return null;
    return (lastSync ?? DateTime.now()).add(d);
  }

  // ---------------------------------------------------------------- status
  void _contact() {
    lastServerContact = DateTime.now();
    if (!online) {
      online = true;
      notifyListeners();
      if (every == SyncEvery.instant) unawaited(syncNow());
    }
    _saveTimes();
  }

  void _lost() {
    if (online) {
      online = false;
      notifyListeners();
    }
  }

  DateTime _lastTimesSave = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _saveTimes({bool force = false}) async {
    if (!force && DateTime.now().difference(_lastTimesSave) < const Duration(minutes: 1)) return;
    _lastTimesSave = DateTime.now();
    try {
      final p = await SharedPreferences.getInstance();
      if (lastSync != null) await p.setString('cp_last_sync', lastSync!.toIso8601String());
      if (lastServerContact != null) await p.setString('cp_last_contact', lastServerContact!.toIso8601String());
    } catch (_) {}
  }

  Future<void> _onTick() async {
    if (!online && DateTime.now().difference(_lastProbe) > const Duration(seconds: 15)) await probe();
    if (!online || syncing || user == null || waiting == 0) return;
    final d = every.every;
    if (d == null || lastSync == null || DateTime.now().difference(lastSync!) >= d) await syncNow();
  }

  /// Checks whether the server can be reached.
  Future<bool> probe() async {
    _lastProbe = DateTime.now();
    try {
      final r = await _inner
          .get(Uri.parse('$_restBase/auth/v1/health'), headers: {'apikey': _apiKey})
          .timeout(const Duration(seconds: 8));
      if (r.statusCode < 500) {
        _contact();
        return true;
      }
    } catch (_) {}
    _lost();
    return false;
  }

  // ------------------------------------------------------------------- sync
  /// Sends every waiting change for the signed-in person, oldest first.
  Future<void> syncNow() {
    if (user == null) return Future.value();
    return _running ??= _sync().whenComplete(() => _running = null);
  }

  Future<void>? _running;

  Future<void> _sync() async {
    syncing = true;
    lastError = null;
    notifyListeners();
    var refreshed = false;
    var reachedServer = false;
    try {
      final failedTemps = <String>{
        for (final i in mine) if (i.status == 'failed' && i.tempId != null && !store.idMap.containsKey(i.tempId)) i.tempId!,
      };
      for (final item in mine.where((i) => i.status == 'pending').toList()) {
        if (failedTemps.any((t) => item.url.contains(t) || item.body.contains(t))) {
          item
            ..status = 'failed'
            ..error = 'Depends on an earlier change that could not be saved.';
          if (item.tempId != null) failedTemps.add(item.tempId!);
          continue;
        }
        _applyIdMap(item);
        http.Response r;
        try {
          r = await _send(item);
        } catch (e) {
          if (isConnectionError(e) || e is TimeoutException) {
            _lost();
            lastError = 'No internet connection. Changes will be sent when it is back.';
            break;
          }
          rethrow;
        }
        reachedServer = true;
        _contact();
        if (r.statusCode == 401 || r.body.contains('JWT expired')) {
          if (!refreshed) {
            refreshed = true;
            await refreshToken();
            r = await _send(item);
          }
          if (r.statusCode == 401 || r.body.contains('JWT expired')) {
            lastError = 'Your sign-in has expired. Sign in again to send the waiting changes.';
            break;
          }
        }
        if (r.statusCode >= 500) {
          lastError = 'The server had a problem (${r.statusCode}). It will try again later.';
          break;
        }
        final duplicate = (item.method == 'POST' && item.table != null && (r.statusCode == 409 || r.body.contains('23505'))) ||
            // The status was already set (e.g. the answer to an earlier send was lost).
            (item.fn == 'cp_set_appointment_status' && RegExp(r'that is (.+) cannot be changed to \1\.').hasMatch(_message(r.body)));
        if (r.statusCode < 300 || duplicate) {
          if (item.tempId != null) {
            final real = _decodeId(r.body);
            if (real != null) store.idMap[item.tempId!] = real;
          }
          store.items.remove(item);
        } else {
          item
            ..status = 'failed'
            ..error = _message(r.body);
          if (item.tempId != null) failedTemps.add(item.tempId!);
        }
        await store.saveOutbox();
        notifyListeners();
      }
      if (lastError == null && (reachedServer || online)) lastSync = DateTime.now();
      if (reachedServer) {
        noteWrite();
        dataChanged();
      }
    } catch (e) {
      lastError = 'Sync stopped: $e';
    } finally {
      await store.saveOutbox();
      syncing = false;
      await _saveTimes(force: true);
      notifyListeners();
    }
  }

  Future<http.Response> _send(OutboxItem item) async {
    final req = http.Request(item.method, Uri.parse(item.url))
      ..headers.addAll(item.headers)
      ..headers['Authorization'] = 'Bearer ${tokenOf() ?? _apiKey}';
    if (item.body.isNotEmpty) req.body = item.body;
    final res = await _inner.send(req).timeout(const Duration(seconds: 30));
    return http.Response.fromStream(res);
  }

  void _applyIdMap(OutboxItem item) {
    store.idMap.forEach((temp, real) {
      item.url = item.url.replaceAll(temp, real);
      item.body = item.body.replaceAll(temp, real);
    });
  }

  static String? _decodeId(String body) {
    try {
      final v = jsonDecode(body);
      return v is String ? v : null;
    } catch (_) {
      return null;
    }
  }

  static String _message(String body) {
    try {
      final j = jsonDecode(body);
      var m = j is Map ? '${j['message'] ?? body}' : body;
      for (final c in const ['CONFLICT: ', 'NOT_ENOUGH_STOCK: ']) {
        if (m.startsWith(c)) m = m.substring(c.length);
      }
      if (m.contains('row-level security')) m = 'Not allowed for this login, or the account is blocked.';
      return m;
    } catch (_) {
      return body.isEmpty ? 'The server refused this change.' : body;
    }
  }

  // -------------------------------------------------------- outbox actions
  Future<void> retry(OutboxItem i) async {
    i
      ..status = 'pending'
      ..error = null;
    await store.saveOutbox();
    notifyListeners();
    await syncNow();
  }

  Future<void> retryAllFailed() async {
    for (final i in mine.where((i) => i.status == 'failed')) {
      i
        ..status = 'pending'
        ..error = null;
    }
    await store.saveOutbox();
    notifyListeners();
    await syncNow();
  }

  Future<void> discard(OutboxItem i) async {
    store.items.remove(i);
    await store.saveOutbox();
    notifyListeners();
  }

  // --------------------------------------------------------------- helpers
  Future<OutboxItem> enqueue(OutboxItem item) async {
    store.items.add(item);
    lastQueuedAt = DateTime.now();
    await store.saveOutbox();
    notifyListeners();
    return item;
  }

  PendingOverlay overlayFor(String user) =>
      PendingOverlay(store.items.where((i) => i.user == user && i.status == 'pending' && i.table != null).toList());

  /// Waiting server-function calls of this person (oldest first), as
  /// (function, decoded body, stand-in id).
  List<(String, Map<String, dynamic>, String?)> pendingCalls(String fn) => [
        for (final i in mine)
          if (i.fn == fn && i.status == 'pending' && i.json is Map) (fn, Map<String, dynamic>.from(i.json as Map), i.tempId),
      ];

  bool hasPendingFor(String user) => store.items.any((i) => i.user == user && i.status == 'pending');

  Future<void> clearAll() async {
    store.items.removeWhere((i) => i.user == user);
    await store.saveOutbox();
    await store.clearCache();
    notifyListeners();
  }

  @visibleForTesting
  void resetForTest() {
    store.items.clear();
    store.idMap.clear();
    online = true;
    every = SyncEvery.instant;
    lastError = null;
  }
}

/// The request never reached the server, so it is safe to keep it for later.
bool isConnectionError(Object e) {
  if (e is SocketException) return true;
  final t = e.toString();
  if (t.contains('Connection closed') || t.contains('Connection reset')) return false;
  return t.contains('SocketException') ||
      t.contains('Failed host lookup') ||
      t.contains('Connection refused') ||
      t.contains('Connection failed') ||
      t.contains('Network is unreachable') ||
      t.contains('No route to host') ||
      t.contains('nodename nor servname') ||
      t.contains('The Internet connection appears to be offline');
}

String? _userFromToken(String? token) {
  if (token == null) return null;
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final j = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map;
    final sub = j['sub'];
    return sub is String && sub.isNotEmpty ? sub : null;
  } catch (_) {
    return null;
  }
}

/// Wraps Supabase's HTTP client: saves every answer for offline use,
/// serves the saved copy when offline, and puts changes in the outbox when
/// offline or when syncing on a timer.
class OfflineClient extends http.BaseClient {
  OfflineClient(this.sync);
  final Sync sync;

  http.Client get _inner => sync._inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest req) async {
    final path = req.url.path;
    final i = path.indexOf('/rest/v1/');
    final user = _userFromToken((req.headers['Authorization'] ?? req.headers['authorization'] ?? '').replaceFirst('Bearer ', ''));
    if (i < 0 || user == null || !sync.store.ready) return _pass(req);

    final body = req is http.Request ? req.body : '';
    final rest = path.substring(i + 9);
    final isRpc = rest.startsWith('rpc/');
    final fn = isRpc ? rest.substring(4) : null;
    final table = isRpc ? null : rest;
    final isRead = req.method == 'GET' || req.method == 'HEAD' || (isRpc && readRpcs.contains(fn));
    if (isRead) return _read(req, body, user, table);
    if (isRpc && onlineOnlyRpcs.containsKey(fn)) return _onlineOnly(req, onlineOnlyRpcs[fn]!);
    return _write(req, body, user, table: table, fn: fn);
  }

  Future<http.StreamedResponse> _pass(http.BaseRequest req) async {
    try {
      final r = await _inner.send(req);
      if (req.url.path.contains('/rest/v1/') || req.url.path.contains('/auth/v1/')) sync._contact();
      return r;
    } catch (e) {
      if (isConnectionError(e)) sync._lost();
      rethrow;
    }
  }

  Future<http.StreamedResponse> _onlineOnly(http.BaseRequest req, String what) async {
    try {
      return await _pass(req);
    } catch (e) {
      if (isConnectionError(e)) return _error(req, NeedsInternet(what).toString());
      rethrow;
    }
  }

  // ------------------------------------------------------------------ reads
  Future<http.StreamedResponse> _read(http.BaseRequest req, String body, String user, String? table) async {
    final accept = req.headers['Accept'] ?? '';
    final single = accept.contains('vnd.pgrst.object');
    final key = '$user ${req.method} ${req.url} $accept $body';

    // Saved copy first: the screen opens at once, the server is checked in the background.
    // (The licence check always asks the server first.)
    if (sync.online && !sync.recentWrite && !req.url.path.endsWith('/cp_my_session')) {
      final c = await sync.store.read(key);
      if (c != null) {
        if (DateTime.now().difference(c.savedAt) >= sync.freshFor) unawaited(_revalidate(req, body, key, c.body));
        return _respond(req, c.status, {...c.headers, 'x-offline-copy': c.savedAt.toIso8601String()},
            table != null ? _overlay(user, table, req.url, c.body, single) : c.body);
      }
    }

    if (sync.online || DateTime.now().difference(sync._lastProbe) > const Duration(seconds: 15)) {
      try {
        final res = await _inner.send(req).timeout(const Duration(seconds: 15));
        final text = await res.stream.bytesToString();
        sync._contact();
        if (res.statusCode < 300) unawaited(sync.store.write(key, res.statusCode, res.headers, text));
        return _respond(req, res.statusCode, res.headers, res.statusCode < 300 && table != null ? _overlay(user, table, req.url, text, single) : text);
      } catch (e) {
        if (!(isConnectionError(e) || e is TimeoutException)) rethrow;
        sync._lost();
        sync._lastProbe = DateTime.now();
      }
    }

    final c = await sync.store.read(key);
    if (c != null) {
      return _respond(req, c.status, {...c.headers, 'x-offline-copy': c.savedAt.toIso8601String()},
          table != null ? _overlay(user, table, req.url, c.body, single) : c.body);
    }
    // Not saved, but it may be a record created offline (e.g. open a new customer).
    if (table != null) {
      final made = sync.overlayFor(user).apply(table, req.url, single ? null : <dynamic>[], single: single);
      if (single && made != null) return _respond(req, 200, const {'content-type': 'application/json'}, jsonEncode(made));
    }
    return _error(req, NotSavedOffline().toString());
  }

  /// An error in PostgREST's shape. Status 400 so the client does not retry.
  http.StreamedResponse _error(http.BaseRequest req, String message) => _respond(req, 400,
      const {'content-type': 'application/json; charset=utf-8'}, jsonEncode({'code': 'OFFLINE', 'message': message, 'details': null, 'hint': null}));

  static final _checking = <String>{};

  /// Fetches the latest answer; if it differs from the saved copy, saves it
  /// and tells the screens to refresh.
  Future<void> _revalidate(http.BaseRequest original, String body, String key, String old) async {
    if (!_checking.add(key)) return;
    try {
      final req = http.Request(original.method, original.url)..headers.addAll(original.headers);
      if (body.isNotEmpty) req.body = body;
      final res = await _inner.send(req).timeout(const Duration(seconds: 20));
      final text = await res.stream.bytesToString();
      sync._contact();
      if (res.statusCode < 300) {
        await sync.store.write(key, res.statusCode, res.headers, text);
        if (text != old) sync.dataChanged();
      }
    } catch (e) {
      if (isConnectionError(e) || e is TimeoutException) sync._lost();
    } finally {
      _checking.remove(key);
    }
  }

  String _overlay(String user, String table, Uri url, String text, bool single) {
    final o = sync.overlayFor(user);
    if (o.pending.isEmpty) return text;
    try {
      final decoded = text.isEmpty ? null : jsonDecode(text);
      return jsonEncode(o.apply(table, url, decoded, single: single));
    } catch (_) {
      return text;
    }
  }

  // ----------------------------------------------------------------- writes
  Future<http.StreamedResponse> _write(http.BaseRequest req, String body, String user, {String? table, String? fn}) async {
    // Give new rows their id now, so the screen and later changes can use it
    // and sending twice can never create a duplicate.
    final prefer = req.headers['Prefer'] ?? '';
    if (req.method == 'POST' && table != null && !prefer.contains('resolution=') && !req.url.queryParameters.containsKey('on_conflict')) {
      body = _withIds(body);
      if (req is http.Request) req.body = body;
    }

    sync.noteWrite();
    final direct = sync.every == SyncEvery.instant && sync.online && !sync.hasPendingFor(user);
    if (direct) {
      try {
        final res = await _inner.send(req).timeout(const Duration(seconds: 30));
        final text = await res.stream.bytesToString();
        sync._contact();
        sync.noteWrite();
        sync.dataChanged();
        return _respond(req, res.statusCode, res.headers, text);
      } on TimeoutException {
        throw TimeoutException('The server did not answer. Check whether the change was saved before trying again.');
      } catch (e) {
        if (!isConnectionError(e)) rethrow;
        sync._lost();
      }
    }

    final tempId = fn != null && _idRpcs.contains(fn) ? newUuid() : null;
    final headers = Map<String, String>.from(req.headers)..removeWhere((k, _) => k.toLowerCase() == 'authorization');
    await sync.enqueue(OutboxItem(
      id: newUuid(),
      user: user,
      createdAt: DateTime.now(),
      method: req.method,
      url: req.url.toString(),
      headers: headers,
      body: body,
      label: describe(req.method, table, fn, body),
      table: table,
      fn: fn,
      tempId: tempId,
    ));
    if (sync.every == SyncEvery.instant && sync.online) unawaited(sync.syncNow());
    return _fake(req, body, table: table, fn: fn, tempId: tempId);
  }

  String _withIds(String body) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['id'] == null) return jsonEncode({...j, 'id': newUuid()});
      if (j is List) {
        return jsonEncode([for (final r in j) r is Map && r['id'] == null ? {...r, 'id': newUuid()} : r]);
      }
    } catch (_) {}
    return body;
  }

  /// The answer the screen gets for a change kept for later.
  http.StreamedResponse _fake(http.BaseRequest req, String body, {String? table, String? fn, String? tempId}) {
    const h = {'content-type': 'application/json; charset=utf-8', 'x-offline-queued': '1'};
    if (fn != null) {
      if (tempId != null) return _respond(req, 200, h, jsonEncode(tempId));
      if (_objectRpcs.contains(fn)) return _respond(req, 200, h, jsonEncode({'offline': true}));
      return _respond(req, 200, h, 'null');
    }
    final wantsRows = (req.headers['Prefer'] ?? '').contains('return=representation');
    if (!wantsRows) return _respond(req, req.method == 'POST' ? 201 : 204, h, '');
    Object? j;
    try {
      j = body.isEmpty ? null : jsonDecode(body);
    } catch (_) {}
    final list = j is List ? j : (j == null ? <dynamic>[] : [j]);
    final single = (req.headers['Accept'] ?? '').contains('vnd.pgrst.object');
    return _respond(req, req.method == 'POST' ? 201 : 200, h, jsonEncode(single ? (list.isEmpty ? null : list.first) : list));
  }

  http.StreamedResponse _respond(http.BaseRequest req, int status, Map<String, String> headers, String body) {
    final bytes = utf8.encode(body);
    return http.StreamedResponse(Stream.value(bytes), status,
        headers: {...headers, 'content-length': '${bytes.length}'}, request: req, contentLength: bytes.length);
  }
}

/// Short description of a waiting change, for the sync panel.
String describe(String method, String? table, String? fn, String body) {
  Object? j;
  try {
    j = body.isEmpty ? null : jsonDecode(body);
  } catch (_) {}
  final m = j is Map ? j : (j is List && j.isNotEmpty && j.first is Map ? j.first as Map : const {});
  final name = m['full_name'] ?? m['name'] ?? m['title'];
  final who = name == null ? '' : ': $name';
  if (fn != null) {
    return switch (fn) {
      'cp_save_appointment' => 'Booking saved',
      'cp_set_appointment_status' => 'Booking marked ${m['p_status'] ?? ''}'.trim(),
      'cp_complete_service' => 'Service completed',
      'cp_reverse_service' => 'Service reversed',
      'cp_create_invoice' => 'Bill created',
      'cp_record_payment' => '${m['p_kind'] == 'refund' ? 'Refund' : 'Payment'} Rs. ${m['p_amount'] ?? ''} (${m['p_method'] ?? ''})',
      'cp_record_advance' => 'Advance Rs. ${m['p_amount'] ?? ''}',
      'cp_receive_stock' => 'Stock received',
      'cp_adjust_stock' => 'Stock adjusted',
      'cp_check_in' => 'Staff checked in',
      'cp_check_out' => 'Staff checked out',
      _ => fn.replaceFirst('cp_', '').replaceAll('_', ' '),
    };
  }
  final t = (table ?? '').replaceAll('_', ' ');
  final count = j is List && j.length > 1 ? ' (${j.length})' : '';
  return switch (method) {
    'POST' => 'New ${_singular(t)}$who$count',
    'PATCH' => 'Changed ${_singular(t)}$who',
    'DELETE' => 'Removed ${_singular(t)}',
    _ => '$method $t',
  };
}

String _singular(String t) {
  if (t.endsWith('ies')) return '${t.substring(0, t.length - 3)}y';
  if (t.endsWith('ses')) return t.substring(0, t.length - 2);
  if (t.endsWith('s')) return t.substring(0, t.length - 1);
  return t;
}
