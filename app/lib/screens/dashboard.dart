import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Every figure is calculated on the server from recorded transactions (one call).
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sess = Session.instance;
    return Loader<Json>(
      load: () async => Json.from(await rpc<Map>('cp_dashboard')),
      builder: (context, d, reload) {
        final a = (d['appointments'] as Map?) ?? const {};
        final low = rows(d['low_stock']);
        final month = d['month'] as Map?;
        return PageFrame(
          title: 'Dashboard',
          actions: [
            Text(fDay(salonToday()), style: tCaption),
            Button(onPressed: reload, child: const Text('Refresh')),
            if (sess.can(Module.appointments))
              FilledButton(
                onPressed: () => Nav.go(Module.appointments, 'new'),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(FluentIcons.add, size: 12), SizedBox(width: 6), Text('New appointment')]),
              ),
          ],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Section('Today'),
            TileGrid(children: [
              StatTile(label: 'Sales', value: rs(n(d['sales_today'])), caption: '${d['services_today']} services · expenses ${rs(n(d['expenses_today']))}', icon: FluentIcons.money, tone: 'success'),
              StatTile(label: 'Received today', value: rs(n(d['received_today'])), caption: '${rs(n(d['outstanding']))} outstanding', icon: FluentIcons.payment_card, tone: 'info'),
              StatTile(label: 'Appointments', value: '${a['total'] ?? 0}', caption: '${a['completed'] ?? 0} completed, ${a['upcoming'] ?? 0} upcoming, ${a['cancelled'] ?? 0} cancelled', icon: FluentIcons.calendar, tone: 'violet'),
              StatTile(label: 'Low stock', value: '${low.length}', caption: d['expiring'] == 0 ? 'Items at or below minimum' : '${d['expiring']} expiring within 30 days', icon: FluentIcons.warning, tone: 'error'),
            ]),
            // The server sends month figures to the owner only; check here too.
            if (month != null && sess.isOwner) ...[
              const SizedBox(height: 16),
              Section('This month (1 to ${salonToday().day} ${fMonth(salonToday()).split(' ').first})'),
              TileGrid(children: [
                StatTile(label: 'Revenue', value: rs(n(month['revenue'])), caption: '${month['sales_count']} services', icon: FluentIcons.chart, tone: 'success'),
                StatTile(label: 'Salary and commission', value: rs(n(month['salaries']) + n(month['commission'])), caption: 'Commission ${rs(n(month['commission']))}', icon: FluentIcons.teamwork, tone: 'warning'),
                StatTile(label: 'Product cost', value: rs(n(month['product_cost'])), caption: 'Used in services', icon: FluentIcons.product, tone: 'info'),
                StatTile(label: 'Net profit', value: rs(n(month['net_profit'])), caption: 'After salaries and expenses ${rs(n(month['expenses']))}', icon: FluentIcons.money, tone: 'violet'),
              ]),
            ],
            const SizedBox(height: 16),
            TwoCols(
              left: CardBox(
                title: "Today's schedule",
                child: _Schedule(rows(d['schedule'])),
              ),
              right: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                CardBox(
                  title: 'Customers',
                  child: Column(children: [
                    KV('Total customers', '${d['customers']}'),
                    KV('New this month', '${d['new_customers_month']}'),
                    KV('Staff on duty', '${(d['attendance'] as Map?)?['present'] ?? 0} of ${d['staff_count']}'),
                    KV('Late today', '${(d['attendance'] as Map?)?['late'] ?? 0}'),
                    KV('Active promotions', '${d['active_promotions']}'),
                  ]),
                ),
                const SizedBox(height: 16),
                CardBox(
                  title: 'Birthdays this week',
                  child: rows(d['birthdays']).isEmpty
                      ? const Empty('No birthdays in the next 7 days.')
                      : Column(children: [
                          for (final b in rows(d['birthdays']))
                            KV(s(b['name']), '${DateTime.parse(s(b['birthday'])).day} ${fMonth(DateTime.parse(s(b['birthday']))).split(' ').first}'),
                        ]),
                ),
                const SizedBox(height: 16),
                CardBox(
                  title: 'Low stock',
                  child: low.isEmpty
                      ? const Empty('All products are above their minimum.')
                      : Column(children: [
                          for (final p in low)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(children: [
                                Expanded(child: Text(s(p['name']))),
                                Text('${qty(n(p['qty']))} / ${qty(n(p['min']))} ${p['unit']}', style: tCaption),
                                const SizedBox(width: 8),
                                const StatusChip('low', label: 'Low'),
                              ]),
                            ),
                        ]),
                ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _Schedule extends StatelessWidget {
  const _Schedule(this.items);
  final List<Json> items;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Empty('No appointments today.');
    return Column(children: [
      for (final a in items)
        HoverButton(
          onPressed: () => Nav.go(Module.appointments),
          builder: (context, st) => Container(
            color: st.isHovered ? pal.subtle : null,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Row(children: [
              SizedBox(width: 92, child: Text('${hm(salonTime(a['starts_at']))}–${hm(salonTime(a['ends_at']))}', style: tStrong)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${a['customer']} · ${a['services'] ?? ''}', overflow: TextOverflow.ellipsis),
                  Text(s(a['staff']).isEmpty ? 'No staff assigned' : s(a['staff']), style: tCaption),
                ]),
              ),
              StatusChip(s(a['status'])),
            ]),
          ),
        ),
    ]);
  }
}
