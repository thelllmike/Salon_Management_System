import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/clever_logo_animated.dart';
import '../widgets/common.dart';
import 'appointments.dart';
import 'checkout.dart';
import 'customers.dart';
import 'dashboard.dart';
import 'gate.dart';
import 'inventory.dart';
import 'messages.dart';
import 'payroll.dart';
import 'promotions.dart';
import 'reports.dart';
import 'services.dart';
import 'settings.dart';
import 'staff.dart';

/// Lets any screen jump to another (e.g. dashboard -> new appointment).
class Nav {
  static Module module = Module.dashboard;

  /// Changes on every navigation, so opening the same module again reloads it.
  static final tick = ValueNotifier<int>(0);

  /// Optional argument for the screen being opened (e.g. an appointment id).
  static Object? arg;
  static void go(Module m, [Object? a]) {
    arg = a;
    module = m;
    tick.value++;
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  @override
  void initState() {
    super.initState();
    Nav.module = Module.dashboard;
    Nav.arg = null;
  }

  Widget _screen(Module m) {
    final a = Nav.arg;
    Nav.arg = null;
    return switch (m) {
      Module.dashboard => const DashboardScreen(),
      Module.customers => CustomersScreen(openId: a as String?),
      Module.appointments => AppointmentsScreen(newBooking: a == 'new'),
      Module.checkout => CheckoutScreen(appointmentId: a as String?),
      Module.staff => const StaffScreen(),
      Module.payroll => const PayrollScreen(),
      Module.services => const ServicesScreen(),
      Module.inventory => const InventoryScreen(),
      Module.promotions => const PromotionsScreen(),
      Module.messages => const MessagesScreen(),
      Module.reports => const ReportsScreen(),
      Module.settings => const SettingsScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final s = Session.instance;
    final trial = trialText();
    return ColoredBox(
      color: pal.bg,
      child: Column(children: [
        _TitleBar(session: s),
        if (trial != null)
          Container(
            width: double.infinity,
            color: pal.warningSoft,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(trial, style: TextStyle(color: pal.warning, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        Expanded(
          child: ValueListenableBuilder<int>(
            valueListenable: Nav.tick,
            builder: (context, tick, _) {
              final m = Nav.module;
              final mods = s.modules;
              final open = mods.contains(m) ? m : Module.dashboard;
              return LayoutBuilder(builder: (context, c) {
                final rail = _Rail(modules: mods, selected: open, horizontal: c.maxWidth < 560);
                // KeyedSubtree: a fresh screen (and fresh data) each time a module opens.
                final body = KeyedSubtree(key: ValueKey('${open.name}-$tick'), child: _screen(open));
                if (c.maxWidth < 560) return Column(children: [rail, Expanded(child: body)]);
                return Row(children: [rail, Expanded(child: body)]);
              });
            },
          ),
        ),
      ]),
    );
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final p = session.profile;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: pal.surface, border: Border(bottom: BorderSide(color: pal.line))),
      child: Row(children: [
        const CleverLogoAnimated(size: 22, showText: false, introDuration: Duration(milliseconds: 600)),
        const SizedBox(width: 10),
        Text(AppConfig.appName, style: tStrong),
        const SizedBox(width: 8),
        Flexible(
          child: Text('·  ${session.businessName}', overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.inkMuted)),
        ),
        const Spacer(),
        Text(fDay(salonToday()), style: tCaption),
        const SizedBox(width: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: pal.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Text('${s(p['full_name'])} · ${title(session.role)}',
              style: TextStyle(color: pal.accent, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: 'Theme',
          child: DropDownButton(
            leading: const Icon(FluentIcons.color, size: 14),
            title: const SizedBox.shrink(),
            items: [
              for (final t in const {'light': 'Light', 'dark': 'Dark', 'plum': 'Plum night'}.entries)
                MenuFlyoutItem(text: Text(t.value), onPressed: () => AppTheme.set(t.key)),
            ],
          ),
        ),
        Tooltip(
          message: 'Sign out',
          child: IconButton(
            icon: const Icon(FluentIcons.sign_out, size: 16),
            onPressed: () async {
              if (await confirm(context, 'Sign out', 'Sign out of ${AppConfig.appName} on this computer?', action: 'Sign out')) {
                await db.auth.signOut();
              }
            },
          ),
        ),
      ]),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.modules, required this.selected, required this.horizontal});
  final List<Module> modules;
  final Module selected;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final m in modules)
        Tooltip(
          message: m.label,
          child: Semantics(
            label: m.label,
            button: true,
            selected: m == selected,
            child: HoverButton(
              onPressed: () => Nav.go(m),
              builder: (context, st) {
                final on = m == selected;
                return Container(
                  width: 52, height: 44,
                  decoration: BoxDecoration(
                    color: on ? pal.subtle : (st.isHovered ? pal.subtle.withValues(alpha: 0.6) : null),
                    border: horizontal
                        ? Border(bottom: BorderSide(color: on ? pal.select : const Color(0x00000000), width: 3))
                        : Border(left: BorderSide(color: on ? pal.select : const Color(0x00000000), width: 3)),
                  ),
                  child: Icon(m.icon, size: 16, color: on ? pal.accent : pal.inkMuted),
                );
              },
            ),
          ),
        ),
    ];
    final deco = BoxDecoration(
      color: pal.surface,
      border: horizontal ? Border(bottom: BorderSide(color: pal.line)) : Border(right: BorderSide(color: pal.line)),
    );
    if (horizontal) {
      return Container(height: 44, decoration: deco, child: ListView(scrollDirection: Axis.horizontal, children: items));
    }
    return Container(width: 52, decoration: deco, child: ListView(padding: const EdgeInsets.only(top: 6), children: items));
  }
}
