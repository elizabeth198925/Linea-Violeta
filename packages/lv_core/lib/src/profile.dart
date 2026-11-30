/// Perfil de la usuaria tal como lo guarda la tabla `profiles`.
library;

enum VerificationStatus { pendiente, enRevision, aprobada, rechazada }

VerificationStatus verificationStatusFromDb(String? value) => switch (value) {
      'en_revision' => VerificationStatus.enRevision,
      'aprobada' => VerificationStatus.aprobada,
      'rechazada' => VerificationStatus.rechazada,
      _ => VerificationStatus.pendiente,
    };

class Profile {
  const Profile({
    required this.id,
    this.fullName,
    this.phone,
    this.email,
    this.birthdate,
    this.verificationStatus = VerificationStatus.pendiente,
    this.hasRequiredConsents = false,
  });

  final String id;
  final String? fullName;
  final String? phone;
  final String? email;
  final DateTime? birthdate;
  final VerificationStatus verificationStatus;

  /// Si ya aceptó las finalidades obligatorias de la política vigente.
  final bool hasRequiredConsents;

  /// El perfil está completo cuando tiene nombre, fecha de nacimiento y
  /// las autorizaciones obligatorias.
  bool get isComplete =>
      (fullName?.trim().isNotEmpty ?? false) && birthdate != null && hasRequiredConsents;

  factory Profile.fromRow(Map<String, dynamic> row, {bool hasRequiredConsents = false}) {
    final birth = row['birthdate'] as String?;
    return Profile(
      id: row['id'] as String,
      fullName: row['full_name'] as String?,
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      birthdate: birth == null ? null : DateTime.parse(birth),
      verificationStatus: verificationStatusFromDb(row['verification_status'] as String?),
      hasRequiredConsents: hasRequiredConsents,
    );
  }
}
