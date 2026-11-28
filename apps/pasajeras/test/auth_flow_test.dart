import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lv_core/lv_core.dart';
import 'package:lv_pasajeras/app.dart';

/// Repositorio falso: simula Supabase en memoria.
class FakeAuth implements AuthRepository {
  final _changes = StreamController<String?>.broadcast();
  String? _uid;
  String? sentTo;
  String validCode = '123456';
  Profile? profile;
  Map<ConsentPurpose, bool>? savedConsents;

  @override
  String? get currentUserId => _uid;

  @override
  Stream<String?> get userIdChanges => _changes.stream;

  @override
  Future<void> sendOtp(String phoneInput) async {
    sentTo = normalizeColombianMobile(phoneInput);
  }

  @override
  Future<void> verifyOtp(String phoneInput, String code) async {
    if (code != validCode) throw const AuthFailure('El código no es válido o ya venció. Pide uno nuevo');
    _uid = 'u1';
    profile ??= Profile(id: 'u1', phone: normalizeColombianMobile(phoneInput));
    _changes.add(_uid);
  }

  @override
  Future<Profile?> loadProfile() async => profile;

  @override
  Future<void> saveProfile({required String fullName, required DateTime birthdate, String? email}) async {
    profile = Profile(
      id: 'u1',
      fullName: fullName,
      birthdate: birthdate,
      email: email,
      hasRequiredConsents: profile?.hasRequiredConsents ?? false,
    );
  }

  @override
  Future<void> recordConsents(Map<ConsentPurpose, bool> answers) async {
    savedConsents = Map.of(answers);
    profile = Profile(
      id: 'u1',
      fullName: profile?.fullName,
      birthdate: profile?.birthdate,
      hasRequiredConsents: requiredConsentsGranted(answers),
    );
  }

  @override
  Future<void> signOut() async {
    _uid = null;
    _changes.add(null);
  }
}

void main() {
  testWidgets('ingreso por celular con código OTP', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(LineaVioletaApp(auth: auth));
    expect(find.text('Línea Violeta'), findsOneWidget);

    await tester.tap(find.text('Ingresar con mi celular'));
    await tester.pumpAndSettle();

    // Número inválido: no se envía nada.
    await tester.enterText(find.byKey(const Key('phone-field')), '602 720 1234');
    await tester.tap(find.byKey(const Key('send-otp')));
    await tester.pumpAndSettle();
    expect(find.textContaining('celular colombiano'), findsOneWidget);
    expect(auth.sentTo, isNull);

    await tester.enterText(find.byKey(const Key('phone-field')), '300 123 4567');
    await tester.tap(find.byKey(const Key('send-otp')));
    await tester.pumpAndSettle();
    expect(auth.sentTo, '+573001234567');
    expect(find.textContaining('+573001234567'), findsOneWidget);

    // Código equivocado.
    await tester.enterText(find.byKey(const Key('otp-field')), '000000');
    await tester.pumpAndSettle();
    expect(find.textContaining('no es válido'), findsOneWidget);

    // Código correcto: pasa a completar el perfil.
    await tester.enterText(find.byKey(const Key('otp-field')), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Completa tu perfil'), findsOneWidget);

    // Deja que termine la cuenta regresiva de reenvío.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('el perfil exige mayoría de edad y autorizaciones obligatorias', (tester) async {
    // Pantalla alta para que todo el formulario quepa sin desplazarse.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = FakeAuth()..profile = const Profile(id: 'u1', phone: '+573001234567');
    await auth.verifyOtp('3001234567', '123456');
    await tester.pumpWidget(LineaVioletaApp(auth: auth));
    await tester.pumpAndSettle();
    expect(find.text('Completa tu perfil'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('name-field')), 'Ana Lucía Pérez');

    // Sin fecha de nacimiento.
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-error')), findsOneWidget);

    // Elegir fecha en el calendario (valor inicial: hace 30 años) y aceptar.
    await tester.tap(find.byKey(const Key('birthdate-button')));
    await tester.pumpAndSettle();
    // Botón de confirmar del calendario (el último de la ventana).
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.byType(TextButton)).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nací el'), findsOneWidget);

    // Sin autorizaciones obligatorias: no avanza.
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();
    expect(find.textContaining('autorizaciones marcadas como obligatorias'), findsOneWidget);
    expect(auth.savedConsents, isNull);

    for (final key in ['consent-politica_tratamiento_datos', 'consent-ubicacion_en_viaje']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const Key('save-profile')));
    await tester.pumpAndSettle();

    expect(auth.savedConsents![ConsentPurpose.politicaTratamientoDatos], isTrue);
    expect(auth.savedConsents![ConsentPurpose.comunicacionesComerciales], isFalse);
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.textContaining('Falta verificar tu identidad'), findsOneWidget);
  });
}
