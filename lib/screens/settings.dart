import 'package:fluent_ui/fluent_ui.dart';
import 'package:file_selector/file_selector.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/logo.dart';
import '../core/offline/sync.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/sync_status.dart';
import 'staff.dart' show Tabs;

const roleNames = {'owner': 'Owner', 'manager': 'Manager', 'receptionist': 'Receptionist', 'staff': 'Hairdresser / Therapist'};

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'Settings',
      actions: [Tabs(tabs: const ['Salon', 'Users and logins', 'Activity log', 'This computer'], value: _tab, onChanged: (i) => setState(() => _tab = i))],
      child: switch (_tab) {
        0 => const _Salon(),
        1 => const _Users(),
        2 => const _Audit(),
        _ => const _Device(),
      },
    );
  }
}

class _Salon extends StatefulWidget {
  const _Salon();
  @override
  State<_Salon> createState() => _SalonState();
}

class _SalonState extends State<_Salon> {
  final b = Session.instance.business;
  late final name = TextEditingController(text: s(b['name']));
  late final phone = TextEditingController(text: s(b['phone']));
  late final address = TextEditingController(text: s(b['address']));
  late final email = TextEditingController(text: s(b['email']));
  late final footer = TextEditingController(text: s(b['receipt_footer']));
  late final rate = TextEditingController(text: numText(b['commission_default']));
  late final starts = TextEditingController(text: s(b['work_starts']).padRight(5).substring(0, 5));
  late final ends = TextEditingController(text: s(b['work_ends']).padRight(5).substring(0, 5));
  bool _busy = false;

  Future<void> _setLogo(String? b64) async {
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () async {
        try {
          await run(() => db.from('businesses').update({'logo': b64}).eq('id', b['id']));
        } on AppError catch (e) {
          if (e.message.contains("'logo'")) {
            throw AppError('The logo is not set up on the server yet. Run supabase/06_salon_logo.sql in the Supabase SQL Editor once, then try again.');
          }
          rethrow;
        }
      },
      success: b64 == null ? 'Logo removed.' : 'Logo saved. It now prints on bills.',
    );
    if (ok) await Session.instance.refreshQuietly();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pickLogo() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'Pictures', extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp']),
    ]);
    if (f == null) return;
    try {
      await _setLogo(await logoForSaving(await f.readAsBytes()));
    } catch (e) {
      if (mounted) toast(context, 'That picture could not be used. Choose a PNG or JPG file.', error: true);
    }
  }

  @override
  void dispose() {
    for (final c in [name, phone, address, email, footer, rate, starts, ends]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final t = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    if (name.text.trim().isEmpty) return toast(context, 'Enter the salon name.', error: true);
    if (!t.hasMatch(starts.text.trim()) || !t.hasMatch(ends.text.trim())) return toast(context, 'Enter work hours as HH:MM, for example 09:00.', error: true);
    setState(() => _busy = true);
    final ok = await attempt(
      context,
      () => run(() => db.from('businesses').update({
            'name': name.text.trim(), 'phone': phone.text.trim(), 'address': address.text.trim(), 'email': email.text.trim(),
            'receipt_footer': footer.text.trim(), 'commission_default': numOr0(rate.text),
            'work_starts': starts.text.trim(), 'work_ends': ends.text.trim(),
          }).eq('id', b['id'])),
      success: 'Salon details saved.',
    );
    if (ok) await Session.instance.refreshQuietly();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final sess = Session.instance;
    return TwoCols(
      left: CardBox(
        title: 'Salon details (printed on bills)',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InfoLabel(
            label: 'Salon logo',
            child: Row(children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: pal.subtle, borderRadius: BorderRadius.circular(8), border: Border.all(color: pal.line)),
                padding: const EdgeInsets.all(6),
                child: salonLogo() == null
                    ? Icon(FluentIcons.photo2, color: pal.inkMuted)
                    : Image.memory(salonLogo()!, fit: BoxFit.contain, gaplessPlayback: true),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Button(onPressed: _busy ? null : _pickLogo, child: Text(salonLogo() == null ? 'Choose logo…' : 'Change logo…')),
                  if (salonLogo() != null) Button(onPressed: _busy ? null : () => _setLogo(null), child: const Text('Remove')),
                  Text('Printed at the top of bills and bill PDFs. A square PNG works best.', style: tCaption),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          FormGrid(children: [
            Field('Salon name', name),
            Field('Phone', phone),
            Field('Address', address, lines: 2),
            Field('Email', email),
            Field('Bill footer', footer, lines: 2),
            Field('Default commission %', rate, number: true),
            Field('Work starts (late after 10 min)', starts, hint: '09:00'),
            Field('Work ends (overtime after)', ends, hint: '18:00'),
          ]),
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerRight, child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save changes'))),
        ]),
      ),
      right: CardBox(
        title: 'Licence',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Text('Status  ', style: tCaption), StatusChip(sess.license)]),
          const SizedBox(height: 8),
          if (sess.license == 'trial') KV('Trial ends', dateOrNull(sess.business['trial_ends_at']) ?? ''),
          if (sess.license == 'active' && sess.business['paid_until'] != null) KV('Paid until', dateOrNull(sess.business['paid_until']) ?? ''),
          if (sess.daysLeft != null) KV('Days left', '${sess.daysLeft}'),
          const SizedBox(height: 12),
          Text('${AppConfig.appName} v${AppConfig.appVersion}', style: tStrong),
          Text('${AppConfig.poweredBy} · ${AppConfig.website}', style: tCaption),
          if (AppConfig.supportPhone.isNotEmpty) Text('Support ${AppConfig.supportPhone}', style: tCaption),
        ]),
      ),
    );
  }
}

class _Users extends StatefulWidget {
  const _Users();
  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  int _v = 0;

  Future<(List<Json>, List<Json>, List<Json>)> _load() => run(() async {
        final r = await Future.wait([
          db.from('profiles').select('*,employees(full_name)').order('created_at'),
          db.from('invites').select().order('created_at'),
          db.from('employees').select('id,full_name').eq('status', 'active').order('full_name'),
        ]);
        return (rows(r[0]), rows(r[1]), rows(r[2]));
      });

  Future<void> _invite(List<Json> staff) async {
    final email = TextEditingController();
    final name = TextEditingController();
    String role = 'receptionist';
    String? emp;
    final ok = await openForm(
      context,
      StatefulBuilder(builder: (context, set) => FormDialog(
            title: 'Invite a login',
            saveLabel: 'Save invite',
            onSave: () async {
              if (!email.text.contains('@')) throw AppError('Enter the person\'s email address.');
              if (name.text.trim().isEmpty) throw AppError('Enter their name.');
              await run(() => db.from('invites').insert({
                    'business_id': Session.instance.business['id'],
                    'email': email.text.trim().toLowerCase(), 'full_name': name.text.trim(), 'role': role, 'employee_id': emp,
                  }));
            },
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              FormGrid(children: [
                Field('Email', email, autofocus: true),
                Field('Name', name),
                Pick<String>(label: 'Role', value: role, items: Map.of(roleNames)..remove('owner'), onChanged: (v) => set(() => role = v ?? role)),
                Pick<String>(label: 'Linked staff record (optional)', value: emp, items: {for (final e in staff) s(e['id']): s(e['full_name'])}, onChanged: (v) => set(() => emp = v)),
              ]),
              const SizedBox(height: 12),
              Text('Next: ask them to open ${AppConfig.appName}, choose "Invited by your salon? Create your login" and use this same email. '
                  'Their login joins your salon automatically with this role.',
                  style: tCaption),
            ]),
          )),
    );
    if (ok) setState(() => _v++);
  }

  @override
  Widget build(BuildContext context) {
    final me = db.auth.currentUser?.id;
    return Loader<(List<Json>, List<Json>, List<Json>)>(
      key: ValueKey(_v),
      load: _load,
      builder: (context, d, reload) {
        final (users, invites, staff) = d;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('One login per person. No shared passwords.', style: tCaption)),
            FilledButton(onPressed: () => _invite(staff), child: const Text('Invite a login')),
          ]),
          const SizedBox(height: 12),
          SimpleTable(
            columns: const [Col('Name', flex: 2), Col('Email', flex: 3), Col('Role', flex: 2), Col('Staff record', flex: 2), Col('Status', width: 90), Col('', width: 230)],
            rows: [
              for (final u in users)
                [
                  Text(s(u['full_name'])),
                  Text(s(u['email'])),
                  u['role'] == 'owner' || u['id'] == me
                      ? Text(roleNames[u['role']] ?? s(u['role']))
                      : ComboBox<String>(
                          value: s(u['role']),
                          items: [for (final r in roleNames.entries.where((e) => e.key != 'owner')) ComboBoxItem(value: r.key, child: Text(r.value))],
                          onChanged: (v) async {
                            if (await attempt(context, () => run(() => db.from('profiles').update({'role': v}).eq('id', u['id'])), success: 'Role changed.')) reload();
                          },
                        ),
                  u['role'] == 'owner'
                      ? const Text('')
                      : ComboBox<String>(
                          value: u['employee_id'] as String?,
                          placeholder: const Text('None'),
                          items: [for (final e in staff) ComboBoxItem(value: s(e['id']), child: Text(s(e['full_name'])))],
                          onChanged: (v) async {
                            if (await attempt(context, () => run(() => db.from('profiles').update({'employee_id': v}).eq('id', u['id'])))) reload();
                          },
                        ),
                  StatusChip(u['active'] == true ? 'active' : 'blocked', label: u['active'] == true ? 'Active' : 'Blocked'),
                  if (u['role'] == 'owner' || u['id'] == me)
                    const SizedBox()
                  else
                    Button(
                      onPressed: () async {
                        final on = u['active'] != true;
                        if (!on && !await confirm(context, 'Block login', 'Block ${u['full_name']}? They will not be able to use the app.', action: 'Block', danger: true)) return;
                        if (!context.mounted) return;
                        if (await attempt(context, () => run(() => db.from('profiles').update({'active': on}).eq('id', u['id'])), success: on ? 'Login turned on.' : 'Login blocked.')) reload();
                      },
                      child: Text(u['active'] == true ? 'Block login' : 'Unblock login'),
                    ),
                ],
            ],
          ),
          if (invites.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Waiting for sign-up', style: tSection),
            const SizedBox(height: 8),
            SimpleTable(
              columns: const [Col('Name', flex: 2), Col('Email', flex: 3), Col('Role', flex: 2), Col('', width: 120)],
              rows: [
                for (final i in invites)
                  [
                    Text(s(i['full_name'])),
                    Text(s(i['email'])),
                    Text(roleNames[i['role']] ?? s(i['role'])),
                    Button(
                      onPressed: () async { if (await attempt(context, () => run(() => db.from('invites').delete().eq('id', i['id'])))) reload(); },
                      child: const Text('Cancel invite'),
                    ),
                  ],
              ],
            ),
          ],
        ]);
      },
    );
  }
}

class _Audit extends StatelessWidget {
  const _Audit();
  @override
  Widget build(BuildContext context) {
    return Loader<(List<Json>, Map<String, String>)>(
      load: () => run(() async {
        final r = await Future.wait([
          db.from('audit_log').select('id,user_id,action,table_name,record_id,at').order('at', ascending: false).limit(200),
          db.from('profiles').select('id,full_name'),
        ]);
        return (rows(r[0]), {for (final p in rows(r[1])) s(p['id']): s(p['full_name'])});
      }),
      builder: (context, d, _) {
        final (log, names) = d;
        return SimpleTable(
          empty: 'No activity yet.',
          columns: const [Col('When', flex: 2), Col('Who', flex: 2), Col('Action'), Col('Record', flex: 2)],
          rows: [
            for (final l in log)
              [
                Text('${fDate(salonTime(l['at']))} ${hm(salonTime(l['at']))}'),
                Text(names[l['user_id']] ?? 'System'),
                Text(title(s(l['action']))),
                Text(title(s(l['table_name']))),
              ],
          ],
        );
      },
    );
  }
}

class _Device extends StatelessWidget {
  const _Device();
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CardBox(title: 'Offline and sync', child: SyncPanel()),
      const SizedBox(height: 16),
      CardBox(
        title: 'This computer',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Theme', style: tStrong),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final t in const {'light': 'Light', 'dark': 'Dark', 'plum': 'Plum night'}.entries)
            ToggleButton(checked: AppTheme.themeName.value == t.key, onChanged: (_) => AppTheme.set(t.key), child: Text(t.value)),
        ]),
        const SizedBox(height: 20),
        Text('Clear storage', style: tStrong),
        const SizedBox(height: 4),
        Text('Removes the saved login, settings and offline copy from this computer only. Salon data in the database is not touched.', style: tCaption),
        const SizedBox(height: 8),
        Button(
          onPressed: () async {
            final w = Sync.instance.waiting + Sync.instance.failed;
            if (w > 0) {
              return toast(context, '$w change${w == 1 ? ' has' : 's have'} not been sent to the server yet. Sync them (or discard them) first.', error: true);
            }
            if (!await confirm(context, 'Clear storage', 'Sign out and clear saved settings on this computer?', action: 'Clear and sign out', danger: true)) return;
            await Sync.instance.clearAll();
            await db.auth.signOut();
            final prefs = await SharedPreferences.getInstance();
            await prefs.clear();
            await prefs.setInt('cp_storage_version', AppConfig.storageVersion);
            AppTheme.themeName.value = 'light';
          },
          child: const Text('Clear storage on this computer'),
        ),
        ]),
      ),
    ]);
  }
}
