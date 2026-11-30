/// Finalidades de tratamiento de datos (Ley 1581 de 2012). Los nombres
/// coinciden con el tipo `consent_purpose` de la base de datos.
library;

/// Versión vigente de la política de tratamiento de datos. Al cambiar la
/// política se sube la versión y la app vuelve a pedir la autorización.
const String kPolicyVersion = 'v1-2026-11';

enum ConsentPurpose {
  politicaTratamientoDatos(
    'politica_tratamiento_datos',
    'Acepto la política de tratamiento de datos personales de Línea Violeta.',
    requiredToUseApp: true,
  ),
  ubicacionEnViaje(
    'ubicacion_en_viaje',
    'Autorizo usar mi ubicación durante los viajes para el servicio y mi seguridad.',
    requiredToUseApp: true,
  ),
  compartirConContactos(
    'compartir_con_contactos',
    'Autorizo enviar el recorrido de mis viajes a mis contactos de confianza.',
  ),
  datosBiometricos(
    'datos_biometricos',
    'Autorizo el tratamiento de mi foto y prueba de vida (datos sensibles) '
        'solo para verificar mi identidad. Esta autorización es facultativa.',
  ),
  consultaAntecedentes(
    'consulta_antecedentes',
    'Autorizo consultar mis antecedentes en las fuentes oficiales permitidas.',
  ),
  datosDeMenores(
    'datos_de_menores',
    'Como responsable legal, autorizo el tratamiento de los datos de los menores que registre.',
  ),
  comunicacionesComerciales(
    'comunicaciones_comerciales',
    'Quiero recibir novedades y promociones (opcional).',
  );

  const ConsentPurpose(this.dbValue, this.label, {this.requiredToUseApp = false});

  /// Valor del enum en PostgreSQL.
  final String dbValue;

  /// Texto que ve la usuaria junto a la casilla.
  final String label;

  /// Si es indispensable para usar la app.
  final bool requiredToUseApp;
}

/// Finalidades que se piden al completar el perfil de una pasajera.
const List<ConsentPurpose> kPassengerSignupConsents = [
  ConsentPurpose.politicaTratamientoDatos,
  ConsentPurpose.ubicacionEnViaje,
  ConsentPurpose.compartirConContactos,
  ConsentPurpose.comunicacionesComerciales,
];

/// ¿Están todas las finalidades obligatorias aceptadas?
bool requiredConsentsGranted(Map<ConsentPurpose, bool> answers) => answers.entries
    .where((e) => e.key.requiredToUseApp)
    .every((e) => e.value);
