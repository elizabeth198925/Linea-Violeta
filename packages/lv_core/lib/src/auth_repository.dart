/// Acceso a la autenticación y al perfil. Las pantallas dependen de la
/// interfaz [AuthRepository]; en producción se usa
/// [SupabaseAuthRepository] y en las pruebas un repositorio falso.
library;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'consents.dart';
import 'profile.dart';
import 'validators.dart';

/// Qué app hace el registro. Define el rol inicial en la base de datos.
enum AppKind {
  pasajeras('pasajeras'),
  conductoras('conductoras');

  const AppKind(this.metadataValue);
  final String metadataValue;
}

/// Error con mensaje en español para mostrar a la usuaria.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class AuthRepository {
  /// Id de la usuaria con sesión, o `null`.
  String? get currentUserId;

  /// Emite cada vez que cambia la sesión (inicio o cierre).
  Stream<String?> get userIdChanges;

  /// Envía el código OTP por SMS al celular.
  Future<void> sendOtp(String phoneInput);

  /// Verifica el código y abre la sesión.
  Future<void> verifyOtp(String phoneInput, String code);

  Future<Profile?> loadProfile();

  Future<void> saveProfile({
    required String fullName,
    required DateTime birthdate,
    String? email,
  });

  Future<void> recordConsents(Map<ConsentPurpose, bool> answers);

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {required this.app});

  final SupabaseClient _client;
  final AppKind app;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Stream<String?> get userIdChanges =>
      _client.auth.onAuthStateChange.map((state) => state.session?.user.id);

  String _phoneOrThrow(String input) {
    final phone = normalizeColombianMobile(input);
    if (phone == null) throw const AuthFailure('Número de celular inválido');
    return phone;
  }

  @override
  Future<void> sendOtp(String phoneInput) async {
    try {
      await _client.auth.signInWithOtp(
        phone: _phoneOrThrow(phoneInput),
        data: {'app': app.metadataValue},
      );
    } on AuthException catch (e) {
      throw AuthFailure(_translate(e));
    }
  }

  @override
  Future<void> verifyOtp(String phoneInput, String code) async {
    try {
      await _client.auth.verifyOTP(
        phone: _phoneOrThrow(phoneInput),
        token: code.trim(),
        type: OtpType.sms,
      );
    } on AuthException catch (e) {
      throw AuthFailure(_translate(e));
    }
  }

  @override
  Future<Profile?> loadProfile() async {
    final uid = currentUserId;
    if (uid == null) return null;
    final row = await _client.from('profiles').select().eq('id', uid).maybeSingle();
    if (row == null) return null;

    final consents = await _client
        .from('current_consents')
        .select('purpose, policy_version, granted')
        .eq('user_id', uid);
    final granted = {
      for (final c in consents)
        if (c['granted'] == true && c['policy_version'] == kPolicyVersion) c['purpose'] as String,
    };
    final hasRequired = ConsentPurpose.values
        .where((p) => p.requiredToUseApp)
        .every((p) => granted.contains(p.dbValue));
    return Profile.fromRow(row, hasRequiredConsents: hasRequired);
  }

  @override
  Future<void> saveProfile({
    required String fullName,
    required DateTime birthdate,
    String? email,
  }) async {
    final uid = currentUserId;
    if (uid == null) throw const AuthFailure('Tu sesión terminó. Ingresa de nuevo');
    final date = '${birthdate.year.toString().padLeft(4, '0')}-'
        '${birthdate.month.toString().padLeft(2, '0')}-'
        '${birthdate.day.toString().padLeft(2, '0')}';
    try {
      await _client.from('profiles').update({
        'full_name': fullName.trim(),
        'birthdate': date,
        'email': (email == null || email.trim().isEmpty) ? null : email.trim(),
      }).eq('id', uid);
    } on PostgrestException catch (e) {
      throw AuthFailure(e.code == '23514'
          ? 'Debes ser mayor de 18 años'
          : 'No pudimos guardar tus datos. Intenta de nuevo');
    }
  }

  @override
  Future<void> recordConsents(Map<ConsentPurpose, bool> answers) async {
    for (final entry in answers.entries) {
      await _client.rpc('record_consent', params: {
        '_purpose': entry.key.dbValue,
        '_policy_version': kPolicyVersion,
        '_granted': entry.value,
        '_user_agent': 'lv-${app.metadataValue}',
      });
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  static String _translate(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('expired') || msg.contains('invalid')) {
      return 'El código no es válido o ya venció. Pide uno nuevo';
    }
    if (msg.contains('rate') || e.statusCode == '429') {
      return 'Hiciste muchos intentos. Espera un minuto e intenta otra vez';
    }
    return 'No pudimos completar el ingreso. Revisa tu conexión e intenta de nuevo';
  }
}
