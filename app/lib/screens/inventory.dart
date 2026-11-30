import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../printing/label_printer.dart';
import '../widgets/common.dart';
import 'staff.dart' show Tabs;

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final int _v = 0; // bump via setState when a full reload is wanted
  int _tab = 0;
  bool _lowOnly = false;

  Future<(List<Json>, List<Json>)> _load() => run(() async {
        final r = await Future.wait([
          db.from('products').select('*,suppliers(name)').order('name'),
          db.from('suppliers').select().order('name'),
        ]);
        return (rows(r[0]), rows(r[1]));
      });

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Json>, List<Json>)>(
      key: ValueKey(_v),
      load: _load,
      builder: (context, d, reload) {
        final (all, suppliers) = d;
        final today = salonToday();
        final list = _lowOnly ? all.where((p) => n(p['qty_on_hand']) <= n(p['min_stock'])).toList() : all;
        final value = all.fold<double>(0, (t, p) => t + n(p['qty_on_hand']) * n(p['avg_cost']));
        return PageFrame(
          title: 'Stock',
          actions: [
            Tabs(tabs: const ['Products', 'Suppliers'], value: _tab, onChanged: (i) => setState(() => _tab = i)),
            if (_tab == 0) ...[
              ToggleButton(checked: _lowOnly, onChanged: (v) => setState(() => _lowOnly = v), child: const Text('Low stock only')),
              FilledButton(onPressed: () async { if (await editProduct(context, suppliers)) reload(); }, child: const Text('Add product')),
            ] else
              FilledButton(onPressed: () async { if (await editSupplier(context)) reload(); }, child: const Text('Add supplier')),
          ],
          child: _tab == 1
              ? SimpleTable(
                  empty: 'No suppliers yet.',
                  columns: const [Col('Supplier', flex: 2), Col('Phone', flex: 2), Col('Notes', flex: 3)],
                  rows: [for (final x in suppliers) [Text(s(x['name'])), Text(s(x['phone'])), Text(s(x['notes']), overflow: TextOverflow.ellipsis)]],
                  onTap: (i) async { if (await editSupplier(context, suppliers[i])) reload(); },
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('${all.length} products · stock value ${rs(value)} at average cost', style: tCaption),
                  const SizedBox(height: 12),
                  SimpleTable(
                    empty: _lowOnly ? 'Nothing is low. Well done.' : 'No products yet. Add the products you use and sell.',
                    columns: const [
                      Col('Product', flex: 3), Col('Brand', flex: 2), Col('On hand', numeric: true), Col('Minimum', numeric: true),
                      Col('Avg cost', numeric: true), Col('Expiry', flex: 2), Col('', width: 300),
                    ],
                    rows: [
                      for (final p in list)
                        () {
                          final low = n(p['qty_on_hand']) <= n(p['min_stock']);
                          final exp = p['expires_on'] == null ? null : DateTime.parse(s(p['expires_on']));
                          final expSoon = exp != null && exp.difference(today).inDays <= 30;
                          return <Widget>[
                            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(s(p['name'])),
                              Text([s(p['code']), s(p['category']), s((p['suppliers'] as Map?)?['name'])].where((e) => e.isNotEmpty).join(' · '), style: tCaption),
                            ]),
                            Text(s(p['brand'])),
                            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              if (low) const StatusChip('low', label: 'Low'),
                              Text('${qty(n(p['qty_on_hand']))} ${p['usage_unit']}'),
                            ]),
                            Text(qty(n(p['min_stock']))),
                            Text(rs(n(p['avg_cost']))),
                            exp == null ? const Text('–') : (expSoon ? StatusChip('expiring', label: fDate(exp)) : Text(fDate(exp))),
                            Wrap(spacing: 6, children: [
                              Button(onPressed: () async { if (await receiveStock(context, p)) reload(); }, child: const Text('Receive')),
                              Button(onPressed: () async { if (await adjustStock(context, p)) reload(); }, child: const Text('Adjust')),
                              Button(onPressed: () => showDialog(context: context, builder: (_) => _History(product: p)), child: const Text('History')),
                              Button(onPressed: () async { if (await barcodeDialog(context, p)) reload(); }, child: const Text('Barcode')),
                            ]),
                          ];
                        }(),
                    ],
                    onTap: (i) async { if (await editProduct(context, suppliers, list[i])) reload(); },
                  ),
                ]),
        );
      },
    );
  }
}

Future<bool> editSupplier(BuildContext context, [Json? x]) {
  final name = TextEditingController(text: s(x?['name']));
  final phone = TextEditingController(text: s(x?['phone']));
  final notes = TextEditingController(text: s(x?['notes']));
  return openForm(
    context,
    FormDialog(
      title: x == null ? 'Add supplier' : 'Edit supplier',
      onSave: () async {
        if (name.text.trim().isEmpty) throw AppError('Enter the supplier name.');
        final data = {'name': name.text.trim(), 'phone': phone.text.trim(), 'notes': notes.text.trim()};
        x == null
            ? await run(() => db.from('suppliers').insert(data))
            : await run(() => db.from('suppliers').update(data).eq('id', x['id']));
      },
      child: FormGrid(children: [Field('Name', name, autofocus: true), Field('Phone', phone), Field('Notes', notes, lines: 2)]),
    ),
  );
}

Future<bool> editProduct(BuildContext context, List<Json> suppliers, [Json? p]) {
  final name = TextEditingController(text: s(p?['name']));
  final brand = TextEditingController(text: s(p?['brand']));
  final cat = TextEditingController(text: s(p?['category']));
  final code = TextEditingController(text: s(p?['code']));
  final unit = TextEditingController(text: s(p?['usage_unit'] ?? 'ml'));
  final sale = TextEditingController(text: numText(p?['sale_price']));
  final min = TextEditingController(text: numText(p?['min_stock']));
  String? sup = p?['supplier_id'] as String?;
  DateTime? exp = p?['expires_on'] == null ? null : DateTime.parse(s(p!['expires_on']));
  bool active = p?['active'] != false;
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: p == null ? 'Add product' : 'Edit ${p['name']}',
          onSave: () async {
            if (name.text.trim().isEmpty) throw AppError('Enter the product name.');
            if (unit.text.trim().isEmpty) throw AppError('Enter the usage unit, for example ml, g or piece.');
            final data = {
              'name': name.text.trim(), 'brand': brand.text.trim(), 'category': cat.text.trim(), 'code': code.text.trim(),
              'usage_unit': unit.text.trim(), 'sale_price': numOr0(sale.text), 'min_stock': numOr0(min.text),
              'supplier_id': sup, 'expires_on': exp == null ? null : isoDate(exp!), 'active': active,
            };
            p == null
                ? await run(() => db.from('products').insert(data))
                : await run(() => db.from('products').update(data).eq('id', p['id']));
          },
          child: FormGrid(children: [
            Field('Product name', name, autofocus: true),
            Field('Brand', brand),
            Field('Category', cat, hint: 'Hair colour, Skin care…'),
            Field('Code or barcode', code),
            Field('Usage unit', unit, hint: 'ml, g, piece'),
            Field('Minimum stock (alert level)', min, number: true),
            Field('Selling price (Rs.)', sale, number: true),
            Pick<String>(label: 'Supplier', value: sup, items: {for (final x in suppliers) s(x['id']): s(x['name'])}, onChanged: (v) => set(() => sup = v)),
            DateField(label: 'Expiry date', value: exp, allowClear: true, onChanged: (v) => set(() => exp = v)),
            ToggleSwitch(checked: active, onChanged: (v) => set(() => active = v), content: Text(active ? 'Active' : 'Inactive')),
            if (p == null) Text('Opening stock: save, then use "Receive" to add quantity and cost.', style: tCaption),
          ]),
        )),
  );
}

Future<bool> receiveStock(BuildContext context, Json p) {
  final q = TextEditingController();
  final cost = TextEditingController();
  final ref = TextEditingController();
  DateTime? exp;
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: 'Receive ${p['name']}',
          saveLabel: 'Record purchase',
          onSave: () => rpc<dynamic>('cp_receive_stock', {
            'p_product_id': p['id'], 'p_qty': numOr0(q.text), 'p_unit_cost': numOrNull(cost.text) ?? -1,
            'p_reason': ref.text.trim(), 'p_expires_on': exp == null ? null : isoDate(exp!),
          }),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormGrid(children: [
              Field('Quantity received (${p['usage_unit']})', q, number: true, autofocus: true),
              Field('Cost per ${p['usage_unit']} (Rs.)', cost, number: true, hint: 'Pack price ÷ pack size'),
              Field('Supplier invoice no.', ref),
              DateField(label: 'Expiry date', value: exp, allowClear: true, onChanged: (v) => set(() => exp = v)),
            ]),
            const SizedBox(height: 8),
            Text('The average cost is updated: (old qty × old avg + new qty × new cost) ÷ total qty. Now ${rs(n(p['avg_cost']))} per ${p['usage_unit']}.', style: tCaption),
          ]),
        )),
  );
}

Future<bool> adjustStock(BuildContext context, Json p) {
  final q = TextEditingController();
  final reason = TextEditingController();
  String type = 'adjustment';
  const types = {'adjustment': 'Count correction (+ or −)', 'damaged': 'Damaged', 'expired': 'Expired', 'supplier_return': 'Returned to supplier', 'sale': 'Sold to customer'};
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: 'Adjust ${p['name']}',
          saveLabel: 'Save adjustment',
          onSave: () => rpc<dynamic>('cp_adjust_stock', {'p_product_id': p['id'], 'p_qty': numOr0(q.text), 'p_type': type, 'p_reason': reason.text.trim()}),
          child: FormGrid(children: [
            Pick<String>(label: 'Type', value: type, items: types, onChanged: (v) => set(() => type = v ?? type)),
            Field(type == 'adjustment' ? 'Change (${p['usage_unit']}, use − to remove)' : 'Quantity (${p['usage_unit']})', q, number: true, signed: type == 'adjustment'),
            Field('Reason', reason),
            Text('On hand now: ${qty(n(p['qty_on_hand']))} ${p['usage_unit']}', style: tCaption),
          ]),
        )),
  );
}

class _History extends StatelessWidget {
  const _History({required this.product});
  final Json product;
  @override
  Widget build(BuildContext context) {
    return ContentDialog(
      constraints: const BoxConstraints(maxWidth: 720, maxHeight: 700),
      title: Text('Stock history · ${product['name']}'),
      content: Loader<List<Json>>(
        load: () => run(() async => rows(await db.from('stock_movements').select().eq('product_id', product['id']).order('created_at', ascending: false).limit(200))),
        builder: (context, list, _) => SingleChildScrollView(
          child: SimpleTable(
            empty: 'No movements yet.',
            columns: const [Col('Date', flex: 2), Col('Type', flex: 2), Col('Qty', numeric: true), Col('Unit cost', numeric: true), Col('Note', flex: 3)],
            rows: [
              for (final m in list)
                [
                  Text('${fDate(salonTime(m['created_at']))} ${hm(salonTime(m['created_at']))}'),
                  Text(title(s(m['type']))),
                  Text('${n(m['qty']) > 0 ? '+' : ''}${qty(n(m['qty']))}', style: TextStyle(color: n(m['qty']) < 0 ? pal.error : pal.success)),
                  Text(rs(n(m['unit_cost']))),
                  Text(s(m['reason']), overflow: TextOverflow.ellipsis),
                ],
            ],
          ),
        ),
      ),
      actions: [Button(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

/// A new product code, used when a product has none yet. Digits only, so any
/// scanner and keyboard layout reads it the same way.
String newProductCode() {
  final t = DateTime.now().millisecondsSinceEpoch % 100000000;
  return '20${t.toString().padLeft(8, '0')}';
}

/// Prints barcode stickers for a product. Gives it a code first if it has none.
/// Returns true when a new code was saved.
Future<bool> barcodeDialog(BuildContext context, Json p) async {
  final hadCode = s(p['code']).trim().isNotEmpty;
  final code = TextEditingController(text: hadCode ? s(p['code']).trim() : newProductCode());
  final copies = TextEditingController(text: '1');
  var size = LabelSize.sticker50x25;
  var price = n(p['sale_price']) > 0;
  var saved = false;
  await openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: 'Barcode for ${p['name']}',
          saveLabel: 'Print labels',
          onSave: () async {
            final c = code.text.trim();
            if (c.isEmpty) throw AppError('Enter a code for the barcode.');
            if (!RegExp(r'^[\x20-\x7E]+$').hasMatch(c)) throw AppError('Use only English letters, numbers and simple symbols in the code.');
            final count = int.tryParse(copies.text.trim()) ?? 0;
            if (count < 1 || count > 500) throw AppError('Enter how many labels to print (1 to 500).');
            if (c != s(p['code']).trim()) {
              final same = await run(() => db.from('products').select('name').eq('code', c).neq('id', p['id']).limit(1));
              if (same.isNotEmpty) throw AppError('${same.first['name']} already uses the code $c.');
              await run(() => db.from('products').update({'code': c}).eq('id', p['id']));
              saved = true;
            }
            await printLabels(
              List.filled(count, LabelItem(name: s(p['name']), code: c, price: price ? n(p['sale_price']) : null)),
              size: size,
              showPrice: price,
            );
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormGrid(children: [
              Field('Code in the barcode', code, hint: 'Scan the maker\'s barcode here to reuse it'),
              Field('How many labels', copies, number: true),
              Pick<LabelSize>(
                label: 'Sticker size',
                value: size,
                items: {for (final x in LabelSize.values) x: x.label},
                onChanged: (v) => set(() => size = v ?? size),
              ),
              CheckLine(checked: price, onChanged: (v) => set(() => price = v ?? price), label: 'Show the selling price on the label'),
            ]),
            const SizedBox(height: 8),
            Text(
              hadCode
                  ? 'The barcode uses this product\'s code. Scanning it types the code, so you can find the product by scanning.'
                  : 'This product had no code, so a new one was made. It is saved to the product when you print.',
              style: tCaption,
            ),
          ]),
        )),
  );
  code.dispose();
  copies.dispose();
  return saved;
}
