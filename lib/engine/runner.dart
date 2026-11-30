// Matching engine. Runs in the requester's app while a request is "searching"
// (this is the logic a Cloud Function would run). Uses only the Backend interface.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/backend.dart';
import '../models/models.dart';
import 'rules.dart';
import 'settings.dart';

class _Plan {
  final String? name;
  final String? phone;
  final double dist;
  final int seenAt;
  bool seenDone = false;
  String? act; // 'accept' | 'decline' | null
  int actAt = 0;
  bool done = false;
  _Plan({required this.name, required this.phone, required this.dist, required this.seenAt});
}

class _Cand {
  final PublicDonor d;
  final double dist;
  _Cand(this.d, this.dist);
}

String _km(double v) => v == v.roundToDouble() ? v.round().toString() : v.toString();

class SearchRunner {
  final Backend backend;
  final String requestId;

  SearchRunner(this.backend, this.requestId);

  final math.Random _rng = math.Random();

  BloodRequest? _req;
  List<DonorResponse> _responses = const [];
  bool _stopped = false;
  bool _started = false;
  bool _busy = false;
  bool _finished = false;
  int _lastAnnounced = -1; // guards against stale snapshots
  int _wroteStage = -1;
  int _lastQuery = 0;
  final Map<String, _Plan> _plans = {}; // donorId -> plan
  final Map<String, PublicDonor> _donorCache = {};

  StreamSubscription<BloodRequest?>? _reqSub;
  StreamSubscription<List<DonorResponse>>? _respSub;
  Timer? _timer;

  bool _isPending(DonorResponse r) => r.status == 'notified' || r.status == 'seen';

  void start() {
    if (_started || _stopped) return;
    _started = true;
    _reqSub = backend.request(requestId).listen((r) {
      final first = _req == null;
      _req = r;
      if (r != null && _respSub == null && !_stopped) {
        _respSub = backend.responsesForRequest(requestId, r.requesterId).listen(
          (list) {
            _responses = list;
          },
          onError: (Object e) => debugPrint('BloodLink runner responses stream: $e'),
        );
      }
      if (first && r != null) {
        Timer(Duration.zero, _tick);
      }
    }, onError: (Object e) => debugPrint('BloodLink runner request stream: $e'));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void dispose() {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    _reqSub?.cancel();
    _reqSub = null;
    _respSub?.cancel();
    _respSub = null;
  }

  Future<void> _tick() async {
    if (_busy || _stopped) return;
    _busy = true;
    try {
      await _step();
    } catch (e) {
      debugPrint('BloodLink search runner: $e');
    } finally {
      _busy = false;
    }
  }

  DonorResponse _patched(DonorResponse r, {String? status, int? seenAt, int? respondedAt}) {
    return DonorResponse(
      requestId: r.requestId,
      requesterId: r.requesterId,
      donorId: r.donorId,
      sim: r.sim,
      status: status ?? r.status,
      dist: r.dist,
      stage: r.stage,
      notifiedAt: r.notifiedAt,
      seenAt: seenAt ?? r.seenAt,
      respondedAt: respondedAt ?? r.respondedAt,
      donorAck: r.donorAck,
      group: r.group,
      units: r.units,
      hospital: r.hospital,
      urgency: r.urgency,
      note: r.note,
      requestCreatedAt: r.requestCreatedAt,
    );
  }

  Future<void> _step() async {
    final req = _req;
    if (req == null || req.status != 'searching' || _finished) return;
    if (req.stage < _wroteStage) return; // our own stage change has not synced back yet

    final now = DateTime.now().millisecondsSinceEpoch;
    final settings = SettingsStore.current;
    final waitMs = settings.waitSeconds * 1000;
    final mode = settings.mode;
    final stage = req.stage;
    final radius = kRadii[math.min(math.max(stage, 0), kRadii.length - 1)];
    final announced = math.max(req.announcedStage, _lastAnnounced);
    final needAnnounce = announced < stage;

    // local view of responses, updated as we write
    final Map<String, DonorResponse> view = {for (final r in _responses) r.donorId: r};
    int acceptedCount() => view.values.where((r) => r.status == 'accepted').length;
    var justAnnounced = false;

    Future<void> writeResp(String donorId, Map<String, dynamic> patch,
        {String? status, int? seenAt, int? respondedAt}) async {
      final r = view[donorId];
      if (r == null) return;
      final next = _patched(r, status: status, seenAt: seenAt, respondedAt: respondedAt);
      view[donorId] = next;
      await backend.updateResponse(next.id, patch);
    }

    // plans sample donors for a list of candidates (all sim)
    void planSims(List<_Cand> list) {
      if (mode == SimMode.manual) return;
      final plannedAccepts = _plans.values.where((p) => p.act == 'accept' && !p.done).length;
      var need = req.units - acceptedCount() - plannedAccepts;
      final willAccept = mode == SimMode.instant || (mode == SimMode.guided && stage >= 1);
      for (final c in list) {
        final p = _Plan(
          name: c.d.simName,
          phone: c.d.simPhone,
          dist: c.dist,
          seenAt: now + (waitMs * (0.08 + _rng.nextDouble() * 0.25)).round(),
        );
        if (willAccept && need > 0) {
          p.act = 'accept';
          p.actAt = now + (waitMs * (0.3 + _rng.nextDouble() * 0.25)).round();
          need--;
        } else if (_rng.nextDouble() < 0.35) {
          p.act = 'decline';
          p.actAt = now + (waitMs * (0.4 + _rng.nextDouble() * 0.35)).round();
        }
        _plans[c.d.id] = p;
      }
      if (willAccept && need > 0) {
        // nobody new in this ring: an earlier silent donor says yes
        for (final entry in _plans.entries) {
          if (need <= 0) break;
          final p = entry.value;
          final r = view[entry.key];
          if (p.act == null && !p.done && r != null && _isPending(r)) {
            p.act = 'accept';
            p.actAt = now + (waitMs * (0.3 + _rng.nextDouble() * 0.25)).round();
            need--;
          }
        }
      }
    }

    // 1. find and notify donors
    if (needAnnounce || now - _lastQuery >= 5000) {
      _lastQuery = now;
      final found = await backend.findDonorsWithin(req.hospital.lat, req.hospital.lng, radius.toDouble());
      final donors = found.where((d) => d.id != req.requesterId && canDonate(d.group, req.group)).toList();
      for (final d in donors) {
        _donorCache[d.id] = d;
      }
      var unavailable = 0;
      var recent = 0;
      final eligible = <_Cand>[];
      for (final d in donors) {
        if (!d.available) {
          unavailable++;
          continue;
        }
        if (!isEligibleDate(d.lastDonation)) {
          recent++;
          continue;
        }
        eligible.add(_Cand(d, distanceKm(req.hospital.lat, req.hospital.lng, d.lat, d.lng)));
      }
      eligible.sort((a, b) => a.dist.compareTo(b.dist));
      final fresh = eligible.where((c) => !view.containsKey(c.d.id)).toList();

      final newResponses = fresh
          .map((c) => DonorResponse(
                requestId: requestId,
                requesterId: req.requesterId,
                donorId: c.d.id,
                sim: c.d.sim,
                status: 'notified',
                dist: round1(c.dist),
                stage: stage,
                notifiedAt: now,
                seenAt: null,
                respondedAt: null,
                donorAck: false,
                group: req.group,
                units: req.units,
                hospital: req.hospital,
                urgency: req.urgency,
                note: req.note,
                requestCreatedAt: req.createdAt,
              ))
          .toList();
      final freshSims = fresh.where((c) => c.d.sim).map((c) => _Cand(c.d, round1(c.dist))).toList();

      if (needAnnounce) {
        if (newResponses.isNotEmpty) await backend.createResponses(newResponses);
        for (final r in newResponses) {
          view[r.donorId] = r;
        }
        final skipped = <String>[];
        if (recent > 0) skipped.add('$recent donated in the last 90 days');
        if (unavailable > 0) skipped.add('$unavailable marked unavailable');
        await backend.appendRequestLog(
          requestId,
          'Radius $radius km: ${plural(donors.length, 'compatible donor')} in range. '
          '${skipped.isNotEmpty ? 'Skipped ${skipped.join(', ')}. ' : ''}'
          'Push alert sent to ${plural(fresh.length, 'new donor')}.',
        );
        _lastAnnounced = stage;
        justAnnounced = true;
        planSims(freshSims);
        await backend.updateRequest(requestId, {'announcedStage': stage});
      } else if (fresh.isNotEmpty) {
        await backend.createResponses(newResponses);
        for (final r in newResponses) {
          view[r.donorId] = r;
        }
        await backend.appendRequestLog(
          requestId,
          '${plural(fresh.length, 'more eligible donor')} came into range and got the alert.',
        );
        planSims(freshSims);
      }
    }

    // adopt sample donors that already have a pending response but no plan (e.g. after a reload)
    if (mode != SimMode.manual) {
      final adopt = <_Cand>[];
      for (final r in view.values) {
        final d = _donorCache[r.donorId];
        if (r.sim && _isPending(r) && !_plans.containsKey(r.donorId) && d != null) {
          adopt.add(_Cand(d, r.dist));
        }
      }
      if (adopt.isNotEmpty) planSims(adopt);
    }

    // 2. execute due sample donor actions
    final due = _plans.entries.where((e) => !e.value.done).toList()
      ..sort((a, b) => a.value.actAt.compareTo(b.value.actAt));
    for (final entry in due) {
      final donorId = entry.key;
      final p = entry.value;
      final r = view[donorId];
      if (r == null) continue; // response not visible yet
      if (!_isPending(r)) {
        p.done = true;
        continue;
      }
      if (r.status == 'notified' && !p.seenDone && now >= p.seenAt) {
        p.seenDone = true;
        await writeResp(donorId, {'status': 'seen', 'seenAt': now}, status: 'seen', seenAt: now);
      }
      final act = p.act;
      if (act != null && now >= p.actAt) {
        p.done = true;
        if (act == 'accept') {
          if (acceptedCount() < req.units) {
            await writeResp(donorId, {'status': 'accepted', 'respondedAt': now},
                status: 'accepted', respondedAt: now);
            await backend.shareDonorContact(
              requestId,
              donorId,
              Contact(name: p.name ?? 'Donor', phone: p.phone ?? ''),
            );
            await backend.appendRequestLog(
              requestId,
              'A donor ${_km(p.dist)} km away accepted. Contact shared with the requester.',
            );
          }
        } else {
          await writeResp(donorId, {'status': 'declined', 'respondedAt': now},
              status: 'declined', respondedAt: now);
          await backend.appendRequestLog(requestId, 'A donor ${_km(p.dist)} km away declined.');
        }
      }
    }

    Future<void> closePending() async {
      final pendingIds = view.values.where(_isPending).map((r) => r.donorId).toList();
      for (final id in pendingIds) {
        await writeResp(id, {'status': 'closed'}, status: 'closed');
      }
    }

    // 3. matched?
    final accepted = acceptedCount();
    if (accepted >= req.units) {
      _finished = true;
      await backend.updateRequest(
        requestId,
        {'status': 'matched', 'closedAt': DateTime.now().millisecondsSinceEpoch},
      );
      await closePending();
      await backend.appendRequestLog(requestId, 'All ${plural(req.units, 'unit')} covered. Search stopped.');
      return;
    }

    // 4. widen the radius or end the search
    if (!justAnnounced && now - req.stageStartedAt >= waitMs) {
      if (stage < kRadii.length - 1) {
        _wroteStage = stage + 1;
        await backend.updateRequest(requestId, {'stage': stage + 1, 'stageStartedAt': now});
        await backend.appendRequestLog(
          requestId,
          'Not enough donors accepted within $radius km. Radius expanded to ${kRadii[stage + 1]} km.',
        );
      } else {
        _finished = true;
        await closePending();
        if (accepted > 0) {
          await backend.updateRequest(
            requestId,
            {'status': 'matched', 'closedAt': DateTime.now().millisecondsSinceEpoch},
          );
          await backend.appendRequestLog(
            requestId,
            'Search ended at 20 km with $accepted of ${plural(req.units, 'unit')} covered.',
          );
        } else {
          await backend.updateRequest(
            requestId,
            {'status': 'expired', 'closedAt': DateTime.now().millisecondsSinceEpoch},
          );
          await backend.appendRequestLog(requestId, 'No donor accepted within 20 km. Search ended.');
        }
      }
    }
  }
}
