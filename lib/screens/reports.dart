import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'appointments.dart' show payMethods;
import 'staff.dart' show Tabs;

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _tab = 0;
  DateTime _day = salonToday();
  DateTime _from = DateTime(salonToday().year, salonToday().month);
  DateTime _to = salonToday();
  int _v = 0;

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Reports',
      actions: [
        Tabs(tabs: const ['Daily closing', 'Sales and profit', 'Expenses'], value: _tab, onChanged: (i) => setState(() => _tab = i)),
        if (_tab == 0) SizedBox(width: 150, child: DatePicker(selected: _day, onChanged: (d) => setState(() => _day = DateTime(d.year, d.month, d.day)))),
        if (_tab != 0) ...[
          SizedBox(width: 150, child: DatePicker(selected: _from, onChanged: (d) => setState(() => _from = DateTime(d.year, d.month, d.day)))),
          const Text('to'),
          SizedBox(width: 150, child: DatePicker(selected: _to, onChanged: (d) => setState(() => _to = DateTime(d.year, d.month, d.day)))),
        ],
        if (_tab == 2) FilledButton(onPressed: () async { if (await addExpense(context)) setState(() => _v++); }, child: const Text('Record expense')),
      ],
      child: switch (_tab) {
        0 => _Daily(key: ValueKey('d${isoDate(_day)}$_v'), day: _day),
        1 => _Sales(key: ValueKey('s${isoDate(_from)}${isoDate(_to)}'), from: _from, to: _to),
        _ => _Expenses(key: ValueKey('e${isoDate(_from)}${isoDate(_to)}$_v'), from: _from, to: _to),
      },
    );
  }
}

class _Daily extends StatelessWidget {
  const _Daily({super.key, required this.day});
  final DateTime day;
  @override
  Widget build(BuildContext context) {
    return Loader<Json>(
      load: () async => Json.from(await rpc<Map>('cp_daily_report', {'p_date': isoDate(day)})),
      builder: (context, d, _) {
        final received = Json.from((d['received'] as Map?) ?? {});
        final recTotal = received.values.fold<double>(0, (a, v) => a + n(v));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TileGrid(children: [
            StatTile(label: 'Sales', value: rs(n(d['sales'])), caption: '${rows(d['services']).fold<int>(0, (a, x) => a + (x['count'] as num).toInt())} services', icon: FluentIcons.money, tone: 'success'),
            StatTile(label: 'Money received', value: rs(recTotal), caption: 'Includes advances ${rs(n(d['advances']))}', icon: FluentIcons.payment_card, tone: 'info'),
            StatTile(label: 'Outstanding on today\'s bills', value: rs(n(d['outstanding_today'])), icon: FluentIcons.clock, tone: 'warning'),
            StatTile(label: 'Expenses', value: rs(n(d['expenses'])), icon: FluentIcons.receipt_check, tone: 'error'),
          ]),
          const SizedBox(height: 16),
          TwoCols(
            left: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardBox(
                title: 'Services',
                child: SimpleTable(
                  empty: 'No services completed.',
                  columns: const [Col('Service', flex: 3), Col('Count', numeric: true), Col('Revenue', numeric: true), Col('Product cost', numeric: true)],
                  rows: [for (final x in rows(d['services'])) [Text(s(x['service'])), Text('${x['count']}'), Text(rs(n(x['revenue']))), Text(rs(n(x['cost'])))]],
                  footer: [const Text('Total'), const Text(''), Text(rs(n(d['sales']))), Text(rs(rows(d['services']).fold<double>(0, (a, x) => a + n(x['cost']))))],
                ),
              ),
              const SizedBox(height: 16),
              CardBox(
                title: 'Stock used',
                child: SimpleTable(
                  empty: 'No stock used.',
                  columns: const [Col('Product', flex: 3), Col('Quantity', numeric: true), Col('Cost', numeric: true)],
                  rows: [for (final x in rows(d['stock_used'])) [Text(s(x['product'])), Text('${qty(n(x['qty']))} ${x['unit']}'), Text(rs(n(x['cost'])))]],
                ),
              ),
            ]),
            right: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CardBox(
                title: 'Received by method',
                child: Column(children: [
                  for (final m in payMethods.entries) KV(m.value, rs(n(received[m.key]))),
                  KV('Total', rs(recTotal), strong: true),
                  const SizedBox(height: 6),
                  Text('Sales = received today + advances received earlier + outstanding on today\'s sales. '
                      'An advance taken today for a future visit is money received, not sales.', style: tCaption),
                ]),
              ),
              const SizedBox(height: 16),
              CardBox(
                title: 'Attendance',
                child: rows(d['attendance']).isEmpty
                    ? const Empty('No attendance recorded.')
                    : Column(children: [
                        for (final a in rows(d['attendance']))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(children: [
                              Expanded(child: Text(s(a['name']))),
                              Text(a['check_in'] == null ? '' : '${hm(salonTime(a['check_in']))}–${a['check_out'] == null ? '' : hm(salonTime(a['check_out']))}  ', style: tCaption),
                              StatusChip(s(a['status'])),
                            ]),
                          ),
                      ]),
              ),
            ]),
          ),
        ]);
      },
    );
  }
}

class _Sales extends StatelessWidget {
  const _Sales({super.key, required this.from, required this.to});
  final DateTime from, to;
  @override
  Widget build(BuildContext context) {
    return Loader<Json>(
      load: () async => Json.from(await rpc<Map>('cp_sales_report', {'p_from': isoDate(from), 'p_to': isoDate(to)})),
      builder: (context, d, _) {
        final pl = d['profit_loss'] as Map?;
        final days = rows(d['by_day']);
        final maxRev = days.fold<double>(1, (a, x) => n(x['revenue']) > a ? n(x['revenue']) : a);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (pl != null) ...[
            TileGrid(children: [
              StatTile(label: 'Revenue', value: rs(n(pl['revenue'])), icon: FluentIcons.chart, tone: 'success'),
              StatTile(label: 'Product cost + commission', value: rs(n(pl['product_cost']) + n(pl['commission'])), caption: 'Commission ${rs(n(pl['commission']))}', icon: FluentIcons.product, tone: 'info'),
              StatTile(label: 'Salaries + expenses', value: rs(n(pl['salaries']) + n(pl['expenses'])), caption: 'Salaries from payroll in this range', icon: FluentIcons.teamwork, tone: 'warning'),
              StatTile(label: 'Net profit', value: rs(n(pl['net_profit'])), icon: FluentIcons.money, tone: 'violet'),
            ]),
            const SizedBox(height: 16),
          ],
          CardBox(
            title: 'Daily sales',
            child: days.isEmpty
                ? const Empty('No sales in this period.')
                : SizedBox(
                    height: 160,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (final x in days)
                        Expanded(
                          child: Tooltip(
                            message: '${fDate(DateTime.parse(s(x['day'])))}: ${rs(n(x['revenue']))} (${x['count']})',
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              height: 8 + 140 * n(x['revenue']) / maxRev,
                              decoration: BoxDecoration(color: pal.primary, borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
                            ),
                          ),
                        ),
                    ]),
                  ),
          ),
          const SizedBox(height: 16),
          TwoCols(
            left: CardBox(
              title: 'Service performance',
              child: SimpleTable(
                empty: 'No services.',
                columns: const [Col('Service', flex: 3), Col('Count', numeric: true), Col('Revenue', numeric: true), Col('Discount', numeric: true), Col('Cost', numeric: true)],
                rows: [for (final x in rows(d['by_service'])) [Text(s(x['service'])), Text('${x['count']}'), Text(rs(n(x['revenue']))), Text(rs(n(x['discount']))), Text(rs(n(x['cost'])))]],
              ),
            ),
            right: CardBox(
              title: 'Employee performance',
              child: SimpleTable(
                empty: 'No commission yet.',
                columns: const [Col('Staff', flex: 2), Col('Services', numeric: true), Col('Revenue share', numeric: true), Col('Commission', numeric: true)],
                rows: [for (final x in rows(d['by_employee'])) [Text(s(x['employee'])), Text('${x['services']}'), Text(rs(n(x['revenue']))), Text(rs(n(x['commission'])))]],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text('Revenue on shared services is split by commission share, so staff totals are not counted twice.'
              '${Session.instance.isOwner ? '' : ' Profit figures are shown to the owner only.'}', style: tCaption),
        ]);
      },
    );
  }
}

class _Expenses extends StatelessWidget {
  const _Expenses({super.key, required this.from, required this.to});
  final DateTime from, to;
  @override
  Widget build(BuildContext context) {
    return Loader<List<Json>>(
      load: () => run(() async => rows(await db.from('expenses').select().gte('spent_on', isoDate(from)).lte('spent_on', isoDate(to)).order('spent_on', ascending: false))),
      builder: (context, list, _) => SimpleTable(
        empty: 'No expenses in this period.',
        columns: const [Col('Date', flex: 2), Col('Category', flex: 2), Col('Method'), Col('Note', flex: 3), Col('Amount', numeric: true)],
        rows: [for (final e in list) [Text(dateOrNull(e['spent_on']) ?? ''), Text(s(e['category'])), Text(payMethods[e['method']] ?? s(e['method'])), Text(s(e['note'])), Text(rs(n(e['amount'])))]],
        footer: [const Text('Total'), const Text(''), const Text(''), const Text(''), Text(rs(list.fold<double>(0, (a, e) => a + n(e['amount']))))],
      ),
    );
  }
}

Future<bool> addExpense(BuildContext context) {
  final amount = TextEditingController();
  final note = TextEditingController();
  String cat = 'Rent';
  String method = 'cash';
  DateTime day = salonToday();
  const cats = ['Rent', 'Electricity', 'Water', 'Telephone and internet', 'Supplies', 'Repairs', 'Marketing', 'Transport', 'Other'];
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: 'Record expense',
          onSave: () async {
            if (numOr0(amount.text) <= 0) throw AppError('Enter an amount above zero.');
            await run(() => db.from('expenses').insert({'spent_on': isoDate(day), 'category': cat, 'amount': numOr0(amount.text), 'method': method, 'note': note.text.trim()}));
          },
          child: FormGrid(children: [
            DateField(label: 'Date', value: day, onChanged: (v) => set(() => day = v ?? day)),
            Pick<String>(label: 'Category', value: cat, items: {for (final c in cats) c: c}, onChanged: (v) => set(() => cat = v ?? cat)),
            Field('Amount (Rs.)', amount, number: true, autofocus: true),
            Pick<String>(label: 'Paid by', value: method, items: payMethods, onChanged: (v) => set(() => method = v ?? method)),
            Field('Note', note),
          ]),
        )),
  );
}
