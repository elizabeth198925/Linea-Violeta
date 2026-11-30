import 'package:material_ui/material_ui.dart';
import 'package:lv_core/lv_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';

/// Las claves llegan al compilar, nunca se escriben en el código:
///   flutter run --dart-define-from-file=env.json
/// con env.json = {"SUPABASE_URL": "...", "SUPABASE_PUBLISHABLE_KEY": "..."}
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_supabaseUrl.isEmpty || _supabasePublishableKey.isEmpty) {
    runApp(const _MissingConfigApp());
    return;
  }
  await Supabase.initialize(url: _supabaseUrl, publishableKey: _supabasePublishableKey);
  final repo = SupabaseAuthRepository(Supabase.instance.client, app: AppKind.pasajeras);
  runApp(LineaVioletaApp(auth: repo));
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: lvLightTheme(),
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Falta la configuración de Supabase.\n'
                'Ejecuta la app con --dart-define-from-file=env.json',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
