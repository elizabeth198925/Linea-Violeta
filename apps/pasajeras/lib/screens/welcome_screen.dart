import 'package:material_ui/material_ui.dart';
import 'package:lv_core/lv_core.dart';

import 'phone_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: LvColors.violeta,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const Icon(Icons.shield_moon_outlined, size: 88, color: LvColors.blanco),
              const SizedBox(height: 16),
              Text('Línea Violeta',
                  textAlign: TextAlign.center,
                  style: text.displaySmall?.copyWith(color: LvColors.blanco, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text('Viajes seguros con conductoras verificadas, para ti y para tus hijos.',
                  textAlign: TextAlign.center,
                  style: text.bodyLarge?.copyWith(color: LvColors.blanco)),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: LvColors.blanco,
                  foregroundColor: LvColors.violeta,
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => PhoneScreen(auth: auth)),
                ),
                child: const Text('Ingresar con mi celular'),
              ),
              const SizedBox(height: 12),
              Text('Si es tu primera vez, se crea tu cuenta al ingresar.',
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: LvColors.violetaClaro)),
            ],
          ),
        ),
      ),
    );
  }
}
