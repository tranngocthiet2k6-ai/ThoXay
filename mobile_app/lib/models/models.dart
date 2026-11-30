class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    required this.expiresAt,
    this.phoneVerified = false,
    this.email,
    this.emailVerified = false,
  });
  final String token, fullName, phoneNumber, role;
  final int userId;
  final DateTime expiresAt;
  final bool phoneVerified, emailVerified;
  final String? email;
  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
    token: json['token'] as String,
    userId: (json['userId'] as num).toInt(),
    fullName: json['fullName'] as String,
    phoneNumber: json['phoneNumber'] as String,
    role: json['role'] as String,
    phoneVerified: json['phoneVerified'] == true,
    email: json['email'] as String?,
    emailVerified: json['emailVerified'] == true,
    expiresAt: json['expiresAt'] != null
        ? DateTime.parse(json['expiresAt'] as String)
        : DateTime.now().add(
            Duration(seconds: (json['expiresIn'] as num).toInt()),
          ),
  );
  Map<String, dynamic> toJson() => {
    'token': token,
    'userId': userId,
    'fullName': fullName,
    'phoneNumber': phoneNumber,
    'role': role,
    'phoneVerified': phoneVerified,
    'email': email,
    'emailVerified': emailVerified,
    'expiresAt': expiresAt.toIso8601String(),
  };
}

class Job {
  const Job({
    required this.id,
    required this.contractorId,
    required this.contractorName,
    required this.contractorPhone,
    required this.title,
    required this.description,
    required this.jobType,
    required this.salaryPerDay,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.requiredWorkers,
    required this.status,
    this.distanceKm,
    this.startsOn,
    this.endsOn,
    this.termsVersion = 1,
    this.contractorVerified = false,
    this.attendanceRequired = false,
    this.recruitmentClosed = false,
    this.ratingsFinalizedAt,
    int? skilledWorkers,
    int? helpers,
  }) : skilledWorkers =
           skilledWorkers ?? (jobType == 'Thợ chính' ? requiredWorkers : 0),
       helpers = helpers ?? (jobType == 'Phụ hồ' ? requiredWorkers : 0);
  final int id, contractorId, requiredWorkers;
  final int skilledWorkers, helpers;
  String get staffingSummary => [
    if (skilledWorkers > 0) '$skilledWorkers thợ chính',
    if (helpers > 0) '$helpers phụ hồ',
  ].join(' · ');
  final String? contractorPhone;
  final String contractorName, title, description, jobType, address, status;
  final double salaryPerDay, latitude, longitude;
  final double? distanceKm;
  final DateTime? startsOn, endsOn;
  final int termsVersion;
  final bool contractorVerified, attendanceRequired;
  final bool recruitmentClosed;
  final DateTime? ratingsFinalizedAt;
  bool get ratingsFinalized => ratingsFinalizedAt != null;
  bool get canRecruit =>
      !recruitmentClosed &&
      !ratingsFinalized &&
      (status == 'OPEN' || status == 'IN_PROGRESS');
  String get displayStatus =>
      recruitmentClosed &&
          !ratingsFinalized &&
          (status == 'OPEN' || status == 'IN_PROGRESS')
      ? 'RECRUITMENT_CLOSED'
      : status;
  factory Job.fromJson(Map<String, dynamic> json) => Job(
    id: (json['id'] as num).toInt(),
    contractorId: (json['contractorId'] as num).toInt(),
    contractorName: json['contractorName'] as String,
    contractorPhone: json['contractorPhone'] as String?,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    jobType: json['jobType'] as String,
    salaryPerDay: (json['salaryPerDay'] as num).toDouble(),
    address: json['address'] as String,
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    requiredWorkers: (json['requiredWorkers'] as num).toInt(),
    skilledWorkers: (json['skilledWorkers'] as num?)?.toInt(),
    helpers: (json['helpers'] as num?)?.toInt(),
    status: json['status'] as String,
    distanceKm: (json['distanceKm'] as num?)?.toDouble(),
    startsOn: json['startsOn'] == null
        ? null
        : DateTime.parse(json['startsOn'] as String),
    endsOn: json['endsOn'] == null
        ? null
        : DateTime.parse(json['endsOn'] as String),
    termsVersion: (json['termsVersion'] as num?)?.toInt() ?? 1,
    contractorVerified: json['contractorVerified'] as bool? ?? false,
    attendanceRequired: json['attendanceRequired'] as bool? ?? false,
    recruitmentClosed: json['recruitmentClosed'] as bool? ?? false,
    ratingsFinalizedAt: json['ratingsFinalizedAt'] == null
        ? null
        : DateTime.parse(json['ratingsFinalizedAt'] as String),
  );
}

class JobApplication {
  const JobApplication({
    required this.id,
    required this.job,
    required this.workerId,
    required this.workerName,
    required this.workerPhone,
    required this.workerRating,
    required this.workerVerified,
    required this.workerActive,
    required this.status,
    this.jobRating,
    this.crewBatchId,
    this.cancellationReason,
    this.cancelledAt,
    this.cancellationPenalty = 0,
    this.workerAvailable = true,
    this.proposedDailyRate,
    this.agreedDailyRate,
    this.wageNote,
    this.consentVersion,
    this.acceptedTermsAt,
    this.contractHash,
    this.paidAt,
  });
  final int id, workerId;
  final Job job;
  final String workerName, status;
  final String? workerPhone;
  final int? jobRating;
  final int? crewBatchId;
  final String? cancellationReason;
  final DateTime? cancelledAt;
  final int cancellationPenalty;
  final bool workerAvailable;
  final int? proposedDailyRate, agreedDailyRate, consentVersion;
  final String? wageNote, contractHash;
  final DateTime? acceptedTermsAt;
  final DateTime? paidAt;
  bool get awaitingPayment =>
      status == 'ACCEPTED' &&
      jobRating != null &&
      paidAt == null &&
      job.ratingsFinalized;
  final double workerRating;
  final bool workerVerified, workerActive;
  factory JobApplication.fromJson(Map<String, dynamic> json) => JobApplication(
    id: (json['id'] as num).toInt(),
    job: Job.fromJson(json['job'] as Map<String, dynamic>),
    workerId: (json['workerId'] as num).toInt(),
    workerName: json['workerName'] as String,
    workerPhone: json['workerPhone'] as String?,
    workerRating: (json['workerRating'] as num).toDouble(),
    workerVerified: json['workerVerified'] as bool,
    workerActive: json['workerActive'] as bool,
    status: json['status'] as String,
    jobRating: (json['jobRating'] as num?)?.toInt(),
    crewBatchId: (json['crewBatchId'] as num?)?.toInt(),
    cancellationReason: json['cancellationReason'] as String?,
    cancelledAt: json['cancelledAt'] == null
        ? null
        : DateTime.parse(json['cancelledAt'] as String),
    cancellationPenalty: (json['cancellationPenalty'] as num?)?.toInt() ?? 0,
    workerAvailable: json['workerAvailable'] as bool? ?? true,
    proposedDailyRate: (json['proposedDailyRate'] as num?)?.toInt(),
    agreedDailyRate: (json['agreedDailyRate'] as num?)?.toInt(),
    consentVersion: (json['consentVersion'] as num?)?.toInt(),
    wageNote: json['wageNote'] as String?,
    contractHash: json['contractHash'] as String?,
    acceptedTermsAt: json['acceptedTermsAt'] == null
        ? null
        : DateTime.parse(json['acceptedTermsAt'] as String),
    paidAt: json['paidAt'] == null
        ? null
        : DateTime.parse(json['paidAt'] as String),
  );
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    required this.role,
    required this.verified,
    required this.rating,
    this.cccdFrontImage,
    this.cccdBackImage,
    this.dateOfBirth,
    this.experienceYears = 0,
    this.experienceSummary = '',
    this.skills = const [],
    this.projectImages = const [],
    this.reputationScore = 100,
    this.completedJobs = 0,
    this.cancelledJobs = 0,
    this.workerTier,
    this.avatarUrl,
  });
  final int id;
  final String fullName, phoneNumber, role;
  final bool verified;
  final double rating;
  final String? cccdFrontImage, cccdBackImage;
  final String? dateOfBirth;
  final int experienceYears;
  final String experienceSummary;
  final List<String> skills, projectImages;
  final int reputationScore, completedJobs, cancelledJobs;
  final String? workerTier;
  final String? avatarUrl;
  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: (json['id'] as num).toInt(),
    fullName: json['fullName'] as String,
    phoneNumber: json['phoneNumber'] as String,
    role: json['role'] as String,
    verified: json['verified'] as bool,
    rating: (json['rating'] as num).toDouble(),
    cccdFrontImage: json['cccdFrontImage'] as String?,
    cccdBackImage: json['cccdBackImage'] as String?,
    dateOfBirth: json['dateOfBirth'] as String?,
    experienceYears: (json['experienceYears'] as num?)?.toInt() ?? 0,
    experienceSummary: json['experienceSummary'] as String? ?? '',
    skills: (json['skills'] as List? ?? []).cast<String>(),
    projectImages: (json['projectImages'] as List? ?? []).cast<String>(),
    reputationScore: (json['reputationScore'] as num?)?.toInt() ?? 100,
    completedJobs: (json['completedJobs'] as num?)?.toInt() ?? 0,
    cancelledJobs: (json['cancelledJobs'] as num?)?.toInt() ?? 0,
    workerTier: json['workerTier'] as String?,
    avatarUrl: json['avatarUrl'] as String?,
  );
}

String statusLabel(String status) => switch (status) {
  'OPEN' => 'Đang tuyển',
  'RECRUITMENT_CLOSED' => 'Đã dừng tuyển',
  'IN_PROGRESS' => 'Đang thi công',
  'COMPLETED' => 'Hoàn thành',
  'CANCELLED' => 'Đã hủy',
  'PENDING' => 'Chờ duyệt',
  'ACCEPTED' => 'Đã nhận',
  'REJECTED' => 'Từ chối',
  _ => status,
};

String money(double amount, {String currency = 'đ'}) =>
    '${amount.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} $currency';
