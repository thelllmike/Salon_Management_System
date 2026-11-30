import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent, AuthState;

import '../core/api.dart';
import '../core/config.dart';
import '../core/format.dart';
import '../core/offline/sync.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/clever_logo_animated.dart';
import 'login.dart';
import 'shell.dart';

/// Decides what to show: login, account problems, or the app.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  StreamSubscription<AuthState>? _sub;
  bool _signedIn = db.auth.currentSession != null;
  final _session = Session.instance;

  @override
  void initState() {
    super.initState();
    _sub = db.auth.onAuthStateChange.listen((e) {
      final now = e.session != null;
      if (e.event == AuthChangeEvent.signedOut) _session.clear();
      if (now != _signedIn) {
        setState(() => _signedIn = now);
        if (now) _session.load();
      }
    });
    if (_signedIn) _session.load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_signedIn) return const LoginScreen();
    return ListenableBuilder(
      listenable: Listenable.merge([_session, Sync.instance]),
      builder: (context, _) {
        final s = _session;
        if (Sync.instance.store.otherCopyOpen) {
          return const Notice(
            icon: FluentIcons.warning,
            title: 'Clever POS is already open',
            message: 'Another Clever POS window is already running on this computer. Use that one and close this window, '
                'so the same change is never sent twice.',
          );
        }
        if (Sync.instance.offlineTooLong) {
          return Notice(
            icon: FluentIcons.cloud_not_synced,
            title: 'Connect to the internet',
            message: 'This computer has been offline for more than ${Sync.offlineLimit.inDays} days. '
                'Connect once so the account can be checked and your changes sent. Nothing has been lost.',
            actions: [
              FilledButton(
                onPressed: () async {
                  if (await Sync.instance.probe()) {
                    await s.load();
                    await Sync.instance.syncNow();
                  }
                },
                child: const Text('Try again'),
              ),
            ],
          );
        }
        if (s.data == null) {
          if (s.error != null) {
            return Notice(
              icon: FluentIcons.error_badge,
              title: 'Could not reach the server',
              message: s.error!,
              actions: [FilledButton(onPressed: s.load, child: const Text('Try again')), const SignOutButton()],
            );
          }
          return const Notice(title: 'Loading…', busy: true);
        }
        if (!s.hasProfile) return const FinishSetup();
        if (!s.userActive) {
          return const Notice(
            icon: FluentIcons.blocked,
            title: 'This login is blocked',
            message: 'Your login has been turned off. Ask the salon owner or Clever Project to turn it back on.',
            actions: [SignOutButton()],
          );
        }
        if (s.license == 'blocked') {
          final reason = s.business['blocked_reason'];
          return Notice(
            icon: FluentIcons.blocked,
            title: 'Account blocked',
            message: 'This salon account has been blocked${reason != null && '$reason'.isNotEmpty ? ': $reason' : '.'}\n'
                'Contact Clever Project to turn it back on. Your data is safe.',
            actions: [Button(onPressed: s.load, child: const Text('Check again')), const SignOutButton()],
          );
        }
        if (s.license == 'expired') {
          return Notice(
            icon: FluentIcons.clock,
            title: 'Your free trial has ended',
            message: 'The trial for ${s.businessName} has finished. Contact Clever Project to activate the full version. '
                'Your data is kept and will be there when the account is activated.',
            actions: [Button(onPressed: s.load, child: const Text('Check again')), const SignOutButton()],
          );
        }
        return const Shell();
      },
    );
  }
}

class SignOutButton extends StatelessWidget {
  const SignOutButton({super.key});
  @override
  Widget build(BuildContext context) => Button(onPressed: () => db.auth.signOut(), child: const Text('Sign out'));
}

/// Full-screen message on the login background.
class Notice extends StatelessWidget {
  const Notice({super.key, required this.title, this.message, this.actions = const [], this.icon, this.busy = false, this.child});
  final String title;
  final String? message;
  final List<Widget> actions;
  final IconData? icon;
  final bool busy;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return FluentTheme(
      data: FluentThemeData(brightness: Brightness.dark, accentColor: Colors.purple, scaffoldBackgroundColor: LoginColors.bg),
      child: ColoredBox(
        color: LoginColors.bg,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Center(child: CleverLogoAnimated(size: 56, introDuration: Duration(milliseconds: 900))),
                const SizedBox(height: 32),
                if (busy) const Center(child: ProgressRing()),
                if (icon != null) Icon(icon, size: 28, color: LoginColors.lime),
                const SizedBox(height: 12),
                Text(title, textAlign: TextAlign.center, style: const TextStyle(color: LoginColors.ink, fontSize: 22, fontWeight: FontWeight.w700)),
                if (message != null) ...[
                  const SizedBox(height: 10),
                  Text(message!, textAlign: TextAlign.center, style: const TextStyle(color: LoginColors.muted, height: 1.5)),
                ],
                if (child != null) ...[const SizedBox(height: 20), child!],
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: actions),
                ],
                const SizedBox(height: 28),
                const PoweredBy(),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class PoweredBy extends StatelessWidget {
  const PoweredBy({super.key, this.color = const Color(0xFF6E6880)});
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
        '${AppConfig.poweredBy}  ·  v${AppConfig.appVersion}',
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: 'JetBrainsMono', color: color, fontSize: 12, letterSpacing: 1.2),
      );
}

/// Signed in but not linked to a salon yet: finish the trial sign-up.
class FinishSetup extends StatefulWidget {
  const FinishSetup({super.key});
  @override
  State<FinishSetup> createState() => _FinishSetupState();
}

class _FinishSetupState extends State<FinishSetup> {
  final _biz = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final meta = db.auth.currentUser?.userMetadata ?? const {};
    _biz.text = s(meta['business_name']);
    _name.text = s(meta['full_name']);
    _phone.text = s(meta['phone']);
    // Came from "Start free trial": create the salon straight away.
    if (_biz.text.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _biz.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await rpc<dynamic>('cp_start_trial', {
        'p_business_name': _biz.text.trim(),
        'p_phone': _phone.text.trim(),
        'p_full_name': _name.text.trim(),
      });
      await Session.instance.load();
    } catch (e) {
      if (mounted) setState(() => _error = toAppError(e).message);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final email = db.auth.currentUser?.email ?? '';
    return Notice(
      icon: FluentIcons.user_followed,
      title: 'Set up your salon',
      message: '$email is not linked to a salon yet.\nIf a salon owner invited you, ask them to check the email they entered. '
          'Or start your own free trial below.',
      actions: [
        FilledButton(onPressed: _busy ? null : _start, child: Text(_busy ? 'Starting…' : 'Start free trial')),
        const SignOutButton(),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LoginBox(controller: _biz, hint: 'Business name', icon: FluentIcons.home),
        const SizedBox(height: 10),
        LoginBox(controller: _name, hint: 'Your name', icon: FluentIcons.contact),
        const SizedBox(height: 10),
        LoginBox(controller: _phone, hint: 'Phone', icon: FluentIcons.phone),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Color(0xFFFF999D))),
        ],
      ]),
    );
  }
}

/// Trial banner shown at the top of the app.
String? trialText() {
  final s = Session.instance;
  if (s.license != 'trial') return null;
  final d = s.daysLeft ?? 0;
  final ends = s.business['trial_ends_at'];
  return 'Free trial: $d day${d == 1 ? '' : 's'} left${ends != null ? ' (ends ${fDate(salonTime(ends))})' : ''}. Contact Clever Project to activate.';
}

class SetupMissing extends StatelessWidget {
  const SetupMissing({super.key});
  @override
  Widget build(BuildContext context) => const Notice(
        icon: FluentIcons.database,
        title: 'Database not connected',
        message: 'Start the app with your Supabase keys:\n'
            'flutter run --dart-define-from-file=supabase.json\n\n'
            'See README.md for the steps.',
      );
}
