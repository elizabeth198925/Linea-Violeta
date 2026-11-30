import 'package:material_ui/material_ui.dart';
import 'package:lv_core/lv_core.dart';

/// Primer ingreso: nombre, fecha de nacimiento, correo opcional y las
/// autorizaciones de tratamiento de datos (Ley 1581 de 2012).
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({
    super.key,
    required this.auth,
    required this.profile,
    required this.onSaved,
    this.today,
  });

  final AuthRepository auth;
  final Profile profile;
  final VoidCallback onSaved;

  /// Solo para pruebas.
  final DateTime? today;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _email = TextEditingController(text: widget.profile.email);
  late DateTime? _birthdate = widget.profile.birthdate;
  final Map<ConsentPurpose, bool> _consents = {for (final p in kPassengerSignupConsents) p: false};
  bool _saving = false;
  String? _error;

  DateTime get _today => widget.today ?? DateTime.now();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pickBirthdate() async {
    final picked = await showDatePicker(
      context: context,
      locale: const Locale('es', 'CO'),
      initialDate: _birthdate ?? DateTime(_today.year - 30),
      firstDate: DateTime(_today.year - 110),
      lastDate: _today,
      helpText: 'Fecha de nacimiento',
    );
    if (picked != null) setState(() => _birthdate = picked);
  }

  Future<void> _save() async {
    final formOk = _form.currentState!.validate();
    final birthError = validateAdultBirthdate(_birthdate, today: _today);
    if (!formOk || birthError != null) {
      setState(() => _error = birthError);
      return;
    }
    if (!requiredConsentsGranted(_consents)) {
      setState(() => _error = 'Para usar Línea Violeta debes aceptar las autorizaciones marcadas como obligatorias');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.auth.saveProfile(fullName: _name.text, birthdate: _birthdate!, email: _email.text);
      await widget.auth.recordConsents(_consents);
      widget.onSaved();
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'No pudimos guardar tus datos. Intenta de nuevo');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Completa tu perfil')),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                TextFormField(
                  key: const Key('name-field'),
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nombre completo'),
                  validator: validateFullName,
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  key: const Key('birthdate-button'),
                  onPressed: _pickBirthdate,
                  icon: const Icon(Icons.cake_outlined),
                  label: Text(_birthdate == null
                      ? 'Fecha de nacimiento'
                      : 'Nací el ${_formatDate(_birthdate!)}'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('email-field'),
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico (opcional)'),
                  validator: validateOptionalEmail,
                ),
                const SizedBox(height: 24),
                Text('Autorizaciones', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                for (final purpose in kPassengerSignupConsents)
                  CheckboxListTile(
                    key: Key('consent-${purpose.dbValue}'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _consents[purpose],
                    onChanged: (v) => setState(() => _consents[purpose] = v ?? false),
                    title: Text(purpose.label),
                    subtitle: purpose.requiredToUseApp ? const Text('Obligatoria') : null,
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, key: const Key('profile-error'),
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('save-profile'),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 3))
                      : const Text('Guardar y continuar'),
                ),
              ],
            ),
          ),
        ),
      );
}
