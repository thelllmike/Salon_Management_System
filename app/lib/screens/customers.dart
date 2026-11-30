import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'shell.dart';

String safeSearch(String q) => q.replaceAll(RegExp(r'[,()%*\\]'), ' ').trim();

/// Search by name, phone or customer ID (max 50 rows, indexed).
Future<List<Json>> searchCustomers(String q, {int limit = 50}) => run(() async {
      final t = safeSearch(q);
      var query = db.from('customers').select('id,code,full_name,phone,birthday,allergies,marketing_consent');
      if (t.isNotEmpty) {
        final digits = t.replaceAll(RegExp(r'\D'), '');
        final parts = ['full_name.ilike.%$t%', 'code.ilike.%$t%'];
        if (digits.length >= 3) parts.add('phone_norm.like.%${digits.startsWith('94') && digits.length > 9 ? '0${digits.substring(2)}' : digits}%');
        return rows(await query.or(parts.join(',')).order('full_name').limit(limit));
      }
      return rows(await query.order('created_at', ascending: false).limit(limit));
    });

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, this.openId});
  final String? openId;
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  String _q = '';
  String? _open;
  int _v = 0;

  @override
  void initState() {
    super.initState();
    _open = widget.openId;
  }

  Future<void> _add() async {
    final id = await editCustomer(context, null, _q);
    if (id != null) {
      setState(() {
        _open = id;
        _v++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Customers',
      scroll: false,
      actions: [
        FilledButton(onPressed: _add, child: const Text('Register customer')),
      ],
      child: LayoutBuilder(builder: (context, c) {
        final list = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SearchField(hint: 'Search by phone, customer ID or name', autofocus: true, onSearch: (v) => setState(() => _q = v)),
          const SizedBox(height: 12),
          Expanded(
            child: Loader<List<Json>>(
              key: ValueKey('$_q-$_v'),
              load: () => searchCustomers(_q),
              builder: (context, list, _) => SimpleTable(
                expand: true,
                columns: const [Col('Name', flex: 3), Col('Phone', flex: 2), Col('ID', width: 70)],
                rows: [
                  for (final r in list)
                    [
                      Row(children: [
                        Flexible(child: Text(s(r['full_name']), overflow: TextOverflow.ellipsis)),
                        if (s(r['allergies']).isNotEmpty) ...[const SizedBox(width: 6), Icon(FluentIcons.warning, size: 12, color: pal.warning)],
                      ]),
                      Text(s(r['phone'])),
                      Text(s(r['code']), style: tCaption),
                    ],
                ],
                selected: list.indexWhere((r) => r['id'] == _open),
                empty: _q.isEmpty ? 'No customers yet. Register the first one.' : 'No customer matches "$_q". Check the number or register them.',
                onTap: (i) => setState(() => _open = s(list[i]['id'])),
              ),
            ),
          ),
        ]);
        final detail = _open == null
            ? CardBox(child: Empty('Choose a customer to see their profile and history.'))
            : CustomerProfile(key: ValueKey('$_open-$_v'), id: _open!, onChanged: () => setState(() => _v++));
        if (c.maxWidth < 900) {
          return _open == null
              ? list
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(alignment: Alignment.centerLeft, child: Button(onPressed: () => setState(() => _open = null), child: const Text('Back to list'))),
                  const SizedBox(height: 8),
                  Expanded(child: SingleChildScrollView(child: detail)),
                ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 420, child: list),
          const SizedBox(width: 16),
          Expanded(child: SingleChildScrollView(child: detail)),
        ]);
      }),
    );
  }
}

/// Register or edit. Returns the customer id when saved.
/// [typed] is what was typed in a search box before clicking Register: a
/// phone number fills Phone, anything else fills Full name.
Future<String?> editCustomer(BuildContext context, [Json? c, String typed = '']) async {
  typed = typed.trim();
  if (RegExp(r'^[A-Za-z]\d{3,}$').hasMatch(typed)) typed = ''; // a customer ID, not a name
  final typedIsPhone = typed.isNotEmpty && RegExp(r'^[\d\s+()-]+$').hasMatch(typed);
  final name = TextEditingController(text: c == null ? (typedIsPhone ? '' : typed) : s(c['full_name']));
  final phone = TextEditingController(text: c == null ? (typedIsPhone ? typed : '') : s(c['phone']));
  final notes = TextEditingController(text: s(c?['notes']));
  final allergies = TextEditingController(text: s(c?['allergies']));
  DateTime? birthday = c?['birthday'] == null ? null : DateTime.parse(s(c!['birthday']));
  bool marketing = c?['marketing_consent'] == true;
  bool photo = c?['photo_consent'] == true;
  String? id = c?['id'] as String?;
  await openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      return FormDialog(
        title: c == null ? 'Register customer' : 'Edit customer',
        saveLabel: c == null ? 'Register customer' : 'Save changes',
        onSave: () async {
          if (name.text.trim().isEmpty) throw AppError('Enter the customer\'s full name.');
          if (phone.text.replaceAll(RegExp(r'\D'), '').length < 9) throw AppError('Enter a valid phone number, for example 077 123 4567.');
          final data = {
            'full_name': name.text.trim(),
            'phone': phone.text.trim(),
            'birthday': birthday == null ? null : isoDate(birthday!),
            'notes': notes.text.trim(),
            'allergies': allergies.text.trim(),
            'marketing_consent': marketing,
            'photo_consent': photo,
          };
          if (c == null) {
            // Shared family numbers are allowed, with a warning (decision 14).
            final norm = phone.text.replaceAll(RegExp(r'\D'), '');
            final last9 = norm.length >= 9 ? norm.substring(norm.length - 9) : norm;
            final same = rows(await run(() => db.from('customers').select('full_name').like('phone_norm', '%$last9').limit(3)));
            if (same.isNotEmpty && context.mounted) {
              final go = await confirm(context, 'Phone number already used',
                  '${same.map((e) => e['full_name']).join(', ')} already has this number. Register another customer with the same number?',
                  action: 'Register anyway');
              if (!go) throw AppError('Not registered. Search for the existing customer instead.');
            }
            final r = await run(() => db.from('customers').insert(data).select('id').single());
            id = s(r['id']);
          } else {
            await run(() => db.from('customers').update(data).eq('id', c['id']));
          }
        },
        child: FormGrid(children: [
          Field('Full name', name, autofocus: true),
          Field('Phone', phone, hint: '077 123 4567'),
          DateField(label: 'Birthday', value: birthday, allowClear: true, onChanged: (v) => set(() => birthday = v)),
          Field('Allergies and sensitivities', allergies, hint: 'Shown as an alert'),
          Field('Notes', notes, lines: 2),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CheckLine(checked: marketing, onChanged: (v) => set(() => marketing = v ?? false), label: 'Agrees to offers by WhatsApp or SMS'),
            const SizedBox(height: 8),
            CheckLine(checked: photo, onChanged: (v) => set(() => photo = v ?? false), label: 'Agrees to before and after photos'),
          ]),
        ]),
      );
    }),
  );
  return id;
}

class CustomerProfile extends StatelessWidget {
  const CustomerProfile({super.key, required this.id, required this.onChanged});
  final String id;
  final VoidCallback onChanged;

  Future<Json> _load() => run(() async {
        final r = await Future.wait([
          db.from('customers').select().eq('id', id).single(),
          db.from('appointments')
              .select('id,code,starts_at,status,appointment_services(price,discount,status,services(name),service_staff(employees(full_name)))')
              .eq('customer_id', id).order('starts_at', ascending: false).limit(30),
          db.from('consultations').select('*,employees(full_name)').eq('customer_id', id).order('visit_date', ascending: false).limit(30),
          db.from('invoices').select('id,code,total,paid,status,created_at').eq('customer_id', id).order('created_at', ascending: false).limit(30),
        ]);
        return {'c': r[0], 'appts': r[1], 'cons': r[2], 'inv': r[3]};
      });

  @override
  Widget build(BuildContext context) {
    final sess = Session.instance;
    return Loader<Json>(
      load: _load,
      builder: (context, d, reload) {
        final c = d['c'] as Json;
        final appts = rows(d['appts']);
        final cons = rows(d['cons']);
        final inv = rows(d['inv']);
        final balance = inv.where((i) => i['status'] == 'open').fold<double>(0, (a, i) => a + n(i['total']) - n(i['paid']));
        final spent = inv.where((i) => i['status'] != 'void').fold<double>(0, (a, i) => a + n(i['paid']));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardBox(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s(c['full_name']), style: tSection),
                    Text('${c['code']} · ${c['phone']}${c['birthday'] != null ? ' · Birthday ${dateOrNull(c['birthday'])}' : ''}', style: tCaption),
                    Text('Registered ${dateOrNull(c['registered_on'])}', style: tCaption),
                  ]),
                ),
                Button(
                  onPressed: () async {
                    if (await editCustomer(context, c) != null) {
                      reload();
                      onChanged();
                    }
                  },
                  child: const Text('Edit'),
                ),
                const SizedBox(width: 8),
                if (sess.can(Module.appointments))
                  FilledButton(onPressed: () => Nav.go(Module.appointments, 'new'), child: const Text('Book')),
              ]),
              if (s(c['allergies']).isNotEmpty) ...[
                const SizedBox(height: 12),
                InfoBar(title: const Text('Allergy alert'), content: Text(s(c['allergies'])), severity: InfoBarSeverity.warning, isLong: true),
              ],
              if (s(c['notes']).isNotEmpty) ...[const SizedBox(height: 8), Text(s(c['notes']))],
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                StatusChip(c['marketing_consent'] == true ? 'active' : 'inactive', label: c['marketing_consent'] == true ? 'Offers: yes' : 'Offers: no'),
                StatusChip(c['photo_consent'] == true ? 'active' : 'inactive', label: c['photo_consent'] == true ? 'Photos: yes' : 'Photos: no'),
                StatusChip('open', label: 'Visits ${appts.where((a) => a['status'] == 'completed').length}'),
                StatusChip('paid', label: 'Paid ${rs(spent)}'),
                if (balance > 0) StatusChip('late', label: 'Balance ${rs(balance)}'),
              ]),
            ]),
          ),
          const SizedBox(height: 16),
          CardBox(
            title: 'Consultations',
            trailing: Wrap(spacing: 8, children: [
              if (sess.role != 'receptionist') ...[
                Button(onPressed: () async { if (await consultationForm(context, c, 'hair')) reload(); }, child: const Text('New hair consultation')),
                Button(onPressed: () async { if (await consultationForm(context, c, 'skin')) reload(); }, child: const Text('New skin consultation')),
              ],
            ]),
            child: cons.isEmpty
                ? const Empty('No consultations yet.')
                : SimpleTable(
                    columns: const [Col('Date', flex: 2), Col('Type'), Col('By', flex: 2), Col('Status')],
                    rows: [
                      for (final k in cons)
                        [
                          Text(dateOrNull(k['visit_date']) ?? ''),
                          Text(title(s(k['type']))),
                          Text(s((k['employees'] as Map?)?['full_name'])),
                          StatusChip(k['signed_at'] != null ? 'completed' : 'draft', label: k['signed_at'] != null ? 'Signed' : 'Draft'),
                        ],
                    ],
                    onTap: (i) async {
                      if (await consultationForm(context, c, s(cons[i]['type']), cons[i])) reload();
                    },
                  ),
          ),
          const SizedBox(height: 16),
          CardBox(
            title: 'Appointment history',
            child: SimpleTable(
              empty: 'No appointments yet.',
              columns: const [Col('Date', flex: 2), Col('Services', flex: 3), Col('Staff', flex: 2), Col('Amount', numeric: true), Col('Status')],
              rows: [
                for (final a in appts)
                  () {
                    final svc = rows(a['appointment_services']);
                    final staff = {for (final x in svc) for (final st in rows(x['service_staff'])) s((st['employees'] as Map?)?['full_name'])};
                    return <Widget>[
                      Text('${fDate(salonTime(a['starts_at']))} ${hm(salonTime(a['starts_at']))}'),
                      Text(svc.map((x) => s((x['services'] as Map?)?['name'])).join(', '), overflow: TextOverflow.ellipsis),
                      Text(staff.join(' + '), overflow: TextOverflow.ellipsis),
                      Text(rs(svc.fold<double>(0, (t, x) => t + n(x['price']) - n(x['discount'])))),
                      StatusChip(s(a['status'])),
                    ];
                  }(),
              ],
              onTap: sess.can(Module.checkout) ? (i) => Nav.go(Module.checkout, s(appts[i]['id'])) : null,
            ),
          ),
          const SizedBox(height: 16),
          CardBox(
            title: 'Bills',
            child: SimpleTable(
              empty: 'No bills yet.',
              columns: const [Col('Bill', flex: 2), Col('Date', flex: 2), Col('Total', numeric: true), Col('Paid', numeric: true), Col('Status')],
              rows: [
                for (final i in inv)
                  [Text(s(i['code'])), Text(fDate(salonTime(i['created_at']))), Text(rs(n(i['total']))), Text(rs(n(i['paid']))), StatusChip(s(i['status']))],
              ],
            ),
          ),
        ]);
      },
    );
  }
}

const hairFields = [
  'Hair type and texture', 'Scalp condition', 'Chemical treatment history', 'Colour history',
  'Damage and condition', 'Goals and expectations', 'Allergies and sensitivities', 'Recommended treatment',
  'Products used', 'Home-care advice', "Stylist's notes",
];
const skinFields = [
  'Skin type', 'Skin condition', 'Concerns and goals', 'Allergy and sensitivity history',
  'Previous facial treatments', 'Current skincare routine', 'Recommended treatment', 'Products used',
  'Aftercare instructions', "Therapist's notes",
];

/// Every visit creates a new record; signed records are read-only.
Future<bool> consultationForm(BuildContext context, Json customer, String type, [Json? existing]) async {
  final fields = type == 'hair' ? hairFields : skinFields;
  final answers = Json.from((existing?['answers'] as Map?) ?? const {});
  final ctl = {for (final f in fields) f: TextEditingController(text: s(answers[f]))};
  final locked = existing?['signed_at'] != null;
  bool consent = existing?['consent'] == true;
  bool sign = false;
  String? emp = existing?['employee_id'] as String?;
  final staff = rows(await run(() => db.from('employees').select('id,full_name').eq('status', 'active').order('full_name')));
  if (!context.mounted) return false;
  // Pre-fill the customer's known allergies.
  final allergyKey = fields.firstWhere((f) => f.startsWith('Allerg'));
  if (existing == null && s(customer['allergies']).isNotEmpty) ctl[allergyKey]!.text = s(customer['allergies']);

  final ok = await openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      return FormDialog(
        width: 760,
        title: '${title(type)} consultation · ${customer['full_name']}${locked ? ' (signed, read-only)' : ''}',
        saveLabel: locked ? 'Close' : (sign ? 'Sign and lock' : 'Save draft'),
        onSave: () async {
          if (locked) return;
          if (sign && !consent) throw AppError('Tick the consent box before signing.');
          final data = {
            'customer_id': customer['id'],
            'type': type,
            'employee_id': emp,
            'answers': {for (final e in ctl.entries) if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim()},
            'consent': consent,
            if (sign) 'signed_at': DateTime.now().toUtc().toIso8601String(),
          };
          if (existing == null) {
            await run(() => db.from('consultations').insert(data));
          } else {
            await run(() => db.from('consultations').update(data).eq('id', existing['id']));
          }
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Pick<String>(
            label: type == 'hair' ? 'Stylist' : 'Therapist',
            value: emp,
            items: {for (final e in staff) s(e['id']): s(e['full_name'])},
            onChanged: locked ? null : (v) => set(() => emp = v),
          ),
          const SizedBox(height: 12),
          FormGrid(children: [for (final f in fields) Field(f, ctl[f]!, lines: 2, enabled: !locked)]),
          const SizedBox(height: 12),
          CheckLine(
            checked: consent,
            onChanged: locked ? null : (v) => set(() => consent = v ?? false),
            label: 'The customer has read and agreed to the treatment and this record',
          ),
          if (!locked) ...[
            const SizedBox(height: 8),
            CheckLine(checked: sign, onChanged: (v) => set(() => sign = v ?? false), label: 'Sign and lock now (cannot be edited after)'),
          ],
          const SizedBox(height: 8),
          Text('This record supports, and does not replace, professional assessment or medical advice.', style: tCaption),
        ]),
      );
    }),
  );
  for (final c in ctl.values) {
    c.dispose();
  }
  return ok && !locked;
}
