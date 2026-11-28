import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lv_core/lv_core.dart';

import 'otp_screen.dart';

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.auth.sendOtp(_phone.text);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => OtpScreen(auth: widget.auth, phoneInput: _phone.text),
      ));
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'No pudimos enviar el código. Revisa tu conexión');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tu celular')),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text('Te enviaremos un código por mensaje de texto para confirmar que el número es tuyo.'),
                const SizedBox(height: 24),
                TextFormField(
                  key: const Key('phone-field'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumberNational],
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 +\-]'))],
                  style: const TextStyle(fontSize: 22, letterSpacing: 1.2),
                  decoration: const InputDecoration(
                    prefixText: '+57  ',
                    hintText: '300 123 4567',
                    labelText: 'Número de celular',
                  ),
                  validator: validateColombianMobile,
                  onFieldSubmitted: (_) => _send(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 32),
                FilledButton(
                  key: const Key('send-otp'),
                  onPressed: _sending ? null : _send,
                  child: _sending
                      ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 3))
                      : const Text('Enviar código'),
                ),
              ],
            ),
          ),
        ),
      );
}
