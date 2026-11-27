import 'package:fluent_ui/fluent_ui.dart';

import '../core/api.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../widgets/clever_logo_animated.dart';
import 'gate.dart';

/// Sign-in with the animated Clever Project logo (from CP POS),
/// plus "Start free trial" for a new salon.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _biz = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _showForm = false;
  bool _trial = false;
  bool _invited = false;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    for (final c in [_email, _password, _biz, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _password.text;
    setState(() {
      _error = null;
      _info = null;
    });
    if (email.isEmpty || !email.contains('@')) return setState(() => _error = 'Enter your email address.');
    if (pass.isEmpty) return setState(() => _error = 'Enter your password.');
    if (_trial || _invited) {
      if (_trial && _biz.text.trim().length < 2) return setState(() => _error = 'Enter the business name.');
      if (_name.text.trim().isEmpty) return setState(() => _error = 'Enter your name.');
      if (pass.length < 8) return setState(() => _error = 'Use a password of at least 8 characters.');
    }
    setState(() => _busy = true);
    try {
      if (_trial || _invited) {
        final r = await run(() => db.auth.signUp(email: email, password: pass, data: {
              if (_trial) 'business_name': _biz.text.trim(),
              'full_name': _name.text.trim(),
              'phone': _phone.text.trim(),
            }));
        if (r.session == null) {
          // Email confirmation is on in Supabase.
          setState(() {
            _info = 'Check your email and open the confirmation link, then sign in here.'
                '${_trial ? ' Your free trial starts at your first sign-in.' : ''}';
            _trial = false;
            _invited = false;
          });
        }
        // With a session, Gate takes over and FinishSetup creates the salon.
      } else {
        await run(() => db.auth.signInWithPassword(email: email, password: pass));
      }
    } catch (e) {
      if (mounted) setState(() => _error = toAppError(e).message);
    }
    if (mounted) setState(() => _busy = false);
  }

  void _mode(bool trial, bool invited) => setState(() {
        _trial = trial;
        _invited = invited;
        _error = null;
        _info = null;
      });

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (!email.contains('@')) return setState(() => _error = 'Type your email above first, then press "Forgot password".');
    try {
      await run(() => db.auth.resetPasswordForEmail(email));
      setState(() {
        _error = null;
        _info = 'We sent a password reset link to $email.';
      });
    } catch (e) {
      setState(() => _error = toAppError(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FluentTheme(
      data: FluentThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: LoginColors.bg,
        accentColor: AccentColor.swatch(const {
          'darkest': Color(0xFF4C1D9E), 'darker': Color(0xFF5B24BC), 'dark': Color(0xFF6A2DD6),
          'normal': LoginColors.purple, 'light': Color(0xFF9461F5), 'lighter': Color(0xFFA67BF7),
          'lightest': CleverColors.lilac,
        }),
      ),
      child: ColoredBox(
        color: LoginColors.bg,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CleverLogoAnimated(
                  size: 88,
                  onIntroDone: () {
                    if (mounted) setState(() => _showForm = true);
                  },
                ),
                const SizedBox(height: 40),
                AnimatedOpacity(
                  opacity: _showForm ? 1 : 0,
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOut,
                  child: AnimatedSlide(
                    offset: _showForm ? Offset.zero : const Offset(0, 0.06),
                    duration: const Duration(milliseconds: 450),
                    curve: Curves.easeOutCubic,
                    child: IgnorePointer(ignoring: !_showForm, child: _form()),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text(AppConfig.appName,
          textAlign: TextAlign.center,
          style: TextStyle(color: LoginColors.ink, fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
      const SizedBox(height: 6),
      Text(_trial ? 'Start a free trial for your salon' : _invited ? 'Create the login your salon invited' : 'Sign in to your POS',
          textAlign: TextAlign.center, style: const TextStyle(color: LoginColors.muted, fontSize: 14)),
      const SizedBox(height: 24),
      if (_trial) ...[
        LoginBox(controller: _biz, hint: 'Business name', icon: FluentIcons.home, enabled: !_busy),
        const SizedBox(height: 12),
      ],
      if (_trial || _invited) ...[
        LoginBox(controller: _name, hint: 'Your name', icon: FluentIcons.contact, enabled: !_busy),
        const SizedBox(height: 12),
        LoginBox(controller: _phone, hint: 'Phone', icon: FluentIcons.phone, enabled: !_busy),
        const SizedBox(height: 12),
      ],
      LoginBox(controller: _email, hint: 'Email', icon: FluentIcons.mail, enabled: !_busy, onSubmit: _submit),
      const SizedBox(height: 12),
      LoginBox(
        controller: _password,
        hint: _trial || _invited ? 'Choose a password (8+ characters)' : 'Password',
        icon: FluentIcons.lock,
        obscure: !_showPassword,
        enabled: !_busy,
        onSubmit: _submit,
        suffix: IconButton(
          icon: Icon(_showPassword ? FluentIcons.hide3 : FluentIcons.view, size: 16, color: LoginColors.muted),
          onPressed: () => setState(() => _showPassword = !_showPassword),
        ),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: const TextStyle(color: Color(0xFFFF999D))),
      ],
      if (_info != null) ...[
        const SizedBox(height: 12),
        Text(_info!, style: const TextStyle(color: LoginColors.lime)),
      ],
      const SizedBox(height: 22),
      SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: _busy ? null : _submit,
          style: ButtonStyle(
            backgroundColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.disabled)
                ? LoginColors.purple.withValues(alpha: 0.5)
                : st.contains(WidgetState.hovered)
                    ? const Color(0xFF8B50F0)
                    : LoginColors.purple),
            foregroundColor: const WidgetStatePropertyAll(Color(0xFFFFFFFF)),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
          ),
          child: _busy
              ? const SizedBox(width: 20, height: 20, child: ProgressRing(strokeWidth: 2.5, activeColor: LoginColors.lime))
              : Text(_trial ? 'Start free trial' : _invited ? 'Create login' : 'Sign in', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
      ),
      const SizedBox(height: 14),
      if (_trial || _invited)
        HyperlinkButton(onPressed: _busy ? null : () => _mode(false, false), child: const Text('I already have a login. Sign in'))
      else ...[
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          HyperlinkButton(onPressed: _busy ? null : () => _mode(true, false), child: const Text('New salon? Start free trial')),
          HyperlinkButton(onPressed: _busy ? null : _forgot, child: const Text('Forgot password')),
        ]),
        HyperlinkButton(onPressed: _busy ? null : () => _mode(false, true), child: const Text('Invited by your salon? Create your login')),
      ],
      const SizedBox(height: 8),
      const Text('Each staff member has their own login',
          textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF8D86A0), fontSize: 12)),
      const SizedBox(height: 18),
      const PoweredBy(),
    ]);
  }
}

class LoginBox extends StatelessWidget {
  const LoginBox({super.key, required this.controller, required this.hint, required this.icon, this.obscure = false, this.enabled = true, this.onSubmit, this.suffix});
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure, enabled;
  final VoidCallback? onSubmit;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return TextBox(
      controller: controller,
      placeholder: hint,
      obscureText: obscure,
      enabled: enabled,
      style: const TextStyle(color: LoginColors.ink),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: WidgetStatePropertyAll(BoxDecoration(
        color: LoginColors.field,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: LoginColors.line),
      )),
      prefix: Padding(padding: const EdgeInsets.only(left: 10), child: Icon(icon, size: 16, color: LoginColors.muted)),
      suffix: suffix,
      onSubmitted: onSubmit == null ? null : (_) => onSubmit!(),
    );
  }
}
