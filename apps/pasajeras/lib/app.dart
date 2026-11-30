import 'package:material_ui/material_ui.dart';
import 'package:lv_core/lv_core.dart';

import 'screens/complete_profile_screen.dart';
import 'screens/home_screen.dart';
import 'screens/welcome_screen.dart';

class LineaVioletaApp extends StatelessWidget {
  const LineaVioletaApp({super.key, required this.auth});

  final AuthRepository auth;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Línea Violeta',
        debugShowCheckedModeBanner: false,
        theme: lvLightTheme(),
        locale: const Locale('es', 'CO'),
        supportedLocales: const [Locale('es', 'CO'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: AuthGate(auth: auth),
      );
}

/// Decide qué pantalla mostrar según la sesión y el perfil:
/// sin sesión → bienvenida; perfil incompleto → completar perfil;
/// perfil completo → inicio.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late String? _userId = widget.auth.currentUserId;
  Future<Profile?>? _profile;

  @override
  void initState() {
    super.initState();
    _reloadProfile();
    widget.auth.userIdChanges.listen((uid) {
      if (!mounted || uid == _userId) return;
      setState(() {
        _userId = uid;
        _reloadProfile();
      });
    });
  }

  void _reloadProfile() {
    _profile = _userId == null ? null : widget.auth.loadProfile();
  }

  void _onProfileSaved() => setState(_reloadProfile);

  @override
  Widget build(BuildContext context) {
    if (_userId == null) return WelcomeScreen(auth: widget.auth);
    return FutureBuilder<Profile?>(
      future: _profile,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final profile = snap.data;
        if (snap.hasError || profile == null) {
          return _ErrorScreen(onRetry: () => setState(_reloadProfile));
        }
        if (!profile.isComplete) {
          return CompleteProfileScreen(auth: widget.auth, profile: profile, onSaved: _onProfileSaved);
        }
        return HomeScreen(auth: widget.auth, profile: profile);
      },
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('No pudimos cargar tu perfil. Revisa tu conexión.', textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
              ],
            ),
          ),
        ),
      );
}
