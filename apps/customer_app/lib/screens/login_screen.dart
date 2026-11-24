import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';
import '../utils/app_theme.dart';
import '../utils/error_text.dart';
import '../utils/phone.dart';

/// Phone number -> 6-digit OTP. On success the session stream flips and the
/// auth gate swaps this screen for the app, so there's no navigation here.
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
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Erundz',
                style: TextStyle(fontSize: 36, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              const Text(
                'Get It Done Your Way',
                style: TextStyle(color: AppColors.gray, fontSize: 16),
              ),
              const SizedBox(height: 48),
              Text(
                _onCodeStep ? 'Enter your code' : 'What\'s your number?',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _onCodeStep
                    ? 'We sent a 6-digit code to ${formatSaMobile(_e164!)}.'
                    : 'We\'ll text you a code to sign in. No password needed.',
                style: const TextStyle(color: AppColors.gray, height: 1.4),
              ),
              if (ref.watch(devAuthActiveProvider)) ...[
                const SizedBox(height: 16),
                const _DevModeNotice(),
              ],
              const SizedBox(height: 24),
              if (_onCodeStep) _codeStep() else _phoneStep(),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.red),
                  key: const Key('login-error'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneStep() {
    return Form(
      key: _phoneKey,
      child: Column(
        children: [
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofocus: true,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
              LengthLimitingTextInputFormatter(16),
            ],
            onFieldSubmitted: (_) => _submitPhone(),
            validator: (v) => normalizeSaMobile(v ?? '') == null
                ? 'Enter a valid South African mobile number'
                : null,
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '82 123 4567',
              prefixText: '+27  ',
              prefixIcon: Icon(Icons.phone_outlined, color: AppColors.text),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submitPhone,
            child: _busy ? const _Spinner() : const Text('Send code'),
          ),
        ],
      ),
    );
  }

  Widget _codeStep() {
    return Column(
      children: [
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
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _verify,
          child: _busy ? const _Spinner() : const Text('Verify'),
        ),
        const SizedBox(height: 8),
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

/// Shown only in dev builds (see `Env.devAuthEnabled`).
class _DevModeNotice extends StatelessWidget {
  const _DevModeNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('dev-mode-notice'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Dev mode: any number and any 6-digit code signs you in. '
              'No SMS is sent.',
              style: TextStyle(fontSize: 13, height: 1.3),
            ),
          ),
        ],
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
