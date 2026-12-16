import 'package:flutter/material.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'bio.dart';
import 'i18n.dart';
import 'models.dart';
import 'storage.dart';

/// Teclado numérico com 4 bolinhas.
class PinPad extends StatefulWidget {
  final String title;
  final String? error;
  final ValueChanged<String> onComplete;
  final int length;
  const PinPad(
      {super.key,
      required this.title,
      this.error,
      required this.onComplete,
      this.length = 6});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String pin = '';

  void tap(String d) {
    if (pin.length >= widget.length) return;
    setState(() => pin += d);
    if (pin.length == widget.length) {
      final p = pin;
      Future.delayed(const Duration(milliseconds: 120), () {
        if (!mounted) return;
        setState(() => pin = '');
        widget.onComplete(p);
      });
    }
  }

  Widget key(String d) => Padding(
        padding: const EdgeInsets.all(6),
        child: SizedBox(
          width: 76,
          height: 64,
          child: FilledButton.tonal(
            onPressed: () => tap(d),
            child: Text(d, style: const TextStyle(fontSize: 24)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 16),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < widget.length; i++)
          Container(
            margin: const EdgeInsets.all(8),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < pin.length ? kGreen : null,
              border: Border.all(color: kGreen, width: 2),
            ),
          ),
      ]),
      SizedBox(
        height: 22,
        child: Center(
          child: Text(widget.error ?? '',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.error, fontSize: 13)),
        ),
      ),
      const SizedBox(height: 8),
      for (final r in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9']
      ])
        Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in r) key(d)]),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        const SizedBox(width: 88),
        key('0'),
        SizedBox(
          width: 88,
          child: IconButton(
            onPressed: pin.isEmpty
                ? null
                : () => setState(() => pin = pin.substring(0, pin.length - 1)),
            icon: const Icon(Icons.backspace_outlined),
          ),
        ),
      ]),
    ]);
  }
}

class _Frame extends StatelessWidget {
  final String subtitle;
  final Widget child;
  const _Frame({required this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircleAvatar(
                  radius: 32,
                  backgroundColor: kGreen,
                  child: Icon(Icons.account_balance_wallet,
                      color: Colors.white, size: 32)),
              const SizedBox(height: 12),
              Text('M-Pay',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(subtitle),
              const SizedBox(height: 24),
              child,
            ]),
          ),
        ),
      ),
    );
  }
}

/// Aceita 923456789 ou 244923456789 e devolve só dígitos (ou null se inválido).
String? normalizePhone(String input) {
  var d = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 9) d = '244$d';
  if (d.length < 11 || d.length > 15) return null;
  return d;
}

/// Entrar ou criar conta no servidor: telemóvel + PIN de 6 dígitos.
class AuthScreen extends StatefulWidget {
  final Store store;
  final VoidCallback onDone;
  const AuthScreen({super.key, required this.store, required this.onDone});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final phoneC = TextEditingController();
  final nameC = TextEditingController();
  bool register = false, busy = false;
  int step = 0; // 0 dados, 1 PIN, 2 confirmar PIN, 3 código SMS
  String first = '', phone = '', name = '', pendingPin = '';
  String? error;

  GoTrueClient get _auth => Supabase.instance.client.auth;

  @override
  void dispose() {
    phoneC.dispose();
    nameC.dispose();
    super.dispose();
  }

  void next() {
    final p = normalizePhone(phoneC.text);
    if (p == null) {
      setState(() => error = 'Número inválido. Ex.: 923 456 789');
      return;
    }
    final n = nameC.text.trim();
    if (register && n.length < 2) {
      setState(() => error = 'Escreva o seu nome.');
      return;
    }
    setState(() {
      phone = p;
      name = n;
      error = null;
      step = 1;
    });
  }

  Future<void> pinDone(String p) async {
    if (busy) return;
    if (step == 3) {
      await verify(p);
      return;
    }
    if (register && step == 1) {
      setState(() {
        first = p;
        error = null;
        step = 2;
      });
      return;
    }
    if (register && p != first) {
      setState(() {
        error = 'Os PINs não coincidem. Tente de novo.';
        step = 1;
      });
      return;
    }
    await submit(p);
  }

  Future<void> submit(String pin) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (register) {
        final res = await _auth
            .signUp(phone: '+$phone', password: pin, data: {'full_name': name});
        if (res.session == null) {
          // O servidor pede confirmação por SMS.
          pendingPin = pin;
          setState(() {
            busy = false;
            step = 3;
          });
          return;
        }
      } else {
        await _auth.signInWithPassword(phone: '+$phone', password: pin);
      }
      await _finish(pin);
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
          step = 1;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Sem ligação ao servidor. Tente de novo.';
          step = 1;
        });
      }
    }
  }

  Future<void> verify(String code) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _auth.verifyOTP(phone: '+$phone', token: code, type: OtpType.sms);
      await _finish(pendingPin);
    } on AuthException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Sem ligação ao servidor.';
        });
      }
    }
  }

  Future<void> _finish(String pin) async {
    if (!register) {
      try {
        final row = await Supabase.instance.client
            .from('profiles')
            .select('full_name')
            .maybeSingle();
        name = (row?['full_name'] as String?) ?? '';
      } catch (_) {}
    }
    await widget.store.setUser(name.isEmpty ? phone : name, phone, pin);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (busy) {
      body = const Padding(
          padding: EdgeInsets.all(40), child: CircularProgressIndicator());
    } else if (step == 0) {
      body = Column(children: [
        SizedBox(
          width: 300,
          child: TextField(
            controller: phoneC,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: tr('Número de telemóvel'),
                prefixText: '+244 ',
                errorText: error == null ? null : tr(error!)),
          ),
        ),
        if (register) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: TextField(
              controller: nameC,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: tr('O seu nome')),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: next, child: const Text('Continuar')),
        TextButton(
          onPressed: () => setState(() {
            register = !register;
            error = null;
          }),
          child: Text(register ? 'Já tenho conta' : 'Criar conta'),
        ),
      ]);
    } else {
      final title = step == 3
          ? '${tr('Código SMS enviado para')} +$phone'
          : step == 2
              ? 'Confirme o PIN'
              : (register ? 'Crie um PIN de 6 dígitos' : 'Introduza o seu PIN');
      body = PinPad(
          key: ValueKey('$register-$step'),
          title: title,
          error: error,
          onComplete: pinDone);
    }
    return _Frame(
        subtitle: register ? 'Crie a sua conta' : 'Entre na sua conta',
        child: body);
  }
}

/// Entrar com o PIN. Depois de 5 erros, espera 30 segundos.
class LoginScreen extends StatefulWidget {
  final Store store;
  final VoidCallback onDone, onReset;
  const LoginScreen(
      {super.key,
      required this.store,
      required this.onDone,
      required this.onReset});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int fails = 0;
  DateTime? lockUntil;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.store.bio) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
    }
  }

  Future<void> _bio() async {
    if (await biometricAuth() && mounted) widget.onDone();
  }

  void check(String p) {
    final now = DateTime.now();
    if (lockUntil != null && now.isBefore(lockUntil!)) {
      final s = lockUntil!.difference(now).inSeconds + 1;
      setState(() => error = '${tr('Muitas tentativas. Aguarde')} ${s}s.');
      return;
    }
    if (widget.store.checkPin(p)) {
      widget.onDone();
      return;
    }
    fails++;
    if (fails >= 5) {
      fails = 0;
      lockUntil = now.add(const Duration(seconds: 30));
      setState(() => error = '${tr('Muitas tentativas. Aguarde')} 30s.');
    } else {
      setState(() => error =
          '${tr('PIN errado. Restam')} ${5 - fails} ${tr('tentativas.')}');
    }
  }

  Future<void> forgot() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Esqueceu o PIN?'),
        content: const Text(
            'Por segurança, o PIN não pode ser recuperado. Pode apagar a conta e os dados deste telemóvel e começar de novo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Apagar tudo')),
        ],
      ),
    );
    if (ok == true) {
      await widget.store.resetAll();
      widget.onReset();
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Frame(
      subtitle: '${tr('Olá')}, ${widget.store.name}',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PinPad(title: 'Introduza o seu PIN', error: error, onComplete: check),
        if (widget.store.bio)
          TextButton.icon(
              onPressed: _bio,
              icon: const Icon(Icons.fingerprint),
              label: const Text('Usar impressão digital / rosto')),
        TextButton(onPressed: forgot, child: const Text('Esqueci o PIN')),
      ]),
    );
  }
}
