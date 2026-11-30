import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:bloodlink/data/local_backend.dart';
import 'package:bloodlink/engine/places.dart';
import 'package:bloodlink/engine/runner.dart';
import 'package:bloodlink/engine/settings.dart';
import 'package:bloodlink/models/models.dart';

const String _requester = 'tester';

Future<String> _newRequest(LocalBackend b, {int units = 2, String group = 'O+'}) {
  final h = kHospitals[0];
  return b.createRequest(NewRequest(
    requesterId: _requester,
    requesterName: 'Test',
    requesterPhone: '9111111111',
    patient: 'P',
    group: group,
    units: units,
    hospital: Hospital(name: h.name, lat: h.lat, lng: h.lng),
    urgency: 'critical',
    note: '',
  ));
}

Future<BloodRequest> _req(LocalBackend b, String id) async => (await b.request(id).first)!;

Future<List<DonorResponse>> _resps(LocalBackend b, String id) => b.responsesForRequest(id, _requester).first;

/// Polls until [cond] is true or [seconds] pass. Returns whether it became true.
Future<bool> _waitFor(Future<bool> Function() cond, int seconds) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end)) {
    if (await cond()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  return cond();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LocalBackend backend;
  SearchRunner? runner;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    backend = await LocalBackend.create();
    await backend.clearSampleDonors();
  });

  tearDown(() {
    runner?.dispose();
    runner = null;
  });

  test('guided: expands 5 to 10 km, then sample donors accept and the request matches', () async {
    await SettingsStore.update(mode: SimMode.guided, waitSeconds: 1);
    final id = await _newRequest(backend, units: 2);
    runner = SearchRunner(backend, id)..start();

    await Future<void>.delayed(const Duration(milliseconds: 300));
    var req = await _req(backend, id);
    expect(req.stage, 0);
    expect(req.announcedStage, 0);
    expect((await _resps(backend, id)).isNotEmpty, isTrue);

    final widened = await _waitFor(() async => (await _req(backend, id)).stage >= 1, 4);
    expect(widened, isTrue);
    req = await _req(backend, id);
    expect(req.log.any((l) => l.msg.contains('Radius expanded to 10 km')), isTrue);
    expect((await _resps(backend, id)).where((r) => r.status == 'accepted').length, 0);

    final matched = await _waitFor(() async => (await _req(backend, id)).status == 'matched', 10);
    expect(matched, isTrue);
    req = await _req(backend, id);
    expect(req.stage, greaterThanOrEqualTo(1));
    final resps = await _resps(backend, id);
    expect(resps.where((r) => r.status == 'accepted').length, 2);
    expect(resps.where((r) => r.isPending).length, 0);
    expect(req.log.any((l) => l.msg.startsWith('All 2 units covered')), isTrue);
    final contacts = await backend.donorContacts(id).first;
    expect(contacts.length, 2);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('instant: accepts within 5 km and never exceeds the units needed', () async {
    await SettingsStore.update(mode: SimMode.instant, waitSeconds: 1);
    final id = await _newRequest(backend, units: 1);
    runner = SearchRunner(backend, id)..start();

    final matched = await _waitFor(() async => (await _req(backend, id)).status == 'matched', 8);
    expect(matched, isTrue);
    final req = await _req(backend, id);
    final resps = await _resps(backend, id);
    expect(req.stage, 0);
    expect(resps.where((r) => r.status == 'accepted').length, 1);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('none: nobody accepts and the search expires at 20 km', () async {
    await SettingsStore.update(mode: SimMode.none, waitSeconds: 1);
    final id = await _newRequest(backend, units: 2);
    runner = SearchRunner(backend, id)..start();

    final expired = await _waitFor(() async => (await _req(backend, id)).status == 'expired', 14);
    expect(expired, isTrue);
    final req = await _req(backend, id);
    expect(req.stage, 2);
    expect(req.log.any((l) => l.msg.contains('No donor accepted within 20 km')), isTrue);
    final resps = await _resps(backend, id);
    expect(resps.where((r) => r.status == 'accepted').length, 0);
    expect(resps.where((r) => r.isPending).length, 0);
  }, timeout: const Timeout(Duration(seconds: 30)));
}
