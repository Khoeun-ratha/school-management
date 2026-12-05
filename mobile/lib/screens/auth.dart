import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/shell.dart';
import '../config.dart';
import '../data/models.dart';
import '../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 76});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .29),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.primary, Color(0xFF6AA5FF)]),
          boxShadow: [BoxShadow(color: C.primary.withValues(alpha: .4), blurRadius: 40, offset: const Offset(0, 16))],
        ),
        child: Icon(Icons.school_rounded, color: Colors.white, size: size * .55),
      );
}

/// Same rule as the server: at least 8 characters with letters and numbers.
String? passwordRule(String? v) {
  final p = v ?? '';
  if (p.length < 8) return 'At least 8 characters';
  if (!RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) return 'Use both letters and numbers';
  return null;
}

Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (_, _, _) => page,
      transitionsBuilder: (_, a, _, c) => FadeTransition(opacity: a, child: c),
    );

void enterApp(BuildContext context, Role r) {
  final s = AppStore.read(context);
  if (s.role != r) s.login(r);
  Navigator.of(context).pushAndRemoveUntil(fadeRoute(const RoleShell()), (_) => false);
}

// ---------------------------------------------------------------- Splash --
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    final s = AppStore.read(context);
    // Show the splash at least 2.2 s while the saved session (if any) is reopened.
    final minDelay = Future<void>.delayed(const Duration(milliseconds: 2200));
    s.restoreSession().catchError((_) => false).then((signedIn) async {
      await minDelay;
      if (!mounted) return;
      if (signedIn && s.role != null) {
        enterApp(context, s.role!);
      } else {
        Navigator.of(context).pushReplacement(fadeRoute(const LoginScreen()));
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -1.1), radius: 1.3, colors: [Color(0xFF12306B), C.bg])),
          child: Stack(children: [
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: .6, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutBack,
                builder: (_, v, c) => Opacity(opacity: ((v - .6) / .4).clamp(0, 1), child: Transform.scale(scale: v, child: c)),
                child: const Column(mainAxisSize: MainAxisSize.min, children: [
                  Logo(),
                  SizedBox(height: 18),
                  Text('EduConnect', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  SizedBox(height: 6),
                  Text('Management System for\nEveryone', textAlign: TextAlign.center, style: TextStyle(color: C.muted, height: 1.4)),
                ]),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 70,
              child: Column(children: [
                const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: C.muted)),
                  SizedBox(width: 8),
                  Text('Initializing...', style: TextStyle(fontSize: 12, color: C.muted)),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  width: 160,
                  child: TweenAnimationBuilder<double>(tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 2000), builder: (_, v, _) => Bar(v, height: 4)),
                ),
                const SizedBox(height: 10),
                const Text('v1.0.0', style: TextStyle(fontSize: 11, color: C.dim)),
              ]),
            ),
          ]),
        ),
      );
}

// ----------------------------------------------------------------- Login --
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.notice});

  /// Shown above the form, e.g. "Your session has ended".
  final String? notice;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController(), _pw = TextEditingController();
  bool _hide = true, _loading = false;
  String? _idErr, _pwErr;

  Future<void> _login() async {
    setState(() => _idErr = _pwErr = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final s = AppStore.read(context);
    String? err;
    if (s.server != null) {
      err = await s.signInRemote(_id.text, _pw.text);
    } else {
      await Future.delayed(const Duration(milliseconds: 700));
      err = s.signIn(_id.text, _pw.text);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (err != null && err.contains('password')) _pwErr = err;
      if (err != null && !err.contains('password')) _idErr = err;
    });
    if (err != null) return;
    if (s.mustChangePassword) {
      // Signed in with a one-time password from the office: choose a new one before entering.
      final oneTime = _pw.text;
      _pw.clear();
      push(context, ResetPasswordScreen(oneTimePassword: oneTime));
      return;
    }
    _pw.clear();
    enterApp(context, s.role!);
  }

  /// Demo only (offline data): there is no real biometric check, so it is not offered with a school server.
  Future<void> _fingerprint() async {
    final s = AppStore.read(context);
    final last = s.lastAccount;
    if (last == null) {
      snack(context, 'Log in with your password once to enable fingerprint', icon: Icons.fingerprint_rounded, color: C.amber);
      return;
    }
    snack(context, 'Biometric verified · ${last.name}', icon: Icons.fingerprint_rounded);
    await Future.delayed(const Duration(milliseconds: 500));
    if (!mounted) return;
    s.signInAs(last);
    enterApp(context, last.role);
  }

  void _serverSheet(BuildContext context) => showAppSheet(context, (_) => const ServerSheet());

  /// One tap on a demo account signs in as that role.
  void _demoLogin(Account a) {
    if (_loading) return;
    setState(() {
      _id.text = a.email;
      _pw.text = a.password;
      _idErr = _pwErr = null;
    });
    _login();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final demo = [for (final r in Role.values) s.accounts.firstWhere((a) => a.role == r)];
    return Scaffold(
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 36, 24, 24), children: [
            Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: const Color(0xFF14403A), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF1F5A50))),
                child: const Icon(Icons.school_rounded, size: 38, color: Color(0xFFD7B56D)),
              ),
            ),
            const SizedBox(height: 20),
            const Text('Welcome Back', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Sign in to continue to EduConnect.', textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
            const SizedBox(height: 28),
            if (widget.notice != null)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: C.soft(C.amber), borderRadius: BorderRadius.circular(12), border: Border.all(color: C.amber.withValues(alpha: .35))),
                child: Row(children: [
                  const Icon(Icons.info_outline_rounded, size: 18, color: C.amber),
                  const SizedBox(width: 8),
                  Expanded(child: Text(widget.notice!, style: const TextStyle(fontSize: 13))),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: TextFormField(
                controller: _id,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(fontSize: 14),
                onChanged: (_) => _idErr == null ? null : setState(() => _idErr = null),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your email or ID' : null,
                decoration: InputDecoration(hintText: 'Email or Student ID', suffixIcon: const Icon(Icons.person_outline_rounded), errorText: _idErr),
              ),
            ),
            TextFormField(
              controller: _pw,
              obscureText: _hide,
              style: const TextStyle(fontSize: 14),
              onChanged: (_) => _pwErr == null ? null : setState(() => _pwErr = null),
              onFieldSubmitted: (_) => _login(),
              validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
              decoration: InputDecoration(
                hintText: 'Password',
                errorText: _pwErr,
                suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _hide = !_hide)),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => push(context, const ForgotPasswordScreen()), child: const Text('Forgot Password?', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w600, fontSize: 13))),
            ),
            const SizedBox(height: 4),
            PrimaryButton('Log In', loading: _loading, onPressed: _login),
            const SizedBox(height: 10),
            Center(child: ServerBadge(key: const Key('server'), onTap: () => _serverSheet(context))),
            if (s.server == null) ...[
            const SizedBox(height: 18),
            Center(
              child: InkWell(
                borderRadius: BorderRadius.circular(30),
                onTap: _fingerprint,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.border)),
                  child: const Icon(Icons.fingerprint_rounded, size: 30, color: C.muted),
                ),
              ),
            ),
            ],
            // Demo accounts: one tap signs in (hide with --dart-define=EDU_HIDE_DEMO=true).
            if (ServerConfig.showDemo) ...[
            const SizedBox(height: 22),
            AppCard(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Row(children: [
                  Icon(Icons.key_rounded, size: 16, color: C.amber),
                  SizedBox(width: 6),
                  Text('Demo accounts', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Spacer(),
                  Text('tap to sign in', style: TextStyle(fontSize: 11, color: C.dim)),
                ]),
                const SizedBox(height: 6),
                for (final a in demo)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _demoLogin(a),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(children: [
                        IconBox(a.role.icon, C.primary2, size: 34, radius: 10),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(a.role.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            Text(a.loginId == null ? a.email : '${a.email}  ·  ${a.loginId}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.muted)),
                          ]),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
                          child: Text(a.password, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.login_rounded, size: 18, color: C.primary2),
                      ]),
                    ),
                  ),
              ]),
            ),
            ],
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('New to EduConnect? ', style: TextStyle(color: C.muted, fontSize: 13)),
              GestureDetector(onTap: () => push(context, const RegisterScreen()), child: const Text('Register Here', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w700, fontSize: 13))),
            ]),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- Register --
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _pw = TextEditingController(), _name = TextEditingController(), _email = TextEditingController(), _idNo = TextEditingController();
  String? _emailErr;
  int _role = 0;
  bool _h1 = true, _h2 = true;
  static const _roles = [Role.student, Role.parent, Role.teacher, Role.admin];

  @override
  Widget build(BuildContext context) {
    // On a school server only students and parents can ask for an account; staff get theirs from the office.
    final remote = AppStore.of(context).server != null;
    final options = remote ? const ['Student', 'Parent'] : const ['Student', 'Parent', 'Teacher', 'Admin'];
    if (_role >= options.length) _role = 0;
    return Scaffold(
        appBar: const Header('Create Account', center: true),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            Text(remote ? 'For students and parents. The school office checks your details before you can log in. Teachers and staff get their login from the office.' : 'Please fill in the details below to register as a new member within the school system.',
                textAlign: TextAlign.center, style: const TextStyle(color: C.muted, fontSize: 13, height: 1.4)),
            const SizedBox(height: 18),
            Segmented(options: options, index: _role, onChanged: (i) => setState(() => _role = i)),
            const SizedBox(height: 18),
            AppField(label: 'Full Name', controller: _name, hint: 'e.g. John Doe', validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your full name' : null),
            AppField(label: 'Email Address', controller: _email, hint: 'john@example.com', keyboard: TextInputType.emailAddress, validator: (v) => !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v ?? '') ? 'Enter a valid email' : _emailErr),
            AppField(label: _role == 1 ? "Child's Student ID" : 'ID Number', controller: _idNo, hint: _role == 2 || _role == 3 ? 'Staff ID' : 'Student ID', validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            AppField(
              label: 'Password',
              hint: 'Min. 8 characters',
              controller: _pw,
              obscure: _h1,
              suffix: IconButton(icon: Icon(_h1 ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _h1 = !_h1)),
              validator: passwordRule,
            ),
            AppField(
              label: 'Confirm Password',
              hint: 'Re-enter password',
              obscure: _h2,
              suffix: IconButton(icon: Icon(_h2 ? Icons.visibility_outlined : Icons.visibility_off_outlined), onPressed: () => setState(() => _h2 = !_h2)),
              validator: (v) => v != _pw.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 6),
            PrimaryButton('Create Account', onPressed: () {
              final s = AppStore.read(context);
              if (s.server != null) {
                _emailErr = null;
                if (!_form.currentState!.validate()) return;
                s.registerRemote(name: _name.text, email: _email.text, password: _pw.text, role: _roles[_role], loginId: _idNo.text.trim()).then((err) {
                  if (!context.mounted) return;
                  if (err != null) return snack(context, err, icon: Icons.error_outline_rounded, color: C.red);
                  Navigator.pop(context);
                  snack(context, 'Request sent · the school office will approve your account', icon: Icons.hourglass_top_rounded, color: C.primary2);
                });
                return;
              }
              _emailErr = s.findAccount(_email.text) != null ? 'This email is already registered' : null;
              if (!_form.currentState!.validate()) return;
              push(context, OtpScreen(onVerified: (c) {
                final err = s.register(name: _name.text, email: _email.text, password: _pw.text, role: _roles[_role], loginId: _idNo.text.trim());
                if (err != null) return snack(c, err, icon: Icons.error_outline_rounded, color: C.red);
                s.signInAs(s.findAccount(_email.text)!);
                snack(c, 'Welcome, ${_name.text.trim().split(' ').first}! Your account is ready.');
                enterApp(c, _roles[_role]);
              }));
            }),
            if (!remote) ...[
            const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Row(children: [Expanded(child: Divider()), Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('Or continue with', style: TextStyle(fontSize: 12, color: C.dim))), Expanded(child: Divider())])),
            Row(children: [
              Expanded(child: PrimaryButton('Google', icon: Icons.g_mobiledata_rounded, outlined: true, height: 46, onPressed: () => snack(context, 'Social sign-in is UI only in this demo', icon: Icons.info_outline_rounded, color: C.primary2))),
              const SizedBox(width: 10),
              Expanded(child: PrimaryButton('Apple', icon: Icons.apple_rounded, outlined: true, height: 46, onPressed: () => snack(context, 'Social sign-in is UI only in this demo', icon: Icons.info_outline_rounded, color: C.primary2))),
            ]),
            ],
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('Already have an account? ', style: TextStyle(color: C.muted, fontSize: 13)),
              GestureDetector(onTap: () => Navigator.pop(context), child: const Text('Log In', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w700, fontSize: 13))),
            ]),
          ]),
        ),
      );
  }
}

// --------------------------------------------------------- Role selection --
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Header(''),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Welcome Back', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            const Text('Please select your role to access your dashboard.', style: TextStyle(color: C.muted)),
            const SizedBox(height: 26),
            for (final r in Role.values)
              Tile(
                leading: IconBox(r.icon, C.primary2, size: 44, radius: 12),
                title: r.label,
                subtitle: r.blurb,
                trailing: const Icon(Icons.chevron_right_rounded, color: C.dim),
                onTap: () => enterApp(context, r),
              ),
            const Spacer(),
            Center(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('Having trouble? ', style: TextStyle(color: C.muted, fontSize: 13)),
                GestureDetector(onTap: () => snack(context, 'Support: support@educonnect.edu', icon: Icons.support_agent_rounded, color: C.primary2), child: const Text('Contact Support', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w700, fontSize: 13))),
              ]),
            ),
          ]),
        ),
      );
}

// ------------------------------------------------------- Forgot password --
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  String? _err;
  /// School server: the office is asked to reset the password and hands over a one-time password.
  Future<void> _askOffice() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    final r = await AppStore.read(context).forgotRemote(_email.text);
    if (!mounted) return;
    setState(() => _loading = false);
    if (!r.ok) return snack(context, r.text, icon: Icons.error_outline_rounded, color: C.red);
    await showAppSheet(
      context,
      (c) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 84, height: 84, decoration: BoxDecoration(shape: BoxShape.circle, color: C.soft(C.primary)), child: const Icon(Icons.support_agent_rounded, size: 44, color: C.primary2)),
        const SizedBox(height: 16),
        const Text('Request sent', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(r.text, textAlign: TextAlign.center, style: const TextStyle(color: C.muted, height: 1.4)),
        const SizedBox(height: 6),
        const Text("You'll choose your own password the first time you log in with it.", textAlign: TextAlign.center, style: TextStyle(color: C.dim, fontSize: 12)),
        const SizedBox(height: 20),
        PrimaryButton('Back to Log In', onPressed: () => Navigator.pop(c)),
      ]),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final remote = AppStore.of(context).server != null;
    return Scaffold(
        appBar: const Header('Account Recovery', center: true),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 24), children: [
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.soft(C.primary)),
                child: const Icon(Icons.lock_reset_rounded, size: 44, color: C.primary2),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Forgot Password?', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(remote ? "Don't worry! Enter your school email or student ID and the school office will be asked to reset your password." : "Don't worry! It happens. Please enter the email address linked to your school account.",
                textAlign: TextAlign.center, style: const TextStyle(color: C.muted, height: 1.4)),
            const SizedBox(height: 28),
            if (remote)
              AppField(label: 'Email or Student ID', controller: _email, hint: 'you@school.edu', icon: Icons.person_outline_rounded, keyboard: TextInputType.emailAddress, validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your email or student ID' : null)
            else
              AppField(label: 'Email Address', controller: _email, hint: 'admin@school.edu', icon: Icons.mail_outline_rounded, keyboard: TextInputType.emailAddress, validator: (v) => !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v ?? '') ? 'Enter a valid email' : _err),
            const SizedBox(height: 4),
            PrimaryButton(remote ? 'Ask the Office to Reset' : 'Send Instructions', loading: _loading, onPressed: () async {
              if (remote) return _askOffice();
              _err = AppStore.read(context).findAccount(_email.text) == null ? 'No account is registered with this email' : null;
              if (!_form.currentState!.validate()) return;
              setState(() => _loading = true);
              await Future.delayed(const Duration(milliseconds: 800));
              if (!context.mounted) return;
              setState(() => _loading = false);
              final email = _email.text.trim();
              push(context, OtpScreen(onVerified: (c) => Navigator.of(c).pushReplacement(MaterialPageRoute(builder: (_) => ResetPasswordScreen(email: email)))));
            }),
            const SizedBox(height: 16),
            Center(child: TextButton(onPressed: () => snack(context, 'Support: support@educonnect.edu', icon: Icons.support_agent_rounded, color: C.primary2), child: const Text('Contact School Support', style: TextStyle(color: C.primary2, fontSize: 13)))),
            const SizedBox(height: 60),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('Remember your password? ', style: TextStyle(color: C.muted, fontSize: 13)),
              GestureDetector(onTap: () => Navigator.pop(context), child: const Text('Log In', style: TextStyle(color: C.primary2, fontWeight: FontWeight.w700, fontSize: 13))),
            ]),
          ]),
        ),
      );
  }
}

// --------------------------------------------------------------------- OTP --
class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.onVerified});
  final void Function(BuildContext) onVerified;
  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _c = List.generate(4, (_) => TextEditingController());
  final _f = List.generate(4, (_) => FocusNode());
  int _secs = 30;
  Timer? _t;
  bool _loading = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _t?.cancel();
    setState(() => _secs = 30);
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_secs == 0) return t.cancel();
      setState(() => _secs--);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    for (final c in _c) {
      c.dispose();
    }
    for (final f in _f) {
      f.dispose();
    }
    super.dispose();
  }

  String get _code => _c.map((c) => c.text).join();

  Future<void> _verify() async {
    if (_code.length < 4) return setState(() => _err = 'Enter all 4 digits');
    setState(() {
      _loading = true;
      _err = null;
    });
    await Future.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _loading = false);
    widget.onVerified(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const Header('Security Check', center: true),
        body: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(children: [
            Container(width: 64, height: 64, decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)), child: const Icon(Icons.phonelink_lock_rounded, color: C.primary2, size: 30)),
            const SizedBox(height: 20),
            const Text('Verification Code', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text.rich(
              TextSpan(text: 'Please enter the 4-digit code sent to your number ending in ', children: [TextSpan(text: '**89', style: TextStyle(fontWeight: FontWeight.w800, color: C.text))]),
              textAlign: TextAlign.center,
              style: TextStyle(color: C.muted, height: 1.4),
            ),
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 4; i++)
                Container(
                  width: 58,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  child: TextField(
                    controller: _c[i],
                    focusNode: _f[i],
                    autofocus: i == 0,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    maxLength: 1,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
                    decoration: const InputDecoration(counterText: '', contentPadding: EdgeInsets.symmetric(vertical: 16)),
                    onChanged: (v) {
                      if (v.isNotEmpty && i < 3) _f[i + 1].requestFocus();
                      if (v.isEmpty && i > 0) _f[i - 1].requestFocus();
                      if (_code.length == 4) _verify();
                    },
                  ),
                ),
            ]),
            if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: const TextStyle(color: C.red, fontSize: 12))),
            const SizedBox(height: 22),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.timer_outlined, size: 16, color: C.muted),
              const SizedBox(width: 6),
              Text('Resend code in 00:${_secs.toString().padLeft(2, '0')}', style: const TextStyle(color: C.muted, fontSize: 13)),
            ]),
            TextButton(
              onPressed: _secs == 0
                  ? () {
                      _start();
                      snack(context, 'A new code has been sent', icon: Icons.sms_rounded, color: C.primary2);
                    }
                  : null,
              child: Text('Resend Code', style: TextStyle(color: _secs == 0 ? C.primary2 : C.dim, fontSize: 13)),
            ),
            const Spacer(),
            PrimaryButton('Verify', icon: Icons.arrow_forward_rounded, loading: _loading, onPressed: _verify),
            const SizedBox(height: 8),
            const Text('Demo: any 4 digits work.', style: TextStyle(fontSize: 11, color: C.dim)),
          ]),
        ),
      );
}

// -------------------------------------------------------- Reset password --
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, this.email, this.oneTimePassword});
  final String? email;

  /// Set after signing in on the school server with a one-time password from the office:
  /// the user must replace it before entering the app.
  final String? oneTimePassword;
  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _pw = TextEditingController();
  double _strength = 0;
  bool _saving = false;

  Future<void> _replaceOneTime() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final s = AppStore.read(context);
    final err = await s.completePasswordChange(widget.oneTimePassword!, _pw.text);
    if (!mounted) return;
    setState(() => _saving = false);
    if (err != null) return snack(context, err, icon: Icons.error_outline_rounded, color: C.red);
    snack(context, 'Password saved · welcome, ${s.account?.name.split(' ').first ?? ''}!');
    enterApp(context, s.role!);
  }

  void _measure(String v) {
    var s = 0.0;
    if (v.length >= 8) s += .25;
    if (RegExp(r'[A-Z]').hasMatch(v)) s += .25;
    if (RegExp(r'\d').hasMatch(v)) s += .25;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(v)) s += .25;
    setState(() => _strength = s);
  }

  @override
  Widget build(BuildContext context) {
    final label = _strength <= .25 ? 'Weak' : (_strength <= .5 ? 'Fair' : (_strength < 1 ? 'Good' : 'Strong'));
    final color = _strength <= .25 ? C.red : (_strength <= .5 ? C.amber : C.green);
    final oneTime = widget.oneTimePassword != null;
    return PopScope(
      // Leaving without a new password signs out (the server allows nothing else with a one-time password).
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && oneTime && AppStore.read(context).mustChangePassword) AppStore.read(context).logout();
      },
      child: Scaffold(
      appBar: Header(oneTime ? 'Choose Your Password' : 'Reset Password', center: true),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 24), children: [
          const Text('Create a new password', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(oneTime ? 'You logged in with a one-time password from the school office. Choose your own password to continue.' : 'Your new password must be different from previously used passwords.',
              style: const TextStyle(color: C.muted, height: 1.4)),
          const SizedBox(height: 24),
          AppField(label: 'New Password', controller: _pw, obscure: true, icon: Icons.lock_outline_rounded, onChanged: _measure, validator: (v) {
            if (oneTime && v == widget.oneTimePassword) return 'Choose a password different from the one-time password';
            return passwordRule(v);
          }),
          Row(children: [Expanded(child: Bar(_strength, color: color, height: 6)), const SizedBox(width: 10), Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 16),
          AppField(label: 'Confirm Password', obscure: true, icon: Icons.lock_outline_rounded, validator: (v) => v != _pw.text ? 'Passwords do not match' : null),
          const SizedBox(height: 8),
          if (oneTime)
            PrimaryButton('Save and Continue', loading: _saving, onPressed: _replaceOneTime)
          else
          PrimaryButton('Reset Password', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            if (widget.email != null) AppStore.read(context).setPassword(widget.email!, _pw.text);
            await showAppSheet(
              context,
              (c) => Column(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 84, height: 84, decoration: BoxDecoration(shape: BoxShape.circle, color: C.soft(C.green)), child: const Icon(Icons.check_rounded, size: 44, color: C.green)),
                const SizedBox(height: 16),
                const Text('Password updated', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(widget.email == null ? 'You can now log in with your new password.' : 'Log in to ${widget.email} with your new password.', textAlign: TextAlign.center, style: const TextStyle(color: C.muted)),
                const SizedBox(height: 20),
                PrimaryButton('Back to Log In', onPressed: () => Navigator.pop(c)),
              ]),
            );
            if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          }),
        ]),
      ),
    ),
    );
  }
}


// ---------------------------------------------------------------- Server --
/// Shows which server the app uses and whether it answers. Tap to change it.
class ServerBadge extends StatelessWidget {
  const ServerBadge({super.key, this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppStore.of(context);
    final (icon, color, text) = switch (s.serverStatus) {
      'ok' => (Icons.cloud_done_rounded, C.green, 'Connected · ${ServerConfig.label(s.server)}'),
      'checking' => (Icons.cloud_sync_rounded, C.primary2, 'Checking ${ServerConfig.label(s.server)}…'),
      'down' => (Icons.cloud_off_rounded, C.red, "Can't reach ${ServerConfig.label(s.server)}"),
      _ => (Icons.cloud_off_rounded, C.amber, 'Offline demo data'),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withValues(alpha: .35))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color))),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded, size: 16, color: C.dim),
          ]),
          if (s.server != null)
            Text(s.serverStatus == 'down' && s.serverNote != null ? s.serverNote! : s.server!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: C.dim)),
        ]),
      ),
    );
  }
}

/// Pick the online server, this PC, a custom address (e.g. your own domain) or offline demo data.
class ServerSheet extends StatefulWidget {
  const ServerSheet({super.key});
  @override
  State<ServerSheet> createState() => _ServerSheetState();
}

class _ServerSheetState extends State<ServerSheet> {
  late final _url = TextEditingController(text: AppStore.read(context).server ?? ServerConfig.school);
  ({bool ok, String text})? _result;
  bool _testing = false;

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _result = null;
    });
    final r = await AppStore.read(context).testServer(_url.text);
    if (mounted) {
      setState(() {
        _testing = false;
        _result = r;
      });
    }
  }

  Future<void> _use(String? url) async {
    final s = AppStore.read(context);
    Navigator.pop(context);
    await s.setServer(url);
  }

  @override
  Widget build(BuildContext context) {
    final current = AppStore.of(context).server;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('School server', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text('The EduConnect server on the school PC. The phone must be on the same Wi-Fi.', style: TextStyle(fontSize: 12, color: C.muted)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in ServerConfig.presets.entries)
            ChoiceChip(
              label: Text(e.key),
              selected: _url.text == e.value,
              onSelected: (_) => setState(() {
                _url.text = e.value;
                _result = null;
              }),
            ),
        ]),
        const SizedBox(height: 12),
        AppField(label: 'Server address', controller: _url, hint: 'https://api.yourschool.com', icon: Icons.dns_rounded, keyboard: TextInputType.url, onChanged: (_) => setState(() => _result = null)),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Icon(_result!.ok ? Icons.check_circle_rounded : Icons.error_rounded, size: 18, color: _result!.ok ? C.green : C.red),
              const SizedBox(width: 8),
              Expanded(child: Text(_result!.text, style: TextStyle(fontSize: 12, color: _result!.ok ? C.green : C.red))),
            ]),
          ),
        Row(children: [
          Expanded(child: PrimaryButton('Test connection', icon: Icons.network_check_rounded, outlined: true, loading: _testing, onPressed: _test)),
          const SizedBox(width: 10),
          Expanded(child: PrimaryButton('Use this server', icon: Icons.cloud_done_rounded, onPressed: () => _use(_url.text))),
        ]),
        const SizedBox(height: 10),
        if (ServerConfig.devTools)
        PrimaryButton(current == null ? 'Using offline demo data' : 'Use offline demo data', icon: Icons.cloud_off_rounded, outlined: true, color: C.amber, onPressed: current == null ? null : () => _use(null)),
      ]),
    );
  }
}
