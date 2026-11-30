import 'dart:convert';
import 'dart:io';

import 'package:clever_salon_pos/core/offline/sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient, PostgrestException;

/// A fake server: remembers rows per table, answers a few RPCs, and can be
/// switched "off" to behave like a dropped internet connection.
class FakeServer {
  bool up = true;
  final tables = <String, List<Map<String, dynamic>>>{
    'customers': [
      {'id': 'c1', 'full_name': 'Dilini Fernando', 'phone': '0775551234', 'phone_norm': '0775551234', 'created_at': '2026-01-01T00:00:00Z'},
    ],
  };
  final log = <String>[];
  final rpcBodies = <String, List<dynamic>>{};
  String? failRpc;
  String failMessage = 'CONFLICT: Staff already booked';

  http.Client get client => MockClient((req) async {
        if (!up) throw const SocketException('Failed host lookup: test.supabase.co');
        final path = req.url.path;
        log.add('${req.method} $path');
        if (path == '/auth/v1/health') return http.Response('{}', 200);
        if (path.startsWith('/rest/v1/rpc/')) {
          final fn = path.split('/').last;
          final body = req.body.isEmpty ? null : jsonDecode(req.body);
          rpcBodies.putIfAbsent(fn, () => []).add(body);
          if (fn == failRpc) return _json({'code': 'P0001', 'message': failMessage}, 400);
          return switch (fn) {
            'cp_create_invoice' => _json('11111111-1111-4111-8111-111111111111'),
            'cp_save_appointment' => _json('22222222-2222-4222-8222-222222222222'),
            'cp_dashboard' => _json({'sales': 1000}),
            _ => _json(null),
          };
        }
        final t = path.split('/').last;
        final list = tables.putIfAbsent(t, () => []);
        if (req.method == 'GET') return _json(list);
        if (req.method == 'POST') {
          final b = jsonDecode(req.body);
          for (final r in (b is List ? b : [b])) {
            if (list.any((x) => x['id'] == r['id'])) return _json({'code': '23505', 'message': 'duplicate key'}, 409);
            list.add(Map<String, dynamic>.from(r as Map));
          }
          final single = req.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
          return _json(single ? (b is List ? b.first : b) : (b is List ? b : [b]), 201);
        }
        if (req.method == 'PATCH') {
          final id = req.url.queryParameters['id']?.replaceFirst('eq.', '');
          for (final r in list.where((r) => r['id'] == id)) {
            r.addAll(Map<String, dynamic>.from(jsonDecode(req.body) as Map));
          }
          return http.Response('', 204);
        }
        return http.Response('', 204);
      });

  static http.Response _json(Object? v, [int status = 200]) =>
      http.Response(jsonEncode(v), status, headers: {'content-type': 'application/json; charset=utf-8'});
}

String fakeJwt(String sub) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': sub, 'role': 'authenticated'})}.sig';
}

void main() {
  late FakeServer server;
  late SupabaseClient db;
  late Directory dir;
  final sync = Sync.instance;
  final token = fakeJwt('user-1');

  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    dir = await Directory.systemTemp.createTemp('cp_offline_test');
    sync.resetForTest();
    await sync.init(url: 'https://test.supabase.co', anonKey: 'anon', inner: server.client, dir: dir, timer: false);
    sync.tokenOf = () => token;
    sync.freshFor = Duration.zero;
    db = SupabaseClient('https://test.supabase.co', 'anon', accessToken: () async => token, httpClient: sync.client);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  Future<void> goOffline() async {
    server.up = false;
    await sync.probe();
    expect(sync.online, isFalse);
  }

  Future<void> goOnline() async {
    server.up = true;
    await sync.probe();
    expect(sync.online, isTrue);
  }

  test('a screen opened online is shown from the saved copy offline', () async {
    final online = await db.from('customers').select('id,full_name').order('full_name');
    expect(online, hasLength(1));
    expect(await db.rpc('cp_dashboard'), {'sales': 1000});
    await goOffline();
    final offline = await db.from('customers').select('id,full_name').order('full_name');
    expect(offline.single['full_name'], 'Dilini Fernando');
    expect(await db.rpc('cp_dashboard'), {'sales': 1000}, reason: 'read-only server functions are saved too');
  });

  test('screens open from the saved copy and update when the server has newer data', () async {
    Future<List<String>> names() async =>
        [for (final r in await db.from('customers').select('id,full_name').order('full_name')) r['full_name'] as String];
    expect(await names(), ['Dilini Fernando']);
    // Someone adds a customer on another computer.
    server.tables['customers']!.add({'id': 'c2', 'full_name': 'Amali Silva', 'phone': '0711234567'});
    final before = sync.dataVersion.value;
    final reads = server.log.length;
    // Opens instantly with the saved copy...
    expect(await names(), ['Dilini Fernando']);
    // ...while the server is checked in the background, and screens are told to refresh.
    for (var i = 0; i < 100 && sync.dataVersion.value == before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(server.log.length, reads + 1);
    expect(sync.dataVersion.value, greaterThan(before));
    expect(await names(), ['Dilini Fernando', 'Amali Silva']);
  });

  test('right after a change the server is asked first, so the change shows', () async {
    await db.from('customers').select('id,full_name');
    await db.from('customers').insert({'full_name': 'Just Added', 'phone': '0766666666'});
    final list = await db.from('customers').select('id,full_name');
    expect(list.map((e) => e['full_name']), contains('Just Added'));
  });

  test('a screen never opened online gives a clear message offline', () async {
    await goOffline();
    await expectLater(
      db.from('products').select(),
      throwsA(isA<PostgrestException>().having((e) => e.message, 'message', contains('not been saved on this computer'))),
    );
  });

  test('customer registered offline shows in the list and is sent later with the same id', () async {
    await db.from('customers').select('id,code,full_name,phone').order('created_at', ascending: false).limit(50);
    await goOffline();
    final r = await db.from('customers').insert({'full_name': 'Nimali Rajapaksa', 'phone': '070 234 5678'}).select('id').single();
    final id = r['id'] as String;
    expect(id, hasLength(36));
    expect(sync.waiting, 1);

    // Visible in the (offline) list and searchable by phone and name.
    final list = await db.from('customers').select('id,code,full_name,phone').order('created_at', ascending: false).limit(50);
    expect(list.first['full_name'], 'Nimali Rajapaksa');
    // Edit it while still offline.
    await db.from('customers').update({'notes': 'Bride'}).eq('id', id);
    final opened = await db.from('customers').select().eq('id', id).single();
    expect(opened['notes'], 'Bride');

    await goOnline();
    await sync.syncNow();
    expect(sync.waiting, 0);
    final saved = server.tables['customers']!.firstWhere((c) => c['id'] == id);
    expect(saved['full_name'], 'Nimali Rajapaksa');
    expect(saved['notes'], 'Bride');
  });

  test('search filters apply to offline rows', () async {
    await goOffline();
    await db.from('customers').insert({'full_name': 'Kasun Perera', 'phone': '0784567123'});
    await db.from('customers').insert({'full_name': 'Malsha Herath', 'phone': '0717776665'});
    sync.online = true; // reads hit the fake server, overlay adds the waiting rows
    server.up = true;
    final byPhone = await db.from('customers').select('id,full_name').or('full_name.ilike.%456%,phone_norm.like.%456%').order('full_name');
    // (The fake server ignores filters, so only the offline rows are checked.)
    expect(byPhone.map((e) => e['full_name']), allOf(contains('Kasun Perera'), isNot(contains('Malsha Herath'))));
    final byName = await db.from('customers').select('id,full_name').or('full_name.ilike.%herath%,code.ilike.%herath%');
    expect(byName.map((e) => e['full_name']), allOf(contains('Malsha Herath'), isNot(contains('Kasun Perera'))));
  });

  test('a bill made offline and its payment reach the server in order with the real bill id', () async {
    await goOffline();
    final tempInvoice = await db.rpc('cp_create_invoice', params: {'p_appointment_id': 'a1', 'p_discount': 0});
    await db.rpc('cp_record_payment', params: {'p_invoice_id': tempInvoice, 'p_method': 'cash', 'p_amount': 5000});
    expect(sync.waiting, 2);
    expect(sync.mine.map((i) => i.label), ['Bill created', 'Payment Rs. 5000 (cash)']);

    await goOnline();
    await sync.syncNow();
    expect(sync.waiting, 0);
    expect(server.rpcBodies['cp_record_payment']!.single['p_invoice_id'], '11111111-1111-4111-8111-111111111111');
  });

  test('a change the server refuses is kept for review and dependants wait', () async {
    await goOffline();
    final tempAppt = await db.rpc('cp_save_appointment', params: {'p': {'customer_id': 'c1'}});
    await db.rpc('cp_set_appointment_status', params: {'p_id': tempAppt, 'p_status': 'confirmed'});
    await db.from('customers').insert({'full_name': 'Unrelated', 'phone': '0711111111'});
    server.failRpc = 'cp_save_appointment';
    await goOnline();
    await sync.syncNow();
    expect(sync.failed, 2);
    expect(sync.waiting, 0);
    expect(sync.mine.first.error, 'Staff already booked');
    expect(server.tables['customers']!.any((c) => c['full_name'] == 'Unrelated'), isTrue, reason: 'other changes still go through');
    expect(server.rpcBodies['cp_set_appointment_status'], isNull);

    server.failRpc = null;
    await sync.retryAllFailed();
    expect(sync.failed, 0);
    expect(server.rpcBodies['cp_set_appointment_status']!.single['p_id'], '22222222-2222-4222-8222-222222222222');
  });

  test('sending the same new row twice does not fail or duplicate', () async {
    await goOffline();
    await db.from('customers').insert({'full_name': 'Twice', 'phone': '0722222222'});
    final item = sync.mine.single;
    server.up = true;
    // The server already got it (e.g. the answer was lost on the way back).
    server.tables['customers']!.add(Map<String, dynamic>.from(item.json as Map));
    await goOnline();
    await sync.syncNow();
    expect(sync.waiting + sync.failed, 0);
    expect(server.tables['customers']!.where((c) => c['full_name'] == 'Twice'), hasLength(1));
  });

  test('timed sync keeps changes on this computer until it is time', () async {
    await sync.setEvery(SyncEvery.h1);
    await db.from('customers').insert({'full_name': 'Later', 'phone': '0733333333'});
    expect(sync.waiting, 1);
    expect(server.tables['customers']!.any((c) => c['full_name'] == 'Later'), isFalse);
    expect(sync.nextSync, isNotNull);
    await sync.syncNow();
    expect(server.tables['customers']!.any((c) => c['full_name'] == 'Later'), isTrue);
  });

  test('straight-away mode writes directly when online', () async {
    await db.from('customers').insert({'full_name': 'Direct', 'phone': '0744444444'});
    expect(sync.waiting, 0);
    expect(server.tables['customers']!.any((c) => c['full_name'] == 'Direct'), isTrue);
  });

  test('the outbox survives a restart', () async {
    await goOffline();
    await db.from('customers').insert({'full_name': 'Kept', 'phone': '0755555555'});
    sync.store.items.clear();
    await sync.init(url: 'https://test.supabase.co', anonKey: 'anon', inner: server.client, dir: dir, timer: false);
    expect(sync.mine.single.label, 'New customer: Kept');
  });

  test('payroll needs the internet', () async {
    await goOffline();
    await expectLater(
      db.rpc('cp_generate_payroll', params: {'p_month': '2026-11-01'}),
      throwsA(isA<PostgrestException>().having((e) => e.message, 'message', contains('needs an internet connection'))),
    );
  });

  test('a status change the server already has is not shown as an error', () async {
    await goOffline();
    await db.rpc('cp_set_appointment_status', params: {'p_id': 'a1', 'p_status': 'confirmed'});
    server.failRpc = 'cp_set_appointment_status';
    server.failMessage = 'An appointment that is confirmed cannot be changed to confirmed.';
    await goOnline();
    await sync.syncNow();
    expect(sync.failed + sync.waiting, 0);
  });
}
