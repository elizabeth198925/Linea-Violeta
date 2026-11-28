import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lv_core/lv_core.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key, required this.auth, required this.phoneInput});

  final AuthRepository auth;
  final String phoneInput;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const _resendSeconds = 60;

  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _verifying = false;
  String? _error;
  int _secondsLeft = _resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  void _startCountdown() {
    _timer?.cancel();
    _secondsLeft = _resendSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await widget.auth.verifyOtp(widget.phoneInput, _code.text);
      // La sesión cambia y AuthGate muestra la siguiente pantalla.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'No pudimos verificar el código. Revisa tu conexión');
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _error = null);
    try {
      await widget.auth.sendOtp(widget.phoneInput);
      setState(_startCountdown);
    } on AuthFailure catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = normalizeColombianMobile(widget.phoneInput) ?? widget.phoneInput;
    return Scaffold(
      appBar: AppBar(title: const Text('Código de verificación')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text('Escribe el código de 6 números que enviamos al $phone.'),
              const SizedBox(height: 24),
              TextFormField(
                key: const Key('otp-field'),
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 32, letterSpacing: 12),
                decoration: const InputDecoration(hintText: '······'),
                validator: validateOtp,
                onChanged: (v) {
                  if (v.length == 6) _verify();
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 32),
              FilledButton(
                key: const Key('verify-otp'),
                onPressed: _verifying ? null : _verify,
                child: _verifying
                    ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 3))
                    : const Text('Confirmar'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _secondsLeft > 0 ? null : _resend,
                child: Text(_secondsLeft > 0
                    ? 'Pedir otro código en $_secondsLeft s'
                    : 'Pedir otro código'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
