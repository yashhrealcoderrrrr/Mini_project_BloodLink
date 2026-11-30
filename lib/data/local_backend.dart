// Local (offline demo) backend. Mirrors the Firestore model in one JSON blob in shared_preferences.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/geohash.dart';
import '../engine/places.dart';
import '../engine/rules.dart';
import '../models/models.dart';
import 'backend.dart';

const String _kStoreKey = 'bloodlink.local.v2';
const String _kUidKey = 'bloodlink.local.uid';

typedef _Coll = Map<String, Map<String, dynamic>>;

const List<String> _publicFields = [
  'isDonor',
  'group',
  'area',
  'lat',
  'lng',
  'available',
  'lastDonation',
  'donations',
];

String _daysAgoStr(int n) => dateStr(DateTime.now().subtract(Duration(days: n)));

const int _two32 = 4294967296;

/// 32 bit integer multiply (like Math.imul) on unsigned values, safe on web and VM.
int _imul(int a, int b) {
  final ah = a ~/ 65536;
  final al = a % 65536;
  return (al * b + ((ah * b) % 65536) * 65536) % _two32;
}

/// mulberry32 returning doubles in [0, 1). Same sequence as the JS reference.
class _Mulberry {
  int _s;
  _Mulberry(int seed) : _s = seed % _two32;

  double next() {
    _s = (_s + 0x6d2b79f5) % _two32;
    var t = _imul(_s ^ (_s >>> 15), 1 | _s);
    t = ((t + _imul(t ^ (t >>> 7), 61 | t)) % _two32) ^ t;
    return (t ^ (t >>> 14)) / _two32;
  }
}

class _Seed {
  final _Coll users;
  final _Coll privateProfiles;
  _Seed(this.users, this.privateProfiles);
}

_Seed _buildSeed() {
  final rng = _Mulberry(20261115);
  double rnd() => rng.next();
  T pick<T>(List<T> a) => a[(rnd() * a.length).floor()];

  const first = [
    'Aarav', 'Sana', 'Rohit', 'Meera', 'Imran', 'Kavya', 'Vikram', 'Ayesha', 'Nikhil', 'Divya',
    'Farhan', 'Sneha', 'Karthik', 'Zoya', 'Harsha', 'Pooja', 'Rahul', 'Nida', 'Sai', 'Lavanya',
    'Aditya', 'Fatima', 'Manoj', 'Swathi', 'Yusuf', 'Anjali', 'Teja', 'Rukhsar', 'Varun', 'Bhavya',
  ];
  const last = [
    'Reddy', 'Khan', 'Sharma', 'Rao', 'Ahmed', 'Naidu', 'Verma', 'Begum', 'Goud', 'Iyer',
    'Qureshi', 'Patel', 'Yadav', 'Hussain', 'Chary', 'Das',
  ];
  const weighted = [
    'O+', 'O+', 'O+', 'O+', 'O+', 'O+', 'B+', 'B+', 'B+', 'B+', 'B+', 'A+', 'A+', 'A+', 'A+',
    'AB+', 'AB+', 'O-', 'O-', 'A-', 'B-', 'AB-',
  ];
  final now = DateTime.now().millisecondsSinceEpoch;
  final _Coll users = {};
  for (var i = 0; i < 90; i++) {
    final a = pick<Place>(kAreas);
    final id = 'sim${i.toString().padLeft(2, '0')}';
    final r = rnd();
    final simName = '${pick<String>(first)} ${pick<String>(last)}';
    final simPhone = '90000${10000 + (rnd() * 89999).floor()}';
    final group = i < 8 ? kGroups[i] : pick<String>(weighted);
    final lat = a.lat + (rnd() - 0.5) * 0.03;
    final lng = a.lng + (rnd() - 0.5) * 0.03;
    final available = rnd() > 0.14;
    final String? lastDonation = r < 0.34
        ? null
        : r < 0.56
            ? _daysAgoStr(8 + (rnd() * 75).floor())
            : _daysAgoStr(95 + (rnd() * 400).floor());
    final donations = r < 0.34 ? 0 : 1 + (rnd() * 6).floor();
    users[id] = <String, dynamic>{
      'isDonor': true,
      'group': group,
      'area': a.name,
      'lat': lat,
      'lng': lng,
      'geohash': geohashEncode(lat, lng),
      'available': available,
      'lastDonation': lastDonation,
      'donations': donations,
      'sim': true,
      'simName': simName,
      'simPhone': simPhone,
      'createdBy': null,
      'createdAt': now,
    };
  }
  final pg = kAreas[1];
  users['readydonor'] = <String, dynamic>{
    'isDonor': true,
    'group': 'O-',
    'area': pg.name,
    'lat': pg.lat,
    'lng': pg.lng,
    'geohash': geohashEncode(pg.lat, pg.lng),
    'available': true,
    'lastDonation': _daysAgoStr(150),
    'donations': 4,
    'sim': false,
    'createdAt': now,
  };
  final _Coll priv = {
    'readydonor': <String, dynamic>{'name': 'Arjun Reddy', 'phone': '9000000001'},
  };
  return _Seed(users, priv);
}

Map<String, dynamic> _newUser() => <String, dynamic>{
      'isDonor': false,
      'group': null,
      'area': null,
      'lat': null,
      'lng': null,
      'geohash': null,
      'available': false,
      'lastDonation': null,
      'donations': 0,
      'sim': false,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };

String _rid() {
  final r = math.Random().nextInt(0x7fffffff).toRadixString(36);
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return r + (t.length > 4 ? t.substring(t.length - 4) : t);
}

_Coll _castColl(dynamic raw) {
  final out = <String, Map<String, dynamic>>{};
  if (raw is Map) {
    raw.forEach((k, v) {
      if (v is Map) out[k as String] = Map<String, dynamic>.from(v);
    });
  }
  return out;
}

Object? _normalizePatchValue(Object? v) {
  if (v is List) {
    return v.map((e) => e is LogEntry ? e.toMap() : e).toList();
  }
  return v;
}

class LocalBackend implements Backend {
  final SharedPreferences? _prefs;

  _Coll _users = {};
  _Coll _privateProfiles = {};
  _Coll _requests = {};
  _Coll _requestPrivate = {};
  _Coll _responses = {};
  Map<String, Map<String, Map<String, dynamic>>> _contacts = {};
  String? _uid;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  final StreamController<void> _authChanges = StreamController<void>.broadcast();
  bool _notifyPending = false;
  Timer? _persistTimer;

  LocalBackend._(this._prefs);

  /// Loads the persisted store (or seeds a fresh one).
  static Future<LocalBackend> create() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('BloodLink local backend: storage unavailable, using memory only ($e)');
    }
    final b = LocalBackend._(prefs);
    var loaded = false;
    final raw = prefs?.getString(_kStoreKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['v'] == 2) {
          b._users = _castColl(decoded['users']);
          b._privateProfiles = _castColl(decoded['privateProfiles']);
          b._requests = _castColl(decoded['requests']);
          b._requestPrivate = _castColl(decoded['requestPrivate']);
          b._responses = _castColl(decoded['responses']);
          final contacts = <String, Map<String, Map<String, dynamic>>>{};
          final rawContacts = decoded['contacts'];
          if (rawContacts is Map) {
            rawContacts.forEach((k, v) {
              contacts[k as String] = _castColl(v);
            });
          }
          b._contacts = contacts;
          loaded = true;
        }
      } catch (e) {
        debugPrint('BloodLink local backend: reseeding ($e)');
      }
    }
    if (!loaded) {
      b._reset();
      b._persistNow();
    }
    b._uid = prefs?.getString(_kUidKey);
    if (b._uid != null && !b._users.containsKey(b._uid)) b._uid = null;
    return b;
  }

  void _reset() {
    final seed = _buildSeed();
    _users = seed.users;
    _privateProfiles = seed.privateProfiles;
    _requests = {};
    _requestPrivate = {};
    _responses = {};
    _contacts = {};
  }

  // ---- persistence and change notification ----

  Map<String, dynamic> _snapshot() => {
        'v': 2,
        'users': _users,
        'privateProfiles': _privateProfiles,
        'requests': _requests,
        'requestPrivate': _requestPrivate,
        'contacts': _contacts,
        'responses': _responses,
      };

  void _persistNow() {
    _persistTimer?.cancel();
    _persistTimer = null;
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      prefs.setString(_kStoreKey, jsonEncode(_snapshot()));
    } catch (e) {
      debugPrint('BloodLink local backend: persist failed ($e)');
    }
  }

  void _schedulePersist() {
    if (_prefs == null) return;
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 300), _persistNow);
  }

  void _notify() {
    if (_notifyPending) return;
    _notifyPending = true;
    scheduleMicrotask(() {
      _notifyPending = false;
      if (!_changes.isClosed) _changes.add(null);
    });
  }

  T _mutate<T>(T Function() fn) {
    final out = fn();
    _schedulePersist();
    _notify();
    return out;
  }

  Stream<T> _watch<T>(T Function() compute) async* {
    yield compute();
    await for (final _ in _changes.stream) {
      yield compute();
    }
  }

  // ---- auth ----

  @override
  String get kind => 'local';

  AppUser? _userOf(String? uid) {
    if (uid == null || !_users.containsKey(uid)) return null;
    final p = _privateProfiles[uid];
    return AppUser(uid: uid, phone: (p?['phone'] ?? '') as String);
  }

  @override
  AppUser? get currentUser => _userOf(_uid);

  void _setUid(String? uid) {
    _uid = uid;
    final prefs = _prefs;
    if (prefs != null) {
      if (uid == null) {
        prefs.remove(_kUidKey);
      } else {
        prefs.setString(_kUidKey, uid);
      }
    }
  }

  void _fireAuth() {
    scheduleMicrotask(() {
      if (!_authChanges.isClosed) _authChanges.add(null);
    });
  }

  @override
  Stream<AppUser?> authChanges() async* {
    yield currentUser;
    await for (final _ in _authChanges.stream) {
      yield currentUser;
    }
  }

  @override
  Future<PhoneSignIn> startPhoneSignIn(String phone10) async {
    final phone = phone10.replaceAll(RegExp(r'[^0-9]'), '');
    if (!isValidIndianMobile(phone)) {
      throw BackendException('Enter a valid 10 digit Indian mobile number.');
    }
    final demoCode = (100000 + math.Random().nextInt(900000)).toString();
    return PhoneSignIn(
      demoCode: demoCode,
      confirm: (String code) async {
        if (code.trim() != demoCode) {
          throw BackendException('That code does not match. Check the SMS and try again.');
        }
        final uid = _mutate<String>(() {
          String? found;
          for (final e in _privateProfiles.entries) {
            final u = _users[e.key];
            if (e.value['phone'] == phone && u != null && u['sim'] != true) {
              found = e.key;
              break;
            }
          }
          if (found != null) return found;
          final id = 'u${_rid()}';
          _users[id] = _newUser();
          _privateProfiles[id] = <String, dynamic>{'name': '', 'phone': phone};
          return id;
        });
        _setUid(uid);
        _fireAuth();
        return AppUser(uid: uid, phone: phone);
      },
    );
  }

  @override
  Future<void> signOut() async {
    _setUid(null);
    _fireAuth();
  }

  @override
  Future<AppUser> signInDemoDonor() async {
    _setUid('readydonor');
    _fireAuth();
    return _userOf('readydonor') ?? const AppUser(uid: 'readydonor', phone: '9000000001');
  }

  // ---- profile ----

  Profile? _mergedProfile(String uid) {
    final u = _users[uid];
    if (u == null) return null;
    final p = _privateProfiles[uid];
    return Profile(
      uid: uid,
      name: (p?['name'] ?? '') as String,
      phone: (p?['phone'] ?? '') as String,
      isDonor: (u['isDonor'] ?? false) as bool,
      group: u['group'] as String?,
      area: u['area'] as String?,
      lat: (u['lat'] as num?)?.toDouble(),
      lng: (u['lng'] as num?)?.toDouble(),
      available: (u['available'] ?? false) as bool,
      lastDonation: u['lastDonation'] as String?,
      donations: ((u['donations'] ?? 0) as num).toInt(),
    );
  }

  @override
  Stream<Profile?> profile(String uid) => _watch<Profile?>(() => _mergedProfile(uid));

  @override
  Future<void> saveProfile(String uid, Map<String, dynamic> patch) async {
    _mutate<void>(() {
      final u = _users.putIfAbsent(uid, _newUser);
      for (final k in _publicFields) {
        if (patch.containsKey(k)) {
          final v = patch[k];
          u[k] = (k == 'lat' || k == 'lng') && v is num ? v.toDouble() : v;
        }
      }
      if (patch.containsKey('lat') || patch.containsKey('lng')) {
        final lat = u['lat'];
        final lng = u['lng'];
        u['geohash'] = (lat is num && lng is num) ? geohashEncode(lat.toDouble(), lng.toDouble()) : null;
      }
      if (patch.containsKey('name') || patch.containsKey('phone')) {
        final p = _privateProfiles.putIfAbsent(uid, () => <String, dynamic>{'name': '', 'phone': ''});
        if (patch.containsKey('name')) p['name'] = patch['name'] ?? '';
        if (patch.containsKey('phone')) p['phone'] = patch['phone'] ?? '';
      }
    });
  }

  // ---- donors ----

  @override
  Future<List<PublicDonor>> findDonorsWithin(double lat, double lng, double radiusKm) async {
    final out = <PublicDonor>[];
    for (final e in _users.entries) {
      final u = e.value;
      if (u['isDonor'] != true) continue;
      final ulat = u['lat'];
      final ulng = u['lng'];
      if (ulat is! num || ulng is! num) continue;
      if (distanceKm(lat, lng, ulat.toDouble(), ulng.toDouble()) <= radiusKm) {
        out.add(PublicDonor.fromMap(e.key, u));
      }
    }
    return out;
  }

  @override
  Future<int> seedSampleDonors(double lat, double lng, int count) async => 0;

  @override
  Future<int> clearSampleDonors() async {
    _persistTimer?.cancel();
    _reset();
    _persistNow();
    _setUid(null);
    _notify();
    _fireAuth();
    return 0;
  }

  @override
  Future<void> markSimDonated(String donorId, String date) async {
    _mutate<void>(() {
      final u = _users[donorId];
      if (u == null || u['sim'] != true) return;
      u['lastDonation'] = date.isEmpty ? todayStr() : date;
      u['donations'] = ((u['donations'] ?? 0) as num).toInt() + 1;
    });
  }

  // ---- requests ----

  @override
  Future<String> createRequest(NewRequest data) async {
    final id = _rid();
    final now = DateTime.now().millisecondsSinceEpoch;
    _mutate<void>(() {
      _requests[id] = <String, dynamic>{
        'requesterId': data.requesterId,
        'patient': data.patient,
        'group': data.group,
        'units': data.units,
        'hospital': <String, dynamic>{
          'name': data.hospital.name,
          'lat': data.hospital.lat,
          'lng': data.hospital.lng,
        },
        'urgency': data.urgency,
        'note': data.note,
        'status': 'searching',
        'stage': 0,
        'announcedStage': -1,
        'stageStartedAt': now,
        'createdAt': now,
        'closedAt': null,
        'log': <Map<String, dynamic>>[
          <String, dynamic>{
            't': now,
            'msg': 'New request: ${plural(data.units, 'unit')} of ${data.group} at ${data.hospital.name}.',
          },
        ],
      };
      _requestPrivate[id] = <String, dynamic>{'name': data.requesterName, 'phone': data.requesterPhone};
    });
    return id;
  }

  BloodRequest? _requestOf(String id) {
    final m = _requests[id];
    return m == null ? null : BloodRequest.fromMap(id, m);
  }

  @override
  Stream<BloodRequest?> request(String id) => _watch<BloodRequest?>(() => _requestOf(id));

  @override
  Stream<List<BloodRequest>> myRequests(String uid) => _watch<List<BloodRequest>>(() {
        final list = <BloodRequest>[];
        for (final e in _requests.entries) {
          if (e.value['requesterId'] == uid) list.add(BloodRequest.fromMap(e.key, e.value));
        }
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return list;
      });

  @override
  Future<void> updateRequest(String id, Map<String, dynamic> patch) async {
    _mutate<void>(() {
      final r = _requests[id];
      if (r == null) return;
      patch.forEach((k, v) {
        r[k] = _normalizePatchValue(v);
      });
    });
  }

  @override
  Future<void> appendRequestLog(String id, String msg) async {
    _mutate<void>(() {
      final r = _requests[id];
      if (r == null) return;
      final log = List<dynamic>.from((r['log'] ?? const []) as List);
      log.add(<String, dynamic>{'t': DateTime.now().millisecondsSinceEpoch, 'msg': msg});
      r['log'] = log;
    });
  }

  // ---- responses ----

  @override
  Future<void> createResponses(List<DonorResponse> responses) async {
    _mutate<void>(() {
      for (final r in responses) {
        if (_responses.containsKey(r.id)) continue;
        _responses[r.id] = r.toMap();
      }
    });
  }

  @override
  Stream<List<DonorResponse>> responsesForRequest(String requestId, String requesterId) =>
      _watch<List<DonorResponse>>(() {
        final list = <DonorResponse>[];
        for (final m in _responses.values) {
          if (m['requestId'] == requestId && m['requesterId'] == requesterId) {
            list.add(DonorResponse.fromMap(m));
          }
        }
        return list;
      });

  @override
  Stream<List<DonorResponse>> myAlerts(String donorId) => _watch<List<DonorResponse>>(() {
        final list = <DonorResponse>[];
        for (final m in _responses.values) {
          if (m['donorId'] == donorId) list.add(DonorResponse.fromMap(m));
        }
        list.sort((a, b) => b.notifiedAt.compareTo(a.notifiedAt));
        return list;
      });

  @override
  Future<void> updateResponse(String responseId, Map<String, dynamic> patch) async {
    _mutate<void>(() {
      final r = _responses[responseId];
      if (r == null) return;
      patch.forEach((k, v) {
        r[k] = v;
      });
    });
  }

  // ---- contacts ----

  @override
  Future<void> shareDonorContact(String requestId, String donorId, Contact contact) async {
    _mutate<void>(() {
      final m = _contacts.putIfAbsent(requestId, () => <String, Map<String, dynamic>>{});
      m[donorId] = contact.toMap();
    });
  }

  @override
  Stream<Map<String, Contact>> donorContacts(String requestId) => _watch<Map<String, Contact>>(() {
        final out = <String, Contact>{};
        final m = _contacts[requestId];
        if (m != null) {
          m.forEach((donorId, c) {
            out[donorId] = Contact.fromMap(c);
          });
        }
        return out;
      });

  @override
  Future<Contact?> requesterContact(String requestId) async {
    final uid = _uid;
    if (uid == null) return null;
    final r = _responses[DonorResponse.responseId(requestId, uid)];
    if (r == null) return null;
    final status = r['status'];
    if (status != 'accepted' && status != 'completed') return null;
    final priv = _requestPrivate[requestId];
    if (priv == null) return null;
    return Contact.fromMap(priv);
  }

  // ---- push ----

  @override
  Future<bool> enablePushNotifications(String uid) async => false;
}
