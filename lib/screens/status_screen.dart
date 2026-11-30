import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../engine/actions.dart';
import '../engine/rules.dart';
import '../engine/settings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/app_card.dart';
import '../widgets/blood_badge.dart';
import '../widgets/buttons.dart';
import '../widgets/radar.dart';
import '../widgets/status_pill.dart';
import 'request_screen.dart';

/// Status of one of my requests. [requestId] null shows my latest request.
/// Give the widget a key derived from [requestId] so state is rebuilt when it changes.
class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key, this.requestId});

  final String? requestId;

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  BloodRequest? _subReq;
  bool _subLoaded = false;
  StreamSubscription<BloodRequest?>? _reqSub;

  String? _subId; // request the responses/contacts subscriptions belong to
  StreamSubscription<List<DonorResponse>>? _respSub;
  StreamSubscription<Map<String, Contact>>? _contSub;
  List<DonorResponse> _responses = const [];
  Map<String, Contact> _contacts = const {};

  List<PublicDonor> _donors = const [];
  String? _donorsKey;
  int _donorsSeq = 0;

  bool _logOpen = false;
  bool _confirmCancel = false;
  bool _busy = false;
  Timer? _confirmTimer;

  @override
  void initState() {
    super.initState();
    final id = widget.requestId;
    if (id != null) {
      final backend = context.read<AppState>().backend;
      _reqSub = backend.request(id).listen(
        (r) {
          if (!mounted) return;
          setState(() {
            _subReq = r;
            _subLoaded = true;
          });
        },
        onError: (Object e) {
          debugPrint('request stream error: $e');
          if (mounted) setState(() => _subLoaded = true);
        },
      );
    }
  }

  @override
  void dispose() {
    _reqSub?.cancel();
    _respSub?.cancel();
    _contSub?.cancel();
    _confirmTimer?.cancel();
    super.dispose();
  }

  void _resubscribe(String? reqId) {
    if (!mounted || _subId != reqId) return;
    _respSub?.cancel();
    _contSub?.cancel();
    _respSub = null;
    _contSub = null;
    setState(() {
      _responses = const [];
      _contacts = const {};
    });
    if (reqId == null) return;
    final app = context.read<AppState>();
    final uid = app.user?.uid;
    if (uid == null) return;
    _respSub = app.backend.responsesForRequest(reqId, uid).listen(
      (r) {
        if (mounted) setState(() => _responses = r);
      },
      onError: (Object e) => debugPrint('responses stream error: $e'),
    );
    _contSub = app.backend.donorContacts(reqId).listen(
      (c) {
        if (mounted) setState(() => _contacts = c);
      },
      onError: (Object e) => debugPrint('contacts stream error: $e'),
    );
  }

  Future<void> _loadDonors(Hospital h, String key) async {
    final seq = ++_donorsSeq;
    try {
      final list = await context.read<AppState>().backend.findDonorsWithin(h.lat, h.lng, 20);
      if (!mounted || seq != _donorsSeq || _donorsKey != key) return;
      setState(() => _donors = list);
    } catch (e) {
      debugPrint('donor lookup failed: $e');
    }
  }

  Future<void> _run(Future<void> Function() fn, String? okMsg) async {
    if (_busy) return;
    final app = context.read<AppState>();
    setState(() => _busy = true);
    try {
      await fn();
      if (okMsg != null) app.showToast(okMsg);
    } catch (e) {
      app.showToast(errText(e, 'Something went wrong.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onCancel(BloodRequest req) {
    final app = context.read<AppState>();
    if (_confirmCancel) {
      _confirmTimer?.cancel();
      setState(() => _confirmCancel = false);
      final responses = List<DonorResponse>.from(_responses);
      _run(() => cancelRequest(app.backend, req, responses), 'Request cancelled.');
    } else {
      setState(() => _confirmCancel = true);
      _confirmTimer?.cancel();
      _confirmTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _confirmCancel = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.user;
    if (me == null) return const SizedBox.shrink();

    // pick the request to show
    BloodRequest? req;
    final id = widget.requestId;
    if (id != null) {
      BloodRequest? fromList;
      for (final r in app.myRequests) {
        if (r.id == id) fromList = r;
      }
      req = _subLoaded ? _subReq : fromList;
      if (req != null && req.requesterId != me.uid) req = null;
    }
    final BloodRequest? latest = app.myRequests.isEmpty ? null : app.myRequests.first;
    final loadingId = id != null && !_subLoaded && req == null;
    if (id == null || (_subLoaded && req == null)) req = latest;

    if (loadingId || (req == null && !app.requestsReady)) {
      return const SafeArea(child: Center(child: CircularProgressIndicator(color: BL.blood)));
    }

    // keep subscriptions in step with the shown request
    final reqId = req?.id;
    if (reqId != _subId) {
      _subId = reqId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _resubscribe(reqId));
    }
    if (req != null) {
      final key = '${req.id}:${req.stage}';
      if (key != _donorsKey) {
        _donorsKey = key;
        final h = req.hospital;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _donorsKey == key) _loadDonors(h, key);
        });
      }
    }

    if (req == null) {
      return PageList(
        children: [
          const ScreenHeader(title: 'My requests'),
          EmptyState(
            icon: Icons.track_changes_rounded,
            message: 'You have not requested blood yet.',
            action: BlButton(
              label: 'Request blood',
              expand: false,
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RequestScreen()));
              },
            ),
          ),
        ],
      );
    }

    final BloodRequest r0 = req;
    final rs = List<DonorResponse>.from(_responses)..sort((a, b) => a.dist.compareTo(b.dist));
    int n(String s) => rs.where((r) => r.status == s).length;
    final acc = rs.where((r) => r.status == 'accepted').toList();
    final others = rs.where((r) => r.status != 'accepted').toList();
    final open = r0.isOpen;
    final searching = r0.status == 'searching';
    final donorMap = <String, PublicDonor>{for (final d in _donors) d.id: d};
    final stage = r0.stage.clamp(0, 2).toInt();

    return PageList(
      children: [
        ScreenHeader(
          title: 'Request status',
          sub: 'Posted ${agoText(r0.createdAt)}',
          trailing: StatusPill(request: r0),
        ),
        AppCard(
          child: Row(
            children: [
              BloodBadge(r0.group, size: BadgeSize.lg),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r0.patient, style: bodyText(size: 17, weight: FontWeight.w700)),
                    Text(r0.hospital.name, style: bodyText(size: 13, color: BL.muted)),
                    Text(
                      '${plural(r0.units, 'unit')} · ${kUrgency[r0.urgency] ?? r0.urgency}',
                      style: bodyText(size: 13, color: BL.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Radar(req: r0, donors: _donors, responses: _responses),
        Row(
          children: [
            for (var i = 0; i < kRadii.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _TrackCell(km: kRadii[i], index: i, stage: stage, searching: searching)),
            ],
          ],
        ),
        if (searching) _Countdown(req: r0),
        FlexGrid(
          columns: 4,
          children: [
            _CountCell(value: '${rs.length}', label: 'Alerted'),
            _CountCell(value: '${n('seen')}', label: 'Seen'),
            _CountCell(value: '${n('declined')}', label: 'Declined'),
            _CountCell(value: '${acc.length}/${r0.units}', label: 'Accepted'),
          ],
        ),
        if (r0.status == 'expired')
          AppCard(
            soft: true,
            child: vstack([
              Text('No donor accepted within 20 km', style: bodyText(size: 17, weight: FontWeight.w700)),
              Text('Post the request again to alert donors once more.',
                  style: bodyText(size: 13, color: BL.muted)),
              BlButton(
                label: 'Request again',
                onPressed: () {
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RequestScreen()));
                },
              ),
            ]),
          ),
        if (acc.isNotEmpty) ...[
          const SectionLabel('Donors who accepted'),
          ...spaced([
            for (final r in acc) _acceptedRow(r, r0, donorMap[r.donorId], _contacts[r.donorId]),
          ], 8),
        ],
        if (others.isNotEmpty) ...[
          const SectionLabel('Other matched donors'),
          ...spaced([
            for (final r in others) _otherRow(r, r0, donorMap[r.donorId]),
          ], 8),
        ] else if (searching && acc.isEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'No eligible donor in this radius yet.',
              textAlign: TextAlign.center,
              style: bodyText(size: 14, color: BL.muted),
            ),
          ),
        _LogCard(
          open: _logOpen,
          log: r0.log,
          onToggle: () => setState(() => _logOpen = !_logOpen),
        ),
        if (r0.status == 'matched')
          BlButton(
            label: 'Mark donation as completed',
            kind: BtnKind.ok,
            onPressed: _busy
                ? null
                : () {
                    final backend = app.backend;
                    final responses = List<DonorResponse>.from(_responses);
                    _run(() => completeRequest(backend, r0, responses), 'Marked as completed.');
                  },
          ),
        if (open)
          BlButton(
            label: _confirmCancel ? 'Tap again to cancel this request' : 'Cancel request',
            kind: BtnKind.danger,
            onPressed: _busy ? null : () => _onCancel(r0),
          ),
        if (app.myRequests.length > 1) ...[
          const SectionLabel('Earlier requests'),
          ...spaced([
            for (final r in app.myRequests.where((x) => x.id != r0.id))
              ItemRow(
                onTap: () => app.openStatus(r.id),
                leading: BloodBadge(r.group, size: BadgeSize.sm, dim: true),
                trailing: StatusPill(request: r),
                child: ItemText(r.patient, lines: ['${r.hospital.name} · ${agoText(r.createdAt)}']),
              ),
          ], 8),
        ],
      ],
    );
  }

  Widget _acceptedRow(DonorResponse r, BloodRequest req, PublicDonor? pd, Contact? c) {
    final area = pd?.area;
    return ItemRow(
      accepted: true,
      leading: BloodBadge(pd?.group ?? req.group, size: BadgeSize.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            c != null ? c.name : 'Donor ${kmText(r.dist)} km away',
            style: bodyText(size: 15, weight: FontWeight.w700),
          ),
          Text(
            '${kmText(r.dist)} km away${(area != null && area.isNotEmpty) ? ' · $area' : ''}',
            style: bodyText(size: 13, color: BL.muted),
          ),
          const SizedBox(height: 4),
          if (c != null)
            Row(
              children: [
                Flexible(
                  child: Text(fmtPhone(c.phone), style: bodyText(size: 15, weight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Call ${c.name}',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(backgroundColor: BL.ok, foregroundColor: Colors.white),
                  onPressed: () => openUrl('tel:+91${c.phone}'),
                  icon: const Icon(Icons.phone_rounded, size: 18),
                ),
              ],
            )
          else
            Text('Sharing contact…', style: bodyText(size: 13, color: BL.muted)),
        ],
      ),
    );
  }

  Widget _otherRow(DonorResponse r, BloodRequest req, PublicDonor? pd) {
    PillTone tone = PillTone.neutral;
    String label = r.status;
    switch (r.status) {
      case 'notified':
        label = 'Alert sent';
        tone = PillTone.red;
        break;
      case 'seen':
        label = 'Seen';
        tone = PillTone.warn;
        break;
      case 'declined':
        label = 'Declined';
        break;
      case 'closed':
        label = 'Closed';
        break;
      case 'completed':
        label = 'Completed';
        tone = PillTone.ok;
        break;
    }
    return ItemRow(
      leading: BloodBadge(pd?.group ?? req.group, size: BadgeSize.sm, dim: true),
      trailing: Pill(label, tone: tone),
      child: ItemText(
        'Donor ${kmText(r.dist)} km away',
        lines: const ['Name and number hidden until they accept'],
      ),
    );
  }
}

class _TrackCell extends StatelessWidget {
  const _TrackCell({
    required this.km,
    required this.index,
    required this.stage,
    required this.searching,
  });

  final int km;
  final int index;
  final int stage;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    Color bg = BL.pillBg;
    Color fg = BL.muted;
    String text = 'Next';
    if (index < stage) {
      bg = BL.bloodTint;
      fg = BL.blood;
      text = 'Searched';
    } else if (index == stage) {
      if (searching) {
        bg = BL.blood;
        fg = Colors.white;
        text = 'Searching';
      } else {
        bg = BL.bloodTint;
        fg = BL.blood;
        text = 'Stopped here';
      }
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text('$km km', style: displayText(size: 17, weight: FontWeight.w800, color: fg)),
          Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: bodyText(size: 12, weight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}

class _CountCell extends StatelessWidget {
  const _CountCell({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      decoration: BoxDecoration(
        color: BL.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: BL.line),
      ),
      child: Column(
        children: [
          Text(value, style: displayText(size: 20, weight: FontWeight.w800)),
          Text(label, style: bodyText(size: 11.5, color: BL.muted)),
        ],
      ),
    );
  }
}

class _Countdown extends StatefulWidget {
  const _Countdown({required this.req});
  final BloodRequest req;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.req;
    final waitMs = SettingsStore.current.waitSeconds * 1000;
    final leftMs = req.stageStartedAt + waitMs - DateTime.now().millisecondsSinceEpoch;
    final left = math.max(0, (leftMs / 1000).ceil());
    final text = req.stage < 2
        ? 'Widening to ${kRadii[req.stage + 1]} km in ${left}s if nobody accepts'
        : 'Search ends in ${left}s if nobody accepts';
    return Text(text, textAlign: TextAlign.center, style: bodyText(size: 13, color: BL.muted));
  }
}

class _LogCard extends StatelessWidget {
  const _LogCard({required this.open, required this.log, required this.onToggle});

  final bool open;
  final List<LogEntry> log;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(child: Text('Matching log', style: bodyText(size: 15, weight: FontWeight.w700))),
                  Icon(open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                      color: BL.muted),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: spaced([
                  for (final l in log)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 64,
                          child: Text(clockText(l.t), style: bodyText(size: 12.5, color: BL.muted)),
                        ),
                        Expanded(child: Text(l.msg, style: bodyText(size: 13))),
                      ],
                    ),
                ], 6),
              ),
            ),
        ],
      ),
    );
  }
}
