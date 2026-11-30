// Firebase implementation of Backend: Firestore + Phone Auth + FCM.
// Port of bloodlink-app/src/data/firebase.js. Every query here is a shape that
// firestore.rules can prove (single-field equality filters, no orderBy mixed with where).
import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../engine/geohash.dart' show geohashEncode, geohashQueryPrefixes;
import '../engine/rules.dart' show dateStr, distanceKm;
import '../models/models.dart';
import 'backend.dart';

typedef _Json = Map<String, dynamic>;

class FirebaseBackend implements Backend {
  FirebaseBackend();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  CollectionReference<_Json> get _users => _db.collection('users');
  CollectionReference<_Json> get _requests => _db.collection('requests');
  CollectionReference<_Json> get _responses => _db.collection('responses');
  DocumentReference<_Json> _privateProfile(String uid) => _users.doc(uid).collection('private').doc('profile');

  static const List<String> _publicKeys = [
    'isDonor',
    'group',
    'area',
    'lat',
    'lng',
    'available',
    'lastDonation',
    'donations',
  ];
  static const List<String> _privateKeys = ['name', 'phone'];

  @override
  String get kind => 'firebase';

  // ---------------------------------------------------------------- helpers

  static String _stripPhone(String? p) {
    final digits = (p ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  static AppUser _mapUser(User u) => AppUser(uid: u.uid, phone: _stripPhone(u.phoneNumber));

  static double? _numOrNull(dynamic v) => v is num ? v.toDouble() : null;

  /// Converts model objects inside a patch into plain Firestore values.
  static dynamic _encode(dynamic v) {
    if (v is LogEntry) return v.toMap();
    if (v is Hospital) return v.toMap();
    if (v is Contact) return v.toMap();
    if (v is List) return v.map<dynamic>(_encode).toList();
    if (v is Map) {
      final out = <String, dynamic>{};
      v.forEach((dynamic k, dynamic val) {
        out[k.toString()] = _encode(val);
      });
      return out;
    }
    return v;
  }

  static _Json _encodePatch(Map<String, dynamic> patch) {
    final out = <String, dynamic>{};
    patch.forEach((String k, dynamic v) {
      out[k] = _encode(v);
    });
    return out;
  }

  static List<List<T>> _chunk<T>(List<T> items, int size) {
    final out = <List<T>>[];
    for (var i = 0; i < items.length; i += size) {
      out.add(items.sublist(i, math.min(i + size, items.length)));
    }
    return out;
  }

  /// Maps a stream, turning data-conversion failures and stream errors into [fallback].
  static Stream<R> _mapSafe<T, R>(Stream<T> source, R Function(T) convert, R fallback, String label) {
    return source.transform(StreamTransformer<T, R>.fromHandlers(
      handleData: (T data, EventSink<R> sink) {
        try {
          sink.add(convert(data));
        } catch (e) {
          debugPrint('[firebase] $label convert failed: $e');
          sink.add(fallback);
        }
      },
      handleError: (Object error, StackTrace stack, EventSink<R> sink) {
        debugPrint('[firebase] $label stream error: $error');
        sink.add(fallback);
      },
    ));
  }

  static BackendException _friendlyAuthError(Object err) {
    if (err is BackendException) return err;
    if (err is FirebaseAuthException) {
      var code = err.code;
      if (code.startsWith('auth/')) code = code.substring(5);
      final msg = err.message ?? '';
      if (code == 'billing-not-enabled' ||
          code == 'quota-exceeded' ||
          RegExp('BILLING_NOT_ENABLED', caseSensitive: false).hasMatch(msg)) {
        return BackendException(
            'Phone SMS needs the Blaze plan. Add a test phone number in Firebase Console > Authentication > Sign-in method > Phone.');
      }
      switch (code) {
        case 'invalid-phone-number':
        case 'missing-phone-number':
          return BackendException('That phone number is not valid. Enter a 10 digit Indian mobile number.');
        case 'too-many-requests':
          return BackendException('Too many attempts. Please wait a few minutes and try again.');
        case 'invalid-verification-code':
        case 'missing-verification-code':
          return BackendException('That code is not correct. Check the SMS and try again.');
        case 'code-expired':
        case 'session-expired':
          return BackendException('That code has expired. Go back and request a new one.');
        case 'captcha-check-failed':
        case 'invalid-app-credential':
          return BackendException('Verification check failed. Reload the page and try again.');
        case 'network-request-failed':
          return BackendException('Network error. Check your connection and try again.');
        case 'operation-not-allowed':
          return BackendException(
              'Phone sign-in is not enabled. Enable it in Firebase Console > Authentication > Sign-in method.');
        case 'unauthorized-domain':
          return BackendException(
              'This domain is not authorised. Add it in Firebase Console > Authentication > Settings > Authorized domains.');
        case 'app-not-authorized':
        case 'missing-client-identifier':
          return BackendException(
              "Add your app's SHA-1 and SHA-256 fingerprints in Firebase Console > Project settings, then download google-services again (flutterfire configure).");
        default:
          return BackendException(msg.isNotEmpty ? msg : 'Sign in failed. Please try again.');
      }
    }
    return BackendException('Sign in failed. Please try again.');
  }

  // ------------------------------------------------------------------- auth

  @override
  Stream<AppUser?> authChanges() {
    return _auth.authStateChanges().map<AppUser?>((User? u) => u == null ? null : _mapUser(u));
  }

  @override
  AppUser? get currentUser {
    final u = _auth.currentUser;
    return u == null ? null : _mapUser(u);
  }

  @override
  Future<PhoneSignIn> startPhoneSignIn(String phone10) async {
    final phone = '+91$phone10';

    if (kIsWeb) {
      try {
        final ConfirmationResult confirmation = await _auth.signInWithPhoneNumber(phone);
        return PhoneSignIn(
          confirm: (String code) async {
            try {
              final UserCredential cred = await confirmation.confirm(code.trim());
              final u = cred.user;
              if (u == null) throw BackendException('Sign in failed. Please try again.');
              return _mapUser(u);
            } on FirebaseAuthException catch (e) {
              throw _friendlyAuthError(e);
            }
          },
        );
      } on FirebaseAuthException catch (e) {
        throw _friendlyAuthError(e);
      }
    }

    // Mobile: verifyPhoneNumber is callback based, bridge it with Completers.
    final codeSentCompleter = Completer<String>();
    final autoCompleter = Completer<AppUser>();
    // Attach no-op listeners so an error completed before anyone awaits is never "unhandled".
    codeSentCompleter.future.then((_) {}, onError: (Object _) {});
    autoCompleter.future.then((_) {}, onError: (Object _) {});

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          // Android instant verification or SMS auto-retrieval.
          if (!codeSentCompleter.isCompleted) codeSentCompleter.complete('');
          try {
            final UserCredential res = await _auth.signInWithCredential(credential);
            final u = res.user;
            if (u != null && !autoCompleter.isCompleted) autoCompleter.complete(_mapUser(u));
          } catch (e) {
            if (!autoCompleter.isCompleted) autoCompleter.completeError(_friendlyAuthError(e));
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!codeSentCompleter.isCompleted) codeSentCompleter.completeError(_friendlyAuthError(e));
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!codeSentCompleter.isCompleted) codeSentCompleter.complete(verificationId);
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          if (!codeSentCompleter.isCompleted) codeSentCompleter.complete(verificationId);
        },
      );
    } on FirebaseAuthException catch (e) {
      throw _friendlyAuthError(e);
    }

    final String verificationId;
    try {
      verificationId = await codeSentCompleter.future;
    } catch (e) {
      throw _friendlyAuthError(e);
    }

    return PhoneSignIn(
      autoVerified: autoCompleter.future,
      confirm: (String code) async {
        try {
          if (verificationId.isEmpty) {
            // Verified instantly, no SMS code involved.
            return await autoCompleter.future;
          }
          final credential = PhoneAuthProvider.credential(
            verificationId: verificationId,
            smsCode: code.trim(),
          );
          final UserCredential res = await _auth.signInWithCredential(credential);
          final u = res.user;
          if (u == null) throw BackendException('Sign in failed. Please try again.');
          return _mapUser(u);
        } on FirebaseAuthException catch (e) {
          throw _friendlyAuthError(e);
        }
      },
    );
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
  }

  @override
  Future<AppUser> signInDemoDonor() async {
    throw BackendException('Not available with Firebase');
  }

  // ---------------------------------------------------------------- profile

  @override
  Stream<Profile?> profile(String uid) {
    late StreamController<Profile?> controller;
    StreamSubscription<DocumentSnapshot<_Json>>? subPublic;
    StreamSubscription<DocumentSnapshot<_Json>>? subPrivate;
    _Json? pub;
    _Json? priv;
    var pubReady = false;
    var privReady = false;

    void emit() {
      if (controller.isClosed || !pubReady || !privReady) return;
      if (pub == null && priv == null) {
        controller.add(null);
        return;
      }
      final p = pub ?? <String, dynamic>{};
      final v = priv ?? <String, dynamic>{};
      try {
        controller.add(Profile(
          uid: uid,
          name: (v['name'] ?? '').toString(),
          phone: (v['phone'] ?? '').toString(),
          isDonor: p['isDonor'] == true,
          group: p['group'] as String?,
          area: p['area'] as String?,
          lat: _numOrNull(p['lat']),
          lng: _numOrNull(p['lng']),
          available: p['available'] is bool ? p['available'] as bool : true,
          lastDonation: p['lastDonation'] as String?,
          donations: p['donations'] is num ? (p['donations'] as num).toInt() : 0,
        ));
      } catch (e) {
        debugPrint('[firebase] profile convert failed: $e');
        controller.add(null);
      }
    }

    controller = StreamController<Profile?>(
      onListen: () {
        pub = null;
        priv = null;
        pubReady = false;
        privReady = false;
        subPublic = _users.doc(uid).snapshots().listen(
          (DocumentSnapshot<_Json> snap) {
            pub = snap.exists ? snap.data() : null;
            pubReady = true;
            emit();
          },
          onError: (Object e) {
            debugPrint('[firebase] profile(public) error: $e');
            pubReady = true;
            emit();
          },
        );
        subPrivate = _privateProfile(uid).snapshots().listen(
          (DocumentSnapshot<_Json> snap) {
            priv = snap.exists ? snap.data() : null;
            privReady = true;
            emit();
          },
          onError: (Object e) {
            debugPrint('[firebase] profile(private) error: $e');
            privReady = true;
            emit();
          },
        );
      },
      onCancel: () async {
        await subPublic?.cancel();
        await subPrivate?.cancel();
        subPublic = null;
        subPrivate = null;
      },
    );
    return controller.stream;
  }

  @override
  Future<void> saveProfile(String uid, Map<String, dynamic> patch) async {
    final p = _encodePatch(patch);
    final existingSnap = await _users.doc(uid).get();
    final _Json? existing = existingSnap.exists ? existingSnap.data() : null;

    final pubPatch = <String, dynamic>{};
    for (final k in _publicKeys) {
      if (p.containsKey(k)) pubPatch[k] = p[k];
    }

    if (pubPatch.containsKey('lat') || pubPatch.containsKey('lng')) {
      final lat = pubPatch.containsKey('lat') ? _numOrNull(pubPatch['lat']) : _numOrNull(existing?['lat']);
      final lng = pubPatch.containsKey('lng') ? _numOrNull(pubPatch['lng']) : _numOrNull(existing?['lng']);
      pubPatch['geohash'] = (lat != null && lng != null) ? geohashEncode(lat, lng) : null;
    }

    if (existing == null) {
      final base = <String, dynamic>{
        'isDonor': false,
        'group': null,
        'area': null,
        'lat': null,
        'lng': null,
        'geohash': null,
        'available': true,
        'lastDonation': null,
        'donations': 0,
        'sim': false,
        'createdAt': DateTime.now().millisecondsSinceEpoch,
      };
      base.addAll(pubPatch);
      await _users.doc(uid).set(base);
    } else if (pubPatch.isNotEmpty) {
      await _users.doc(uid).update(pubPatch);
    }

    final privPatch = <String, dynamic>{};
    for (final k in _privateKeys) {
      if (p.containsKey(k)) privPatch[k] = p[k];
    }
    if (privPatch.isNotEmpty) {
      if (privPatch.containsKey('name') && !privPatch.containsKey('phone')) {
        privPatch['phone'] = _stripPhone(_auth.currentUser?.phoneNumber);
      }
      await _privateProfile(uid).set(privPatch, SetOptions(merge: true));
    }
  }

  // ----------------------------------------------------------------- donors

  @override
  Future<List<PublicDonor>> findDonorsWithin(double lat, double lng, double radiusKm) async {
    final prefixes = geohashQueryPrefixes(lat, lng, radiusKm);
    final snaps = await Future.wait(prefixes.map((String p) =>
        _users.orderBy('geohash').startAt(<Object?>[p]).endAt(<Object?>['$p~']).get()));

    final seen = <String, PublicDonor>{};
    for (final snap in snaps) {
      for (final d in snap.docs) {
        if (seen.containsKey(d.id)) continue;
        final data = d.data();
        if (data['isDonor'] != true) continue;
        final dLat = data['lat'];
        final dLng = data['lng'];
        if (dLat is! num || dLng is! num) continue;
        if (distanceKm(lat, lng, dLat.toDouble(), dLng.toDouble()) > radiusKm) continue;
        try {
          seen[d.id] = PublicDonor.fromMap(d.id, data);
        } catch (e) {
          debugPrint('[firebase] skipping malformed donor ${d.id}: $e');
        }
      }
    }
    return seen.values.toList();
  }

  static const List<String> _firstNames = [
    'Aarav', 'Vivaan', 'Aditya', 'Arjun', 'Rohan', 'Karthik', 'Sai', 'Rahul', 'Vikram', 'Nikhil',
    'Ananya', 'Priya', 'Sneha', 'Divya', 'Kavya', 'Meera', 'Pooja', 'Lakshmi', 'Swathi', 'Neha',
    'Ravi', 'Suresh', 'Manoj', 'Harsha', 'Srinivas', 'Imran', 'Faisal', 'Zoya', 'Ayesha', 'Harpreet',
  ];
  static const List<String> _lastNames = [
    'Reddy', 'Sharma', 'Rao', 'Naidu', 'Kumar', 'Singh', 'Patel', 'Gupta', 'Iyer', 'Menon',
    'Khan', 'Shaikh', 'Verma', 'Joshi', 'Das', 'Nair', 'Chowdary', 'Yadav', 'Mishra', 'Kapoor',
  ];
  static const List<String> _groupPool = [
    'O+', 'O+', 'O+', 'O+', 'O+', 'O+',
    'B+', 'B+', 'B+', 'B+', 'B+',
    'A+', 'A+', 'A+', 'A+',
    'AB+', 'AB+',
    'O-', 'O-',
    'A-',
    'B-',
    'AB-',
  ];

  _Json _makeSampleDonor(math.Random rnd, double lat, double lng, String createdBy) {
    final r = math.sqrt(rnd.nextDouble()) * 18; // km
    final theta = rnd.nextDouble() * math.pi * 2;
    final dLat = lat + (r * math.cos(theta)) / 111;
    final dLng = lng + (r * math.sin(theta)) / (111 * math.cos(lat * math.pi / 180));
    final latR = (dLat * 1e5).round() / 1e5;
    final lngR = (dLng * 1e5).round() / 1e5;

    String? lastDonation;
    int donations;
    final roll = rnd.nextDouble();
    if (roll < 0.3) {
      lastDonation = dateStr(DateTime.now().subtract(Duration(days: 5 + rnd.nextInt(80))));
      donations = 1 + rnd.nextInt(8);
    } else if (roll < 0.65) {
      lastDonation = null;
      donations = rnd.nextInt(2);
    } else {
      lastDonation = dateStr(DateTime.now().subtract(Duration(days: 100 + rnd.nextInt(300))));
      donations = 1 + rnd.nextInt(10);
    }

    final phone = StringBuffer('90000');
    for (var i = 0; i < 5; i++) {
      phone.write(rnd.nextInt(10));
    }

    return <String, dynamic>{
      'isDonor': true,
      'group': _groupPool[rnd.nextInt(_groupPool.length)],
      'area': 'Sample donor',
      'lat': latR,
      'lng': lngR,
      'geohash': geohashEncode(latR, lngR),
      'available': rnd.nextDouble() >= 0.15,
      'lastDonation': lastDonation,
      'donations': donations,
      'sim': true,
      'simName':
          '${_firstNames[rnd.nextInt(_firstNames.length)]} ${_lastNames[rnd.nextInt(_lastNames.length)]}',
      'simPhone': phone.toString(),
      'createdBy': createdBy,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
  }

  @override
  Future<int> seedSampleDonors(double lat, double lng, int count) async {
    final me = _auth.currentUser;
    if (me == null) throw BackendException('Sign in first');
    final n = count < 1 ? 1 : (count > 500 ? 500 : count);
    final rnd = math.Random();
    const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';

    final ids = <String>{};
    while (ids.length < n) {
      final sb = StringBuffer('sim_');
      for (var i = 0; i < 8; i++) {
        sb.write(alphabet[rnd.nextInt(alphabet.length)]);
      }
      ids.add(sb.toString());
    }

    for (final part in _chunk<String>(ids.toList(), 400)) {
      final batch = _db.batch();
      for (final id in part) {
        batch.set(_users.doc(id), _makeSampleDonor(rnd, lat, lng, me.uid));
      }
      await batch.commit();
    }
    return n;
  }

  @override
  Future<int> clearSampleDonors() async {
    final me = _auth.currentUser;
    if (me == null) return 0;
    final snap = await _users.where('createdBy', isEqualTo: me.uid).get();
    final docs = snap.docs.where((d) => d.data()['sim'] == true).toList();
    for (final part in _chunk<QueryDocumentSnapshot<_Json>>(docs, 400)) {
      final batch = _db.batch();
      for (final d in part) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
    return docs.length;
  }

  @override
  Future<void> markSimDonated(String donorId, String date) async {
    await _users.doc(donorId).update(<String, dynamic>{
      'lastDonation': date,
      'donations': FieldValue.increment(1),
    });
  }

  // --------------------------------------------------------------- requests

  @override
  Future<String> createRequest(NewRequest data) async {
    final ref = _requests.doc();
    final now = DateTime.now().millisecondsSinceEpoch;
    final unitsText = '${data.units} unit${data.units == 1 ? '' : 's'}';
    await ref.set(<String, dynamic>{
      'requesterId': data.requesterId,
      'patient': data.patient,
      'group': data.group,
      'units': data.units,
      'hospital': data.hospital.toMap(),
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
          'msg': 'New request: $unitsText of ${data.group} at ${data.hospital.name}.',
        },
      ],
    });
    // Written after the request exists so the rules can verify the requester.
    await ref.collection('private').doc('requester').set(<String, dynamic>{
      'name': data.requesterName,
      'phone': data.requesterPhone,
    });
    return ref.id;
  }

  @override
  Stream<BloodRequest?> request(String id) {
    return _mapSafe<DocumentSnapshot<_Json>, BloodRequest?>(
      _requests.doc(id).snapshots(),
      (DocumentSnapshot<_Json> snap) {
        final data = snap.data();
        if (!snap.exists || data == null) return null;
        return BloodRequest.fromMap(snap.id, data);
      },
      null,
      'request',
    );
  }

  @override
  Stream<List<BloodRequest>> myRequests(String uid) {
    return _mapSafe<QuerySnapshot<_Json>, List<BloodRequest>>(
      _requests.where('requesterId', isEqualTo: uid).snapshots(),
      (QuerySnapshot<_Json> snap) {
        final out = <BloodRequest>[];
        for (final d in snap.docs) {
          try {
            out.add(BloodRequest.fromMap(d.id, d.data()));
          } catch (e) {
            debugPrint('[firebase] skipping malformed request ${d.id}: $e');
          }
        }
        out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return out;
      },
      <BloodRequest>[],
      'myRequests',
    );
  }

  @override
  Future<void> updateRequest(String id, Map<String, dynamic> patch) async {
    await _requests.doc(id).update(_encodePatch(patch));
  }

  @override
  Future<void> appendRequestLog(String id, String msg) async {
    await _requests.doc(id).update(<String, dynamic>{
      'log': FieldValue.arrayUnion(<Object?>[
        <String, dynamic>{'t': DateTime.now().millisecondsSinceEpoch, 'msg': msg},
      ]),
    });
  }

  // -------------------------------------------------------------- responses

  @override
  Future<void> createResponses(List<DonorResponse> responses) async {
    if (responses.isEmpty) return;

    // Find which already exist with list queries the rules can prove safe.
    final existing = <String>{};
    final groups = <String, DonorResponse>{};
    for (final r in responses) {
      groups['${r.requestId}|${r.requesterId}'] = r;
    }
    await Future.wait(groups.values.map((DonorResponse r) async {
      final snap = await _responses
          .where('requestId', isEqualTo: r.requestId)
          .where('requesterId', isEqualTo: r.requesterId)
          .get();
      for (final d in snap.docs) {
        existing.add(d.id);
      }
    }));

    final fresh = responses.where((r) => !existing.contains(r.id)).toList();
    // Chunks stay under the rules' access-call limit for batched writes.
    for (final part in _chunk<DonorResponse>(fresh, 15)) {
      final batch = _db.batch();
      for (final r in part) {
        batch.set(_responses.doc(r.id), r.toMap());
      }
      await batch.commit();
    }
  }

  List<DonorResponse> _parseResponses(QuerySnapshot<_Json> snap) {
    final out = <DonorResponse>[];
    for (final d in snap.docs) {
      try {
        out.add(DonorResponse.fromMap(d.data()));
      } catch (e) {
        debugPrint('[firebase] skipping malformed response ${d.id}: $e');
      }
    }
    return out;
  }

  @override
  Stream<List<DonorResponse>> responsesForRequest(String requestId, String requesterId) {
    return _mapSafe<QuerySnapshot<_Json>, List<DonorResponse>>(
      _responses
          .where('requestId', isEqualTo: requestId)
          .where('requesterId', isEqualTo: requesterId)
          .snapshots(),
      (QuerySnapshot<_Json> snap) {
        final out = _parseResponses(snap);
        out.sort((a, b) {
          final c = a.notifiedAt.compareTo(b.notifiedAt);
          return c != 0 ? c : a.dist.compareTo(b.dist);
        });
        return out;
      },
      <DonorResponse>[],
      'responsesForRequest',
    );
  }

  @override
  Stream<List<DonorResponse>> myAlerts(String donorId) {
    return _mapSafe<QuerySnapshot<_Json>, List<DonorResponse>>(
      _responses.where('donorId', isEqualTo: donorId).snapshots(),
      (QuerySnapshot<_Json> snap) {
        final out = _parseResponses(snap);
        out.sort((a, b) => b.notifiedAt.compareTo(a.notifiedAt));
        return out;
      },
      <DonorResponse>[],
      'myAlerts',
    );
  }

  @override
  Future<void> updateResponse(String responseId, Map<String, dynamic> patch) async {
    await _responses.doc(responseId).update(_encodePatch(patch));
  }

  // --------------------------------------------------------------- contacts

  @override
  Future<void> shareDonorContact(String requestId, String donorId, Contact contact) async {
    await _requests.doc(requestId).collection('contacts').doc(donorId).set(<String, dynamic>{
      'name': contact.name,
      'phone': contact.phone,
    });
  }

  @override
  Stream<Map<String, Contact>> donorContacts(String requestId) {
    return _mapSafe<QuerySnapshot<_Json>, Map<String, Contact>>(
      _requests.doc(requestId).collection('contacts').snapshots(),
      (QuerySnapshot<_Json> snap) {
        final out = <String, Contact>{};
        for (final d in snap.docs) {
          final v = d.data();
          out[d.id] = Contact(
            name: (v['name'] ?? '').toString(),
            phone: (v['phone'] ?? '').toString(),
          );
        }
        return out;
      },
      <String, Contact>{},
      'donorContacts',
    );
  }

  @override
  Future<Contact?> requesterContact(String requestId) async {
    try {
      final snap = await _requests.doc(requestId).collection('private').doc('requester').get();
      final v = snap.data();
      if (!snap.exists || v == null) return null;
      return Contact(
        name: (v['name'] ?? '').toString(),
        phone: (v['phone'] ?? '').toString(),
      );
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') {
        debugPrint('[firebase] requesterContact: ${e.code} ${e.message}');
      }
      return null;
    } catch (e) {
      debugPrint('[firebase] requesterContact: $e');
      return null;
    }
  }

  // ------------------------------------------------------------------- push

  @override
  Future<bool> enablePushNotifications(String uid) async {
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return false;

      String? token;
      if (kIsWeb) {
        const vapidKey = String.fromEnvironment('FCM_VAPID_KEY');
        if (vapidKey.isEmpty) return false;
        token = await messaging.getToken(vapidKey: vapidKey);
      } else {
        token = await messaging.getToken();
      }
      if (token == null || token.isEmpty) return false;

      await _users.doc(uid).set(<String, dynamic>{'fcmToken': token}, SetOptions(merge: true));
      return true;
    } catch (e) {
      debugPrint('[firebase] enablePushNotifications: $e');
      return false;
    }
  }
}
