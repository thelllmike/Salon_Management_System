import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'services.dart' show costOf;

class PromotionsScreen extends StatefulWidget {
  const PromotionsScreen({super.key});
  @override
  State<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends State<PromotionsScreen> {
  final int _v = 0; // bump via setState when a full reload is wanted

  Future<(List<Json>, List<Json>)> _load() => run(() async {
        final r = await Future.wait([
          db.from('promotions').select('*,promotion_services(service_id,visits,services(name,price))').order('starts_on', ascending: false),
          db.from('services').select('id,name,price,other_cost,commission_rate,service_products(expected_qty,products(avg_cost))').eq('active', true).order('name'),
        ]);
        return (rows(r[0]), rows(r[1]));
      });

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Json>, List<Json>)>(
      key: ValueKey(_v),
      load: _load,
      builder: (context, d, reload) {
        final (promos, services) = d;
        final today = salonToday();
        return PageFrame(
          title: 'Promotions',
          actions: [FilledButton(onPressed: () async { if (await editPromotion(context, services)) reload(); }, child: const Text('New promotion'))],
          child: SimpleTable(
            empty: 'No promotions yet. Create seasonal offers and packages here.',
            columns: const [Col('Promotion', flex: 3), Col('Services', flex: 3), Col('Price', numeric: true), Col('Dates', flex: 2), Col('Sold', numeric: true), Col('Status', width: 90)],
            rows: [
              for (final p in promos)
                () {
                  final end = p['ends_on'] == null ? null : DateTime.parse(s(p['ends_on']));
                  final start = DateTime.parse(s(p['starts_on']));
                  final live = p['active'] == true && !start.isAfter(today) && (end == null || !end.isBefore(today));
                  final st = p['active'] != true ? 'inactive' : (end != null && end.isBefore(today) ? 'expired' : (live ? 'active' : 'pending'));
                  return <Widget>[
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s(p['name'])), Text(s(p['description']), style: tCaption, overflow: TextOverflow.ellipsis)]),
                    Text(rows(p['promotion_services']).map((x) => '${(x['services'] as Map?)?['name']}${n(x['visits']) > 1 ? ' ×${x['visits']}' : ''}').join(', '), overflow: TextOverflow.ellipsis),
                    Text(rs(n(p['price']))),
                    Text('${fDate(start)} – ${end == null ? 'open' : fDate(end)}'),
                    Text('${p['sold']}${p['usage_limit'] == null ? '' : ' / ${p['usage_limit']}'}'),
                    StatusChip(st, label: st == 'pending' ? 'Scheduled' : null),
                  ];
                }(),
            ],
            onTap: (i) async { if (await editPromotion(context, services, promos[i])) reload(); },
          ),
        );
      },
    );
  }
}

Future<bool> editPromotion(BuildContext context, List<Json> services, [Json? p]) {
  final name = TextEditingController(text: s(p?['name']));
  final desc = TextEditingController(text: s(p?['description']));
  final price = TextEditingController(text: numText(p?['price']));
  final limit = TextEditingController(text: s(p?['usage_limit']));
  DateTime start = p == null ? salonToday() : DateTime.parse(s(p['starts_on']));
  DateTime? end = p?['ends_on'] == null ? null : DateTime.parse(s(p!['ends_on']));
  bool active = p?['active'] != false;
  final picked = <String, int>{for (final x in rows(p?['promotion_services'])) s(x['service_id']): (x['visits'] as num).toInt()};
  final byId = {for (final x in services) s(x['id']): x};
  final defRate = n(Session.instance.business['commission_default']);

  return openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      double separate = 0, cost = 0;
      for (final e in picked.entries) {
        final x = byId[e.key];
        if (x == null) continue;
        separate += n(x['price']) * e.value;
        cost += costOf(x, defRate).cost * e.value;
      }
      final pr = numOr0(price.text);
      final comm = pr * defRate / 100;
      return FormDialog(
        width: 720,
        title: p == null ? 'New promotion' : 'Edit ${p['name']}',
        onSave: () async {
          if (name.text.trim().isEmpty) throw AppError('Enter the promotion name.');
          if (picked.isEmpty) throw AppError('Add at least one service.');
          if (end != null && end!.isBefore(start)) throw AppError('The end date is before the start date.');
          final data = {
            'name': name.text.trim(), 'description': desc.text.trim(), 'price': pr,
            'starts_on': isoDate(start), 'ends_on': end == null ? null : isoDate(end!),
            'usage_limit': int.tryParse(limit.text.trim()), 'active': active,
          };
          final id = p == null ? s((await run(() => db.from('promotions').insert(data).select('id').single()))['id']) : s(p['id']);
          if (p != null) await run(() => db.from('promotions').update(data).eq('id', id));
          await run(() => db.from('promotion_services').delete().eq('promotion_id', id));
          await run(() => db.from('promotion_services').insert([
                for (final e in picked.entries) {'promotion_id': id, 'service_id': e.key, 'visits': e.value},
              ]));
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormGrid(children: [
            Field('Name', name, autofocus: true, hint: 'Christmas Radiance Package'),
            Field('Package price (Rs.)', price, number: true, onChanged: (_) => set(() {})),
            DateField(label: 'Starts', value: start, onChanged: (v) => set(() => start = v ?? start)),
            DateField(label: 'Ends', value: end, allowClear: true, onChanged: (v) => set(() => end = v)),
            Field('Usage limit (empty = no limit)', limit, number: true),
            ToggleSwitch(checked: active, onChanged: (v) => set(() => active = v), content: Text(active ? 'Active' : 'Inactive')),
          ]),
          const SizedBox(height: 12),
          Field('Description', desc, lines: 2),
          const SizedBox(height: 12),
          Text('Services in this offer', style: tSection),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in services)
              ToggleButton(
                checked: picked.containsKey(s(x['id'])),
                onChanged: (on) => set(() => on ? picked[s(x['id'])] = 1 : picked.remove(s(x['id']))),
                child: Text('${x['name']} · ${rs(n(x['price']))}'),
              ),
          ]),
          const SizedBox(height: 12),
          CardBox(
            child: Column(children: [
              KV('Bought separately', rs(separate)),
              KV('Package price', rs(pr)),
              KV('Customer saves', rs(separate - pr)),
              KV('Product cost', '-${rs(cost)}'),
              KV('Commission (${numText(defRate)}%)', '-${rs(comm)}'),
              KV('Margin', rs(pr - cost - comm), strong: true),
            ]),
          ),
        ]),
      );
    }),
  );
}
