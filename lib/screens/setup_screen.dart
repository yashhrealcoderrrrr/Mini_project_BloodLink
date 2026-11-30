import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import 'auth_chrome.dart';

class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final TextEditingController _name = TextEditingController();
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final n = _name.text.trim();
    if (n.length < 2) {
      setState(() => _err = 'Enter your name.');
      return;
    }
    final app = context.read<AppState>();
    final user = app.user;
    if (user == null) return;
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      await app.backend.saveProfile(user.uid, {
        'name': n,
        'phone': user.phone,
        'isDonor': false,
        'available': false,
        'donations': 0,
        'lastDonation': null,
        'group': null,
        'area': null,
        'lat': null,
        'lng': null,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = errText(e, 'Could not save. Try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthChrome(
      title: 'Welcome',
      subtitle: 'One detail and you are in.',
      sheetTitle: 'What should we call you?',
      children: [
        Field(
          label: 'Full name',
          child: TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            style: bodyText(size: 16, weight: FontWeight.w600),
            cursorColor: BL.blood,
            decoration: blInput(hint: 'Your name'),
            onChanged: (_) {
              if (_err.isNotEmpty) setState(() => _err = '');
            },
            onSubmitted: (_) => _submit(),
          ),
        ),
        ErrText(_err),
        BlButton(label: 'Continue', onPressed: _busy ? null : _submit),
      ],
    );
  }
}
