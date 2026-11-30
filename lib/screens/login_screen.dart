import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../engine/rules.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import 'auth_chrome.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _otpStep = false;
  String _err = '';
  bool _busy = false;
  String _phoneDigits = '';
  Future<AppUser> Function(String code)? _confirm;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendOtp(String p) async {
    final app = context.read<AppState>();
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      final res = await app.backend.startPhoneSignIn(p);
      if (!mounted) return;
      _confirm = res.confirm;
      _phoneDigits = p;
      _code.clear();
      setState(() => _otpStep = true);
      final demo = res.demoCode;
      if (demo != null) {
        app.showBanner('Messages · demo SMS', '$demo is your BloodLink verification code.', ms: 20000);
      }
      res.autoVerified?.then((_) => app.clearBanner(), onError: (Object _) {});
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = errText(e, 'Could not send the code. Try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submitPhone() {
    if (_busy) return;
    final p = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (!isValidIndianMobile(p)) {
      setState(() => _err = 'Enter a valid 10 digit Indian mobile number.');
      return;
    }
    _sendOtp(p);
  }

  Future<void> _submitOtp() async {
    if (_busy) return;
    final confirm = _confirm;
    if (confirm == null) return;
    if (_code.text.length < 6) {
      setState(() => _err = 'Enter the 6 digit code.');
      return;
    }
    final app = context.read<AppState>();
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await confirm(_code.text);
      app.clearBanner();
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = errText(e, 'That code does not match. Check the SMS and try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _demoDonor() async {
    if (_busy) return;
    final app = context.read<AppState>();
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await app.backend.signInDemoDonor();
      app.clearBanner();
      app.showToast('Signed in as Arjun Reddy, O− donor in Punjagutta.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = errText(e, 'Could not sign in.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changeNumber() {
    context.read<AppState>().clearBanner();
    _confirm = null;
    setState(() {
      _err = '';
      _otpStep = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    if (!_otpStep) {
      return AuthChrome(
        key: const ValueKey<String>('login-phone'),
        title: 'BloodLink',
        subtitle: 'The right donor, near the hospital, in minutes.',
        sheetTitle: 'Sign in with your phone',
        children: [
          Field(
            label: 'Mobile number',
            child: TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              style: bodyText(size: 16, weight: FontWeight.w600),
              cursorColor: BL.blood,
              decoration: blInput(hint: '10 digit number', prefixText: '+91  '),
              onChanged: (_) {
                if (_err.isNotEmpty) setState(() => _err = '');
              },
              onSubmitted: (_) => _submitPhone(),
            ),
          ),
          ErrText(_err),
          BlButton(label: _busy ? 'Sending...' : 'Send OTP', onPressed: _busy ? null : _submitPhone),
          if (app.backend.kind == 'local')
            LinkButton(
              label: 'Demo shortcut: sign in as a ready donor (Arjun, O−)',
              onPressed: _busy ? null : _demoDonor,
            ),
        ],
      );
    }
    return AuthChrome(
      key: const ValueKey<String>('login-otp'),
      title: 'BloodLink',
      subtitle: 'Enter the 6 digit code we sent to ${fmtPhone(_phoneDigits)}.',
      sheetTitle: 'Verify your number',
      children: [
        Field(
          label: 'One time password',
          child: TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            textAlign: TextAlign.center,
            style: bodyText(size: 24, weight: FontWeight.w700, letterSpacing: 8),
            cursorColor: BL.blood,
            decoration: blInput(hint: '••••••'),
            onChanged: (_) {
              if (_err.isNotEmpty) setState(() => _err = '');
            },
            onSubmitted: (_) => _submitOtp(),
          ),
        ),
        ErrText(_err),
        BlButton(label: _busy ? 'Verifying...' : 'Verify and continue', onPressed: _busy ? null : _submitOtp),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            LinkButton(label: 'Resend code', onPressed: _busy ? null : () => _sendOtp(_phoneDigits)),
            LinkButton(label: 'Change number', onPressed: _changeNumber),
          ],
        ),
      ],
    );
  }
}
