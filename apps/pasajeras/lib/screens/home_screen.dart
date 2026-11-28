import 'package:material_ui/material_ui.dart';
import 'package:lv_core/lv_core.dart';

/// Inicio provisional. El mapa, la solicitud de viajes y el SOS llegan en
/// las etapas 5 a 8.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.auth, required this.profile});

  final AuthRepository auth;
  final Profile profile;

  String get _statusText => switch (profile.verificationStatus) {
        VerificationStatus.pendiente => 'Falta verificar tu identidad para pedir viajes.',
        VerificationStatus.enRevision => 'Estamos revisando tu identidad. Te avisaremos.',
        VerificationStatus.aprobada => 'Tu identidad está verificada.',
        VerificationStatus.rechazada => 'No pudimos verificar tu identidad. Envía tus documentos de nuevo.',
      };

  @override
  Widget build(BuildContext context) {
    final firstName = (profile.fullName ?? '').split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Línea Violeta'),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: auth.signOut,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Hola, $firstName', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          Card(
            color: LvColors.violetaClaro,
            child: ListTile(
              leading: const Icon(Icons.verified_user_outlined, color: LvColors.violeta),
              title: Text(_statusText),
            ),
          ),
        ],
      ),
    );
  }
}
