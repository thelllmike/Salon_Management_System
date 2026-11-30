import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../widgets/common.dart';

/// Monthly draft from attendance and commission, review, approve (locks), mark paid.
class PayrollScreen extends StatefulWidget {
  const PayrollScreen({super.key});
  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  DateTime _month = DateTime(salonToday().year, salonToday().month);
  int _v = 0;

  Future<(Json?, List<Json>)> _load() => run(() async {
        final p = await db.from('payroll_periods').select().eq('month', isoDate(_month)).maybeSingle();
        if (p == null) return (null, <Json>[]);
        final lines = rows(await db.from('payroll_lines').select('*,employees(code,full_name,position)').eq('period_id', p['id']));
        lines.sort((a, b) => s((a['employees'] as Map?)?['code']).compareTo(s((b['employees'] as Map?)?['code'])));
        return (p, lines);
      });

  void _shift(int m) => setState(() => _month = DateTime(_month.year, _month.month + m));

  @override
  Widget build(BuildContext context) {
    return Loader<(Json?, List<Json>)>(
      key: ValueKey('${isoDate(_month)}-$_v'),
      load: _load,
      builder: (context, d, reload) {
        final (period, lines) = d;
        final st = s(period?['status']);
        double sum(String k) => lines.fold(0, (a, l) => a + n(l[k]));
        return PageFrame(
          title: 'Payroll',
          actions: [
            IconButton(icon: const Icon(FluentIcons.chevron_left, size: 14), onPressed: () => _shift(-1)),
            SizedBox(width: 130, child: Center(child: Text(fMonth(_month), style: tStrong))),
            IconButton(icon: const Icon(FluentIcons.chevron_right, size: 14), onPressed: () => _shift(1)),
            if (period == null || st == 'draft')
              Button(
                onPressed: () async {
                  if (await attempt(context, () => rpc<dynamic>('cp_generate_payroll', {'p_month': isoDate(_month)}), success: 'Draft payroll ready to review.')) {
                    setState(() => _v++);
                  }
                },
                child: Text(period == null ? 'Generate draft' : 'Recalculate draft'),
              ),
            if (st == 'draft')
              FilledButton(
                onPressed: () async {
                  if (!await confirm(context, 'Approve and lock', 'Approve payroll for ${fMonth(_month)}? It cannot be edited after this. Fix later mistakes with adjustments in the next month.', action: 'Approve and lock')) return;
                  if (!context.mounted) return;
                  if (await attempt(context, () => rpc<dynamic>('cp_set_payroll_status', {'p_period_id': period!['id'], 'p_status': 'approved'}), success: 'Payroll approved and locked.')) {
                    reload();
                  }
                },
                child: const Text('Approve and lock'),
              ),
            if (st == 'approved')
              FilledButton(
                onPressed: () async {
                  if (await attempt(context, () => rpc<dynamic>('cp_set_payroll_status', {'p_period_id': period!['id'], 'p_status': 'paid'}), success: 'Marked as paid.')) reload();
                },
                child: const Text('Mark paid'),
              ),
          ],
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (period == null)
              CardBox(child: Empty('No payroll for ${fMonth(_month)} yet. Close attendance, then press "Generate draft".'))
            else ...[
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [StatusChip(st), Text('${lines.length} staff · net total ${rs(sum('net'))}', style: tCaption)]),
              const SizedBox(height: 12),
              SimpleTable(
                columns: const [
                  Col('Staff', flex: 3), Col('Basic', numeric: true), Col('Commission', numeric: true), Col('Allowances', numeric: true),
                  Col('Overtime', numeric: true), Col('Unpaid days', numeric: true), Col('Deductions', numeric: true), Col('Net pay', numeric: true),
                ],
                rows: [
                  for (final l in lines)
                    [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s((l['employees'] as Map?)?['full_name'])),
                        Text(s((l['employees'] as Map?)?['position']), style: tCaption),
                      ]),
                      Text(rs(n(l['basic']))),
                      Text(rs(n(l['commission']))),
                      Text(rs(n(l['allowances']))),
                      Text(rs(n(l['overtime']))),
                      Text(numText(l['unpaid_days'])),
                      Text(n(l['deductions']) == 0 ? '–' : '-${rs(n(l['deductions']))}'),
                      Text(rs(n(l['net'])), style: tStrong),
                    ],
                ],
                footer: [
                  const Text('Total'), Text(rs(sum('basic'))), Text(rs(sum('commission'))), Text(rs(sum('allowances'))),
                  Text(rs(sum('overtime'))), Text(numText(sum('unpaid_days'))), Text(rs(sum('deductions'))), Text(rs(sum('net'))),
                ],
                onTap: (i) => showDialog(context: context, builder: (_) => _Sheet(line: lines[i], month: _month)),
              ),
              const SizedBox(height: 8),
              Text('Net = basic + commission + allowances + overtime − deductions. Unpaid days are deducted at basic ÷ working days (Mon–Sat). '
                  'EPF, ETF and tax are not included: confirm the rules with your accountant. Click a row for the salary sheet.', style: tCaption),
            ],
          ]),
        );
      },
    );
  }
}

/// Salary sheet with the traceable commission list.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.line, required this.month});
  final Json line;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final e = (line['employees'] as Map?) ?? const {};
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
      title: Text('Salary sheet · ${e['full_name']} · ${fMonth(month)}'),
      content: Loader<List<Json>>(
        load: () => run(() async => rows(await db
            .from('commission_entries')
            .select('work_date,base,rate,share,amount,appointment_services(services(name),appointments(code,customers(full_name)))')
            .eq('payroll_line_id', line['id'])
            .order('work_date'))),
        builder: (context, list, _) => SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KV('Basic salary', rs(n(line['basic']))),
            KV('Service commission', rs(n(line['commission']))),
            KV('Allowances', rs(n(line['allowances']))),
            KV('Overtime', rs(n(line['overtime']))),
            KV('Deductions (${numText(line['unpaid_days'])} unpaid days)', '-${rs(n(line['deductions']))}'),
            KV('Net pay', rs(n(line['net'])), strong: true),
            const SizedBox(height: 12),
            Text('Commission trace', style: tSection),
            const SizedBox(height: 8),
            SimpleTable(
              empty: 'No commission this month.',
              columns: const [Col('Date', flex: 2), Col('Service', flex: 3), Col('Base', numeric: true), Col('Rate × share', flex: 2, numeric: true), Col('Amount', numeric: true)],
              rows: [
                for (final c in list)
                  () {
                    final x = (c['appointment_services'] as Map?) ?? const {};
                    final ap = (x['appointments'] as Map?) ?? const {};
                    return <Widget>[
                      Text(dateOrNull(c['work_date']) ?? ''),
                      Text('${(x['services'] as Map?)?['name'] ?? ''} · ${(ap['customers'] as Map?)?['full_name'] ?? ''}', overflow: TextOverflow.ellipsis),
                      Text(rs(n(c['base']))),
                      Text('${numText(c['rate'])}% × ${numText(c['share'])}%'),
                      Text(rs(n(c['amount']))),
                    ];
                  }(),
              ],
            ),
          ]),
        ),
      ),
      actions: [Button(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}
