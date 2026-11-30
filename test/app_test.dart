import 'dart:convert';

import 'package:clever_salon_pos/core/api.dart';
import 'package:clever_salon_pos/core/format.dart';
import 'package:clever_salon_pos/core/session.dart';
import 'package:clever_salon_pos/core/theme.dart';
import 'package:clever_salon_pos/printing/bill_printer.dart';
import 'package:clever_salon_pos/screens/gate.dart';
import 'package:clever_salon_pos/screens/login.dart';
import 'package:clever_salon_pos/screens/shell.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, EmptyLocalStorage, FlutterAuthClientOptions, PostgrestException, Supabase;

import 'fixtures.dart';

final fx = Fixtures();

/// Lets Supabase's JSON isolate and mock HTTP finish between frames.
Future<void> settle(WidgetTester t, [int rounds = 10]) async {
  for (var i = 0; i < rounds; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await t.pump(const Duration(milliseconds: 120));
  }
}

Future<void> pumpHome(WidgetTester t, Widget home, {Size size = const Size(1440, 900)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(FluentApp(theme: AppTheme.data(), home: home));
  await settle(t);
}

Future<void> unmount(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump();
}

void expectNoLoadErrors() => expect(find.text('Could not load'), findsNothing, reason: 'a screen failed to load its data');

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost:54321',
      publishableKey: 'test-key',
      httpClient: fx.client(),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), detectSessionInUri: false, autoRefreshToken: false),
    );
  });

  group('formatting', () {
    test('money in rupees', () {
      expect(rs(10000), 'Rs. 10,000');
      expect(rs(10000.5), 'Rs. 10,000.50');
      expect(rs(0), 'Rs. 0');
      expect(rs(-1500), '-Rs. 1,500');
      expect(rs(7400.004), 'Rs. 7,400');
    });
    test('salon time zone (Asia/Colombo)', () {
      final day = DateTime(2026, 11, 27);
      expect(salonIso(day, 10 * 60), '2026-11-27T04:30:00.000Z');
      expect(hm(salonTime('2026-11-27T04:30:00Z')), '10:00');
      expect(dayStartUtc(day).toIso8601String(), '2026-11-26T18:30:00.000Z');
      expect(isoDate(day), '2026-11-27');
    });
    test('server errors become plain messages', () {
      final e = toAppError(const PostgrestException(message: 'CONFLICT: Nadeesha already has a booking between 10:00 and 12:00.'));
      expect(e.code, 'CONFLICT');
      expect(e.message, 'Nadeesha already has a booking between 10:00 and 12:00.');
      expect(toAppError(const PostgrestException(message: 'new row violates row-level security policy for table "customers"')).message,
          contains('permission'));
      expect(toAppError(const AuthException('Invalid login credentials')).message, 'The email or password is wrong. Try again.');
    });
  });

  group('bill printing', () {
    test('80 mm bill has the salon, lines, balance and Powered by Clever Project', () async {
      final inv = fx.tables['invoices']!.first;
      final appt = fx.tables['appointments']![1];
      final bytes = await buildBillPdf(invoice: inv, appointment: appt, business: sessionFor('owner')['business'] as Json, compress: false);
      final text = latin1.decode(bytes);
      expect(text.startsWith('%PDF'), isTrue);
      for (final s in ['Salon Marian', 'INV-000001', 'Haircut', 'Rs. 2,000', 'BALANCE DUE', 'Rs. 1,500', 'Powered by Clever Project', 'cleverproject.lk', 'Thank you. See you again!']) {
        expect(text.contains(s), isTrue, reason: 'bill should contain "$s"');
      }
    });
  });

  group('login and account screens', () {
    testWidgets('login shows the Clever logo animation, Clever Project POS and Powered by', (t) async {
      await pumpHome(t, const LoginScreen());
      await t.pump(const Duration(seconds: 3)); // logo intro
      await t.pump(const Duration(milliseconds: 600)); // form fade-in
      expect(find.text('Clever Project POS'), findsOneWidget);
      expect(find.textContaining('Powered by Clever Project'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      // validation without network
      await t.tap(find.text('Sign in'));
      await t.pump();
      expect(find.text('Enter your email address.'), findsOneWidget);
      // switch to trial and invited modes
      await t.tap(find.text('New salon? Start free trial'));
      await t.pump();
      expect(find.text('Start a free trial for your salon'), findsOneWidget);
      await t.tap(find.text('I already have a login. Sign in'));
      await t.pump();
      await t.tap(find.text('Invited by your salon? Create your login'));
      await t.pump();
      expect(find.text('Create the login your salon invited'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('blocked and expired notices', (t) async {
      await pumpHome(t, const Notice(title: 'Account blocked', message: 'This salon account has been blocked: Payment overdue', actions: [SignOutButton()]));
      expect(find.text('Account blocked'), findsOneWidget);
      expect(find.textContaining('Payment overdue'), findsOneWidget);
      expect(find.textContaining('Powered by Clever Project'), findsOneWidget);
      await unmount(t);
    });
  });

  group('every screen renders with data', () {
    const expected = {
      'owner': 12,
      'manager': 10,
      'receptionist': 4,
      'staff': 3,
    };
    for (final role in expected.keys) {
      for (final size in const [Size(1440, 900), Size(820, 1000), Size(480, 900)]) {
        testWidgets('$role at ${size.width.toInt()} px', (t) async {
          Session.instance.setForTest(sessionFor(role));
          await pumpHome(t, const Shell(), size: size);
          expect(Session.instance.modules.length, expected[role]);
          expect(find.textContaining('Free trial: 9 days left'), findsOneWidget);
          for (final m in Session.instance.modules) {
            Nav.go(m);
            await settle(t, 8);
            expectNoLoadErrors();
            expect(t.takeException(), isNull, reason: '${m.label} threw');
          }
          await unmount(t);
        });
      }
    }

    testWidgets('dashboard shows calculated figures; month money only for the owner', (t) async {
      Session.instance.setForTest(sessionFor('owner'));
      await pumpHome(t, const Shell());
      expect(find.text('Rs. 12,000'), findsWidgets);
      expect(find.text('Net profit'), findsOneWidget);
      expect(find.text('Shampoo'), findsOneWidget);
      await unmount(t);
      Session.instance.setForTest(sessionFor('receptionist'));
      await pumpHome(t, const Shell());
      expect(find.text('Net profit'), findsNothing);
      await unmount(t);
    });
  });

  group('flows', () {
    Future<void> open(WidgetTester t, Module m, {String role = 'owner', Object? arg}) async {
      Session.instance.setForTest(sessionFor(role));
      await pumpHome(t, const Shell());
      Nav.go(m, arg);
      await settle(t);
    }

    testWidgets('register customer validates and saves', (t) async {
      await open(t, Module.customers);
      await t.tap(find.text('Register customer'));
      await settle(t, 3);
      await t.tap(find.widgetWithText(FilledButton, 'Register customer').last);
      await settle(t, 3);
      expect(find.textContaining("Enter the customer's full name."), findsOneWidget);
      await t.enterText(find.byType(TextBox).at(1), 'Amaya Jayasuriya');
      await t.enterText(find.byType(TextBox).at(2), '0719998888');
      fx.tables['customers'] = []; // no duplicate phone
      await t.tap(find.widgetWithText(FilledButton, 'Register customer').last);
      await settle(t, 6);
      expect(fx.bodies['POST /rest/v1/customers'], containsPair('full_name', 'Amaya Jayasuriya'));
      fx.tables['customers'] = Fixtures().tables['customers']!;
      await unmount(t);
    });

    testWidgets('customer profile shows allergy alert and consultation form opens', (t) async {
      await open(t, Module.customers, arg: 'c1');
      expect(find.text('Allergy alert'), findsWidgets);
      expect(find.text('Ammonia'), findsWidgets);
      await t.tap(find.text('New skin consultation'));
      await settle(t, 6);
      expect(find.textContaining('Skin consultation'), findsOneWidget);
      expect(find.text('Skin type'), findsOneWidget);
      await t.tap(find.text('Go back'));
      await settle(t, 3);
      await unmount(t);
    });

    testWidgets('booking dialog: services, two staff split 50/50, saves to cp_save_appointment', (t) async {
      await open(t, Module.appointments, arg: 'new');
      expect(find.text('New appointment'), findsWidgets);
      // pick a customer
      await t.enterText(find.byType(TextBox).first, 'Dil');
      await settle(t, 6);
      await t.tap(find.textContaining('Dilini Fernando ·').first);
      await settle(t, 3);
      // pick a service
      await t.tap(find.text('Choose').last);
      await settle(t, 3);
      await t.tap(find.textContaining('Haircut ·').last);
      await settle(t, 3);
      await t.tap(find.widgetWithText(ToggleButton, 'Nadeesha Perera').last);
      await t.pump();
      await t.tap(find.widgetWithText(ToggleButton, 'Kumari Silva').last);
      await settle(t, 2);
      expect(find.text('Nadeesha Perera share %'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Book appointment'));
      await settle(t, 6);
      final p = (fx.bodies['POST /rest/v1/rpc/cp_save_appointment'] as Map)['p'] as Map;
      expect(p['customer_id'], 'c1');
      final svc = (p['services'] as List).first as Map;
      expect(svc['service_id'], 's2');
      expect((svc['staff'] as List).map((e) => (e as Map)['share']), [50, 50]);
      await unmount(t);
    });

    testWidgets('booking conflict shows the server message', (t) async {
      await open(t, Module.appointments, role: 'receptionist', arg: 'new');
      await t.enterText(find.byType(TextBox).first, 'Dil');
      await settle(t, 6);
      await t.tap(find.textContaining('Dilini Fernando ·').first);
      await settle(t, 3);
      await t.tap(find.text('Choose').last);
      await settle(t, 3);
      await t.tap(find.textContaining('Haircut ·').last);
      await settle(t, 3);
      fx.rpcErrors['cp_save_appointment'] = 'CONFLICT: Nadeesha Perera already has a booking between 10:00 and 12:00.';
      await t.tap(find.widgetWithText(FilledButton, 'Book appointment'));
      await settle(t, 6);
      expect(find.text('Nadeesha Perera already has a booking between 10:00 and 12:00.'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('appointment detail: arrived customer can go to billing', (t) async {
      await open(t, Module.appointments);
      await t.tap(find.text('List'));
      await settle(t, 3);
      await t.tap(find.text('Keratin treatment').first);
      await settle(t, 3);
      expect(find.text('Start service'), findsOneWidget);
      expect(find.text('Complete and bill'), findsOneWidget);
      await t.tap(find.text('Complete and bill'));
      await settle(t);
      expect(find.text('Complete service'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('checkout: complete service with recipe usage and 60/40 staff', (t) async {
      await open(t, Module.checkout, arg: 'a1');
      expect(find.textContaining('Products used'), findsOneWidget);
      expect(find.textContaining('Estimated product cost Rs. 1,500'), findsOneWidget); // 100×11 + 50×5 + 150
      await t.tap(find.text('Complete service'));
      await settle(t, 6);
      final body = fx.bodies['POST /rest/v1/rpc/cp_complete_service'] as Map;
      expect(body['p_as_id'], 'as1');
      expect(body['p_usage'], [
        {'product_id': 'p1', 'quantity': 100},
        {'product_id': 'p2', 'quantity': 50},
      ]);
      expect((body['p_staff'] as List).map((e) => (e as Map)['share']), [60, 40]);
      await unmount(t);
    });

    testWidgets('checkout: bill with advance, take payment', (t) async {
      final a2 = fx.tables['appointments']![1];
      fx.tables['appointments'] = [a2, fx.tables['appointments']![0]];
      await open(t, Module.checkout, arg: 'a2');
      expect(find.text('Bill INV-000001'), findsOneWidget);
      expect(find.text('Rs. 1,500'), findsWidgets); // balance after 500 advance
      await t.tap(find.textContaining('Take payment'));
      await settle(t, 6);
      final body = fx.bodies['POST /rest/v1/rpc/cp_record_payment'] as Map;
      expect(body['p_amount'], 1500);
      expect(body['p_method'], 'cash');
      fx.tables['appointments'] = Fixtures().tables['appointments']!;
      await unmount(t);
    });

    testWidgets('service editor computes gross profit', (t) async {
      await open(t, Module.services);
      expect(find.text('Keratin treatment'), findsOneWidget);
      // 10000 − (100×11 + 150) − 10% = 7750
      expect(find.text('Rs. 7,750'), findsOneWidget);
      await t.tap(find.text('Keratin treatment'));
      await settle(t, 6);
      expect(find.descendant(of: find.byType(ContentDialog), matching: find.text('Gross profit')), findsOneWidget);
      await t.tap(find.text('Go back'));
      await settle(t, 3);
      await unmount(t);
    });

    testWidgets('stock: receive dialog posts to cp_receive_stock', (t) async {
      await open(t, Module.inventory);
      expect(find.text('Low'), findsWidgets);
      await t.tap(find.text('Receive').first);
      await settle(t, 3);
      await t.enterText(find.byType(TextBox).at(0), '500');
      await t.enterText(find.byType(TextBox).at(1), '12');
      await t.tap(find.text('Record purchase'));
      await settle(t, 6);
      final body = fx.bodies['POST /rest/v1/rpc/cp_receive_stock'] as Map;
      expect(body['p_qty'], 500);
      expect(body['p_unit_cost'], 12);
      await unmount(t);
    });

    testWidgets('payroll lines and salary sheet trace', (t) async {
      await open(t, Module.payroll);
      expect(find.text('Rs. 45,600'), findsWidgets);
      await t.tap(find.text('Nadeesha Perera'));
      await settle(t, 6);
      expect(find.text('Commission trace'), findsOneWidget);
      expect(find.text('10% × 60%'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('reports: daily closing, sales and expenses tabs', (t) async {
      await open(t, Module.reports);
      expect(find.text('Received by method'), findsOneWidget);
      await t.tap(find.text('Sales and profit'));
      await settle(t);
      expect(find.text('Employee performance'), findsOneWidget);
      await t.tap(find.text('Expenses'));
      await settle(t);
      expect(find.text('Electricity'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('settings: users, invite, activity, clear storage', (t) async {
      await open(t, Module.settings);
      expect(find.text('Salon details (printed on bills)'), findsOneWidget);
      await t.tap(find.text('Users and logins'));
      await settle(t);
      expect(find.text('Waiting for sign-up'), findsOneWidget);
      expect(find.text('Block login'), findsOneWidget);
      await t.tap(find.text('Activity log'));
      await settle(t);
      expect(find.text('Customers'), findsWidgets);
      await t.tap(find.text('This computer'));
      await settle(t, 3);
      expect(find.text('Clear storage on this computer'), findsOneWidget);
      await unmount(t);
    });

    testWidgets('theme switch to Plum night and Dark keeps every screen working', (t) async {
      for (final theme in ['plum', 'dark', 'light']) {
        await AppTheme.set(theme);
        Session.instance.setForTest(sessionFor('owner'));
        await pumpHome(t, const Shell());
        for (final m in [Module.dashboard, Module.appointments, Module.checkout]) {
          Nav.go(m);
          await settle(t, 6);
          expect(t.takeException(), isNull);
        }
        await unmount(t);
      }
    });
  });
}
