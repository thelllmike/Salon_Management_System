import 'dart:convert';

import 'package:clever_salon_pos/core/api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Database-shaped sample data (same shapes the real PostgREST returns).
class Fixtures {
  Fixtures() {
    final today = salonToday();
    final t10 = salonIso(today, 600), t12 = salonIso(today, 720), t1230 = salonIso(today, 750);
    final emp = [
      {'id': 'e1', 'code': 'E001', 'full_name': 'Nadeesha Perera', 'position': 'Hairdresser', 'phone': '0771111111', 'joined_on': '2024-01-10', 'status': 'active', 'basic_salary': 45000, 'allowances': 0, 'commission_rate': null, 'overtime_rate': 250},
      {'id': 'e2', 'code': 'E002', 'full_name': 'Kumari Silva', 'position': 'Therapist', 'phone': '0772222222', 'joined_on': '2024-03-01', 'status': 'active', 'basic_salary': 40000, 'allowances': 2000, 'commission_rate': 12, 'overtime_rate': 0},
    ];
    final cust = {'id': 'c1', 'code': 'C00001', 'full_name': 'Dilini Fernando', 'phone': '077 555 1234', 'phone_norm': '0775551234', 'birthday': isoDate(today.add(const Duration(days: 3))), 'notes': 'Prefers mornings', 'allergies': 'Ammonia', 'marketing_consent': true, 'photo_consent': false, 'registered_on': isoDate(today)};
    Json staff(String id, double share) => {'employee_id': id, 'share': share, 'role': 'performed', 'employees': {'full_name': emp.firstWhere((e) => e['id'] == id)['full_name']}};
    final recipe = [{'product_id': 'p1', 'expected_qty': 100}, {'product_id': 'p2', 'expected_qty': 50}];
    final apptArrived = {
      'id': 'a1', 'code': 'A00001', 'starts_at': t10, 'ends_at': t12, 'status': 'arrived', 'instructions': 'Sensitive scalp', 'cancel_reason': null, 'customer_id': 'c1',
      'customers': {'full_name': cust['full_name'], 'phone': cust['phone'], 'allergies': cust['allergies']},
      'invoices': <dynamic>[],
      'appointment_services': [
        {'id': 'as1', 'service_id': 's1', 'starts_at': t10, 'ends_at': t12, 'price': 10000, 'discount': 0, 'status': 'pending', 'product_cost': 0,
         'services': {'name': 'Keratin treatment', 'other_cost': 150, 'service_products': recipe},
         'service_staff': [staff('e1', 60), staff('e2', 40)]},
      ],
    };
    final apptDone = {
      'id': 'a2', 'code': 'A00002', 'starts_at': t12, 'ends_at': t1230, 'status': 'completed', 'instructions': null, 'cancel_reason': null, 'customer_id': 'c1',
      'customers': {'full_name': cust['full_name'], 'phone': cust['phone'], 'allergies': null},
      'invoices': [{'status': 'open', 'total': 2000, 'paid': 500}],
      'appointment_services': [
        {'id': 'as2', 'service_id': 's2', 'starts_at': t12, 'ends_at': t1230, 'price': 2000, 'discount': 0, 'status': 'completed', 'product_cost': 120,
         'services': {'name': 'Haircut', 'other_cost': 0, 'service_products': <dynamic>[]},
         'service_staff': [staff('e1', 100)]},
      ],
    };
    tables = {
      'employees': emp,
      'customers': [cust],
      'appointments': [apptArrived, apptDone],
      'products': [
        {'id': 'p1', 'code': 'K1', 'name': 'Keratin product', 'brand': 'Brazil', 'category': 'Hair', 'supplier_id': 'sup1', 'suppliers': {'name': 'Beauty Lanka'}, 'usage_unit': 'ml', 'avg_cost': 11, 'sale_price': 0, 'qty_on_hand': 300, 'min_stock': 150, 'expires_on': isoDate(today.add(const Duration(days: 20))), 'active': true},
        {'id': 'p2', 'code': null, 'name': 'Shampoo', 'brand': null, 'category': null, 'supplier_id': null, 'suppliers': null, 'usage_unit': 'ml', 'avg_cost': 5, 'sale_price': 1500, 'qty_on_hand': 80, 'min_stock': 100, 'expires_on': null, 'active': true},
      ],
      'suppliers': [{'id': 'sup1', 'name': 'Beauty Lanka', 'phone': '0112345678', 'notes': ''}],
      'services': [
        {'id': 's1', 'name': 'Keratin treatment', 'description': '', 'category_id': 'cat1', 'service_categories': {'name': 'Hair'}, 'price': 10000, 'promo_price': 9000, 'promo_from': null, 'promo_to': null, 'minutes': 120, 'other_cost': 150, 'commission_rate': null, 'active': true,
         'service_products': [{'product_id': 'p1', 'expected_qty': 100, 'products': {'name': 'Keratin product', 'avg_cost': 11, 'usage_unit': 'ml'}}]},
        {'id': 's2', 'name': 'Haircut', 'description': '', 'category_id': 'cat1', 'service_categories': {'name': 'Hair'}, 'price': 2000, 'promo_price': null, 'promo_from': null, 'promo_to': null, 'minutes': 30, 'other_cost': 0, 'commission_rate': 15, 'active': true, 'service_products': <dynamic>[]},
      ],
      'service_categories': [{'id': 'cat1', 'name': 'Hair'}, {'id': 'cat2', 'name': 'Skin'}],
      'consultations': [
        {'id': 'k1', 'customer_id': 'c1', 'type': 'hair', 'employee_id': 'e1', 'visit_date': isoDate(today), 'answers': {'Hair type and texture': 'Wavy'}, 'consent': true, 'signed_at': t10, 'employees': {'full_name': 'Nadeesha Perera'}},
      ],
      'invoices': [
        {'id': 'i1', 'code': 'INV-000001', 'appointment_id': 'a2', 'customer_id': 'c1', 'subtotal': 2000, 'discount': 0, 'total': 2000, 'paid': 500, 'status': 'open', 'created_at': t1230,
         'invoice_lines': [{'description': 'Haircut', 'qty': 1, 'price': 2000, 'discount': 0, 'amount': 2000}],
         'payments': [{'kind': 'advance', 'method': 'cash', 'amount': 500, 'reference': null, 'created_at': t10}],
         'appointments': {'id': 'a2', 'code': 'A00002', 'starts_at': t12, 'status': 'completed', 'customers': {'full_name': cust['full_name']}}},
      ],
      'payments': [{'amount': 500}],
      'attendance': [{'employee_id': 'e1', 'work_date': isoDate(today), 'check_in': t10, 'check_out': null, 'status': 'late', 'late_min': 60, 'overtime_min': 0, 'paid_leave': false}],
      'payroll_periods': [{'id': 'pp1', 'month': isoDate(DateTime(today.year, today.month)), 'status': 'draft'}],
      'payroll_lines': [
        {'id': 'pl1', 'period_id': 'pp1', 'employee_id': 'e1', 'basic': 45000, 'commission': 600, 'allowances': 0, 'overtime': 0, 'deductions': 0, 'unpaid_days': 0, 'net': 45600, 'employees': {'code': 'E001', 'full_name': 'Nadeesha Perera', 'position': 'Hairdresser'}},
      ],
      'commission_entries': [
        {'work_date': isoDate(today), 'base': 10000, 'rate': 10, 'share': 60, 'amount': 600, 'appointment_services': {'services': {'name': 'Keratin treatment'}, 'appointments': {'code': 'A00001', 'customers': {'full_name': 'Dilini Fernando'}}}},
      ],
      'promotions': [
        {'id': 'pr1', 'name': 'Radiance Package', 'description': 'Christmas offer', 'price': 13000, 'starts_on': isoDate(today), 'ends_on': isoDate(today.add(const Duration(days: 30))), 'usage_limit': 50, 'sold': 3, 'active': true,
         'promotion_services': [{'service_id': 's1', 'visits': 1, 'services': {'name': 'Keratin treatment', 'price': 10000}}]},
      ],
      'message_templates': [
        {'id': 't1', 'occasion': 'birthday', 'channel': 'whatsapp', 'body': 'Happy birthday {name}! Reply STOP to opt out.', 'approved': true},
        {'id': 't2', 'occasion': 'aftercare', 'channel': 'whatsapp', 'body': 'Thank you {name}.', 'approved': true},
      ],
      'messages': [{'id': 'm1', 'customer_id': 'c1', 'body': 'Thank you Dilini.', 'status': 'queued', 'channel': 'whatsapp', 'created_at': t12, 'customers': {'full_name': 'Dilini Fernando', 'phone': '077 555 1234'}}],
      'expenses': [{'id': 'x1', 'spent_on': isoDate(today), 'category': 'Electricity', 'amount': 8500, 'method': 'bank', 'note': 'CEB'}],
      'profiles': [
        {'id': 'u-owner', 'full_name': 'Marian Perera', 'email': 'owner@salon.lk', 'role': 'owner', 'employee_id': null, 'active': true, 'employees': null},
        {'id': 'u-rec', 'full_name': 'Ruwani', 'email': 'rec@salon.lk', 'role': 'receptionist', 'employee_id': null, 'active': true, 'employees': null},
      ],
      'invites': [{'id': 'inv1', 'email': 'new@salon.lk', 'full_name': 'New Person', 'role': 'staff'}],
      'audit_log': [{'id': 1, 'user_id': 'u-owner', 'action': 'insert', 'table_name': 'customers', 'record_id': 'c1', 'at': t10}],
      'stock_movements': [{'created_at': t10, 'type': 'usage', 'qty': -100, 'unit_cost': 11, 'reason': null}],
    };
    rpcs = {
      'cp_dashboard': {
        'sales_today': 12000, 'services_today': 2, 'received_today': 9500, 'outstanding': 1500, 'expenses_today': 0,
        'appointments': {'total': 2, 'completed': 1, 'upcoming': 1, 'cancelled': 0},
        'schedule': [
          {'id': 'a1', 'starts_at': t10, 'ends_at': t12, 'status': 'arrived', 'customer': 'Dilini Fernando', 'services': 'Keratin treatment', 'staff': 'Kumari Silva + Nadeesha Perera'},
          {'id': 'a2', 'starts_at': t12, 'ends_at': t1230, 'status': 'completed', 'customer': 'Dilini Fernando', 'services': 'Haircut', 'staff': null},
        ],
        'low_stock': [{'id': 'p2', 'name': 'Shampoo', 'qty': 80, 'min': 100, 'unit': 'ml'}],
        'expiring': 1, 'customers': 1, 'new_customers_month': 1,
        'birthdays': [{'id': 'c1', 'name': 'Dilini Fernando', 'phone': '077', 'birthday': isoDate(today.add(const Duration(days: 3)))}],
        'attendance': {'present': 1, 'late': 1, 'leave': 0}, 'staff_count': 2, 'active_promotions': 1,
        'month': {'revenue': 12000, 'product_cost': 1620, 'commission': 1300, 'salaries': 85000, 'expenses': 8500, 'net_profit': -84420, 'sales_count': 2},
      },
      'cp_daily_report': {
        'date': isoDate(today), 'sales': 12000,
        'services': [{'service': 'Keratin treatment', 'count': 1, 'revenue': 10000, 'cost': 1500}, {'service': 'Haircut', 'count': 1, 'revenue': 2000, 'cost': 120}],
        'received': {'cash': 3500, 'card': 6000}, 'advances': 3000, 'outstanding_today': 1500, 'expenses': 8500,
        'stock_used': [{'product': 'Keratin product', 'qty': 100, 'unit': 'ml', 'cost': 1100}],
        'attendance': [{'name': 'Nadeesha Perera', 'status': 'late', 'check_in': t10, 'check_out': null, 'late_min': 60}],
      },
      'cp_sales_report': {
        'by_day': [{'day': isoDate(today), 'revenue': 12000, 'count': 2}, {'day': isoDate(today.subtract(const Duration(days: 1))), 'revenue': 5000, 'count': 1}],
        'by_service': [{'service': 'Keratin treatment', 'count': 1, 'revenue': 10000, 'discount': 0, 'cost': 1500}],
        'by_employee': [{'employee': 'Nadeesha Perera', 'services': 2, 'revenue': 8000, 'commission': 900}],
        'profit_loss': {'revenue': 12000, 'product_cost': 1620, 'commission': 1300, 'salaries': 85000, 'expenses': 8500, 'net_profit': -84420},
      },
      'cp_complete_service': {'product_cost': 1500, 'commission': 1000, 'revenue': 10000, 'gross_profit': 7500},
      'cp_create_invoice': 'i1',
      'cp_record_payment': {'total': 2000, 'paid': 2000, 'balance': 0, 'status': 'paid'},
      'cp_save_appointment': 'a3',
    };
  }

  late Map<String, List<Map<String, dynamic>>> tables;
  late Map<String, dynamic> rpcs;
  final calls = <String>[];
  final bodies = <String, dynamic>{};

  /// Set to make the next rpc of this name fail with this message.
  final rpcErrors = <String, String>{};

  /// postgrest needs `response.request` set, as a real client does.
  http.Client client() => MockClient((req) async {
        final r = await _handle(req);
        return http.Response.bytes(r.bodyBytes, r.statusCode, headers: r.headers, request: req);
      });

  Future<http.Response> _handle(http.Request req) async {
        final path = req.url.path;
        calls.add('${req.method} $path${req.url.query.isEmpty ? '' : '?${req.url.query}'}');
        if (req.body.isNotEmpty) bodies['${req.method} $path'] = jsonDecode(req.body);
        if (path.startsWith('/rest/v1/rpc/')) {
          final fn = path.split('/').last;
          final err = rpcErrors.remove(fn);
          if (err != null) return _json({'code': 'P0001', 'message': err, 'details': null, 'hint': null}, 400);
          return _json(rpcs[fn]);
        }
        if (path.startsWith('/rest/v1/')) {
          final t = path.split('/').last;
          final single = req.headers['Accept']?.contains('vnd.pgrst.object') ?? false;
          if (req.method == 'GET') {
            final list = tables[t] ?? const [];
            if (single) return list.isEmpty ? _json({'code': 'PGRST116', 'message': 'no rows'}, 406) : _json(list.first);
            return _json(list);
          }
          final row = {'id': 'new-$t'};
          if (single) return _json(row, 201);
          return _json((req.headers['Prefer'] ?? '').contains('return=representation') ? [row] : null, 201);
        }
        return _json({}, 200);
  }

  static http.Response _json(Object? v, [int status = 200]) =>
      http.Response(v == null ? '' : jsonEncode(v), status, headers: {'content-type': 'application/json; charset=utf-8'});
}

Map<String, dynamic> sessionFor(String role, {String license = 'trial'}) => {
      'has_profile': true,
      'is_developer': false,
      'user_active': true,
      'license': license,
      'days_left': license == 'trial' ? 9 : null,
      'profile': {'id': 'u-$role', 'full_name': 'Test ${role[0].toUpperCase()}${role.substring(1)}', 'role': role, 'active': true, 'business_id': 'b1'},
      'business': {
        'id': 'b1', 'name': 'Salon Marian', 'phone': '0771234567', 'address': '12 Galle Road, Colombo 03', 'email': 'hello@salon.lk',
        'receipt_footer': 'Thank you. See you again!', 'commission_default': 10, 'work_starts': '09:00:00', 'work_ends': '18:00:00',
        'status': license == 'active' ? 'active' : 'trial', 'trial_ends_at': DateTime.now().add(const Duration(days: 9)).toIso8601String(),
        'paid_until': null, 'blocked_reason': null,
      },
    };
