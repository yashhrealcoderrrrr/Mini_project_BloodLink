// Data models shared by every layer. Field names match the Firestore documents exactly
// (see firestore.rules). All times are epoch milliseconds (int). Dates are "YYYY-MM-DD".

class AppUser {
  final String uid;
  final String phone; // 10 digits, no +91
  const AppUser({required this.uid, required this.phone});
}

class Contact {
  final String name;
  final String phone;
  const Contact({required this.name, required this.phone});
  Map<String, dynamic> toMap() => {'name': name, 'phone': phone};
  factory Contact.fromMap(Map<String, dynamic> m) =>
      Contact(name: (m['name'] ?? '') as String, phone: (m['phone'] ?? '') as String);
}

class Hospital {
  final String name;
  final double lat;
  final double lng;
  const Hospital({required this.name, required this.lat, required this.lng});
  Map<String, dynamic> toMap() => {'name': name, 'lat': lat, 'lng': lng};
  factory Hospital.fromMap(Map<String, dynamic> m) => Hospital(
      name: (m['name'] ?? '') as String,
      lat: (m['lat'] as num).toDouble(),
      lng: (m['lng'] as num).toDouble());
}

/// Merged view of users/{uid} (public) and users/{uid}/private/profile (name, phone).
class Profile {
  final String uid;
  final String name;
  final String phone;
  final bool isDonor;
  final String? group;
  final String? area;
  final double? lat;
  final double? lng;
  final bool available;
  final String? lastDonation;
  final int donations;

  const Profile({
    required this.uid,
    this.name = '',
    this.phone = '',
    this.isDonor = false,
    this.group,
    this.area,
    this.lat,
    this.lng,
    this.available = false,
    this.lastDonation,
    this.donations = 0,
  });

  bool get hasLocation => lat != null && lng != null;
}

/// Public donor document (users/{uid}) as returned by Backend.findDonorsWithin.
class PublicDonor {
  final String id;
  final bool isDonor;
  final String? group;
  final String? area;
  final double lat;
  final double lng;
  final bool available;
  final String? lastDonation;
  final int donations;
  final bool sim;
  final String? simName;
  final String? simPhone;

  const PublicDonor({
    required this.id,
    required this.isDonor,
    required this.group,
    required this.area,
    required this.lat,
    required this.lng,
    required this.available,
    required this.lastDonation,
    required this.donations,
    this.sim = false,
    this.simName,
    this.simPhone,
  });

  factory PublicDonor.fromMap(String id, Map<String, dynamic> m) => PublicDonor(
        id: id,
        isDonor: (m['isDonor'] ?? false) as bool,
        group: m['group'] as String?,
        area: m['area'] as String?,
        lat: ((m['lat'] ?? 0) as num).toDouble(),
        lng: ((m['lng'] ?? 0) as num).toDouble(),
        available: (m['available'] ?? false) as bool,
        lastDonation: m['lastDonation'] as String?,
        donations: ((m['donations'] ?? 0) as num).toInt(),
        sim: (m['sim'] ?? false) as bool,
        simName: m['simName'] as String?,
        simPhone: m['simPhone'] as String?,
      );
}

class LogEntry {
  final int t;
  final String msg;
  const LogEntry(this.t, this.msg);
  Map<String, dynamic> toMap() => {'t': t, 'msg': msg};
  factory LogEntry.fromMap(Map<String, dynamic> m) => LogEntry(((m['t'] ?? 0) as num).toInt(), (m['msg'] ?? '') as String);
}

/// requests/{id}. status: searching | matched | fulfilled | cancelled | expired. stage: 0|1|2 (5/10/20 km).
class BloodRequest {
  final String id;
  final String requesterId;
  final String patient;
  final String group;
  final int units;
  final Hospital hospital;
  final String urgency; // critical | urgent | planned
  final String note;
  final String status;
  final int stage;
  final int announcedStage;
  final int stageStartedAt;
  final int createdAt;
  final int? closedAt;
  final List<LogEntry> log;

  const BloodRequest({
    required this.id,
    required this.requesterId,
    required this.patient,
    required this.group,
    required this.units,
    required this.hospital,
    required this.urgency,
    required this.note,
    required this.status,
    required this.stage,
    required this.announcedStage,
    required this.stageStartedAt,
    required this.createdAt,
    required this.closedAt,
    required this.log,
  });

  bool get isOpen => status == 'searching' || status == 'matched';

  Map<String, dynamic> toMap() => {
        'requesterId': requesterId,
        'patient': patient,
        'group': group,
        'units': units,
        'hospital': hospital.toMap(),
        'urgency': urgency,
        'note': note,
        'status': status,
        'stage': stage,
        'announcedStage': announcedStage,
        'stageStartedAt': stageStartedAt,
        'createdAt': createdAt,
        'closedAt': closedAt,
        'log': log.map((e) => e.toMap()).toList(),
      };

  factory BloodRequest.fromMap(String id, Map<String, dynamic> m) => BloodRequest(
        id: id,
        requesterId: (m['requesterId'] ?? '') as String,
        patient: (m['patient'] ?? '') as String,
        group: (m['group'] ?? '') as String,
        units: ((m['units'] ?? 1) as num).toInt(),
        hospital: Hospital.fromMap(Map<String, dynamic>.from(m['hospital'] as Map)),
        urgency: (m['urgency'] ?? 'critical') as String,
        note: (m['note'] ?? '') as String,
        status: (m['status'] ?? 'searching') as String,
        stage: ((m['stage'] ?? 0) as num).toInt(),
        announcedStage: ((m['announcedStage'] ?? -1) as num).toInt(),
        stageStartedAt: ((m['stageStartedAt'] ?? 0) as num).toInt(),
        createdAt: ((m['createdAt'] ?? 0) as num).toInt(),
        closedAt: (m['closedAt'] as num?)?.toInt(),
        log: ((m['log'] ?? const []) as List)
            .map((e) => LogEntry.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// responses/{requestId}_{donorId}. status: notified | seen | accepted | declined | closed | completed.
/// Request info is copied in so the donor never needs to read the request document.
class DonorResponse {
  final String requestId;
  final String requesterId;
  final String donorId;
  final bool sim;
  final String status;
  final double dist; // km, 1 decimal
  final int stage;
  final int notifiedAt;
  final int? seenAt;
  final int? respondedAt;
  final bool donorAck;
  final String group;
  final int units;
  final Hospital hospital;
  final String urgency;
  final String note;
  final int requestCreatedAt;

  const DonorResponse({
    required this.requestId,
    required this.requesterId,
    required this.donorId,
    required this.sim,
    required this.status,
    required this.dist,
    required this.stage,
    required this.notifiedAt,
    this.seenAt,
    this.respondedAt,
    this.donorAck = false,
    required this.group,
    required this.units,
    required this.hospital,
    required this.urgency,
    required this.note,
    required this.requestCreatedAt,
  });

  String get id => responseId(requestId, donorId);
  bool get isPending => status == 'notified' || status == 'seen';

  static String responseId(String requestId, String donorId) => '${requestId}_$donorId';

  Map<String, dynamic> toMap() => {
        'requestId': requestId,
        'requesterId': requesterId,
        'donorId': donorId,
        'sim': sim,
        'status': status,
        'dist': dist,
        'stage': stage,
        'notifiedAt': notifiedAt,
        'seenAt': seenAt,
        'respondedAt': respondedAt,
        'donorAck': donorAck,
        'group': group,
        'units': units,
        'hospital': hospital.toMap(),
        'urgency': urgency,
        'note': note,
        'requestCreatedAt': requestCreatedAt,
      };

  factory DonorResponse.fromMap(Map<String, dynamic> m) => DonorResponse(
        requestId: (m['requestId'] ?? '') as String,
        requesterId: (m['requesterId'] ?? '') as String,
        donorId: (m['donorId'] ?? '') as String,
        sim: (m['sim'] ?? false) as bool,
        status: (m['status'] ?? 'notified') as String,
        dist: ((m['dist'] ?? 0) as num).toDouble(),
        stage: ((m['stage'] ?? 0) as num).toInt(),
        notifiedAt: ((m['notifiedAt'] ?? 0) as num).toInt(),
        seenAt: (m['seenAt'] as num?)?.toInt(),
        respondedAt: (m['respondedAt'] as num?)?.toInt(),
        donorAck: (m['donorAck'] ?? false) as bool,
        group: (m['group'] ?? '') as String,
        units: ((m['units'] ?? 1) as num).toInt(),
        hospital: Hospital.fromMap(Map<String, dynamic>.from(m['hospital'] as Map)),
        urgency: (m['urgency'] ?? 'critical') as String,
        note: (m['note'] ?? '') as String,
        requestCreatedAt: ((m['requestCreatedAt'] ?? 0) as num).toInt(),
      );
}

/// Input for Backend.createRequest.
class NewRequest {
  final String requesterId;
  final String requesterName;
  final String requesterPhone;
  final String patient;
  final String group;
  final int units;
  final Hospital hospital;
  final String urgency;
  final String note;
  const NewRequest({
    required this.requesterId,
    required this.requesterName,
    required this.requesterPhone,
    required this.patient,
    required this.group,
    required this.units,
    required this.hospital,
    required this.urgency,
    required this.note,
  });
}
