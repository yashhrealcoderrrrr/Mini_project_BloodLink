import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../engine/places.dart';
import '../engine/rules.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/app_card.dart';
import '../widgets/blood_badge.dart';
import '../widgets/buttons.dart';
import '../widgets/status_pill.dart';
import 'donor_screen.dart';
import 'request_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _compat = 'O+';
  Map<String, int> _near = {for (final g in kGroups) g: 0};
  DateTime? _loadedAt;
  bool _loading = false;
  bool _refreshQueued = false;

  @override
  void initState() {
    super.initState();
    _loadNear();
  }

  Future<void> _loadNear() async {
    if (_loading) return;
    _loading = true;
    final app = context.read<AppState>();
    final u = app.profile;
    final uid = app.user?.uid;
    double lat = kCity.lat;
    double lng = kCity.lng;
    if (u != null && u.isDonor && u.lat != null && u.lng != null) {
      lat = u.lat!;
      lng = u.lng!;
    }
    try {
      final list = await app.backend.findDonorsWithin(lat, lng, 10);
      if (!mounted) return;
      final counts = {for (final g in kGroups) g: 0};
      for (final d in list) {
        final g = d.group;
        if (d.id == uid || !d.available || !isEligibleDate(d.lastDonation) || g == null) continue;
        if (!counts.containsKey(g)) continue;
        counts[g] = (counts[g] ?? 0) + 1;
      }
      setState(() {
        _near = counts;
        _loadedAt = DateTime.now();
      });
    } catch (e) {
      debugPrint('near donors failed: $e');
      if (mounted) setState(() => _loadedAt = DateTime.now());
    } finally {
      _loading = false;
    }
  }

  Future<void> _toggleAvail(Profile u) async {
    final app = context.read<AppState>();
    final uid = app.user?.uid;
    if (uid == null) return;
    final next = !u.available;
    try {
      await app.backend.saveProfile(uid, {'available': next});
      app.showToast(next ? 'You will receive nearby requests.' : 'You will not receive requests.');
    } catch (e) {
      app.showToast(errText(e, 'Could not save.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.profile;
    if (u == null) return const SizedBox.shrink();

    // refresh the nearby counts when coming back to this tab after a while
    final at = _loadedAt;
    if (app.tab == Tabs.home && !_loading && !_refreshQueued && at != null &&
        DateTime.now().difference(at).inSeconds > 20) {
      _refreshQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refreshQueued = false;
        if (mounted) _loadNear();
      });
    }

    final pend = app.pendingAlerts;
    final active = app.activeRequest;
    final gives = kGroups.where((g) => canDonate(_compat, g)).toList();
    final takes = kGroups.where((g) => canDonate(g, _compat)).toList();
    final area = u.area;
    final place = (u.isDonor && area != null && area.isNotEmpty)
        ? (area == 'Current location' ? area : '$area, Hyderabad')
        : 'Hyderabad';

    Widget? elig;
    if (u.isDonor) {
      if (isEligibleDate(u.lastDonation)) {
        elig = u.available ? const Pill('Ready to donate', tone: PillTone.ok) : const Pill('Not available');
      } else {
        elig = Pill('Eligible from ${eligibleFromText(u.lastDonation)}', tone: PillTone.warn);
      }
    }

    return PageList(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(place, style: bodyText(size: 13, color: BL.muted)),
                  const SizedBox(height: 2),
                  Text('Hi, ${firstName(u.name)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: displayText(size: 26, weight: FontWeight.w800, height: 1.1)),
                ],
              ),
            ),
            if (u.isDonor && u.group != null) ...[
              const SizedBox(width: 12),
              BloodBadge(u.group!),
            ],
          ],
        ),
        if (pend.isNotEmpty)
          AppCard(
            soft: true,
            onTap: () => app.goTab(Tabs.incoming),
            child: Row(
              children: [
                BloodBadge(pend.first.group, size: BadgeSize.sm),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${pend.length} blood ${pend.length == 1 ? 'request needs' : 'requests need'} you',
                        style: bodyText(size: 17, weight: FontWeight.w700),
                      ),
                      Text(
                        '${pend.first.hospital.name}, ${kmText(pend.first.dist)} km away',
                        style: bodyText(size: 13, color: BL.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Pill('Open', tone: PillTone.red, live: true),
              ],
            ),
          ),
        if (active != null)
          AppCard(
            onTap: () => app.openStatus(active.id),
            child: Row(
              children: [
                BloodBadge(active.group, size: BadgeSize.sm),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your request for ${active.patient}',
                          style: bodyText(size: 17, weight: FontWeight.w700)),
                      Text(active.hospital.name, style: bodyText(size: 13, color: BL.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(request: active),
              ],
            ),
          ),
        AppCard(
          hero: true,
          child: vstack([
            Text('Need blood urgently?',
                style: displayText(size: 24, weight: FontWeight.w800, color: Colors.white, height: 1.15)),
            Text(
              'We alert compatible donors within 5 km of the hospital first, then 10 km, then 20 km.',
              style: bodyText(size: 14.5, color: BL.bloodSoftText, height: 1.35),
            ),
            BlButton(
              label: 'Request blood',
              kind: BtnKind.light,
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RequestScreen()));
              },
            ),
          ]),
        ),
        if (u.isDonor)
          AppCard(
            child: vstack([
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Available to donate', style: bodyText(size: 17, weight: FontWeight.w700)),
                        Text('Turn off when you cannot be reached.',
                            style: bodyText(size: 13, color: BL.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Switch(
                    value: u.available,
                    onChanged: (_) => _toggleAvail(u),
                    activeTrackColor: BL.ok,
                    inactiveTrackColor: const Color(0xFFD9CBCE),
                    thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
                    trackOutlineColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      u.lastDonation != null
                          ? 'Last donated ${niceDate(u.lastDonation!)}'
                          : 'No donation recorded yet',
                      style: bodyText(size: 13, color: BL.muted),
                    ),
                  ),
                  if (elig != null) ...[const SizedBox(width: 8), Flexible(child: elig)],
                ],
              ),
            ], gap: 8),
          )
        else
          AppCard(
            child: vstack([
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: BL.bloodTint,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.water_drop, color: BL.blood, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Become a donor', style: bodyText(size: 17, weight: FontWeight.w700)),
                        Text('One donation can save up to three lives.',
                            style: bodyText(size: 13, color: BL.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              BlButton(
                label: 'Register as donor',
                kind: BtnKind.ghost,
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DonorScreen()));
                },
              ),
            ]),
          ),
        AppCard(
          child: vstack([
            Row(
              children: [
                Expanded(
                  child: Text('Ready donors within 10 km',
                      style: bodyText(size: 17, weight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                Text(u.isDonor ? 'of you' : 'of city centre', style: bodyText(size: 13, color: BL.muted)),
              ],
            ),
            FlexGrid(
              columns: 4,
              children: [for (final g in kGroups) _StatCell(group: g, count: _near[g] ?? 0)],
            ),
          ], gap: 12),
        ),
        AppCard(
          child: vstack([
            Text('Who can give to whom', style: bodyText(size: 17, weight: FontWeight.w700)),
            _CompatPicker(value: _compat, onChanged: (g) => setState(() => _compat = g)),
            _CompatLine(label: '$_compat can donate to', groups: gives),
            _CompatLine(label: '$_compat can receive from', groups: takes),
          ], gap: 12),
        ),
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.group, required this.count});
  final String group;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: BL.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: BL.line),
      ),
      child: Column(
        children: [
          Text('$count',
              style: displayText(
                  size: 17, weight: FontWeight.w800, color: count == 0 ? const Color(0xFFC9B9BD) : BL.ink)),
          Text(group, style: bodyText(size: 12, color: BL.muted)),
        ],
      ),
    );
  }
}

class _CompatPicker extends StatelessWidget {
  const _CompatPicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return FlexGrid(
      columns: 4,
      children: [
        for (final g in kGroups)
          Material(
            color: g == value ? BL.blood : BL.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: BorderSide(color: g == value ? BL.blood : BL.line, width: 1.5),
            ),
            child: InkWell(
              onTap: () => onChanged(g),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                child: Text(g,
                    style: displayText(
                        size: 16, weight: FontWeight.w700, color: g == value ? Colors.white : BL.ink)),
              ),
            ),
          ),
      ],
    );
  }
}

class _CompatLine extends StatelessWidget {
  const _CompatLine({required this.label, required this.groups});
  final String label;
  final List<String> groups;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(label, style: bodyText(size: 13, color: BL.muted)),
        for (final g in groups)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: BL.bloodTint, borderRadius: BorderRadius.circular(8)),
            child: Text(g, style: displayText(size: 14, weight: FontWeight.w700, color: BL.blood)),
          ),
      ],
    );
  }
}
