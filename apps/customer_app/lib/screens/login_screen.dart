import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../utils/app_theme.dart';
import '../utils/error_text.dart';
import '../utils/phone.dart';
import '../widgets/brand.dart';

/// Phone number -> 6-digit OTP, for logging in and for signing up (the same
/// thing: a new number just creates the account). On success the session
/// stream flips and the auth gate swaps this screen for the app, so there's no
/// navigation here.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const _resendSeconds = 30;

  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _phoneKey = GlobalKey<FormState>();

  String? _e164;

  /// Which of the two the customer chose. Both end the same way (the code
  /// logs an existing number in and creates the account for a new one); this
  /// only changes what the screen says.
  bool _signUp = false;
  bool _busy = false;
  String? _error;
  int _resendIn = 0;
  Timer? _timer;

  bool get _onCodeStep => _e164 != null;

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _resendIn = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  Future<void> _sendCode({String? to}) async {
    final number = to ?? normalizeSaMobile(_phone.text);
    if (number == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider).sendOtp(number);
      if (!mounted) return;
      setState(() => _e164 = number);
      _code.clear();
      _startCooldown();
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitPhone() async {
    FocusScope.of(context).unfocus();
    if (!_phoneKey.currentState!.validate()) return;
    await _sendCode();
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider).verifyOtp(_e164!, code);
      // Success: the session stream swaps this screen out.
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = authErrorText(e);
        });
      }
    }
  }

  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _e164 = null;
      _error = null;
      _resendIn = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light icons: the top of this screen is dark.
      value: AppTheme.overlayStyle.copyWith(
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.cardBottom,
        body: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                children: [
                  Expanded(child: _Brand(compact: keyboardOpen)),
                  _Entrance(
                    child: _Sheet(
                      step: _onCodeStep ? 'code' : 'phone',
                      child: _onCodeStep ? _codeStep() : _phoneStep(),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(color: AppColors.grayText, height: 1.4),
        ),
        const SizedBox(height: 22),
      ],
    );
  }

  Widget _errorText() {
    if (_error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Text(
        _error!,
        style: const TextStyle(color: AppColors.red),
        key: const Key('login-error'),
      ),
    );
  }

  Widget _phoneStep() {
    return Form(
      key: _phoneKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _modeSwitch(),
          const SizedBox(height: 20),
          _heading(
            _signUp ? 'Create your account' : "What's your number?",
            _signUp
                ? "Enter your mobile number and we'll text you a code to get "
                      'started. No password needed.'
                : "We'll text you a code to log in.",
          ),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
              LengthLimitingTextInputFormatter(16),
            ],
            onFieldSubmitted: (_) => _submitPhone(),
            validator: (v) => normalizeSaMobile(v ?? '') == null
                ? 'Enter a valid South African mobile number'
                : null,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '82 123 4567',
              prefixText: '+27  ',
              prefixStyle: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
              prefixIcon: Icon(Icons.phone_outlined, color: AppColors.text),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _busy ? null : _submitPhone,
            child: _busy ? const _Spinner() : const Text('Send code'),
          ),
          _errorText(),
          const SizedBox(height: 6),
          Center(
            child: TextButton(
              key: const Key('mode-link'),
              onPressed: _busy ? null : () => _setSignUp(!_signUp),
              child: Text(
                _signUp
                    ? 'Already have an account? Log in'
                    : 'New to Erundz? Sign up',
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _setSignUp(bool value) {
    if (value == _signUp) return;
    setState(() {
      _signUp = value;
      _error = null;
    });
  }

  /// "Log in | Sign up", so a new customer can see where to start.
  Widget _modeSwitch() {
    Widget tab(String label, bool signUp) {
      final selected = _signUp == signUp;
      return Expanded(
        child: GestureDetector(
          key: Key(signUp ? 'mode-signup' : 'mode-login'),
          behavior: HitTestBehavior.opaque,
          onTap: _busy ? null : () => _setSignUp(signUp),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.cardBottom : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: selected ? Colors.white : AppColors.grayText,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [tab('Log in', false), tab('Sign up', true)]),
    );
  }

  Widget _codeStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _heading(
          'Enter your code',
          'We sent a 6-digit code to ${formatSaMobile(_e164!)}.',
        ),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          autofocus: true,
          textAlign: TextAlign.center,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: 10,
          ),
          onChanged: (v) {
            if (v.length == 6 && !_busy) _verify();
          },
          decoration: const InputDecoration(hintText: '------'),
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _verify,
          child: _busy ? const _Spinner() : const Text('Verify'),
        ),
        _errorText(),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton(
              onPressed: _busy ? null : _changeNumber,
              child: const Text('Change number'),
            ),
            TextButton(
              onPressed: (_busy || _resendIn > 0)
                  ? null
                  : () => _sendCode(to: _e164),
              child: Text(
                _resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend code',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The dark top of the screen: the logo, the name and what the app does.
class _Brand extends StatelessWidget {
  const _Brand({required this.compact});

  /// With the keyboard up there is little room, so only the logo and name.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.cardTop, AppColors.cardBottom],
        ),
      ),
      child: Stack(
        children: [
          const Positioned(right: -70, top: 40, child: _Ring(size: 240)),
          const Positioned(left: -50, bottom: 24, child: _Ring(size: 130)),
          const Positioned(right: 36, bottom: 10, child: _Ring(size: 44)),
          Padding(
            padding: EdgeInsets.fromLTRB(24, top + 16, 24, 28),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: _Entrance(
                  rise: 0,
                  scaleFrom: 0.9,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LogoMark(width: 96, color: Colors.white),
                      const SizedBox(height: 18),
                      const Text(
                        'Erundz',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Get It Done Your Way',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (!compact) ...[
                        const SizedBox(height: 22),
                        const Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _Perk(Icons.bolt_rounded, 'Fast pickup'),
                            _Perk(Icons.place_rounded, 'Live tracking'),
                            _Perk(Icons.payments_rounded, 'Card or cash'),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withValues(alpha: 0.10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
  );
}

/// The white sheet the form sits on, rounded at the top.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.step, required this.child});

  /// Changes when the form moves on, so the old one fades out.
  final String step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(key: ValueKey(step), child: child),
        ),
      ),
    );
  }
}

/// Fades in while moving up (or just growing, with [rise] 0) once, when the
/// screen first appears.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.child, this.rise = 48, this.scaleFrom = 1});

  final Widget child;
  final double rise;
  final double scaleFrom;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, rise * (1 - t)),
          child: Transform.scale(
            scale: scaleFrom + (1 - scaleFrom) * t,
            child: child,
          ),
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 22,
    height: 22,
    child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
  );
}
