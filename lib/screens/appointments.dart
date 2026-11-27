import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'customers.dart';
import 'shell.dart';

const _startHour = 7, _endHour = 21;
const _hourPx = 64.0;

Future<List<Json>> loadDay(DateTime day) => run(() async => rows(await db
    .from('appointments')
    .select('id,code,starts_at,ends_at,status,instructions,cancel_reason,customer_id,'
        'customers(full_name,phone,allergies),'
        'appointment_services(id,service_id,starts_at,ends_at,price,discount,status,services(name),'
        'service_staff(employee_id,share,role,employees(full_name)))')
    .gte('starts_at', dayStartUtc(day).toIso8601String())
    .lt('starts_at', dayStartUtc(day).add(const Duration(days: 1)).toIso8601String())
    .order('starts_at')));

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key, this.newBooking = false});
  final bool newBooking;
  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  DateTime _day = salonToday();
  int _v = 0;
  List<Json> _staff = const [];
  bool _list = false;

  @override
  void initState() {
    super.initState();
    run(() async => rows(await db.from('employees').select('id,full_name,position').eq('status', 'active').order('full_name')))
        .then((v) {
      if (mounted) setState(() => _staff = v);
    }).catchError((_) {});
    if (widget.newBooking) WidgetsBinding.instance.addPostFrameCallback((_) => _book());
  }

  Future<void> _book([Json? existing]) async {
    if (await bookingDialog(context, day: _day, existing: existing)) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Appointments',
      scroll: false,
      actions: [
        IconButton(icon: const Icon(FluentIcons.chevron_left, size: 14), onPressed: () => setState(() => _day = _day.subtract(const Duration(days: 1)))),
        SizedBox(width: 150, child: DatePicker(selected: _day, onChanged: (d) => setState(() => _day = DateTime(d.year, d.month, d.day)))),
        IconButton(icon: const Icon(FluentIcons.chevron_right, size: 14), onPressed: () => setState(() => _day = _day.add(const Duration(days: 1)))),
        Button(onPressed: () => setState(() => _day = salonToday()), child: const Text('Today')),
        ToggleButton(checked: _list, onChanged: (v) => setState(() => _list = v), child: const Text('List')),
        FilledButton(onPressed: () => _book(), child: const Text('New appointment')),
      ],
      child: Loader<List<Json>>(
        key: ValueKey('${isoDate(_day)}-$_v'),
        load: () => loadDay(_day),
        builder: (context, appts, reload) {
          void open(Json a) async {
            final changed = await showDialog<bool>(context: context, builder: (_) => AppointmentDetail(appt: a, onEdit: () => _book(a)));
            if (changed == true) reload();
          }

          if (_list || _staff.isEmpty) {
            return SimpleTable(
              expand: true,
              empty: 'No appointments on ${fDay(_day)}.',
              columns: const [Col('Time', width: 110), Col('Customer', flex: 2), Col('Services', flex: 3), Col('Staff', flex: 2), Col('Status', width: 110)],
              rows: [
                for (final a in appts)
                  [
                    Text('${hm(salonTime(a['starts_at']))}–${hm(salonTime(a['ends_at']))}'),
                    Text(s((a['customers'] as Map?)?['full_name'])),
                    Text(rows(a['appointment_services']).map((x) => s((x['services'] as Map?)?['name'])).join(', '), overflow: TextOverflow.ellipsis),
                    Text(_staffNames(a), overflow: TextOverflow.ellipsis),
                    StatusChip(s(a['status'])),
                  ],
              ],
              onTap: (i) => open(appts[i]),
            );
          }
          return _DayCalendar(staff: _staff, appts: appts, onOpen: open);
        },
      ),
    );
  }
}

String _staffNames(Json a) => {
      for (final x in rows(a['appointment_services']))
        for (final st in rows(x['service_staff'])) s((st['employees'] as Map?)?['full_name'])
    }.join(' + ');

/// Day view by employee. A shared service shows in each person's column.
class _DayCalendar extends StatelessWidget {
  const _DayCalendar({required this.staff, required this.appts, required this.onOpen});
  final List<Json> staff, appts;
  final void Function(Json) onOpen;

  @override
  Widget build(BuildContext context) {
    const colW = 180.0, timeW = 56.0;
    final height = (_endHour - _startHour) * _hourPx;
    final blocks = <String, List<(Json appt, Json svc)>>{for (final e in staff) s(e['id']): []};
    final unassigned = <(Json, Json)>[];
    for (final a in appts) {
      for (final x in rows(a['appointment_services'])) {
        final st = rows(x['service_staff']);
        if (st.isEmpty) unassigned.add((a, x));
        for (final p in st) {
          blocks[s(p['employee_id'])]?.add((a, x));
        }
      }
    }
    Widget column(List<(Json, Json)> items) => SizedBox(
          width: colW,
          height: height,
          child: Stack(children: [
            for (var h = 0; h < _endHour - _startHour; h++)
              Positioned(top: h * _hourPx, left: 0, right: 0, child: Container(height: 1, color: pal.line)),
            for (final (a, x) in items) _block(a, x, colW),
          ]),
        );

    return CardBox(
      padding: EdgeInsets.zero,
      child: Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // header
            Container(
              color: pal.subtle,
              child: Row(children: [
                const SizedBox(width: timeW),
                for (final e in staff)
                  SizedBox(
                    width: colW,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s(e['full_name']), style: tStrong, overflow: TextOverflow.ellipsis),
                        Text(s(e['position']), style: tCaption),
                      ]),
                    ),
                  ),
                if (unassigned.isNotEmpty)
                  SizedBox(width: colW, child: Padding(padding: const EdgeInsets.all(8), child: Text('No staff yet', style: tStrong))),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: timeW,
                    height: height,
                    child: Stack(children: [
                      for (var h = _startHour; h < _endHour; h++)
                        Positioned(top: (h - _startHour) * _hourPx + 2, left: 8, child: Text(hmMin(h * 60), style: tCaption)),
                    ]),
                  ),
                  for (final e in staff) column(blocks[s(e['id'])]!),
                  if (unassigned.isNotEmpty) column(unassigned),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _block(Json a, Json x, double w) {
    final st = salonTime(x['starts_at']), en = salonTime(x['ends_at']);
    final top = ((st.hour - _startHour) * 60 + st.minute) / 60 * _hourPx;
    final h = (en.difference(st).inMinutes / 60 * _hourPx).clamp(22.0, 2000.0);
    final (fg, bgc) = pal.tone(toneFor(s(a['status'])));
    return Positioned(
      top: top.clamp(0, (_endHour - _startHour) * _hourPx - 22),
      left: 4,
      width: w - 8,
      height: h - 2,
      child: HoverButton(
        onPressed: () => onOpen(a),
        builder: (context, states) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: bgc,
            borderRadius: BorderRadius.circular(4),
            border: Border(left: BorderSide(color: fg, width: 3)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${hm(st)} ${s((a['customers'] as Map?)?['full_name'])}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
            if (h > 36)
              Text(s((x['services'] as Map?)?['name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: fg)),
          ]),
        ),
      ),
    );
  }
}

/// Status changes, advance and links to billing.
class AppointmentDetail extends StatelessWidget {
  const AppointmentDetail({super.key, required this.appt, required this.onEdit});
  final Json appt;
  final VoidCallback onEdit;

  Future<void> _status(BuildContext context, String status) async {
    String? reason;
    if (status == 'cancelled') {
      reason = await askText(context, 'Cancel appointment', 'Reason for cancelling', action: 'Cancel appointment');
      if (reason == null) return;
    }
    if (!context.mounted) return;
    final ok = await attempt(context, () => rpc<dynamic>('cp_set_appointment_status', {'p_id': appt['id'], 'p_status': status, 'p_reason': reason}),
        success: 'Appointment marked ${title(status).toLowerCase()}.');
    if (ok && context.mounted) Navigator.pop(context, true);
  }

  Future<void> _advance(BuildContext context) async {
    final amount = TextEditingController();
    final ref = TextEditingController();
    String method = 'cash';
    final ok = await openForm(
      context,
      StatefulBuilder(builder: (context, set) => FormDialog(
            title: 'Take advance',
            saveLabel: 'Record advance',
            onSave: () => rpc<dynamic>('cp_record_advance', {
              'p_appointment_id': appt['id'], 'p_method': method, 'p_amount': numOr0(amount.text), 'p_reference': ref.text.trim(),
            }),
            child: FormGrid(children: [
              Field('Amount (Rs.)', amount, number: true, autofocus: true),
              Pick<String>(label: 'Method', value: method, items: payMethods, onChanged: (v) => set(() => method = v ?? 'cash')),
              Field('Reference', ref, hint: 'Optional'),
            ]),
          )),
    );
    if (ok && context.mounted) {
      toast(context, 'Advance recorded. It moves to the bill at checkout.');
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = s(appt['status']);
    final c = (appt['customers'] as Map?) ?? const {};
    final svc = rows(appt['appointment_services']);
    final sess = Session.instance;
    final next = switch (st) {
      'booked' => ['confirmed', 'arrived', 'no_show', 'cancelled'],
      'confirmed' => ['arrived', 'no_show', 'cancelled'],
      'arrived' => ['in_progress', 'cancelled'],
      _ => <String>[],
    };
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 620),
      title: Row(children: [
        Expanded(child: Text('${c['full_name']} · ${appt['code']}')),
        StatusChip(st),
      ]),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('${fDay(salonTime(appt['starts_at']))} · ${hm(salonTime(appt['starts_at']))} to ${hm(salonTime(appt['ends_at']))} · ${c['phone']}', style: tCaption),
          if (s(c['allergies']).isNotEmpty) ...[
            const SizedBox(height: 8),
            InfoBar(title: const Text('Allergy alert'), content: Text(s(c['allergies'])), severity: InfoBarSeverity.warning, isLong: true),
          ],
          const SizedBox(height: 12),
          for (final x in svc)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s((x['services'] as Map?)?['name']), style: tStrong),
                    Text(
                      '${hm(salonTime(x['starts_at']))}–${hm(salonTime(x['ends_at']))} · ${rows(x['service_staff']).map((p) => '${(p['employees'] as Map?)?['full_name']} ${numText(p['share'])}%').join(', ')}',
                      style: tCaption,
                    ),
                  ]),
                ),
                Text(rs(n(x['price']) - n(x['discount']))),
                const SizedBox(width: 8),
                StatusChip(s(x['status'])),
              ]),
            ),
          if (s(appt['instructions']).isNotEmpty) ...[const SizedBox(height: 8), Text('Instructions: ${appt['instructions']}')],
          if (s(appt['cancel_reason']).isNotEmpty) ...[const SizedBox(height: 8), Text('Cancelled: ${appt['cancel_reason']}', style: TextStyle(color: pal.error))],
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in next)
              t == 'cancelled' || t == 'no_show'
                  ? Button(onPressed: () => _status(context, t), child: Text(t == 'no_show' ? 'No-show' : 'Cancel'))
                  : FilledButton(onPressed: () => _status(context, t), child: Text(switch (t) { 'confirmed' => 'Confirm', 'arrived' => 'Customer arrived', _ => 'Start service' })),
          ]),
        ]),
      ),
      actions: [
        if (st == 'booked' || st == 'confirmed') ...[
          Button(onPressed: () { Navigator.pop(context); onEdit(); }, child: const Text('Reschedule or edit')),
          if (sess.can(Module.checkout)) Button(onPressed: () => _advance(context), child: const Text('Take advance')),
        ],
        if (sess.can(Module.checkout) && ['arrived', 'in_progress', 'completed'].contains(st))
          FilledButton(onPressed: () { Navigator.pop(context); Nav.go(Module.checkout, s(appt['id'])); }, child: const Text('Complete and bill')),
        Button(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}

const payMethods = {'cash': 'Cash', 'card': 'Card', 'bank': 'Bank transfer', 'other': 'Other'};

class _Line {
  _Line(this.serviceId, {this.price, this.discount = 0, Map<String, double>? staff}) : staff = staff ?? {};
  String? serviceId;
  double? price;
  double discount;
  final Map<String, double> staff; // employee -> share
}

/// New booking or reschedule, with several services and several staff.
Future<bool> bookingDialog(BuildContext context, {required DateTime day, Json? existing}) async {
  final data = await run(() async {
    final r = await Future.wait([
      db.from('services').select('id,name,price,promo_price,promo_from,promo_to,minutes').eq('active', true).order('name'),
      db.from('employees').select('id,full_name').eq('status', 'active').order('full_name'),
    ]);
    return (rows(r[0]), rows(r[1]));
  }).catchError((Object e) {
    if (context.mounted) toast(context, toAppError(e).message, error: true);
    return (<Json>[], <Json>[]);
  });
  final (services, staff) = data;
  if (!context.mounted) return false;
  if (services.isEmpty) {
    toast(context, 'Add services first (Services and costing).', error: true);
    return false;
  }
  Json? customer = existing == null ? null : {'id': existing['customer_id'], ...?(existing['customers'] as Map?)?.cast<String, dynamic>()};
  DateTime date = existing == null ? day : salonTime(existing['starts_at']);
  date = DateTime(date.year, date.month, date.day);
  int start = existing == null ? 10 * 60 : salonTime(existing['starts_at']).hour * 60 + salonTime(existing['starts_at']).minute;
  final instr = TextEditingController(text: s(existing?['instructions']));
  final lines = existing == null
      ? [_Line(null)]
      : [
          for (final x in rows(existing['appointment_services']))
            _Line(s(x['service_id']), price: n(x['price']), discount: n(x['discount']),
                staff: {for (final p in rows(x['service_staff'])) s(p['employee_id']): n(p['share'])}),
        ];
  final svcById = {for (final x in services) s(x['id']): x};
  final staffNames = {for (final e in staff) s(e['id']): s(e['full_name'])};
  String? override;

  Future<void> save() async {
    if (customer == null) throw AppError('Choose a customer.');
    if (lines.any((l) => l.serviceId == null)) throw AppError('Choose a service on every line, or remove the empty line.');
    final p = {
      if (existing != null) 'id': existing['id'],
      'customer_id': customer!['id'],
      'starts_at': salonIso(date, start),
      'instructions': instr.text.trim(),
      'override_reason': ?override,
      'services': [
        for (final l in lines)
          {
            'service_id': l.serviceId,
            'price': ?l.price,
            'discount': l.discount,
            'staff': [for (final e in l.staff.entries) {'employee_id': e.key, 'share': e.value}],
          },
      ],
    };
    try {
      await rpc<dynamic>('cp_save_appointment', {'p': p});
    } on AppError catch (e) {
      if (e.code == 'CONFLICT' && Session.instance.isManager && context.mounted) {
        final r = await askText(context, 'Staff already booked', '${e.message}\nBook anyway? Give a reason.', action: 'Book anyway');
        if (r != null && r.isNotEmpty) {
          override = r;
          return save();
        }
      }
      rethrow;
    }
  }

  final ok = await openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      final slots = {for (var m = _startHour * 60; m < _endHour * 60; m += 15) m: hmMin(m)};
      var t = start;
      return FormDialog(
        width: 820,
        title: existing == null ? 'New appointment' : 'Edit appointment ${existing['code']}',
        saveLabel: existing == null ? 'Book appointment' : 'Save changes',
        onSave: save,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InfoLabel(
            label: 'Customer',
            child: customer == null
                ? CustomerPicker(onPicked: (c) => set(() => customer = c))
                : Row(children: [
                    Expanded(child: Text('${customer!['full_name']} · ${customer!['phone'] ?? ''}', style: tStrong)),
                    if (existing == null) Button(onPressed: () => set(() => customer = null), child: const Text('Change')),
                  ]),
          ),
          if (customer != null && s(customer!['allergies']).isNotEmpty) ...[
            const SizedBox(height: 8),
            InfoBar(title: const Text('Allergy alert'), content: Text(s(customer!['allergies'])), severity: InfoBarSeverity.warning),
          ],
          const SizedBox(height: 12),
          FormGrid(perRow: 3, children: [
            DateField(label: 'Date', value: date, onChanged: (v) => set(() => date = v ?? date)),
            Pick<int>(label: 'Start time', value: start, items: slots, onChanged: (v) => set(() => start = v ?? start)),
            Field('Instructions', instr, hint: 'Optional'),
          ]),
          const SizedBox(height: 16),
          Text('Services', style: tSection),
          const SizedBox(height: 8),
          for (final (i, l) in lines.indexed) ...[
            () {
              final svc = svcById[l.serviceId];
              final from = t;
              t += svc == null ? 0 : (svc['minutes'] as int);
              return CardBox(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      flex: 3,
                      child: Pick<String>(
                        label: svc == null ? 'Service' : 'Service (${hmMin(from)}–${hmMin(t)})',
                        value: l.serviceId,
                        items: {for (final x in services) s(x['id']): '${x['name']} · ${rs(n(x['price']))} · ${x['minutes']} min'},
                        onChanged: (v) => set(() {
                          l.serviceId = v;
                          l.price = null;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 110,
                      child: InfoLabel(
                        label: 'Discount',
                        child: TextBox(
                          placeholder: '0',
                          inputFormatters: moneyInput,
                          controller: TextEditingController(text: l.discount == 0 ? '' : numText(l.discount)),
                          onChanged: (v) => l.discount = numOr0(v),
                        ),
                      ),
                    ),
                    if (lines.length > 1)
                      IconButton(icon: const Icon(FluentIcons.delete, size: 14), onPressed: () => set(() => lines.removeAt(i))),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('Staff:', style: tCaption),
                    for (final e in staffNames.entries)
                      ToggleButton(
                        checked: l.staff.containsKey(e.key),
                        onChanged: (on) => set(() {
                          if (on) {
                            l.staff[e.key] = 0;
                          } else {
                            l.staff.remove(e.key);
                          }
                          // Split one pool equally by default (decision 2); last one takes the remainder.
                          final k = l.staff.keys.toList();
                          for (var j = 0; j < k.length; j++) {
                            l.staff[k[j]] = j == k.length - 1 ? 100 - (100 / k.length).floorToDouble() * (k.length - 1) : (100 / k.length).floorToDouble();
                          }
                        }),
                        child: Text(e.value),
                      ),
                  ]),
                  if (l.staff.length > 1) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 12, runSpacing: 8, children: [
                      for (final e in l.staff.entries)
                        SizedBox(
                          width: 170,
                          child: InfoLabel(
                            label: '${staffNames[e.key]} share %',
                            child: TextBox(
                              controller: TextEditingController(text: numText(e.value)),
                              inputFormatters: moneyInput,
                              onChanged: (v) => l.staff[e.key] = numOr0(v),
                            ),
                          ),
                        ),
                    ]),
                  ],
                ]),
              );
            }(),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: Button(onPressed: () => set(() => lines.add(_Line(null))), child: const Text('Add another service')),
          ),
          const SizedBox(height: 8),
          Text('Ends at ${hmMin(t)}. Staff overlap is checked when you save.', style: tCaption),
        ]),
      );
    }),
  );
  instr.dispose();
  return ok;
}

/// Type to find a customer, or register a new one on the spot.
class CustomerPicker extends StatefulWidget {
  const CustomerPicker({super.key, required this.onPicked});
  final ValueChanged<Json> onPicked;
  @override
  State<CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<CustomerPicker> {
  List<Json> _found = const [];
  String _q = '';

  Future<void> _search(String q) async {
    _q = q;
    if (q.length < 2) return setState(() => _found = const []);
    try {
      final r = await searchCustomers(q, limit: 8);
      if (mounted && _q == q) setState(() => _found = r);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: SearchField(hint: 'Type phone or name', autofocus: true, onSearch: _search)),
        const SizedBox(width: 8),
        Button(
          onPressed: () async {
            final id = await editCustomer(context);
            if (id == null) return;
            final c = await run(() => db.from('customers').select('id,full_name,phone,allergies').eq('id', id).single());
            widget.onPicked(c);
          },
          child: const Text('Register new'),
        ),
      ]),
      for (final c in _found)
        HoverButton(
          onPressed: () => widget.onPicked(c),
          builder: (context, st) => Container(
            color: st.isHovered ? pal.subtle : null,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            child: Text('${c['full_name']} · ${c['phone']} · ${c['code']}'),
          ),
        ),
      if (_q.length >= 2 && _found.isEmpty) Padding(padding: const EdgeInsets.all(6), child: Text('No match. Register a new customer.', style: tCaption)),
    ]);
  }
}
