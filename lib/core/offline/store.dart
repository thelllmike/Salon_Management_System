import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// A change made on this computer that has not reached the server yet.
class OutboxItem {
  OutboxItem({
    required this.id,
    required this.user,
    required this.createdAt,
    required this.method,
    required this.url,
    required this.headers,
    required this.body,
    required this.label,
    this.table,
    this.fn,
    this.tempId,
    this.status = 'pending',
    this.error,
  });

  final String id;
  final String user;
  final DateTime createdAt;
  final String method;
  String url;
  final Map<String, String> headers;
  String body;
  final String label;

  /// Table name for plain table writes, function name for RPCs.
  final String? table, fn;

  /// Stand-in id handed to the screen for an RPC that creates a record
  /// (booking, bill). Swapped for the real id once the server answers.
  final String? tempId;

  /// pending: waiting to be sent. failed: the server refused it.
  String status;
  String? error;

  Map<String, dynamic> toJson() => {
        'id': id, 'user': user, 'createdAt': createdAt.toIso8601String(), 'method': method, 'url': url,
        'headers': headers, 'body': body, 'label': label, 'table': table, 'fn': fn, 'tempId': tempId,
        'status': status, 'error': error,
      };

  static OutboxItem fromJson(Map<String, dynamic> j) => OutboxItem(
        id: j['id'] as String,
        user: j['user'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        method: j['method'] as String,
        url: j['url'] as String,
        headers: Map<String, String>.from(j['headers'] as Map),
        body: j['body'] as String,
        label: j['label'] as String,
        table: j['table'] as String?,
        fn: j['fn'] as String?,
        tempId: j['tempId'] as String?,
        status: j['status'] as String? ?? 'pending',
        error: j['error'] as String?,
      );

  /// The decoded JSON body (object, list or null).
  Object? get json {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}

class CachedResponse {
  CachedResponse(this.status, this.headers, this.body, this.savedAt);
  final int status;
  final Map<String, String> headers;
  final String body;
  final DateTime savedAt;
}

/// Files on this computer: the last server answer for every screen
/// (so it can be shown offline) and the outbox of unsent changes.
class OfflineStore {
  OfflineStore._();
  static final instance = OfflineStore._();

  Directory? _dir;
  final items = <OutboxItem>[];

  /// Stand-in id -> real id, for changes that refer to records created offline.
  final idMap = <String, String>{};

  bool get ready => _dir != null;

  /// True when another copy of the app on this computer already holds the
  /// offline files. This copy then must not run.
  bool otherCopyOpen = false;
  RandomAccessFile? _lockFile;

  bool _lock(Directory d) {
    try {
      _lockFile?.closeSync();
      _lockFile = File('${d.path}${Platform.pathSeparator}app.lock').openSync(mode: FileMode.write);
      _lockFile!.lockSync(FileLock.exclusive);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> init({Directory? dir}) async {
    _mem.clear();
    try {
      final base = dir ?? await getApplicationSupportDirectory();
      final d = Directory('${base.path}${Platform.pathSeparator}offline');
      await Directory('${d.path}${Platform.pathSeparator}cache').create(recursive: true);
      // Only one copy of the app may use the outbox, or the same change
      // could be sent twice.
      otherCopyOpen = !_lock(d);
      if (otherCopyOpen) return;
      _dir = d;
      await _loadOutbox();
      await _prune();
    } catch (_) {
      _dir = null; // no disk: the app keeps working online only
    }
  }

  File _f(String name) => File('${_dir!.path}${Platform.pathSeparator}$name');
  File _cacheFile(String key) =>
      File('${_dir!.path}${Platform.pathSeparator}cache${Platform.pathSeparator}${sha1.convert(utf8.encode(key))}.json');

  // ------------------------------------------------------------------ cache
  /// Recently used answers kept in memory, so screens open without a disk read.
  final _mem = <String, CachedResponse>{};
  static const _memMax = 300;

  void _remember(String key, CachedResponse c) {
    _mem.remove(key);
    _mem[key] = c;
    if (_mem.length > _memMax) _mem.remove(_mem.keys.first);
  }

  Future<CachedResponse?> read(String key) async {
    if (!ready) return null;
    final m = _mem[key];
    if (m != null) return m;
    try {
      final f = _cacheFile(key);
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString()) as Map;
      if (j['key'] != key) return null;
      final c = CachedResponse(j['status'] as int, Map<String, String>.from(j['headers'] as Map), j['body'] as String,
          DateTime.parse(j['savedAt'] as String));
      _remember(key, c);
      return c;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(String key, int status, Map<String, String> headers, String body) async {
    if (!ready) return;
    final keep = {for (final h in const ['content-type', 'content-range']) if (headers[h] != null) h: headers[h]!};
    final now = DateTime.now();
    _remember(key, CachedResponse(status, keep, body, now));
    try {
      await _atomicWrite(_cacheFile(key),
          jsonEncode({'key': key, 'status': status, 'headers': keep, 'body': body, 'savedAt': now.toIso8601String()}));
    } catch (_) {/* cache is best effort */}
  }

  /// Removes saved screens older than 45 days.
  Future<void> _prune() async {
    try {
      final limit = DateTime.now().subtract(const Duration(days: 45));
      await for (final e in Directory('${_dir!.path}${Platform.pathSeparator}cache').list()) {
        if (e is File && (await e.lastModified()).isBefore(limit)) await e.delete();
      }
    } catch (_) {}
  }

  Future<void> clearCache() async {
    _mem.clear();
    if (!ready) return;
    try {
      final d = Directory('${_dir!.path}${Platform.pathSeparator}cache');
      if (await d.exists()) await d.delete(recursive: true);
      await d.create(recursive: true);
    } catch (_) {}
  }

  // ----------------------------------------------------------------- outbox
  Future<void> _loadOutbox() async {
    final f = _f('outbox.json');
    if (!await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map;
      items
        ..clear()
        ..addAll([for (final i in (j['items'] as List)) OutboxItem.fromJson(Map<String, dynamic>.from(i as Map))]);
      idMap
        ..clear()
        ..addAll(Map<String, String>.from(j['idMap'] as Map? ?? const {}));
    } catch (_) {
      // Keep a copy of an unreadable outbox instead of silently losing changes.
      try {
        await f.rename('${f.path}.broken-${DateTime.now().millisecondsSinceEpoch}');
      } catch (_) {}
    }
  }

  Future<void> saveOutbox() async {
    if (!ready) return;
    // Only keep id mappings that a waiting change still needs.
    idMap.removeWhere((temp, _) => !items.any((i) => i.url.contains(temp) || i.body.contains(temp)));
    await _atomicWrite(_f('outbox.json'), jsonEncode({'items': [for (final i in items) i.toJson()], 'idMap': idMap}));
  }

  Future<void> _atomicWrite(File f, String text) async {
    final tmp = File('${f.path}.${DateTime.now().microsecondsSinceEpoch}.${_rnd.nextInt(1 << 32)}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(f.path);
  }
}

final _rnd = Random.secure();

/// Random v4 UUID, the same format the database uses for ids.
String newUuid() {
  final b = List<int>.generate(16, (_) => _rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
