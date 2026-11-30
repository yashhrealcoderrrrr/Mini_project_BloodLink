// UI actions. They take the backend explicitly so they work with Firebase and the local backend.
import 'package:flutter/foundation.dart';

import '../data/backend.dart';
import '../models/models.dart';
import 'rules.dart';

int _now() => DateTime.now().millisecondsSinceEpoch;

/// Donor accepts or declines an alert. Throws [BackendException] for user-facing failures.
Future<void> respondToAlert(Backend b, Profile me, DonorResponse r, bool accept) async {
  if (!r.isPending) {
    throw BackendException('This request is no longer open.');
  }
  if (accept && (!me.available || !isEligibleDate(me.lastDonation))) {
    throw BackendException('You are not eligible to donate right now.');
  }
  await b.updateResponse(r.id, {
    'status': accept ? 'accepted' : 'declined',
    'respondedAt': _now(),
  });
  if (accept) {
    await b.shareDonorContact(r.requestId, me.uid, Contact(name: me.name, phone: me.phone));
  }
}

/// Requester confirms the donation happened.
Future<void> completeRequest(Backend b, BloodRequest req, List<DonorResponse> responses) async {
  if (req.status != 'matched') return;
  final accepted = responses.where((r) => r.status == 'accepted').toList();
  for (final r in accepted) {
    await b.updateResponse(r.id, {'status': 'completed'});
    if (r.sim) await b.markSimDonated(r.donorId, todayStr());
  }
  await b.updateRequest(req.id, {'status': 'fulfilled', 'closedAt': _now()});
  await b.appendRequestLog(
    req.id,
    "Donation completed. Donor's last donation date updated, next eligible after 90 days.",
  );
}

/// Requester cancels an open request.
Future<void> cancelRequest(Backend b, BloodRequest req, List<DonorResponse> responses) async {
  if (req.status != 'searching' && req.status != 'matched') return;
  for (final r in responses) {
    if (r.isPending) await b.updateResponse(r.id, {'status': 'closed'});
  }
  await b.updateRequest(req.id, {'status': 'cancelled', 'closedAt': _now()});
  await b.appendRequestLog(req.id, 'Request cancelled by the requester.');
}

final Set<String> _handled = <String>{};

/// For alerts that the requester marked completed, bump my donation count and last donation date once.
Future<void> reconcileMyDonations(Backend b, Profile me, List<DonorResponse> alerts) async {
  final todo = alerts.where((a) => a.status == 'completed' && !a.donorAck && !_handled.contains(a.id)).toList();
  var count = me.donations;
  for (final a in todo) {
    _handled.add(a.id);
    try {
      count += 1;
      await b.saveProfile(me.uid, {'lastDonation': todayStr(), 'donations': count});
      await b.updateResponse(a.id, {'donorAck': true});
    } catch (e) {
      _handled.remove(a.id);
      debugPrint('BloodLink reconcile failed: $e');
      return;
    }
  }
}
