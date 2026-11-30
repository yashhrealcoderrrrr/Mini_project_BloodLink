import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../engine/places.dart';
import '../engine/rules.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/app_card.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/group_chips.dart';

const String _kCurrent = 'Current location';

class DonorScreen extends StatefulWidget {
  const DonorScreen({super.key});

  @override
  State<DonorScreen> createState() => _DonorScreenState();
}

class _DonorScreenState extends State<DonorScreen> {
  String? _group;
  String _area = '';
  double? _lat;
  double? _lng;
  String _last = '';
  bool _decl = false;
  String _err = '';
  bool _busy = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final u = context.read<AppState>().profile;
    if (u != null) {
      _group = u.group;
      _area = u.area ?? '';
      _lat = u.lat;
      _lng = u.lng;
      _last = u.lastDonation ?? '';
      _decl = u.isDonor;
    }
  }

  void _pickArea(String? name) {
    if (name == null) return;
    setState(() {
      _err = '';
      _area = name;
      if (name == _kCurrent) return;
      for (final a in kAreas) {
        if (a.name == name) {
          _lat = a.lat;
          _lng = a.lng;
        }
      }
    });
  }

  Future<void> _useLocation() async {
    setState(() {
      _err = '';
      _locating = true;
    });
    String? problem;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!enabled) {
        problem = 'Location is turned off. Pick your area from the list instead.';
      } else {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) {
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
          problem = 'Location permission was denied. Pick your area from the list instead.';
        } else {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
          ).timeout(const Duration(seconds: 15));
          if (!mounted) return;
          setState(() {
            _lat = (pos.latitude * 1000).round() / 1000;
            _lng = (pos.longitude * 1000).round() / 1000;
            _area = _kCurrent;
            _locating = false;
          });
          return;
        }
      }
    } catch (_) {
      problem = 'Could not get your location. Pick your area from the list instead.';
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _err = problem ?? 'Could not get your location. Pick your area from the list instead.';
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    DateTime initial = now;
    if (_last.isNotEmpty) {
      try {
        initial = DateTime.parse(_last);
      } catch (_) {
        initial = now;
      }
    }
    if (initial.isAfter(now)) initial = now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 10),
      lastDate: now,
      helpText: 'Last donation date',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _last = dateStr(picked);
      _err = '';
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final group = _group;
    final lat = _lat;
    final lng = _lng;
    if (group == null) {
      setState(() => _err = 'Select your blood group.');
      return;
    }
    if (_area.isEmpty || lat == null || lng == null) {
      setState(() => _err = 'Select your area.');
      return;
    }
    if (_last.isNotEmpty && _last.compareTo(todayStr()) > 0) {
      setState(() => _err = 'Last donation date cannot be in the future.');
      return;
    }
    if (!_decl) {
      setState(() => _err = 'Confirm the health declaration to continue.');
      return;
    }
    final app = context.read<AppState>();
    final uid = app.user?.uid;
    if (uid == null) return;
    final first = !(app.profile?.isDonor ?? false);
    setState(() {
      _err = '';
      _busy = true;
    });
    try {
      final patch = <String, dynamic>{
        'group': group,
        'area': _area,
        'lat': lat,
        'lng': lng,
        'lastDonation': _last.isEmpty ? null : _last,
        'isDonor': true,
      };
      if (first) patch['available'] = true;
      await app.backend.saveProfile(uid, patch);
      app.goTab(first ? Tabs.home : Tabs.profile);
      app.showToast(first ? 'You are now a registered donor.' : 'Donor details saved.');
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = errText(e, 'Could not save. Try again.');
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDonor = context.read<AppState>().profile?.isDonor ?? false;

    final areaItems = <DropdownMenuItem<String>>[];
    final known = kAreas.map((a) => a.name).toSet();
    if (_area.isNotEmpty && !known.contains(_area)) {
      areaItems.add(DropdownMenuItem<String>(value: _area, child: Text(_area)));
    }
    for (final a in kAreas) {
      areaItems.add(DropdownMenuItem<String>(value: a.name, child: Text(a.name)));
    }

    return Scaffold(
      backgroundColor: BL.paper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                label: Text('Back', style: bodyText(size: 15, weight: FontWeight.w700)),
                style: TextButton.styleFrom(foregroundColor: BL.ink),
              ),
            ),
            const SizedBox(height: 4),
            ScreenHeader(
              title: isDonor ? 'Donor details' : 'Become a donor',
              sub: 'Requests reach you only when you are compatible, nearby and eligible.',
            ),
            const SizedBox(height: 18),
            ...spaced([
              Field(
                label: 'Blood group',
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
                label: 'Your area',
                hint: 'Used only to measure distance from the hospital.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BlDropdown<String>(
                      value: _area.isEmpty ? null : _area,
                      hint: 'Select area',
                      items: areaItems,
                      onChanged: _pickArea,
                    ),
                    const SizedBox(height: 8),
                    BlButton(
                      label: _locating ? 'Locating...' : 'Use my current location',
                      kind: BtnKind.ghost,
                      small: true,
                      icon: Icons.my_location_rounded,
                      expand: false,
                      onPressed: _locating ? null : _useLocation,
                    ),
                  ],
                ),
              ),
              Field(
                label: 'Last donation date',
                hint: 'Leave empty if you have never donated. You get no requests for 90 days after a donation.',
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _pickDate,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 50),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            color: BL.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: BL.line, width: 1.5),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _last.isEmpty ? 'Select date (optional)' : niceDate(_last),
                                  style: bodyText(
                                    size: 15,
                                    color: _last.isEmpty ? const Color(0xFFB5A8AB) : BL.ink,
                                  ),
                                ),
                              ),
                              const Icon(Icons.calendar_today_rounded, size: 18, color: BL.muted),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_last.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear date',
                        onPressed: () => setState(() => _last = ''),
                        icon: const Icon(Icons.close_rounded, color: BL.muted),
                      ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => setState(() {
                  _decl = !_decl;
                  _err = '';
                }),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: Checkbox(
                        value: _decl,
                        activeColor: BL.blood,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => setState(() {
                          _decl = v ?? false;
                          _err = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'I am between 18 and 65, weigh over 50 kg and am in good health.',
                          style: bodyText(size: 13.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ErrText(_err),
              BlButton(
                label: isDonor ? 'Save changes' : 'Register as donor',
                onPressed: _busy ? null : _submit,
              ),
            ], 16),
          ],
        ),
      ),
    );
  }
}
