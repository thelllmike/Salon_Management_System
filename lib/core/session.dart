import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';

import 'api.dart';

enum Module {
  dashboard('Dashboard', FluentIcons.home),
  customers('Customers', FluentIcons.people),
  appointments('Appointments', FluentIcons.calendar),
  checkout('Billing', FluentIcons.shopping_cart),
  staff('Staff and attendance', FluentIcons.teamwork),
  payroll('Payroll', FluentIcons.money),
  services('Services and costing', FluentIcons.tag),
  inventory('Stock', FluentIcons.product),
  promotions('Promotions', FluentIcons.lightbulb),
  messages('Messages', FluentIcons.chat),
  reports('Reports', FluentIcons.chart),
  settings('Settings', FluentIcons.settings);

  const Module(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Who can open what (06-roles-security.md). The database enforces the same rules.
const _access = <String, Set<Module>>{
  'owner': {...Module.values},
  'manager': {
    Module.dashboard, Module.customers, Module.appointments, Module.checkout, Module.staff,
    Module.services, Module.inventory, Module.promotions, Module.messages, Module.reports,
  },
  'receptionist': {Module.dashboard, Module.customers, Module.appointments, Module.checkout},
  'staff': {Module.dashboard, Module.customers, Module.appointments},
};

/// The signed-in user, their salon and the license state.
class Session extends ChangeNotifier {
  Session._();
  static final instance = Session._();

  Json? _data;
  bool loading = false;
  String? error;
  Timer? _timer;

  Json? get data => _data;
  bool get hasProfile => _data?['has_profile'] == true;
  bool get userActive => _data?['user_active'] != false;
  Json get profile => (_data?['profile'] as Json?) ?? const {};
  Json get business => (_data?['business'] as Json?) ?? const {};
  String get role => s(profile['role']);
  String get license => s(_data?['license']);
  int? get daysLeft => _data?['days_left'] as int?;
  bool get licenseOk => license == 'trial' || license == 'active';
  bool get isOwner => role == 'owner';
  bool get isManager => role == 'owner' || role == 'manager';
  String get businessName => s(business['name']);

  bool can(Module m) => _access[role]?.contains(m) ?? false;
  List<Module> get modules => Module.values.where(can).toList();

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final r = await rpc<dynamic>('cp_my_session');
      _data = r == null ? null : Json.from(r as Map);
    } catch (e) {
      error = toAppError(e).message;
    }
    loading = false;
    notifyListeners();
    // Re-check the license every 15 minutes so a block takes effect without a restart.
    _timer ??= Timer.periodic(const Duration(minutes: 15), (_) => refreshQuietly());
  }

  Future<void> refreshQuietly() async {
    if (db.auth.currentSession == null) return;
    try {
      final r = await rpc<dynamic>('cp_my_session');
      _data = r == null ? null : Json.from(r as Map);
      notifyListeners();
    } catch (_) {/* keep the last known state when offline */}
  }

  /// Tests only: set the session without calling the server.
  @visibleForTesting
  void setForTest(Json? data) {
    _data = data;
    notifyListeners();
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _data = null;
    error = null;
    notifyListeners();
  }
}
