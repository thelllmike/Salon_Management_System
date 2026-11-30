import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline/sync.dart';
import '../core/session.dart';
import '../printing/bill_printer.dart';
import '../printing/bill_share.dart';
import '../widgets/common.dart';
import 'appointments.dart';
import 'customers.dart' show safeSearch, searchCustomers;

/// Service completion and payment.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, this.appointmentId});
  final String? appointmentId;
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String? _open;
  int _v = 0;
  String _q = '';

  static const _apptCols = 'id,code,customer_id,starts_at,status,customers(full_name,phone),invoices(code,status,total,paid)';

  /// Search mode: past and present visits by customer name, phone or ID,
  /// appointment number (A00012) or bill number (INV-000012).
  Future<List<Json>> _search(String q) => run(() async {
        final t = safeSearch(q);
        final found = await Future.wait([
          searchCustomers(t, limit: 30),
          db.from('appointments').select(_apptCols).ilike('code', '%$t%').order('starts_at', ascending: false).limit(20),
          db.from('invoices').select('appointment_id').ilike('code', '%$t%').limit(20),
        ]);
        final custIds = [for (final c in found[0]) s(c['id'])];
        final billAppts = [for (final i in rows(found[2])) if (i['appointment_id'] != null) s(i['appointment_id'])];
        final more = await Future.wait([
          if (custIds.isNotEmpty)
            db.from('appointments').select(_apptCols).inFilter('customer_id', custIds)
                .inFilter('status', ['arrived', 'in_progress', 'completed']).order('starts_at', ascending: false).limit(40),
          if (billAppts.isNotEmpty) db.from('appointments').select(_apptCols).inFilter('id', billAppts),
        ]);
        final out = <String, Json>{};
        for (final a in [...rows(found[1]), for (final r in more) ...rows(r)]) {
          out[s(a['id'])] = a;
        }
        final list = out.values.toList()..sort((a, b) => s(b['starts_at']).compareTo(s(a['starts_at'])));
        // Customers found who have no visit yet: offer to start a bill for them.
        final seen = {for (final a in list) s(a['customer_id'])};
        for (final c in found[0]) {
          if (!seen.contains(s(c['id']))) list.add({'_customer': c});
        }
        return list;
      });

  @override
  void initState() {
    super.initState();
    _open = widget.appointmentId;
  }

  Future<List<Json>> _queue() => _q.trim().length >= 2 ? _search(_q) : run(() async {
        final today = salonToday();
        final r = await Future.wait([
          db.from('appointments')
              .select('id,code,starts_at,status,customers(full_name),invoices(status,total,paid)')
              .gte('starts_at', dayStartUtc(today).toIso8601String())
              .lt('starts_at', dayStartUtc(today).add(const Duration(days: 1)).toIso8601String())
              .inFilter('status', ['arrived', 'in_progress', 'completed'])
              .order('starts_at'),
          db.from('invoices')
              .select('appointment_id,code,total,paid,status,appointments(id,code,starts_at,status,customers(full_name))')
              .eq('status', 'open')
              .order('created_at')
              .limit(50),
        ]);
        final out = <String, Json>{};
        for (final a in rows(r[0])) {
          out[s(a['id'])] = a;
        }
        for (final i in rows(r[1])) {
          final a = i['appointments'] as Map?;
          if (a != null) out.putIfAbsent(s(a['id']), () => {...Json.from(a), 'invoices': [i]});
        }
        return out.values.toList();
      });

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Billing',
      scroll: false,
      actions: [
        FilledButton(
          onPressed: () async {
            final id = await walkInDialog(context);
            if (id != null && mounted) {
              setState(() {
                _open = id;
                _v++;
              });
            }
          },
          child: const Text('Walk-in bill'),
        ),
        Button(onPressed: () => setState(() => _v++), child: const Text('Refresh')),
      ],
      child: LayoutBuilder(builder: (context, c) {
        final list = Loader<List<Json>>(
          key: ValueKey('q$_v-$_q'),
          load: _queue,
          builder: (context, q, _) => SimpleTable(
            expand: true,
            empty: _q.trim().length >= 2 ? 'No bills or visits found for "${_q.trim()}".' : 'No customers waiting. Click Walk-in bill for a customer without a booking, or mark a booked customer as arrived in Appointments.',
            columns: const [Col('Time', width: 56), Col('Customer', flex: 3), Col('Status', width: 104)],
            rows: [
              for (final a in q)
                () {
                  final c = a['_customer'] as Map?;
                  if (c != null) {
                    return <Widget>[
                      Text('–', style: tCaption),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(s(c['full_name']), overflow: TextOverflow.ellipsis),
                        Text('${c['code']} · ${c['phone']} · no visits yet', style: tCaption),
                      ]),
                      const StatusChip('pending', label: 'Start bill'),
                    ];
                  }
                  final inv = rows(a['invoices']).where((i) => i['status'] != 'void').toList();
                  final status = inv.isEmpty ? s(a['status']) : s(inv.first['status']);
                  return <Widget>[
                    () {
                      final at = salonTime(a['starts_at']);
                      final today = isoDate(at) == isoDate(salonToday());
                      return today
                          ? Text(hm(at))
                          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${at.day} ${fMonth(at).substring(0, 3)}'),
                              Text(hm(at), style: tCaption),
                            ]);
                    }(),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s((a['customers'] as Map?)?['full_name']), overflow: TextOverflow.ellipsis),
                      Text(inv.isEmpty ? s(a['code']) : '${a['code']}${inv.first['code'] == null ? '' : ' · ${inv.first['code']}'} · balance ${rs(n(inv.first['total']) - n(inv.first['paid']))}', style: tCaption),
                    ]),
                    StatusChip(status, label: inv.isNotEmpty && status == 'open' ? 'Unpaid' : null),
                  ];
                }(),
            ],
            selected: q.indexWhere((a) => a['id'] == _open),
            onTap: (i) async {
              final c = q[i]['_customer'] as Map?;
              if (c == null) return setState(() => _open = s(q[i]['id']));
              // No visit yet: start a walk-in bill with this customer already chosen.
              final id = await walkInDialog(context, customer: Json.from(c));
              if (id != null && mounted) {
                setState(() {
                  _open = id;
                  _v++;
                });
              }
            },
          ),
        );
        final listWithSearch = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SearchField(hint: 'Search name, phone, A00012 or INV-000012', onSearch: (v) => setState(() => _q = v)),
          const SizedBox(height: 8),
          Expanded(child: list),
        ]);
        final detail = _open == null
            ? CardBox(child: Empty('Choose a customer on the left to complete their services and take payment.'))
            : CheckoutPanel(key: ValueKey('$_open-$_v'), appointmentId: _open!, onChanged: () => setState(() => _v++));
        if (c.maxWidth < 900) {
          return _open == null
              ? listWithSearch
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(alignment: Alignment.centerLeft, child: Button(onPressed: () => setState(() => _open = null), child: const Text('Back to list'))),
                  const SizedBox(height: 8),
                  Expanded(child: SingleChildScrollView(child: detail)),
                ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 340, child: listWithSearch),
          const SizedBox(width: 16),
          Expanded(child: SingleChildScrollView(child: detail)),
        ]);
      }),
    );
  }
}

class CheckoutPanel extends StatefulWidget {
  const CheckoutPanel({super.key, required this.appointmentId, required this.onChanged});
  final String appointmentId;
  final VoidCallback onChanged;
  @override
  State<CheckoutPanel> createState() => _CheckoutPanelState();
}

class _CheckoutPanelState extends State<CheckoutPanel> {
  Json? _a;
  List<Json> _products = const [], _staff = const [];
  Json? _invoice;
  String? _error;
  final _usage = <String, List<_Use>>{}; // appointment_service_id -> lines
  final _shares = <String, Map<String, double>>{};
  final _discount = TextEditingController();
  final _pay = TextEditingController();
  final _ref = TextEditingController();
  String _method = 'cash';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    Sync.instance.dataVersion.addListener(_load);
  }

  @override
  void dispose() {
    Sync.instance.dataVersion.removeListener(_load);
    _discount.dispose();
    _pay.dispose();
    _ref.dispose();
    for (final l in _usage.values) {
      for (final u in l) {
        u.ctl.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await run(() => Future.wait([
            db.from('appointments')
                .select('id,code,starts_at,status,customer_id,customers(full_name,phone,allergies),'
                    'appointment_services(id,service_id,price,discount,status,product_cost,services(name,other_cost,service_products(product_id,expected_qty)),'
                    'service_staff(employee_id,share,role,employees(full_name)))')
                .eq('id', widget.appointmentId)
                .single(),
            db.from('products').select('id,name,usage_unit,qty_on_hand,avg_cost').eq('active', true).order('name'),
            db.from('employees').select('id,full_name').eq('status', 'active').order('full_name'),
            db.from('invoices')
                .select('*,invoice_lines(*),payments(kind,method,amount,reference,created_at)')
                .eq('appointment_id', widget.appointmentId)
                .neq('status', 'void')
                .maybeSingle(),
            db.from('payments').select('amount').eq('appointment_id', widget.appointmentId).eq('kind', 'advance'),
          ]));
      if (!mounted) return;
      final a = Json.from(r[0] as Map);
      a['advance_total'] = rows(r[4]).fold<double>(0, (t, p) => t + n(p['amount']));
      setState(() {
        _a = a;
        _products = rows(r[1]);
        _staff = rows(r[2]);
        _invoice = r[3] == null ? null : Json.from(r[3] as Map);
        if (_invoice != null && _discount.text.isEmpty && n(_invoice!['discount']) > 0) _discount.text = numText(_invoice!['discount']);
        for (final x in rows(a['appointment_services'])) {
          final id = s(x['id']);
          if (x['status'] != 'pending') continue;
          final recipe = rows((x['services'] as Map?)?['service_products']);
          _usage.putIfAbsent(id, () => [for (final p in recipe) _Use(s(p['product_id']), numText(p['expected_qty']))]);
          _shares.putIfAbsent(id, () => {for (final st in rows(x['service_staff'])) s(st['employee_id']): n(st['share'])});
        }
        _error = null;
      });
    } catch (e) {
      // A background refresh that fails keeps what is on screen.
      if (mounted && _a == null) setState(() => _error = toAppError(e).message);
    }
  }

  Future<void> _complete(Json x, {String? override}) async {
    final id = s(x['id']);
    final shares = _shares[id] ?? {};
    if (shares.isEmpty) return toast(context, 'Choose who performed the service.', error: true);
    final total = shares.values.fold<double>(0, (a, b) => a + b);
    if ((total - 100).abs() > 0.001) return toast(context, 'Staff shares must add up to 100% (now ${numText(total)}%).', error: true);
    setState(() => _busy = true);
    try {
      final res = await rpc<Map>('cp_complete_service', {
        'p_as_id': id,
        'p_usage': [
          for (final u in _usage[id] ?? <_Use>[])
            if (u.productId != null && numOr0(u.ctl.text) > 0) {'product_id': u.productId, 'quantity': numOr0(u.ctl.text)},
        ],
        'p_staff': [for (final e in shares.entries) {'employee_id': e.key, 'share': e.value, 'role': 'performed'}],
        'p_stock_override_reason': ?override,
      });
      if (mounted) {
        res['offline'] == true
            ? toastQueued(context)
            : toast(context, 'Service completed. Commission ${rs(n(res['commission']))}, product cost ${rs(n(res['product_cost']))}.');
      }
      widget.onChanged();
    } on AppError catch (e) {
      if (!mounted) return;
      if (e.code == 'NOT_ENOUGH_STOCK' && Session.instance.isManager) {
        final r = await askText(context, 'Not enough stock', '${e.message}\nConfirm with a reason. The product will be flagged for a stock count.', action: 'Complete anyway');
        if (r != null && r.isNotEmpty) {
          setState(() => _busy = false);
          return _complete(x, override: r);
        }
      } else {
        toast(context, e.message, error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeBill() async {
    setState(() => _busy = true);
    final ok = await attempt(context, () => rpc<dynamic>('cp_create_invoice', {'p_appointment_id': widget.appointmentId, 'p_discount': numOr0(_discount.text)}));
    if (ok) await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _takePayment(double balance) async {
    final amt = numOrNull(_pay.text) ?? balance;
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => rpc<dynamic>('cp_record_payment', {'p_invoice_id': _invoice!['id'], 'p_method': _method, 'p_amount': amt, 'p_reference': _ref.text.trim()}),
      success: 'Payment of ${rs(amt)} recorded.',
    );
    if (ok) {
      _pay.clear();
      _ref.clear();
      await _load();
      widget.onChanged();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refund() async {
    final amount = TextEditingController();
    final ok = await openForm(
      context,
      FormDialog(
        title: 'Refund',
        saveLabel: 'Record refund',
        onSave: () => rpc<dynamic>('cp_record_payment', {'p_invoice_id': _invoice!['id'], 'p_method': _method, 'p_amount': numOr0(amount.text), 'p_kind': 'refund'}),
        child: Field('Refund amount (Rs.), method: ${payMethods[_method]}', amount, number: true, autofocus: true),
      ),
    );
    if (ok) {
      await _load();
      widget.onChanged();
    }
  }

  Future<void> _reverse(Json x) async {
    final r = await askText(context, 'Reverse service', 'Reason. Stock and commission are put back with opposite entries.', action: 'Reverse');
    if (r == null || !mounted) return;
    if (await attempt(context, () => rpc<dynamic>('cp_reverse_service', {'p_as_id': x['id'], 'p_reason': r}), success: 'Service reversed.')) {
      widget.onChanged();
    }
  }

  Future<void> _savePdf(Json inv, Json a) async {
    try {
      final f = await saveBillPdf(inv, a);
      await showInFolder(f);
      if (mounted) toast(context, 'Saved ${f.uri.pathSegments.last} in Downloads > Clever POS Bills.');
    } catch (e) {
      if (mounted) toast(context, 'Could not save the PDF: ${toAppError(e).message}', error: true);
    }
  }

  /// Saves the PDF, puts it on the clipboard and opens the customer's chat
  /// with the message typed in. WhatsApp does not let apps attach files, so
  /// the person pastes it (Cmd+V / Ctrl+V) and presses Send.
  Future<void> _whatsApp(Json inv, Json a) async {
    final c = (a['customers'] as Map?) ?? const {};
    var number = waPhone(s(c['phone']));
    if (number == null) {
      final typed = await askText(context, 'WhatsApp number', 'Customer\'s mobile number', action: 'Open WhatsApp', initial: '07');
      if (typed == null) return;
      number = waPhone(typed);
      if (number == null) {
        if (mounted) toast(context, 'Enter a Sri Lankan mobile number, for example 077 123 4567.', error: true);
        return;
      }
    }
    try {
      final f = await saveBillPdf(inv, a);
      if (mounted) toast(context, 'Preparing the bill link…');
      final (link, linkProblem) = await billLink(f, inv);
      final copied = await copyFileToClipboard(f);
      final opened = await openWhatsApp(number, billMessage(inv, a, link: link));
      if (!copied) await showInFolder(f);
      if (!mounted) return;
      final paste = Platform.isMacOS ? 'Cmd+V' : 'Ctrl+V';
      displayInfoBar(context, duration: const Duration(seconds: 12), builder: (context, close) => InfoBar(
            title: Text(opened ? 'WhatsApp opened' : 'Could not open WhatsApp'),
            content: Text(!opened
                ? 'Install WhatsApp on this computer, or open web.whatsapp.com. The bill is saved in Downloads > Clever POS Bills.'
                : [
                    if (link != null) 'The message has a link to the bill PDF. Press Send.',
                    if (link == null) ?linkProblem,
                    if (copied) '${link != null ? 'To also attach the PDF itself' : 'To attach the PDF'}, press $paste in the chat.',
                    if (!copied) 'Drag the bill PDF from the folder that opened into the chat.',
                  ].join(' ')),
            severity: opened ? InfoBarSeverity.success : InfoBarSeverity.warning,
            isLong: true,
            onClose: close,
          ));
    } catch (e) {
      if (mounted) toast(context, 'Could not prepare the bill: ${toAppError(e).message}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorBox(_error!, onRetry: _load);
    final a = _a;
    if (a == null) return const Padding(padding: EdgeInsets.all(40), child: Center(child: ProgressRing()));
    final c = (a['customers'] as Map?) ?? const {};
    final svc = rows(a['appointment_services']);
    final anyDone = svc.any((x) => x['status'] == 'completed');
    final staffNames = {for (final e in _staff) s(e['id']): s(e['full_name'])};
    final prodById = {for (final p in _products) s(p['id']): p};
    final canBill = ['arrived', 'in_progress'].contains(a['status']);
    final sess = Session.instance;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      CardBox(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s(c['full_name']), style: tSection),
              Text('${a['code']} · ${c['phone']} · ${fDay(salonTime(a['starts_at']))} ${hm(salonTime(a['starts_at']))}', style: tCaption),
            ]),
          ),
          StatusChip(s(a['status'])),
        ]),
      ),
      if (s(c['allergies']).isNotEmpty) ...[
        const SizedBox(height: 8),
        InfoBar(title: const Text('Allergy alert'), content: Text(s(c['allergies'])), severity: InfoBarSeverity.warning, isLong: true),
      ],
      if (a['status'] == 'booked' || a['status'] == 'confirmed') ...[
        const SizedBox(height: 8),
        const InfoBar(title: Text('Not arrived yet'), content: Text('Mark the customer as arrived in Appointments before completing services.'), severity: InfoBarSeverity.info),
      ],
      const SizedBox(height: 16),
      for (final x in svc) ...[
        _serviceCard(x, staffNames, prodById, canBill, sess),
        const SizedBox(height: 12),
      ],
      if (anyDone) _billCard(a),
    ]);
  }

  Widget _serviceCard(Json x, Map<String, String> staffNames, Map<String, Json> prodById, bool canBill, Session sess) {
    final id = s(x['id']);
    final name = s((x['services'] as Map?)?['name']);
    final pending = x['status'] == 'pending';
    if (!pending) {
      return CardBox(
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: tStrong),
              Text('${rows(x['service_staff']).map((p) => '${(p['employees'] as Map?)?['full_name']} ${numText(p['share'])}%').join(', ')} · product cost ${rs(n(x['product_cost']))}',
                  style: tCaption),
            ]),
          ),
          Text(rs(n(x['price']) - n(x['discount'])), style: tStrong),
          const SizedBox(width: 8),
          StatusChip(s(x['status'])),
          if (x['status'] == 'completed' && sess.isManager && (_invoice == null || n(_invoice!['paid']) == 0)) ...[
            const SizedBox(width: 8),
            Button(onPressed: () => _reverse(x), child: const Text('Reverse')),
          ],
        ]),
      );
    }
    final uses = _usage[id] ?? [];
    final shares = _shares[id] ?? {};
    double cost = n((x['services'] as Map?)?['other_cost']);
    for (final u in uses) {
      final p = prodById[u.productId];
      if (p != null) cost += numOr0(u.ctl.text) * n(p['avg_cost']);
    }
    return CardBox(
      title: '$name · ${rs(n(x['price']) - n(x['discount']))}',
      trailing: const StatusChip('pending', label: 'To complete'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Products used (pre-filled from the recipe, change to the actual amounts)', style: tCaption),
        const SizedBox(height: 6),
        for (final (i, u) in uses.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(
                flex: 3,
                child: ComboBox<String>(
                  isExpanded: true,
                  value: prodById.containsKey(u.productId) ? u.productId : null,
                  placeholder: const Text('Product'),
                  items: [
                    for (final p in _products)
                      ComboBoxItem(value: s(p['id']), child: Text('${p['name']} (${qty(n(p['qty_on_hand']))} ${p['usage_unit']} left)', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => u.productId = v),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(width: 90, child: TextBox(controller: u.ctl, inputFormatters: moneyInput, onChanged: (_) => setState(() {}))),
              const SizedBox(width: 6),
              SizedBox(width: 30, child: Text(s(prodById[u.productId]?['usage_unit']), style: tCaption)),
              IconButton(icon: const Icon(FluentIcons.delete, size: 12), onPressed: () => setState(() => uses.removeAt(i).ctl.dispose())),
            ]),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Button(onPressed: () => setState(() => (_usage[id] ??= []).add(_Use(null, ''))), child: const Text('Add product')),
        ),
        const SizedBox(height: 12),
        Text('Who did the work (shares of the commission pool)', style: tCaption),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in staffNames.entries)
            ToggleButton(
              checked: shares.containsKey(e.key),
              onChanged: (on) => setState(() {
                final m = _shares[id] ??= {};
                if (on) {
                  m[e.key] = 0;
                } else {
                  m.remove(e.key);
                }
                final k = m.keys.toList();
                for (var j = 0; j < k.length; j++) {
                  m[k[j]] = j == k.length - 1 ? 100 - (100 / k.length).floorToDouble() * (k.length - 1) : (100 / k.length).floorToDouble();
                }
              }),
              child: Text(e.value),
            ),
        ]),
        if (shares.length > 1) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 8, children: [
            for (final e in shares.entries)
              SizedBox(
                width: 170,
                child: InfoLabel(
                  label: '${staffNames[e.key] ?? 'Staff'} %',
                  child: TextBox(
                    controller: TextEditingController(text: numText(e.value)),
                    inputFormatters: moneyInput,
                    onChanged: (v) => shares[e.key] = numOr0(v),
                  ),
                ),
              ),
          ]),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Estimated product cost ${rs(cost)}', style: tCaption)),
          FilledButton(
            onPressed: _busy || !canBill ? null : () => _complete(x),
            child: const Text('Complete service'),
          ),
        ]),
      ]),
    );
  }

  Widget _billCard(Json a) {
    final inv = _invoice;
    if (inv == null) {
      final sub = rows(a['appointment_services']).where((x) => x['status'] == 'completed').fold<double>(0, (t, x) => t + n(x['price']) - n(x['discount']));
      return CardBox(
        title: 'Bill',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          KV('Completed services', rs(sub)),
          if (n(a['advance_total']) > 0) KV('Advance already paid', rs(n(a['advance_total']))),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            SizedBox(width: 180, child: Field('Bill discount (Rs.)', _discount, number: true)),
            const Spacer(),
            FilledButton(onPressed: _busy ? null : _makeBill, child: const Text('Make bill')),
          ]),
        ]),
      );
    }
    final total = n(inv['total']), paid = n(inv['paid']);
    final balance = total - paid;
    final pays = rows(inv['payments']);
    return CardBox(
      title: 'Bill ${inv['code']}',
      trailing: StatusChip(s(inv['status'])),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in rows(inv['invoice_lines'])) KV(s(l['description']), rs(n(l['amount']))),
        const Divider(),
        KV('Subtotal', rs(n(inv['subtotal']))),
        if (n(inv['discount']) > 0) KV('Discount', '-${rs(n(inv['discount']))}'),
        KV('Total', rs(total), strong: true),
        for (final p in pays)
          KV('${title(s(p['kind']))} · ${payMethods[p['method']] ?? p['method']}${s(p['reference']).isEmpty ? '' : ' · ${p['reference']}'}',
              '${p['kind'] == 'refund' ? '-' : ''}${rs(n(p['amount']))}'),
        KV('Balance', rs(balance), strong: true),
        const SizedBox(height: 12),
        if (inv['status'] == 'open') ...[
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            SizedBox(width: 160, child: Field('Bill discount (Rs.)', _discount, number: true)),
            const SizedBox(width: 8),
            Button(onPressed: _busy ? null : _makeBill, child: const Text('Update bill')),
          ]),
          const SizedBox(height: 12),
          FormGrid(perRow: 3, children: [
            Pick<String>(label: 'Payment method', value: _method, items: payMethods, onChanged: (v) => setState(() => _method = v ?? 'cash')),
            Field('Amount (Rs.)', _pay, number: true, hint: numText(balance)),
            Field('Reference', _ref, hint: 'Card or transfer ref'),
          ]),
          const SizedBox(height: 12),
        ],
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
          if (Session.instance.isManager && paid > 0) Button(onPressed: _refund, child: const Text('Refund')),
          Button(
            onPressed: () => attempt(context, () => printBill(inv, a)),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(FluentIcons.print, size: 14), SizedBox(width: 6), Text('Print bill')]),
          ),
          Button(
            onPressed: () => _savePdf(inv, a),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(FluentIcons.pdf, size: 14), SizedBox(width: 6), Text('Save PDF')]),
          ),
          Button(
            onPressed: () => _whatsApp(inv, a),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(FluentIcons.chat, size: 14), SizedBox(width: 6), Text('WhatsApp bill')]),
          ),
          if (inv['status'] == 'open')
            FilledButton(onPressed: _busy || balance <= 0 ? null : () => _takePayment(balance), child: Text('Take payment ${rs(numOrNull(_pay.text) ?? balance)}')),
        ]),
      ]),
    );
  }
}

class _Use {
  _Use(this.productId, String amount) : ctl = TextEditingController(text: amount);
  String? productId;
  final TextEditingController ctl;
}
