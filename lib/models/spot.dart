class Spot {
  const Spot({
    required this.id,
    required this.title,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.status,
    required this.beforePhotoUrl,
    required this.reporterId,
    required this.createdAt,
    required this.points,
    this.reservedBy,
    this.reservedAt,
    this.afterPhotoUrl,
    this.cleanerId,
    this.cleanedAt,
  });

  final int id;
  final String title;
  final String description;
  final double latitude;
  final double longitude;
  final String status;
  final String beforePhotoUrl;
  final String reporterId;
  final DateTime? createdAt;
  final int points;
  final String? reservedBy;
  final DateTime? reservedAt;
  final String? afterPhotoUrl;
  final String? cleanerId;
  final DateTime? cleanedAt;

  factory Spot.fromJson(Map<String, dynamic> json) => Spot(
    id: (json['id'] as num).toInt(),
    title: json['title'] as String? ?? 'موقع تنظيف',
    description: json['description'] as String? ?? '',
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    status: json['status'] as String? ?? 'dirty',
    beforePhotoUrl:
        (json['beforePhotoUrl'] ?? json['before_photo_url']) as String? ?? '',
    reporterId:
        (json['reporterId'] ?? json['reporter_id']) as String? ?? '',
    createdAt: DateTime.tryParse(
      (json['createdAt'] ?? json['created_at']) as String? ?? '',
    ),
    points: (json['points'] as num?)?.toInt() ?? 0,
    reservedBy: (json['reservedBy'] ?? json['reserved_by']) as String?,
    reservedAt: DateTime.tryParse(
      (json['reservedAt'] ?? json['reserved_at']) as String? ?? '',
    ),
    afterPhotoUrl:
        (json['afterPhotoUrl'] ?? json['after_photo_url']) as String?,
    cleanerId: (json['cleanerId'] ?? json['cleaner_id']) as String?,
    cleanedAt: DateTime.tryParse(
      (json['cleanedAt'] ?? json['cleaned_at']) as String? ?? '',
    ),
  );
}

class CommunityTotals {
  const CommunityTotals({
    this.total = 0,
    this.dirty = 0,
    this.inProgress = 0,
    this.clean = 0,
    this.volunteers = 0,
  });

  final int total;
  final int dirty;
  final int inProgress;
  final int clean;
  final int volunteers;

  factory CommunityTotals.fromJson(Map<String, dynamic> json) =>
      CommunityTotals(
        total: (json['total'] as num?)?.toInt() ?? 0,
        dirty: (json['dirty'] as num?)?.toInt() ?? 0,
        inProgress: (json['inProgress'] as num?)?.toInt() ?? 0,
        clean: (json['clean'] as num?)?.toInt() ?? 0,
        volunteers: (json['volunteers'] as num?)?.toInt() ?? 0,
      );
}

class PhotoAnalysis {
  const PhotoAnalysis({
    required this.status,
    required this.confidence,
    required this.explanation,
  });

  final String status;
  final double confidence;
  final String explanation;

  factory PhotoAnalysis.fromJson(Map<String, dynamic> json) => PhotoAnalysis(
    status: json['status'] as String? ?? 'uncertain',
    confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
    explanation: json['explanation'] as String? ?? '',
  );
}

class CleanupMember {
  const CleanupMember({
    required this.userId,
    required this.displayName,
    required this.state,
    required this.awardedPoints,
    this.arrivedAt,
  });

  final String userId;
  final String displayName;
  final String state;
  final String? arrivedAt;
  final int awardedPoints;

  factory CleanupMember.fromJson(Map<String, dynamic> json) => CleanupMember(
    userId: json['userId'] as String? ?? '',
    displayName: json['displayName'] as String? ?? 'متطوع',
    state: json['state'] as String? ?? 'pending',
    arrivedAt: json['arrivedAt'] as String?,
    awardedPoints: (json['awardedPoints'] as num?)?.toInt() ?? 0,
  );
}

class CleanupTeam {
  const CleanupTeam({
    required this.leaderId,
    required this.members,
    required this.cleanRadiusMeters,
    required this.pointsPerMember,
  });

  final String? leaderId;
  final List<CleanupMember> members;
  final double cleanRadiusMeters;
  final int pointsPerMember;

  factory CleanupTeam.fromJson(Map<String, dynamic> json) => CleanupTeam(
    leaderId: json['leaderId'] as String?,
    members: (json['members'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CleanupMember.fromJson)
        .toList(growable: false),
    cleanRadiusMeters: (json['cleanRadiusMeters'] as num?)?.toDouble() ?? 50,
    pointsPerMember: (json['pointsPerMember'] as num?)?.toInt() ?? 50,
  );
}

class MyImpact {
  const MyImpact({
    required this.points,
    required this.reportedCount,
    required this.cleanedCount,
    required this.reports,
    required this.cleanups,
  });

  final int points;
  final int reportedCount;
  final int cleanedCount;
  final List<Spot> reports;
  final List<Spot> cleanups;

  factory MyImpact.fromJson(Map<String, dynamic> json) => MyImpact(
    points: (json['points'] as num?)?.toInt() ?? 0,
    reportedCount: (json['reportedCount'] as num?)?.toInt() ?? 0,
    cleanedCount: (json['cleanedCount'] as num?)?.toInt() ?? 0,
    reports: _spots(json['reports']),
    cleanups: _spots(json['cleanups']),
  );

  static List<Spot> _spots(dynamic json) => (json as List? ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(Spot.fromJson)
      .toList(growable: false);
}
