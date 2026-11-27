import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';

class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});
  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  int _v = 0;

  Future<(List<Json>, List<Json>, double)> _load() => run(() async {
        final r = await Future.wait([
          db.from('services').select('*,service_categories(name),service_products(product_id,expected_qty,products(name,avg_cost,usage_unit))').order('name'),
          db.from('service_categories').select('id,name').order('name'),
        ]);
        return (rows(r[0]), rows(r[1]), n(Session.instance.business['commission_default']));
      });

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Json>, List<Json>, double)>(
      key: ValueKey(_v),
      load: _load,
      builder: (context, d, reload) {
        final (list, cats, defRate) = d;
        return PageFrame(
          title: 'Services and costing',
          actions: [
            Button(
              onPressed: () async {
                final name = await askText(context, 'New category', 'Category name', action: 'Add category');
                if (name == null || !context.mounted) return;
                if (await attempt(context, () => run(() => db.from('service_categories').insert({'name': name})), success: 'Category added.')) reload();
              },
              child: const Text('Add category'),
            ),
            FilledButton(onPressed: () async { if (await editService(context, cats)) setState(() => _v++); }, child: const Text('Add service')),
          ],
          child: SimpleTable(
            empty: 'No services yet. Add your price list.',
            columns: const [
              Col('Service', flex: 3), Col('Category', flex: 2), Col('Minutes', numeric: true), Col('Price', numeric: true),
              Col('Product cost', numeric: true), Col('Commission', numeric: true), Col('Gross profit', numeric: true), Col('Status', width: 90),
            ],
            rows: [
              for (final x in list)
                () {
                  final c = costOf(x, defRate);
                  return <Widget>[
                    Text(s(x['name'])),
                    Text(s((x['service_categories'] as Map?)?['name'])),
                    Text('${x['minutes']}'),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(rs(n(x['price']))),
                      if (x['promo_price'] != null) Text('Promo ${rs(n(x['promo_price']))}', style: TextStyle(fontSize: 12, color: pal.accent)),
                    ]),
                    Text(rs(c.cost)),
                    Text(rs(c.commission)),
                    Text(rs(c.profit), style: TextStyle(color: c.profit < 0 ? pal.error : pal.ink, fontWeight: FontWeight.w600)),
                    StatusChip(x['active'] == true ? 'active' : 'inactive'),
                  ];
                }(),
            ],
            onTap: (i) async {
              if (await editService(context, cats, list[i])) reload();
            },
          ),
        );
      },
    );
  }
}

class Costing {
  Costing(this.cost, this.commission, this.profit);
  final double cost, commission, profit;
}

/// Product recipe cost + other cost; commission at the service or salon rate.
Costing costOf(Json x, double defaultRate) {
  double cost = n(x['other_cost']);
  for (final r in rows(x['service_products'])) {
    cost += n(r['expected_qty']) * n((r['products'] as Map?)?['avg_cost']);
  }
  final price = n(x['price']);
  final comm = price * (x['commission_rate'] == null ? defaultRate : n(x['commission_rate'])) / 100;
  return Costing(cost, comm, price - cost - comm);
}

Future<bool> editService(BuildContext context, List<Json> cats, [Json? x]) async {
  List<Json> products = const [];
  try {
    products = rows(await run(() => db.from('products').select('id,name,avg_cost,usage_unit').eq('active', true).order('name')));
  } catch (e) {
    if (context.mounted) toast(context, toAppError(e).message, error: true);
    return false;
  }
  if (!context.mounted) return false;
  final defRate = n(Session.instance.business['commission_default']);
  final name = TextEditingController(text: s(x?['name']));
  final desc = TextEditingController(text: s(x?['description']));
  final price = TextEditingController(text: numText(x?['price']));
  final promo = TextEditingController(text: numText(x?['promo_price']));
  final minutes = TextEditingController(text: s(x?['minutes'] ?? 60));
  final other = TextEditingController(text: numText(x?['other_cost']));
  final rate = TextEditingController(text: numText(x?['commission_rate']));
  String? cat = x?['category_id'] as String?;
  DateTime? promoFrom = x?['promo_from'] == null ? null : DateTime.parse(s(x!['promo_from']));
  DateTime? promoTo = x?['promo_to'] == null ? null : DateTime.parse(s(x!['promo_to']));
  bool active = x?['active'] != false;
  final recipe = [
    for (final r in rows(x?['service_products'])) (id: s(r['product_id']), qty: TextEditingController(text: numText(r['expected_qty']))),
  ];
  final prodById = {for (final p in products) s(p['id']): p};

  final ok = await openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      double cost = numOr0(other.text);
      for (final r in recipe) {
        cost += numOr0(r.qty.text) * n(prodById[r.id]?['avg_cost']);
      }
      final p = numOr0(price.text);
      final comm = p * (numOrNull(rate.text) ?? defRate) / 100;
      return FormDialog(
        width: 760,
        title: x == null ? 'Add service' : 'Edit ${x['name']}',
        onSave: () async {
          if (name.text.trim().isEmpty) throw AppError('Enter the service name.');
          if ((int.tryParse(minutes.text) ?? 0) <= 0) throw AppError('Enter the duration in minutes.');
          if (recipe.any((r) => !prodById.containsKey(r.id))) throw AppError('Choose a product on every recipe line.');
          final data = {
            'name': name.text.trim(),
            'description': desc.text.trim(),
            'category_id': cat,
            'price': numOr0(price.text),
            'promo_price': numOrNull(promo.text),
            'promo_from': promoFrom == null ? null : isoDate(promoFrom!),
            'promo_to': promoTo == null ? null : isoDate(promoTo!),
            'minutes': int.parse(minutes.text),
            'other_cost': numOr0(other.text),
            'commission_rate': numOrNull(rate.text),
            'active': active,
          };
          final id = x == null
              ? s((await run(() => db.from('services').insert(data).select('id').single()))['id'])
              : s(x['id']);
          if (x != null) await run(() => db.from('services').update(data).eq('id', id));
          await run(() => db.from('service_products').delete().eq('service_id', id));
          final lines = {for (final r in recipe) if (numOr0(r.qty.text) > 0) r.id: numOr0(r.qty.text)};
          if (lines.isNotEmpty) {
            await run(() => db.from('service_products').insert([
                  for (final e in lines.entries) {'service_id': id, 'product_id': e.key, 'expected_qty': e.value},
                ]));
          }
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FormGrid(perRow: 3, children: [
            Field('Service name', name, autofocus: true),
            Pick<String>(label: 'Category', value: cat, items: {for (final c in cats) s(c['id']): s(c['name'])}, onChanged: (v) => set(() => cat = v)),
            Field('Minutes', minutes, number: true),
            Field('Standard price (Rs.)', price, number: true, onChanged: (_) => set(() {})),
            Field('Commission % (empty = staff or salon default ${numText(defRate)}%)', rate, number: true, onChanged: (_) => set(() {})),
            Field('Other direct cost (Rs.)', other, number: true, onChanged: (_) => set(() {})),
            Field('Promotional price (Rs.)', promo, number: true),
            DateField(label: 'Promo from', value: promoFrom, allowClear: true, onChanged: (v) => set(() => promoFrom = v)),
            DateField(label: 'Promo to', value: promoTo, allowClear: true, onChanged: (v) => set(() => promoTo = v)),
          ]),
          const SizedBox(height: 12),
          Field('Description', desc, lines: 2),
          const SizedBox(height: 16),
          Text('Product recipe (expected use per service)', style: tSection),
          const SizedBox(height: 8),
          for (final (i, r) in recipe.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(
                  flex: 3,
                  child: ComboBox<String>(
                    isExpanded: true,
                    value: prodById.containsKey(r.id) ? r.id : null,
                    placeholder: const Text('Product'),
                    items: [for (final p in products) ComboBoxItem(value: s(p['id']), child: Text('${p['name']} · ${rs(n(p['avg_cost']))}/${p['usage_unit']}'))],
                    onChanged: (v) => set(() => recipe[i] = (id: v ?? '', qty: r.qty)),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 90, child: TextBox(controller: r.qty, placeholder: 'Qty', inputFormatters: moneyInput, onChanged: (_) => set(() {}))),
                const SizedBox(width: 6),
                SizedBox(width: 90, child: Text(rs(numOr0(r.qty.text) * n(prodById[r.id]?['avg_cost'])), textAlign: TextAlign.right)),
                IconButton(icon: const Icon(FluentIcons.delete, size: 12), onPressed: () => set(() => recipe.removeAt(i))),
              ]),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: Button(
              onPressed: products.isEmpty ? null : () => set(() => recipe.add((id: '', qty: TextEditingController()))),
              child: Text(products.isEmpty ? 'Add products in Stock first' : 'Add product'),
            ),
          ),
          const SizedBox(height: 12),
          CardBox(
            child: Column(children: [
              KV('Price', rs(p)),
              KV('Product and other cost', '-${rs(cost)}'),
              KV('Commission', '-${rs(comm)}'),
              KV('Gross profit', rs(p - cost - comm), strong: true),
            ]),
          ),
          const SizedBox(height: 12),
          ToggleSwitch(checked: active, onChanged: (v) => set(() => active = v), content: Text(active ? 'Active (can be booked)' : 'Inactive')),
        ]),
      );
    }),
  );
  return ok;
}
