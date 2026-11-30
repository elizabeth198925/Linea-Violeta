/// Validaciones de formularios. Devuelven `null` si el valor es válido o
/// un mensaje en español listo para mostrar.
library;

/// Indicativo de Colombia.
const String kColombiaPrefix = '+57';

/// Convierte lo que escribe la usuaria ("300 123 4567", "+57 3001234567",
/// "573001234567") al formato E.164 que usa Supabase: `+573001234567`.
/// Devuelve `null` si no es un celular colombiano válido.
String? normalizeColombianMobile(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 12 && digits.startsWith('57')) {
    digits = digits.substring(2);
  }
  // Los celulares en Colombia tienen 10 dígitos y empiezan por 3.
  if (digits.length != 10 || !digits.startsWith('3')) return null;
  return '$kColombiaPrefix$digits';
}

String? validateColombianMobile(String? input) {
  if (input == null || input.trim().isEmpty) return 'Escribe tu número de celular';
  if (normalizeColombianMobile(input) == null) {
    return 'Debe ser un celular colombiano de 10 dígitos que empiece por 3';
  }
  return null;
}

String? validateOtp(String? input) {
  final code = (input ?? '').trim();
  if (code.isEmpty) return 'Escribe el código que te llegó';
  if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) return 'El código tiene 6 números';
  return null;
}

String? validateFullName(String? input) {
  final name = (input ?? '').trim();
  if (name.length < 3) return 'Escribe tu nombre completo';
  if (name.length > 120) return 'El nombre es demasiado largo';
  if (!name.contains(' ')) return 'Escribe nombre y apellido';
  return null;
}

String? validateOptionalEmail(String? input) {
  final email = (input ?? '').trim();
  if (email.isEmpty) return null;
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Revisa el correo electrónico';
  }
  return null;
}

/// Edad cumplida a la fecha [today].
int ageOn(DateTime birthdate, DateTime today) {
  var age = today.year - birthdate.year;
  final hadBirthday = today.month > birthdate.month ||
      (today.month == birthdate.month && today.day >= birthdate.day);
  if (!hadBirthday) age--;
  return age;
}

/// Las cuentas son solo para mayores de 18 años: los menores nunca tienen
/// cuenta propia y viajan bajo el módulo de menores de su responsable.
String? validateAdultBirthdate(DateTime? birthdate, {DateTime? today}) {
  if (birthdate == null) return 'Elige tu fecha de nacimiento';
  final now = today ?? DateTime.now();
  if (birthdate.isAfter(now)) return 'La fecha no puede ser futura';
  if (ageOn(birthdate, now) < 18) {
    return 'Debes ser mayor de 18 años. Los menores viajan con la cuenta de su madre, padre o tutor';
  }
  if (ageOn(birthdate, now) > 110) return 'Revisa la fecha de nacimiento';
  return null;
}
