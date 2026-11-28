import 'package:flutter_test/flutter_test.dart';
import 'package:lv_core/lv_core.dart';

void main() {
  group('normalizeColombianMobile', () {
    test('acepta formatos comunes', () {
      expect(normalizeColombianMobile('300 123 4567'), '+573001234567');
      expect(normalizeColombianMobile('+57 300-123-4567'), '+573001234567');
      expect(normalizeColombianMobile('573001234567'), '+573001234567');
    });
    test('rechaza fijos y números incompletos', () {
      expect(normalizeColombianMobile('6027201234'), isNull);
      expect(normalizeColombianMobile('30012345'), isNull);
      expect(normalizeColombianMobile(''), isNull);
    });
  });

  test('validateOtp exige 6 números', () {
    expect(validateOtp('123456'), isNull);
    expect(validateOtp('12345'), isNotNull);
    expect(validateOtp('12a456'), isNotNull);
  });

  test('validateFullName exige nombre y apellido', () {
    expect(validateFullName('Ana Pérez'), isNull);
    expect(validateFullName('Ana'), isNotNull);
  });

  group('validateAdultBirthdate', () {
    final today = DateTime(2026, 11, 28);
    test('18 años cumplidos hoy es válido', () {
      expect(validateAdultBirthdate(DateTime(2008, 11, 28), today: today), isNull);
    });
    test('un día antes de cumplir 18 no es válido', () {
      expect(validateAdultBirthdate(DateTime(2008, 11, 29), today: today), isNotNull);
    });
    test('fecha futura no es válida', () {
      expect(validateAdultBirthdate(DateTime(2027, 1, 1), today: today), isNotNull);
    });
  });

  test('las finalidades obligatorias deben estar aceptadas', () {
    expect(
      requiredConsentsGranted({
        ConsentPurpose.politicaTratamientoDatos: true,
        ConsentPurpose.ubicacionEnViaje: true,
        ConsentPurpose.comunicacionesComerciales: false,
      }),
      isTrue,
    );
    expect(
      requiredConsentsGranted({
        ConsentPurpose.politicaTratamientoDatos: true,
        ConsentPurpose.ubicacionEnViaje: false,
      }),
      isFalse,
    );
  });

  test('los valores de finalidad coinciden con la base de datos', () {
    expect(
      ConsentPurpose.values.map((p) => p.dbValue).toList(),
      [
        'politica_tratamiento_datos',
        'ubicacion_en_viaje',
        'compartir_con_contactos',
        'datos_biometricos',
        'consulta_antecedentes',
        'datos_de_menores',
        'comunicaciones_comerciales',
      ],
    );
  });
}
