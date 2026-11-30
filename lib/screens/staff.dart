import 'dart:async';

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
        if (_tab == 0)
          FilledButton(
            onPressed: () async {
              await cardTapDialog(context);
              setState(() => _v++);
            },
            child: const Text('Card tap'),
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
  final card = TextEditingController(text: s(e?['card_id']));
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
              // Only sent once the card column exists (05_nfc_cards.sql), or when a card is given.
              if (e?.containsKey('card_id') == true || card.text.trim().isNotEmpty) 'card_id': normCard(card.text).isEmpty ? null : normCard(card.text),
              if (owner) ...{
                'basic_salary': numOr0(basic.text),
                'allowances': numOr0(allow.text),
                'overtime_rate': numOr0(ot.text),
              },
            };
            try {
              if (e == null) {
                await run(() => db.from('employees').insert(data));
              } else {
                await run(() => db.from('employees').update(data).eq('id', e['id']));
              }
            } on AppError catch (x) {
              if (x.message.contains('card_id')) throw AppError(_needsSql);
              if (x.message.contains('employees_card_idx') || x.message.contains('duplicate')) {
                throw AppError('This card already belongs to another staff member.');
              }
              rethrow;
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
            Field('Attendance card', card, hint: 'Click here, then tap the card on the reader'),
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

const _needsSql = 'Card attendance is not set up on the server yet. Run supabase/05_nfc_cards.sql in the Supabase SQL Editor once, then try again.';

/// Card number as the reader types it, without spaces or dashes.
String normCard(String v) => v.replaceAll(RegExp(r'[^0-9A-Za-z]'), '').toUpperCase();

/// Front-desk tap screen for USB NFC/RFID readers that type the card number
/// like a keyboard. First tap of the day checks in, the next checks out.
Future<void> cardTapDialog(BuildContext context) => showDialog(
      context: context,
      builder: (c) => ContentDialog(
        constraints: const BoxConstraints(maxWidth: 560),
        title: const Text('Card attendance'),
        content: const _CardTap(),
        actions: [Button(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
      ),
    );

class _CardTap extends StatefulWidget {
  const _CardTap();
  @override
  State<_CardTap> createState() => _CardTapState();
}

class _CardTapState extends State<_CardTap> {
  final _box = TextEditingController();
  final _focus = FocusNode();
  final _log = <(String, String, bool)>[]; // (time, message, ok)
  Timer? _idle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Keep the reader's typing coming here even after a click elsewhere in the window.
    _focus.addListener(() {
      if (!_focus.hasFocus && mounted) Future.delayed(const Duration(milliseconds: 100), () => mounted ? _focus.requestFocus() : null);
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    _box.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String v) {
    // Some readers do not press Enter after the number: send when typing stops.
    _idle?.cancel();
    _idle = Timer(const Duration(milliseconds: 400), () => _tap());
  }

  Future<void> _tap() async {
    _idle?.cancel();
    final card = normCard(_box.text);
    _box.clear();
    if (card.length < 4 || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await rpc<dynamic>('cp_card_tap', {'p_card': card}) as Map;
      final at = r['at'] == null ? '' : hm(salonTime(r['at']));
      final name = s(r['name']);
      final msg = switch (r['action']) {
        'in' => '$name checked in at $at${n(r['late_min']) > 0 ? ' (${r['late_min']} min late)' : ''}',
        'out' => '$name checked out at $at${n(r['overtime_min']) > 0 ? ' (${r['overtime_min']} min overtime)' : ''}',
        'already_in' => '$name is already checked in (at $at)',
        _ => '$name has already checked out today (at $at)',
      };
      _add(msg, true);
    } catch (e) {
      var m = toAppError(e).message;
      if (m.contains('cp_card_tap')) m = _needsSql;
      _add(m, false);
    } finally {
      if (mounted) setState(() => _busy = false);
      _focus.requestFocus();
    }
  }

  void _add(String msg, bool ok) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, (hm(salonNow()), msg, ok));
      if (_log.length > 8) _log.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) {
    final last = _log.firstOrNull;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
        decoration: BoxDecoration(
          color: last == null ? pal.subtle : (last.$3 ? pal.successSoft : pal.errorSoft),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(children: [
          Icon(_busy ? FluentIcons.sync : FluentIcons.contact_card, size: 36, color: last == null ? pal.inkMuted : (last.$3 ? pal.success : pal.error)),
          const SizedBox(height: 10),
          Text(last?.$2 ?? 'Tap your card on the reader', textAlign: TextAlign.center, style: tSection),
        ]),
      ),
      const SizedBox(height: 12),
      TextBox(
        controller: _box,
        focusNode: _focus,
        autofocus: true,
        placeholder: 'Card number (the reader types it here)',
        onChanged: _typed,
        onSubmitted: (_) => _tap(),
      ),
      const SizedBox(height: 6),
      Text('First tap of the day checks in. The next tap checks out. Keep this window open at the front desk. '
          'Times are Sri Lanka time and need the internet.', style: tCaption),
      if (_log.length > 1) ...[
        const SizedBox(height: 12),
        for (final (t, m, ok) in _log.skip(1))
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('$t  $m', style: TextStyle(fontSize: 12, color: ok ? pal.inkMuted : pal.error)),
          ),
      ],
    ]);
  }
}
