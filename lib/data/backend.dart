import '../models/models.dart';

/// Result of starting phone sign-in.
class PhoneSignIn {
  /// Verifies the 6 digit code and signs in.
  final Future<AppUser> Function(String code) confirm;

  /// Local demo backend only: the code to show as a fake SMS.
  final String? demoCode;

  /// Android only: completes if the SMS was auto-verified (Firebase verificationCompleted).
  final Future<AppUser>? autoVerified;

  const PhoneSignIn({required this.confirm, this.demoCode, this.autoVerified});
}

/// The one interface the app talks to. Two implementations:
/// LocalBackend (offline demo, works before Firebase is connected) and FirebaseBackend.
///
/// Streams emit the current value first, then on every change. Writes are Futures.
/// Throw a [BackendException] with a user-readable message on failure.
abstract class Backend {
  String get kind; // "firebase" or "local"

  // ---- auth ----
  Stream<AppUser?> authChanges();
  AppUser? get currentUser;
  Future<PhoneSignIn> startPhoneSignIn(String phone10);
  Future<void> signOut();

  /// Local only: signs in as the seeded ready donor (Arjun Reddy, O-, Punjagutta). Firebase throws.
  Future<AppUser> signInDemoDonor();

  // ---- profile ----
  /// Emits null until the user has a profile (public doc or private doc).
  Stream<Profile?> profile(String uid);

  /// Partial update. Keys are Profile field names: name, phone, isDonor, group, area, lat, lng,
  /// available, lastDonation, donations. Backend splits public/private and recomputes geohash when lat/lng change.
  Future<void> saveProfile(String uid, Map<String, dynamic> patch);

  // ---- donors ----
  /// Donor docs (isDonor true) within radiusKm of (lat,lng), haversine checked. Includes sim donors.
  Future<List<PublicDonor>> findDonorsWithin(double lat, double lng, double radiusKm);

  /// Firebase: creates [count] sample donors near (lat,lng). Local: no-op (already seeded). Returns number created.
  Future<int> seedSampleDonors(double lat, double lng, int count);

  /// Firebase: deletes sample donors I created. Local: resets the whole demo store and signs out. Returns number removed.
  Future<int> clearSampleDonors();

  /// Sets lastDonation=date and donations+1 on a sim donor.
  Future<void> markSimDonated(String donorId, String date);

  // ---- requests ----
  /// Creates the request (status searching, stage 0, announcedStage -1, stageStartedAt/createdAt now,
  /// log with first line "New request: N unit(s) of G at Hospital.") and stores requester name/phone privately.
  Future<String> createRequest(NewRequest data);
  Stream<BloodRequest?> request(String id);
  Stream<List<BloodRequest>> myRequests(String uid); // createdAt desc
  Future<void> updateRequest(String id, Map<String, dynamic> patch);
  Future<void> appendRequestLog(String id, String msg);

  // ---- responses ----
  /// Creates only those whose id does not exist yet.
  Future<void> createResponses(List<DonorResponse> responses);
  Stream<List<DonorResponse>> responsesForRequest(String requestId, String requesterId);
  Stream<List<DonorResponse>> myAlerts(String donorId); // notifiedAt desc
  Future<void> updateResponse(String responseId, Map<String, dynamic> patch);

  // ---- contacts (revealed only after accept) ----
  Future<void> shareDonorContact(String requestId, String donorId, Contact contact);
  Stream<Map<String, Contact>> donorContacts(String requestId); // donorId -> contact, requester only
  Future<Contact?> requesterContact(String requestId); // donor only, after accepting

  // ---- push (Firebase only; local returns false) ----
  Future<bool> enablePushNotifications(String uid);
}

class BackendException implements Exception {
  final String message;
  BackendException(this.message);
  @override
  String toString() => message;
}
