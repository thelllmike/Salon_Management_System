import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../widgets/common.dart';
import 'customers.dart' show searchCustomers;
import 'staff.dart' show Tabs;

const occasions = {
  'confirmation': 'Booking confirmation', 'reminder': 'Reminder', 'promotion': 'New promotion',
  'birthday': 'Birthday', 'aftercare': 'Aftercare', 'return': 'Return reminder',
};

/// Templates, queue and history. Sending through a WhatsApp/SMS provider is
/// connected later; until then staff copy the text and mark it sent.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  int _tab = 0;
  final int _v = 0; // bump via setState when a full reload is wanted

  Future<(List<Json>, List<Json>)> _load() => run(() async {
        final r = await Future.wait([
          db.from('messages').select('*,customers(full_name,phone)').order('created_at', ascending: false).limit(200),
          db.from('message_templates').select().order('occasion'),
        ]);
        return (rows(r[0]), rows(r[1]));
      });

  @override
  Widget build(BuildContext context) {
    return Loader<(List<Json>, List<Json>)>(
      key: ValueKey(_v),
      load: _load,
      builder: (context, d, reload) {
        final (msgs, templates) = d;
        return PageFrame(
          title: 'Messages',
          actions: [
            Tabs(tabs: const ['Queue and history', 'Templates'], value: _tab, onChanged: (i) => setState(() => _tab = i)),
            if (_tab == 0) ...[
              Button(onPressed: () async { if (await _birthdays(context, templates)) reload(); }, child: const Text('Queue birthday wishes')),
              FilledButton(onPressed: () async { if (await _compose(context, templates)) reload(); }, child: const Text('New message')),
            ] else
              FilledButton(onPressed: () async { if (await _editTemplate(context)) reload(); }, child: const Text('New template')),
          ],
          child: _tab == 1
              ? SimpleTable(
                  columns: const [Col('Occasion', flex: 2), Col('Channel'), Col('Text', flex: 5), Col('Approved', width: 100)],
                  rows: [
                    for (final t in templates)
                      [Text(occasions[t['occasion']] ?? s(t['occasion'])), Text(title(s(t['channel']))), Text(s(t['body']), maxLines: 2, overflow: TextOverflow.ellipsis), StatusChip(t['approved'] == true ? 'approved' : 'draft', label: t['approved'] == true ? 'Approved' : 'Draft')],
                  ],
                  onTap: (i) async { if (await _editTemplate(context, templates[i])) reload(); },
                )
              : SimpleTable(
                  empty: 'No messages yet.',
                  columns: const [Col('Date', flex: 2), Col('Customer', flex: 2), Col('Message', flex: 5), Col('Status', width: 90), Col('', width: 170)],
                  rows: [
                    for (final m in msgs)
                      [
                        Text('${fDate(salonTime(m['created_at']))} ${hm(salonTime(m['created_at']))}'),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s((m['customers'] as Map?)?['full_name'])), Text(s((m['customers'] as Map?)?['phone']), style: tCaption)]),
                        Text(s(m['body']), maxLines: 2, overflow: TextOverflow.ellipsis),
                        StatusChip(s(m['status'])),
                        Wrap(spacing: 6, children: [
                          Button(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: s(m['body'])));
                              toast(context, 'Message copied. Paste it into WhatsApp or SMS.');
                            },
                            child: const Text('Copy'),
                          ),
                          if (m['status'] == 'queued')
                            Button(
                              onPressed: () async {
                                if (await attempt(context, () => run(() => db.from('messages').update({'status': 'sent', 'sent_at': DateTime.now().toUtc().toIso8601String()}).eq('id', m['id'])))) reload();
                              },
                              child: const Text('Mark sent'),
                            ),
                        ]),
                      ],
                  ],
                ),
        );
      },
    );
  }
}

String fill(String body, Json customer) => body
    .replaceAll('{name}', s(customer['full_name']).split(' ').first)
    .replaceAll('{salon}', Session.instance.businessName);

Future<bool> _editTemplate(BuildContext context, [Json? t]) {
  final body = TextEditingController(text: s(t?['body']));
  String occ = s(t?['occasion'] ?? 'promotion');
  String channel = s(t?['channel'] ?? 'whatsapp');
  bool approved = t?['approved'] == true;
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) => FormDialog(
          title: t == null ? 'New template' : 'Edit template',
          onSave: () async {
            if (body.text.trim().isEmpty) throw AppError('Write the message text.');
            if ((occ == 'promotion' || occ == 'birthday') && !body.text.toUpperCase().contains('STOP')) {
              throw AppError('Promotional messages must include an opt-out line, for example "Reply STOP to opt out."');
            }
            final data = {'occasion': occ, 'channel': channel, 'body': body.text.trim(), 'approved': approved};
            t == null ? await run(() => db.from('message_templates').insert(data)) : await run(() => db.from('message_templates').update(data).eq('id', t['id']));
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FormGrid(children: [
              Pick<String>(label: 'Occasion', value: occ, items: occasions, onChanged: (v) => set(() => occ = v ?? occ)),
              Pick<String>(label: 'Channel', value: channel, items: const {'whatsapp': 'WhatsApp', 'sms': 'SMS'}, onChanged: (v) => set(() => channel = v ?? channel)),
            ]),
            const SizedBox(height: 12),
            Field('Text. Use {name}, {salon}, {date}, {time}', body, lines: 4),
            const SizedBox(height: 12),
            Checkbox(checked: approved, onChanged: (v) => set(() => approved = v ?? false), content: const Text('Approved for use')),
          ]),
        )),
  );
}

Future<bool> _compose(BuildContext context, List<Json> templates) async {
  final approved = templates.where((t) => t['approved'] == true).toList();
  if (approved.isEmpty) {
    toast(context, 'Approve a template first (Templates tab).', error: true);
    return false;
  }
  final q = TextEditingController();
  Json? tpl = approved.first;
  List<Json> found = [];
  final picked = <String, Json>{};
  return openForm(
    context,
    StatefulBuilder(builder: (context, set) {
      final promo = tpl?['occasion'] == 'promotion' || tpl?['occasion'] == 'birthday';
      return FormDialog(
        width: 640,
        title: 'New message',
        saveLabel: 'Queue ${picked.length} message${picked.length == 1 ? '' : 's'}',
        onSave: () async {
          if (picked.isEmpty) throw AppError('Choose at least one customer.');
          final to = promo ? picked.values.where((c) => c['marketing_consent'] == true).toList() : picked.values.toList();
          if (to.isEmpty) throw AppError('None of these customers agreed to offers. Offers go only to customers who agreed.');
          await run(() => db.from('messages').insert([
                for (final c in to) {'customer_id': c['id'], 'template_id': tpl!['id'], 'channel': tpl!['channel'], 'body': fill(s(tpl!['body']), c)},
              ]));
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Pick<String>(
            label: 'Template',
            value: s(tpl?['id']),
            items: {for (final t in approved) s(t['id']): '${occasions[t['occasion']]} · ${t['channel']}'},
            onChanged: (v) => set(() => tpl = approved.firstWhere((t) => t['id'] == v)),
          ),
          const SizedBox(height: 8),
          Text(s(tpl?['body']), style: tCaption),
          const SizedBox(height: 12),
          InfoLabel(
            label: 'Find customers',
            child: TextBox(
              controller: q,
              placeholder: 'Name or phone, then Enter',
              onSubmitted: (v) async {
                try {
                  final r = await searchCustomers(v, limit: 20);
                  set(() => found = r);
                } catch (e) {
                  if (context.mounted) toast(context, toAppError(e).message, error: true);
                }
              },
            ),
          ),
          for (final c in found)
            Checkbox(
              checked: picked.containsKey(s(c['id'])),
              onChanged: (v) => set(() => v == true ? picked[s(c['id'])] = c : picked.remove(s(c['id']))),
              content: Text('${c['full_name']} · ${c['phone']}${promo && c['marketing_consent'] != true ? ' (no offers consent: will be skipped)' : ''}'),
            ),
        ]),
      );
    }),
  );
}

Future<bool> _birthdays(BuildContext context, List<Json> templates) async {
  final tpl = templates.where((t) => t['occasion'] == 'birthday' && t['approved'] == true).firstOrNull;
  if (tpl == null) {
    toast(context, 'Approve a birthday template first.', error: true);
    return false;
  }
  final today = salonToday();
  final all = rows(await run(() => db.from('customers').select('id,full_name,birthday').eq('marketing_consent', true).not('birthday', 'is', null)));
  final list = all.where((c) {
    final b = DateTime.parse(s(c['birthday']));
    return b.month == today.month && b.day == today.day;
  }).toList();
  if (!context.mounted) return false;
  if (list.isEmpty) {
    toast(context, 'No consenting customers have a birthday today.');
    return false;
  }
  if (!await confirm(context, 'Birthday wishes', 'Queue birthday messages for ${list.map((c) => c['full_name']).join(', ')}?', action: 'Queue messages')) return false;
  if (!context.mounted) return false;
  return attempt(context, () => run(() => db.from('messages').insert([
        for (final c in list) {'customer_id': c['id'], 'template_id': tpl['id'], 'channel': tpl['channel'], 'body': fill(s(tpl['body']), c)},
      ])), success: '${list.length} birthday messages queued.');
}
