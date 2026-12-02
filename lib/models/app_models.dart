////
// [app_models.dart] app er main data model gula — UserRole, AppointmentStatus, AppUser, Doctor (lat/lng + createdAt soho) ar Appointment
//
// app er core model gula (User, Doctor, Appointment, Summary)
// app e dui dhoroner user role ache: patient ar doctor
enum UserRole { patient, doctor }

// appointment lifecycle: pending -> approved / rejected / cancelled
enum AppointmentStatus { pending, approved, rejected, cancelled }

// protita appointment slot 20 minute er
const Duration kSlotLength = Duration(minutes: 20);
const String kOtherReason = 'Other';

const List<String> kVisitTypes = [
  'Checkup',
  'Follow-up',
  'New symptom',
  'Test results',
  'Prescription refill',
  kOtherReason,
];

const List<String> kPatientCancelReasons = [
  "I'm feeling better and no longer need the visit",
  "I'm sick and can't come",
  'Emergency or family situation',
  'Travel or work schedule conflict',
  "I'm going to a different doctor or clinic",
  'Transport problem',
  kOtherReason,
];

const List<String> kDoctorRejectReasons = [
  'Fully booked that day',
  'Not taking new patients right now',
  'Outside my specialty for this need',
  'Need a different type of visit',
  kOtherReason,
];

// login kora user er data model (patient ba doctor)
class AppUser {
  final String id; // firebase uid (demo mode e email)
  final String email;
  final String name;
  final UserRole role;
  final String phone;
  final DateTime? dateOfBirth;
  final String? profilePhotoPath; // local file path ba base64 data URI
  final String? gender;
  final String? homeAddress;
  final double? homeLat;
  final double? homeLng;
  final bool emailVerified;

  const AppUser({
    required this.id,
    this.email = '',
    required this.name,
    required this.role,
    this.phone = '',
    this.dateOfBirth,
    this.profilePhotoPath,
    this.gender,
    this.homeAddress,
    this.homeLat,
    this.homeLng,
    this.emailVerified = true,
  });

  AppUser copyWith({
    String? email,
    String? name,
    String? phone,
    DateTime? dateOfBirth,
    String? profilePhotoPath,
    String? gender,
    String? homeAddress,
    double? homeLat,
    double? homeLng,
    bool? emailVerified,
  }) {
    return AppUser(
      id: id,
      email: email ?? this.email,
      name: name ?? this.name,
      role: role,
      phone: phone ?? this.phone,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      profilePhotoPath: profilePhotoPath ?? this.profilePhotoPath,
      gender: gender ?? this.gender,
      homeAddress: homeAddress ?? this.homeAddress,
      homeLat: homeLat ?? this.homeLat,
      homeLng: homeLng ?? this.homeLng,
      emailVerified: emailVerified ?? this.emailVerified,
    );
  }

  bool get hasHomeCoordinates => homeLat != null && homeLng != null;
}

// doctor directory te dekhanor jonno Doctor model
class Doctor {
  final String id;
  final String name;
  final String specialty;
  final String licenseNumber;
  final String chamberAddress;
  final double? chamberLat;
  final double? chamberLng;
  final String assistantPhone;
  final String biography;
  final List<String> qualifications;
  final int yearsOfExperience;
  final String hospitalAffiliation;
  final String profilePhotoPath;
  final String gender;
  final String homeAddress;
  final DateTime? dateOfBirth;
  final String phone;
  final DateTime? createdAt; // newest registered sort er jonno

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    this.licenseNumber = '',
    this.chamberAddress = '',
    this.chamberLat,
    this.chamberLng,
    this.assistantPhone = '',
    this.biography = '',
    this.qualifications = const [],
    this.yearsOfExperience = 0,
    this.hospitalAffiliation = '',
    this.profilePhotoPath = '',
    this.gender = '',
    this.homeAddress = '',
    this.dateOfBirth,
    this.phone = '',
    this.createdAt,
  });

  Doctor copyWith({
    String? name,
    String? specialty,
    String? licenseNumber,
    String? chamberAddress,
    double? chamberLat,
    double? chamberLng,
    String? assistantPhone,
    String? biography,
    List<String>? qualifications,
    int? yearsOfExperience,
    String? hospitalAffiliation,
    String? profilePhotoPath,
    String? gender,
    String? homeAddress,
    DateTime? dateOfBirth,
    String? phone,
    DateTime? createdAt,
  }) {
    return Doctor(
      id: id,
      name: name ?? this.name,
      specialty: specialty ?? this.specialty,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      chamberAddress: chamberAddress ?? this.chamberAddress,
      chamberLat: chamberLat ?? this.chamberLat,
      chamberLng: chamberLng ?? this.chamberLng,
      assistantPhone: assistantPhone ?? this.assistantPhone,
      biography: biography ?? this.biography,
      qualifications: qualifications ?? this.qualifications,
      yearsOfExperience: yearsOfExperience ?? this.yearsOfExperience,
      hospitalAffiliation: hospitalAffiliation ?? this.hospitalAffiliation,
      profilePhotoPath: profilePhotoPath ?? this.profilePhotoPath,
      gender: gender ?? this.gender,
      homeAddress: homeAddress ?? this.homeAddress,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      phone: phone ?? this.phone,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  bool get hasChamberCoordinates => chamberLat != null && chamberLng != null;
}

// patient ar doctor er appointment record + payment info
class Appointment {
  final String id;
  final String patientId;
  final String patientName;
  final String patientPhotoPath;
  final String doctorId;
  final DateTime start;
  final String visitType;
  final String note;
  AppointmentStatus status;
  String reason;
  String approvalNote;
  final double consultationFee;

  // payment complete hole egulo set hobe
  String paymentStatus; // 'unpaid', 'paid', 'refunded'
  String paymentMethod; // 'bKash', 'Nagad', 'Rocket', 'Debit / Credit Card'
  String transactionId;

  Appointment({
    required this.id,
    required this.patientId,
    this.patientName = '',
    this.patientPhotoPath = '',
    required this.doctorId,
    required this.start,
    this.visitType = '',
    required this.note,
    this.status = AppointmentStatus.pending,
    this.reason = '',
    this.approvalNote = '',
    this.consultationFee = 0.0,
    this.paymentStatus = 'unpaid',
    this.paymentMethod = '',
    this.transactionId = '',
  });

  DateTime get end => start.add(kSlotLength);

  bool get isActive =>
      status == AppointmentStatus.pending ||
      status == AppointmentStatus.approved;

  bool isUpcomingAt(DateTime now) => isActive && end.isAfter(now);
  bool get isPaid => paymentStatus == 'paid';
  bool get isRefunded => paymentStatus == 'refunded';
}

// doctor dashboard er top summary metric gula (today visits, pending count, next visit)
class DoctorSummary {
  final int visitsToday;
  final int pendingRequests;
  final Appointment? nextVisit;

  const DoctorSummary({
    required this.visitsToday,
    required this.pendingRequests,
    this.nextVisit,
  });
}
