import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../engine/places.dart';
import '../engine/rules.dart';
import '../engine/settings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/app_card.dart';
import '../widgets/blood_badge.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/status_pill.dart';
import 'donor_screen.dart';

const List<List<Object>> _kModes = [
  [SimMode.guided, 'Nobody accepts in 5 km, a donor accepts after 10 km'],
  [SimMode.instant, 'A nearby donor accepts within 5 km'],
  [SimMode.none, 'Nobody accepts, search ends at 20 km'],
  [SimMode.manual, 'Sample donors stay silent, only real sign-ins answer'],
];
const List<int> _kWaits = [10, 15, 30, 60];

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _confirmReset = false;
  bool _seeding = false;
  bool _resetting = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _change({SimMode? mode, int? wait}) async {
    final app = context.read<AppState>();
    try {
      await SettingsStore.update(mode: mode, waitSeconds: wait);
      app.showToast('Demo setting saved.');
    } catch (e) {
      app.showToast(errText(e, 'Could not save the setting.'));
    }
    if (mounted) setState(() {});
  }

  Future<void> _seed(Profile u) async {
    if (_seeding) return;
    final app = context.read<AppState>();
    setState(() => _seeding = true);
    try {
      double lat = kCity.lat;
      double lng = kCity.lng;
      if (u.isDonor && u.lat != null && u.lng != null) {
        lat = u.lat!;
        lng = u.lng!;
      }
      await app.backend.seedSampleDonors(lat, lng, 60);
      app.showToast('Added 60 sample donors nearby.');
    } catch (e) {
      app.showToast(errText(e, 'Could not add sample donors.'));
    } finally {
      if (mounted) setState(() => _seeding = false);
    }
  }

  Future<void> _reset() async {
    if (_resetting) return;
    final app = context.read<AppState>();
    if (!_confirmReset) {
      setState(() => _confirmReset = true);
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _confirmReset = false);
      });
      return;
    }
    _timer?.cancel();
    final local = app.backend.kind == 'local';
    setState(() {
      _confirmReset = false;
      _resetting = true;
    });
    try {
      await app.backend.clearSampleDonors();
      app.showToast(local ? 'Demo data reset.' : 'Sample donors removed.');
    } catch (e) {
      app.showToast(errText(e, 'Could not reset.'));
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
  }

  Future<void> _logout() async {
    final app = context.read<AppState>();
    try {
      await app.signOut();
    } catch (e) {
      app.showToast(errText(e, 'Could not sign out.'));
    }
  }

  String _dateOf(int ms) => niceDate(dateStr(DateTime.fromMillisecondsSinceEpoch(ms)));

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.profile;
    if (u == null) return const SizedBox.shrink();
    final kind = app.backend.kind;
    final settings = SettingsStore.current;

    final hist = app.alerts.where((a) => a.status == 'completed').toList()
      ..sort((a, b) => (b.respondedAt ?? b.notifiedAt).compareTo(a.respondedAt ?? a.notifiedAt));

    final waits = <int>{..._kWaits, settings.waitSeconds}.toList()..sort();
    final isLocal = kind == 'local';
    final resetLabel = isLocal ? 'Reset demo data' : 'Remove sample donors';
    final resetConfirm = isLocal ? 'Tap again to erase all demo data' : 'Tap again to remove sample donors';

    String status;
    if (!isEligibleDate(u.lastDonation)) {
      status = 'Eligible from ${eligibleFromText(u.lastDonation)}';
    } else {
      status = u.available ? 'Ready to donate' : 'Not available';
    }

    final initial = u.name.isEmpty ? '?' : u.name.substring(0, 1).toUpperCase();

    return PageList(
      children: [
        ScreenHeader(
          title: 'Profile',
          trailing: Pill(kind == 'firebase' ? 'Using Firebase' : 'Offline demo mode'),
        ),
        AppCard(
          child: vstack([
            Row(
              children: [
                if (u.isDonor && u.group != null)
                  BloodBadge(u.group!, size: BadgeSize.lg)
                else
                  BloodBadge(initial, size: BadgeSize.lg, dim: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(u.name, style: displayText(size: 20, weight: FontWeight.w800)),
                      Text(fmtPhone(u.phone), style: bodyText(size: 15, color: BL.muted)),
                      Text(
                        u.isDonor ? 'Donor · ${u.area ?? ''}' : 'Not registered as donor',
                        style: bodyText(size: 13, color: BL.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (u.isDonor)
              KvList([
                ['Donations', '${u.donations}'],
                ['Last donation', u.lastDonation != null ? niceDate(u.lastDonation!) : 'None yet'],
                ['Status', status],
                ['Requests posted', '${app.myRequests.length}'],
              ]),
            BlButton(
              label: u.isDonor ? 'Edit donor details' : 'Register as donor',
              kind: BtnKind.ghost,
              small: true,
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DonorScreen()));
              },
            ),
          ], gap: 12),
        ),
        if (u.isDonor)
          AppCard(
            child: vstack([
              Text('Donation history', style: bodyText(size: 17, weight: FontWeight.w700)),
              if (hist.isNotEmpty)
                Column(
                  children: spaced([
                    for (final a in hist)
                      ItemRow(
                        leading: BloodBadge(a.group, size: BadgeSize.sm, dim: true),
                        trailing: const Pill('Donated', tone: PillTone.ok),
                        child: ItemText(a.hospital.name, lines: [_dateOf(a.respondedAt ?? a.notifiedAt)]),
                      ),
                  ], 8),
                )
              else
                Text(
                  'Donations you complete through BloodLink appear here.',
                  style: bodyText(size: 13, color: BL.muted),
                ),
            ], gap: 10),
          ),
        AppCard(
          child: vstack([
            Text('Demo controls', style: bodyText(size: 17, weight: FontWeight.w700)),
            Text(
              'Sample donors around Hyderabad answer on their own so the full flow can be shown on one phone.',
              style: bodyText(size: 13, color: BL.muted),
            ),
            Field(
              label: 'Sample donor behaviour',
              child: BlDropdown<SimMode>(
                value: settings.mode,
                hint: 'Select',
                items: [
                  for (final m in _kModes)
                    DropdownMenuItem<SimMode>(
                      value: m[0] as SimMode,
                      child: Text(
                        m[1] as String,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: bodyText(size: 13.5),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) _change(mode: v);
                },
              ),
            ),
            Field(
              label: 'Wait before widening the radius',
              child: BlDropdown<int>(
                value: settings.waitSeconds,
                hint: 'Select',
                items: [
                  for (final w in waits) DropdownMenuItem<int>(value: w, child: Text('$w seconds')),
                ],
                onChanged: (v) {
                  if (v != null) _change(wait: v);
                },
              ),
            ),
            if (kind == 'firebase')
              BlButton(
                label: _seeding ? 'Adding sample donors...' : 'Add 60 sample donors near me',
                kind: BtnKind.ghost,
                small: true,
                onPressed: _seeding ? null : () => _seed(u),
              ),
            BlButton(
              label: _confirmReset ? resetConfirm : resetLabel,
              kind: BtnKind.danger,
              small: true,
              onPressed: _resetting ? null : _reset,
            ),
          ], gap: 12),
        ),
        BlButton(label: 'Sign out', kind: BtnKind.ghost, onPressed: _logout),
      ],
    );
  }
}
