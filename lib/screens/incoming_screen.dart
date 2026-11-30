import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../engine/actions.dart';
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

class IncomingScreen extends StatefulWidget {
  const IncomingScreen({super.key});

  @override
  State<IncomingScreen> createState() => _IncomingScreenState();
}

class _IncomingScreenState extends State<IncomingScreen> {
  String? _busyId;
  final Set<String> _marked = {};

  /// Opening the list marks notified alerts as seen.
  void _markSeen(AppState app) {
    final backend = app.backend;
    for (final a in app.alerts) {
      if (a.status != 'notified' || _marked.contains(a.id)) continue;
      final key = a.id;
      _marked.add(key);
      backend
          .updateResponse(key, {'status': 'seen', 'seenAt': DateTime.now().millisecondsSinceEpoch})
          .catchError((Object e) {
        debugPrint('mark seen failed: $e');
        _marked.remove(key);
      });
    }
  }

  Future<void> _respond(DonorResponse a, bool accept) async {
    if (_busyId != null) return;
    final app = context.read<AppState>();
    final me = app.profile;
    if (me == null) return;
    setState(() => _busyId = a.id);
    try {
      await respondToAlert(app.backend, me, a, accept);
      if (accept) app.showToast('Thank you. Your number is now shared with the requester.');
    } catch (e) {
      app.showToast(errText(e, 'Could not send your answer.'));
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final u = app.profile;
    if (u == null) return const SizedBox.shrink();

    if (!u.isDonor) {
      return PageList(
        children: [
          const ScreenHeader(title: 'Incoming requests'),
          EmptyState(
            icon: Icons.notifications_rounded,
            message: 'Register as a donor to receive blood requests near you.',
            action: BlButton(
              label: 'Become a donor',
              expand: false,
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DonorScreen()));
              },
            ),
          ),
        ],
      );
    }

    if (app.tab == Tabs.incoming) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.read<AppState>().tab == Tabs.incoming) {
          _markSeen(context.read<AppState>());
        }
      });
    }

    final alerts = app.alerts;
    final pend = alerts.where((a) => a.isPending).toList();
    final mine = alerts.where((a) => a.status == 'accepted').toList();
    final past = alerts.where((a) => !a.isPending && a.status != 'accepted').toList();

    String blocked = '';
    if (!u.available) {
      blocked = 'You are marked unavailable, so new requests will not reach you.';
    } else if (!isEligibleDate(u.lastDonation) && u.lastDonation != null) {
      blocked =
          'You donated on ${niceDate(u.lastDonation!)}. New requests resume from ${eligibleFromText(u.lastDonation)}.';
    }

    String pastLabel(DonorResponse a) {
      switch (a.status) {
        case 'declined':
          return 'You declined';
        case 'closed':
          return 'Closed';
        case 'completed':
          return 'Donated';
        default:
          return a.status;
      }
    }

    return PageList(
      children: [
        ScreenHeader(
          title: 'Incoming requests',
          sub: 'Matched to you by blood group, distance and eligibility.',
          trailing: u.group != null ? BloodBadge(u.group!, size: BadgeSize.sm) : null,
        ),
        if (blocked.isNotEmpty)
          AppCard(soft: true, child: Text(blocked, style: bodyText(size: 14))),
        if (pend.isNotEmpty) ...[
          for (final a in pend)
            AppCard(
              child: vstack([
                _AlertHead(a: a),
                _AlertFacts(a: a, profile: u),
                Row(
                  children: [
                    Expanded(
                      child: BlButton(
                        label: 'Decline',
                        kind: BtnKind.ghost,
                        onPressed: _busyId != null ? null : () => _respond(a, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BlButton(
                        label: 'Accept',
                        onPressed: _busyId != null ? null : () => _respond(a, true),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const Icon(Icons.shield_outlined, size: 16, color: BL.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Your number is shared only if you accept.',
                        style: bodyText(size: 13, color: BL.muted),
                      ),
                    ),
                  ],
                ),
              ], gap: 12),
            ),
        ] else
          const EmptyState(
            icon: Icons.notifications_rounded,
            message: 'No open requests for you right now.',
          ),
        if (mine.isNotEmpty) ...[
          const SectionLabel('Requests you accepted'),
          for (final a in mine) _AcceptedCard(key: ValueKey<String>(a.id), a: a, profile: u),
        ],
        if (past.isNotEmpty) ...[
          const SectionLabel('Earlier'),
          ...spaced([
            for (final a in past)
              ItemRow(
                leading: BloodBadge(a.group, size: BadgeSize.sm, dim: true),
                trailing: Pill(pastLabel(a)),
                child: ItemText(a.hospital.name, lines: [agoText(a.notifiedAt)]),
              ),
          ], 8),
        ],
      ],
    );
  }
}

class _AlertHead extends StatelessWidget {
  const _AlertHead({required this.a});
  final DonorResponse a;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        BloodBadge(a.group),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${plural(a.units, 'unit')} needed', style: bodyText(size: 17, weight: FontWeight.w700)),
              Text(a.hospital.name, style: bodyText(size: 13, color: BL.muted)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Pill('${kmText(a.dist)} km', tone: PillTone.red),
      ],
    );
  }
}

class _AlertFacts extends StatelessWidget {
  const _AlertFacts({required this.a, required this.profile});
  final DonorResponse a;
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    return KvList([
      ['Urgency', kUrgency[a.urgency] ?? a.urgency],
      ['Your group', '${profile.group ?? ''} can give to ${a.group}'],
      ['Posted', agoText(a.requestCreatedAt)],
      if (a.note.isNotEmpty) ['Note', a.note],
    ]);
  }
}

class _AcceptedCard extends StatefulWidget {
  const _AcceptedCard({super.key, required this.a, required this.profile});
  final DonorResponse a;
  final Profile profile;

  @override
  State<_AcceptedCard> createState() => _AcceptedCardState();
}

class _AcceptedCardState extends State<_AcceptedCard> {
  Contact? _contact;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await context.read<AppState>().backend.requesterContact(widget.a.requestId);
      if (!mounted) return;
      setState(() {
        _contact = c;
        _loaded = true;
      });
    } catch (e) {
      debugPrint('requester contact failed: $e');
      if (mounted) setState(() => _loaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final c = _contact;
    return AppCard(
      child: vstack([
        _AlertHead(a: a),
        _AlertFacts(a: a, profile: widget.profile),
        ItemRow(
          accepted: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Contact the requester', style: bodyText(size: 13, color: BL.muted)),
              Text(c != null ? c.name : 'Requester', style: bodyText(size: 15, weight: FontWeight.w700)),
              const SizedBox(height: 4),
              if (c != null)
                Row(
                  children: [
                    Flexible(
                      child: Text(fmtPhone(c.phone), style: bodyText(size: 15, weight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Call requester',
                      visualDensity: VisualDensity.compact,
                      style: IconButton.styleFrom(backgroundColor: BL.ok, foregroundColor: Colors.white),
                      onPressed: () => openUrl('tel:+91${c.phone}'),
                      icon: const Icon(Icons.phone_rounded, size: 18),
                    ),
                  ],
                )
              else
                Text(
                  _loaded ? 'Contact not available yet' : 'Loading contact…',
                  style: bodyText(size: 13, color: BL.muted),
                ),
            ],
          ),
        ),
        BlButton(
          label: 'Open hospital in Maps',
          kind: BtnKind.ghost,
          small: true,
          icon: Icons.place_rounded,
          onPressed: () => openUrl(
              'https://www.google.com/maps/search/?api=1&query=${a.hospital.lat},${a.hospital.lng}'),
        ),
        const Align(alignment: Alignment.centerLeft, child: Pill('You accepted', tone: PillTone.ok)),
      ], gap: 10),
    );
  }
}
