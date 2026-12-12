import 'package:flutter/material.dart';

import 'models.dart';
import 'storage.dart';

/// Teclado numérico com 4 bolinhas.
class PinPad extends StatefulWidget {
  final String title;
  final String? error;
  final ValueChanged<String> onComplete;
  const PinPad(
      {super.key, required this.title, this.error, required this.onComplete});
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String pin = '';

  void tap(String d) {
    if (pin.length >= 4) return;
    setState(() => pin += d);
    if (pin.length == 4) {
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
        for (var i = 0; i < 4; i++)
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

/// Primeira vez: nome + PIN de 4 dígitos (pedido duas vezes).
class RegisterScreen extends StatefulWidget {
  final Store store;
  final VoidCallback onDone;
  const RegisterScreen({super.key, required this.store, required this.onDone});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final nameC = TextEditingController();
  int step = 0;
  String first = '', name = '';
  String? error;

  @override
  void dispose() {
    nameC.dispose();
    super.dispose();
  }

  void next() {
    final n = nameC.text.trim();
    if (n.length < 2) {
      setState(() => error = 'Escreva o seu nome.');
      return;
    }
    setState(() {
      name = n;
      error = null;
      step = 1;
    });
  }

  Future<void> pinDone(String p) async {
    if (step == 1) {
      setState(() {
        first = p;
        error = null;
        step = 2;
      });
    } else if (p == first) {
      await widget.store.setUser(name, p);
      widget.onDone();
    } else {
      setState(() {
        error = 'Os PINs não coincidem. Tente de novo.';
        step = 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Frame(
      subtitle: 'Crie a sua conta',
      child: step == 0
          ? Column(children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: nameC,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                      border: const OutlineInputBorder(),
                      labelText: 'O seu nome',
                      errorText: error),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: next, child: const Text('Continuar')),
            ])
          : PinPad(
              key: ValueKey(step),
              title: step == 1 ? 'Crie um PIN de 4 dígitos' : 'Confirme o PIN',
              error: error,
              onComplete: pinDone,
            ),
    );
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

  void check(String p) {
    final now = DateTime.now();
    if (lockUntil != null && now.isBefore(lockUntil!)) {
      final s = lockUntil!.difference(now).inSeconds + 1;
      setState(() => error = 'Muitas tentativas. Aguarde ${s}s.');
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
      setState(() => error = 'Muitas tentativas. Aguarde 30s.');
    } else {
      setState(() => error = 'PIN errado. Restam ${5 - fails} tentativas.');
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
      subtitle: 'Olá, ${widget.store.name}',
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PinPad(title: 'Introduza o seu PIN', error: error, onComplete: check),
        TextButton(onPressed: forgot, child: const Text('Esqueci o PIN')),
      ]),
    );
  }
}
