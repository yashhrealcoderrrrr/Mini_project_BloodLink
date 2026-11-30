import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../engine/places.dart';
import '../engine/rules.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/app_card.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/group_chips.dart';

class RequestScreen extends StatefulWidget {
  const RequestScreen({super.key});

  @override
  State<RequestScreen> createState() => _RequestScreenState();
}

class _RequestScreenState extends State<RequestScreen> {
  final TextEditingController _patient = TextEditingController();
  final TextEditingController _note = TextEditingController();
  String? _group;
  int _units = 1;
  int? _hospital;
  String _urgency = 'critical';
  String _err = '';
  bool _busy = false;

  @override
  void dispose() {
    _patient.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final p = _patient.text.trim();
    if (p.length < 2) {
      setState(() => _err = "Enter the patient's name.");
      return;
    }
    final group = _group;
    if (group == null) {
      setState(() => _err = 'Select the blood group needed.');
      return;
    }
    final hi = _hospital;
    if (hi == null) {
      setState(() => _err = 'Select the hospital.');
      return;
    }
    final app = context.read<AppState>();
    final user = app.user;
    final profile = app.profile;
    if (user == null || profile == null) return;
    final h = kHospitals[hi];
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      final id = await app.backend.createRequest(NewRequest(
        requesterId: user.uid,
        requesterName: profile.name,
        requesterPhone: profile.phone,
        patient: p,
        group: group,
        units: _units,
        hospital: Hospital(name: h.name, lat: h.lat, lng: h.lng),
        urgency: _urgency,
        note: _note.text.trim(),
      ));
      app.openStatus(id);
      app.showToast('Request posted. Alerting donors within 5 km.');
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = errText(e, 'Could not post the request. Try again.');
        _busy = false;
      });
    }
  }

  Widget _back() {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.arrow_back_rounded, size: 20),
        label: Text('Back', style: bodyText(size: 15, weight: FontWeight.w700)),
        style: TextButton.styleFrom(foregroundColor: BL.ink),
      ),
    );
  }

  Widget _stepBtn(IconData icon, String tip, VoidCallback onTap) {
    return Material(
      color: BL.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: const BorderSide(color: BL.line, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        child: Tooltip(
          message: tip,
          child: SizedBox(width: 46, height: 46, child: Icon(icon, color: BL.ink)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final active = app.activeRequest;

    if (active != null && !_busy) {
      return Scaffold(
        backgroundColor: BL.paper,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              _back(),
              const SizedBox(height: 4),
              const ScreenHeader(title: 'Request blood'),
              const SizedBox(height: 14),
              AppCard(
                child: vstack([
                  Text('You already have an open request', style: bodyText(size: 17, weight: FontWeight.w700)),
                  Text('Finish or cancel it before posting another one.',
                      style: bodyText(size: 14, color: BL.muted)),
                  BlButton(
                    label: 'View request status',
                    onPressed: () {
                      app.openStatus(active.id);
                      Navigator.of(context).pop();
                    },
                  ),
                ]),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: BL.paper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            _back(),
            const SizedBox(height: 4),
            const ScreenHeader(
              title: 'Request blood',
              sub: 'Donors see the hospital and blood group. Your number stays hidden until a donor accepts.',
            ),
            const SizedBox(height: 18),
            ...spaced([
              Field(
                label: 'Patient name',
                child: TextField(
                  controller: _patient,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 40,
                  style: bodyText(size: 16, weight: FontWeight.w600),
                  cursorColor: BL.blood,
                  decoration: blInput(hint: 'Who needs the blood'),
                  onChanged: (_) {
                    if (_err.isNotEmpty) setState(() => _err = '');
                  },
                ),
              ),
              Field(
                label: 'Blood group needed',
                child: GroupChips(
                  groups: kGroups,
                  value: _group,
                  onChanged: (g) => setState(() {
                    _group = g;
                    _err = '';
                  }),
                ),
              ),
              Field(
                label: 'Units needed',
                child: Row(
                  children: [
                    _stepBtn(Icons.remove_rounded, 'Fewer units', () {
                      setState(() => _units = _units > 1 ? _units - 1 : 1);
                    }),
                    SizedBox(
                      width: 56,
                      child: Text(
                        '$_units',
                        textAlign: TextAlign.center,
                        style: displayText(size: 26, weight: FontWeight.w800),
                      ),
                    ),
                    _stepBtn(Icons.add_rounded, 'More units', () {
                      setState(() => _units = _units < 6 ? _units + 1 : 6);
                    }),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('One donor gives one unit.', style: bodyText(size: 13, color: BL.muted)),
                    ),
                  ],
                ),
              ),
              Field(
                label: 'Hospital',
                child: BlDropdown<int>(
                  value: _hospital,
                  hint: 'Select hospital',
                  items: [
                    for (var i = 0; i < kHospitals.length; i++)
                      DropdownMenuItem<int>(
                        value: i,
                        child: Text(kHospitals[i].name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() {
                    _hospital = v;
                    _err = '';
                  }),
                ),
              ),
              Field(
                label: 'Urgency',
                child: ChipGrid(
                  columns: 3,
                  display: false,
                  values: const ['critical', 'urgent', 'planned'],
                  labels: const ['Critical', 'Urgent', 'Planned'],
                  selected: _urgency,
                  onChanged: (v) => setState(() => _urgency = v),
                ),
              ),
              Field(
                label: 'Note for donors (optional)',
                child: TextField(
                  controller: _note,
                  maxLength: 140,
                  maxLines: 3,
                  minLines: 2,
                  style: bodyText(size: 15),
                  cursorColor: BL.blood,
                  decoration: blInput(hint: 'Ward, bed number or timing'),
                ),
              ),
              ErrText(_err),
              BlButton(label: 'Find donors now', onPressed: _busy ? null : _submit),
            ], 16),
          ],
        ),
      ),
    );
  }
}
