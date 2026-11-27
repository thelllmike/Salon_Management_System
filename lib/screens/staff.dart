import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';

class Tabs extends StatelessWidget {
  const Tabs({super.key, required this.tabs, required this.value, required this.onChanged});
  final List<String> tabs;
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, children: [
        for (final (i, t) in tabs.indexed) ToggleButton(checked: i == value, onChanged: (_) => onChanged(i), child: Text(t)),
      ]);
}

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  int _tab = 0;
  int _v = 0;
  DateTime _day = salonToday();

  @override
  Widget build(BuildContext context) {
    final owner = Session.instance.isOwner;
    return PageFrame(
      title: 'Staff and attendance',
      actions: [
        Tabs(tabs: const ['Attendance', 'Staff'], value: _tab, onChanged: (i) => setState(() => _tab = i)),
        if (_tab == 1)
          FilledButton(
            onPressed: () async {
              if (await editEmployee(context)) setState(() => _v++);
            },
            child: const Text('Add staff member'),
          ),
        if (_tab == 0) SizedBox(width: 150, child: DatePicker(selected: _day, onChanged: (d) => setState(() => _day = DateTime(d.year, d.month, d.day)))),
      ],
      child: _tab == 1
          ? Loader<List<Json>>(
              key: ValueKey('e$_v'),
              load: () => run(() async => rows(await db.from('employees').select().order('code'))),
              builder: (context, list, reload) => SimpleTable(
                empty: 'No staff yet. Add your team to book appointments.',
                columns: [
                  const Col('ID', width: 60), const Col('Name', flex: 2), const Col('Position', flex: 2), const Col('Phone', flex: 2),
                  const Col('Joined', flex: 2), if (owner) const Col('Basic', numeric: true), const Col('Commission', numeric: true), const Col('Status', width: 90),
                ],
                rows: [
                  for (final e in list)
                    [
                      Text(s(e['code']), style: tCaption),
                      Text(s(e['full_name'])),
                      Text(s(e['position'])),
                      Text(s(e['phone'])),
                      Text(dateOrNull(e['joined_on']) ?? ''),
                      if (owner) Text(rs(n(e['basic_salary']))),
                      Text(e['commission_rate'] == null ? 'Default' : '${numText(e['commission_rate'])}%'),
                      StatusChip(s(e['status'])),
                    ],
                ],
                onTap: (i) async {
                  if (await editEmployee(context, list[i])) reload();
                },
              ),
            )
          : _Attendance(key: ValueKey('a${isoDate(_day)}$_v'), day: _day),
    );
  }
}

Future<bool> editEmployee(BuildContext context, [Json? e]) async {
  final owner = Session.instance.isOwner;
  final name = TextEditingController(text: s(e?['full_name']));
  final phone = TextEditingController(text: s(e?['phone']));
  final position = TextEditingController(text: s(e?['position'] ?? 'Hairdresser'));
  final basic = TextEditingController(text: numText(e?['basic_salary']));
  final allow = TextEditingController(text: numText(e?['allowances']));
  final rate = TextEditingController(text: numText(e?['commission_rate']));
  final ot = TextEditingController(text: numText(e?['overtime_rate']));
  DateTime joined = e?['joined_on'] == null ? salonToday() : DateTime.parse(s(e!['joined_on']));
  bool active = (e?['status'] ?? 'active') == 'active';
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: e == null ? 'Add staff member' : 'Edit ${e['full_name']}',
          onSave: () async {
            if (name.text.trim().isEmpty) throw AppError('Enter the name.');
            final data = {
              'full_name': name.text.trim(),
              'phone': phone.text.trim(),
              'position': position.text.trim().isEmpty ? 'Staff' : position.text.trim(),
              'joined_on': isoDate(joined),
              'status': active ? 'active' : 'inactive',
              'commission_rate': numOrNull(rate.text),
              if (owner) ...{
                'basic_salary': numOr0(basic.text),
                'allowances': numOr0(allow.text),
                'overtime_rate': numOr0(ot.text),
              },
            };
            if (e == null) {
              await run(() => db.from('employees').insert(data));
            } else {
              await run(() => db.from('employees').update(data).eq('id', e['id']));
            }
          },
          child: FormGrid(children: [
            Field('Full name', name, autofocus: true),
            Field('Phone', phone),
            Field('Position', position, hint: 'Hairdresser, Therapist, Receptionist'),
            DateField(label: 'Joining date', value: joined, onChanged: (v) => set(() => joined = v ?? joined)),
            Field('Commission rate % (empty = salon default)', rate, number: true),
            if (owner) ...[
              Field('Basic salary (Rs.)', basic, number: true),
              Field('Allowances per month (Rs.)', allow, number: true),
              Field('Overtime per hour (Rs.)', ot, number: true),
            ],
            ToggleSwitch(checked: active, onChanged: (v) => set(() => active = v), content: Text(active ? 'Active' : 'Inactive (cannot be booked)')),
          ]),
        )),
  );
}

class _Attendance extends StatelessWidget {
  const _Attendance({super.key, required this.day});
  final DateTime day;

  Future<(List<Json>, List<Json>)> _load() => run(() async {
        final r = await Future.wait([
          db.from('employees').select('id,code,full_name,position').eq('status', 'active').order('code'),
          db.from('attendance').select().eq('work_date', isoDate(day)),
        ]);
        return (rows(r[0]), rows(r[1]));
      });

  @override
  Widget build(BuildContext context) {
    final today = isoDate(day) == isoDate(salonToday());
    final canEdit = Session.instance.can(Module.staff) || Session.instance.role == 'receptionist';
    return Loader<(List<Json>, List<Json>)>(
      load: _load,
      builder: (context, d, reload) {
        final (staff, att) = d;
        final byEmp = {for (final a in att) s(a['employee_id']): a};
        Future<void> mark(Json e, String status, {bool paid = false}) async {
          final ok = await attempt(context, () => run(() => db.from('attendance').upsert({
                'employee_id': e['id'],
                'work_date': isoDate(day),
                'status': status,
                'paid_leave': paid,
              }, onConflict: 'employee_id,work_date')));
          if (ok) reload();
        }

        return SimpleTable(
          empty: 'Add staff first.',
          columns: const [Col('Name', flex: 2), Col('In', width: 60), Col('Out', width: 60), Col('Late', width: 60), Col('Status', width: 100), Col('', flex: 3)],
          rows: [
            for (final e in staff)
              () {
                final a = byEmp[s(e['id'])];
                return <Widget>[
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s(e['full_name'])), Text(s(e['position']), style: tCaption)]),
                  Text(a?['check_in'] == null ? '–' : hm(salonTime(a!['check_in']))),
                  Text(a?['check_out'] == null ? '–' : hm(salonTime(a!['check_out']))),
                  Text(a == null || n(a['late_min']) == 0 ? '–' : '${a['late_min']} min'),
                  a == null ? const StatusChip('pending', label: 'Not in') : StatusChip(s(a['status'])),
                  if (!canEdit)
                    const SizedBox()
                  else
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      if (today && a?['check_in'] == null)
                        FilledButton(onPressed: () async { if (await attempt(context, () => rpc<dynamic>('cp_check_in', {'p_employee_id': e['id']}))) reload(); }, child: const Text('Check in')),
                      if (today && a?['check_in'] != null && a?['check_out'] == null)
                        Button(onPressed: () async { if (await attempt(context, () => rpc<dynamic>('cp_check_out', {'p_employee_id': e['id']}))) reload(); }, child: const Text('Check out')),
                      if (a?['check_in'] == null) ...[
                        Button(onPressed: () => mark(e, 'absent'), child: const Text('Absent')),
                        Button(onPressed: () => mark(e, 'leave', paid: true), child: const Text('Paid leave')),
                        Button(onPressed: () => mark(e, 'leave'), child: const Text('Unpaid leave')),
                      ],
                      if (a?['check_in'] != null && a?['status'] != 'half_day') Button(onPressed: () => mark(e, 'half_day'), child: const Text('Half day')),
                    ]),
                ];
              }(),
          ],
        );
      },
    );
  }
}
