import 'store.dart';

/// Shows changes that are still waiting in the outbox on top of what the
/// server (or the offline copy) returned, so a customer registered offline
/// appears in the list straight away.
///
/// Covers plain table writes (insert, update, delete). Changes made through
/// server functions (bookings, bills, payments) are listed in the sync panel
/// and appear on screen once they reach the server.
class PendingOverlay {
  PendingOverlay(this.pending);

  /// Waiting table writes, oldest first.
  final List<OutboxItem> pending;

  /// [body] is the decoded list (or object, when [single]) for a GET on [table].
  /// Returns the merged result, or [body] unchanged when nothing applies.
  Object? apply(String table, Uri url, Object? body, {required bool single}) {
    final mine = pending.where((i) => i.table == table).toList();
    if (mine.isEmpty) return body;
    final filters = _Filters(url.queryParametersAll);

    if (single) {
      Map<String, dynamic>? row = body is Map ? Map<String, dynamic>.from(body) : null;
      row ??= _inserted(mine).where(filters.match).firstOrNull;
      if (row == null) return body;
      for (final i in mine) {
        if (_matches(i, row) && i.method == 'PATCH') row.addAll(_obj(i.json));
        if (_matches(i, row) && i.method == 'DELETE') return null;
      }
      return row;
    }

    if (body is! List) return body;
    var list = [for (final r in body) r is Map ? Map<String, dynamic>.from(r) : r];
    final have = {for (final r in list) if (r is Map) '${r['id']}'};
    var added = false;
    for (final r in _inserted(mine)) {
      if (have.contains('${r['id']}') || !filters.match(r)) continue;
      list.add(r);
      added = true;
    }
    final patched = <Object>{};
    for (final i in mine) {
      if (i.method == 'PATCH') {
        for (final r in list) {
          if (r is Map<String, dynamic> && _matches(i, r)) {
            r.addAll(_obj(i.json));
            patched.add(r);
          }
        }
      } else if (i.method == 'DELETE') {
        list.removeWhere((r) => r is Map<String, dynamic> && _matches(i, r));
      }
    }
    // Rows edited offline may no longer fit this screen's filters.
    list = [for (final r in list) if (!patched.contains(r) || filters.match(r as Map<String, dynamic>)) r];
    if (added) {
      filters.sort(list);
      final limit = int.tryParse(url.queryParameters['limit'] ?? '');
      if (limit != null && list.length > limit) list = list.sublist(0, limit);
    }
    return list;
  }

  /// Rows created offline, as the screen would see them.
  List<Map<String, dynamic>> _inserted(List<OutboxItem> items) {
    final out = <Map<String, dynamic>>[];
    for (final i in items.where((i) => i.method == 'POST')) {
      final j = i.json;
      for (final r in (j is List ? j : [j])) {
        if (r is! Map || r['id'] == null) continue;
        final row = Map<String, dynamic>.from(r);
        row['created_at'] ??= i.createdAt.toUtc().toIso8601String();
        if (i.table == 'customers' && row['phone'] != null) row['phone_norm'] ??= normPhone('${row['phone']}');
        row['_offline'] = true;
        out.add(row);
      }
    }
    return out;
  }

  bool _matches(OutboxItem i, Map<String, dynamic> row) => _Filters(Uri.parse(i.url).queryParametersAll).match(row);

  Map<String, dynamic> _obj(Object? j) => j is Map ? Map<String, dynamic>.from(j) : const {};
}

/// Same rule as cp_norm_phone in the database.
String normPhone(String p) {
  var d = p.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('94') && d.length == 11) {
    d = '0${d.substring(2)}';
  } else if (d.length == 9 && !d.startsWith('0')) {
    d = '0$d';
  }
  return d;
}

/// PostgREST filters from a query string (eq, neq, gt, gte, lt, lte, like,
/// ilike, in, is, not.*, or=(...)). Filters on embedded tables and columns
/// a row does not carry are treated as matching.
class _Filters {
  _Filters(Map<String, List<String>> q) {
    q.forEach((k, vs) {
      if (const {'select', 'order', 'limit', 'offset', 'on_conflict', 'columns'}.contains(k)) return;
      for (final v in vs) {
        if (k == 'or' || k == 'and') {
          final parts = _split(v.substring(1, v.length - 1));
          final conds = [for (final p in parts) _cond(p)].whereType<_Cond>().toList();
          if (conds.isNotEmpty) _groups.add((k == 'or', conds));
        } else if (!k.contains('.')) {
          final c = _parse(k, v);
          if (c != null) _all.add(c);
        }
      }
    });
    _order = q['order']?.last;
  }

  final _all = <_Cond>[];
  final _groups = <(bool, List<_Cond>)>[];
  String? _order;

  bool match(Map<String, dynamic> row) {
    if (!_all.every((c) => c.test(row) ?? true)) return false;
    for (final (any, conds) in _groups) {
      final r = [for (final c in conds) c.test(row)];
      if (any) {
        // Unknown columns cannot satisfy an OR, unless nothing is known.
        if (r.every((x) => x == null)) continue;
        if (!r.contains(true)) return false;
      } else if (r.contains(false)) {
        return false;
      }
    }
    return true;
  }

  void sort(List<dynamic> list) {
    final o = _order;
    if (o == null) return;
    final keys = [
      for (final part in o.split(','))
        if (!part.contains('(')) part.split('.'),
    ];
    if (keys.isEmpty) return;
    list.sort((a, b) {
      if (a is! Map || b is! Map) return 0;
      for (final k in keys) {
        final desc = k.contains('desc');
        final c = _cmp(a[k[0]], b[k[0]]);
        if (c != 0) return desc ? -c : c;
      }
      return 0;
    });
  }

  /// "a.eq.1,b.ilike.%x%" -> pieces, keeping nested brackets together.
  static List<String> _split(String s) {
    final out = <String>[];
    var depth = 0, start = 0;
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == '(') depth++;
      if (ch == ')') depth--;
      if (ch == ',' && depth == 0) {
        out.add(s.substring(start, i));
        start = i + 1;
      }
    }
    out.add(s.substring(start));
    return out;
  }

  static _Cond? _cond(String p) {
    final dot = p.indexOf('.');
    if (dot < 0) return null;
    return _parse(p.substring(0, dot), p.substring(dot + 1));
  }

  static _Cond? _parse(String col, String v) {
    var neg = false;
    if (v.startsWith('not.')) {
      neg = true;
      v = v.substring(4);
    }
    final dot = v.indexOf('.');
    if (dot < 0) return null;
    final op = v.substring(0, dot), arg = v.substring(dot + 1);
    if (!const {'eq', 'neq', 'gt', 'gte', 'lt', 'lte', 'like', 'ilike', 'in', 'is'}.contains(op)) return null;
    return _Cond(col, op, arg, neg);
  }
}

class _Cond {
  _Cond(this.col, this.op, this.arg, this.neg);
  final String col, op, arg;
  final bool neg;

  /// null when the row does not carry this column.
  bool? test(Map<String, dynamic> row) {
    if (!row.containsKey(col)) return null;
    final r = _test(row[col]);
    return neg ? !r : r;
  }

  bool _test(Object? v) {
    switch (op) {
      case 'is':
        if (arg == 'null') return v == null;
        if (arg == 'true') return v == true;
        if (arg == 'false') return v == false;
        return false;
      case 'eq':
        return _str(v) == arg;
      case 'neq':
        return _str(v) != arg;
      case 'in':
        final items = arg.replaceAll(RegExp(r'^\(|\)$'), '').split(',').map((e) => e.replaceAll('"', ''));
        return items.contains(_str(v));
      case 'like':
      case 'ilike':
        if (v == null) return false;
        final pattern = RegExp(
          '^${arg.split(RegExp(r'[%*]')).map(RegExp.escape).join('.*')}\$',
          caseSensitive: op == 'like',
          dotAll: true,
        );
        return pattern.hasMatch('$v');
      default:
        if (v == null) return false;
        final c = _cmp(v, arg);
        return switch (op) { 'gt' => c > 0, 'gte' => c >= 0, 'lt' => c < 0, _ => c <= 0 };
    }
  }

  static String _str(Object? v) => v == null ? 'null' : '$v';
}

int _cmp(Object? a, Object? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  final na = num.tryParse('$a'), nb = num.tryParse('$b');
  if (na != null && nb != null) return na.compareTo(nb);
  final da = DateTime.tryParse('$a'), db = DateTime.tryParse('$b');
  if (da != null && db != null) return da.compareTo(db);
  return '$a'.toLowerCase().compareTo('$b'.toLowerCase());
}
