import 'package:flutter/material.dart' hide Text;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth.dart';
import 'bio.dart';
import 'i18n.dart';
import 'models.dart';
import 'storage.dart';

/// Pede o PIN numa folha de baixo. Devolve true se estiver certo.
Future<bool> askPin(BuildContext context, Store store,
    {String title = 'Confirme o PIN para continuar'}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _PinAsk(store: store, title: title),
  );
  return ok == true;
}

class _PinAsk extends StatefulWidget {
  final Store store;
  final String title;
  const _PinAsk({required this.store, required this.title});
  @override
  State<_PinAsk> createState() => _PinAskState();
}

class _PinAskState extends State<_PinAsk> {
  String? error;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PinPad(
              title: widget.title,
              error: error,
              onComplete: (p) {
                if (widget.store.checkPin(p)) {
                  Navigator.pop(context, true);
                } else {
                  setState(() => error = tr('PIN errado.'));
                }
              }),
        ]),
      );
}

/// Definições: tema, idioma, PIN, biometria, privacidade e conta.
class SettingsPage extends StatefulWidget {
  final Store store;
  final ValueChanged<bool?> onTheme;
  final ValueChanged<String> onLang;
  final VoidCallback onLogout;
  final VoidCallback onChanged;
  const SettingsPage(
      {super.key,
      required this.store,
      required this.onTheme,
      required this.onLang,
      required this.onLogout,
      required this.onChanged});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Store get s => widget.store;

  String get themeName =>
      s.dark == null ? tr('Sistema') : (s.dark! ? tr('Escuro') : tr('Claro'));

  void snack(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> pickTheme() async {
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(title: Text('Tema'), children: [
        for (final o in const ['Sistema', 'Claro', 'Escuro'])
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, o), child: Text(o)),
      ]),
    );
    if (v == null) return;
    widget.onTheme(v == 'Sistema' ? null : v == 'Escuro');
    if (mounted) setState(() {});
  }

  Future<void> pickLang() async {
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in langNames.entries)
            ListTile(
              title: Text(e.value),
              trailing: e.key == lang ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, e.key),
            ),
        ]),
      ),
    );
    if (v != null) widget.onLang(v);
  }

  Future<void> toggleBio(bool on) async {
    if (!on) {
      s.bio = false;
      widget.onChanged();
      setState(() {});
      return;
    }
    if (!await biometricAvailable()) {
      if (mounted) snack(tr('Biometria não disponível neste telemóvel.'));
      return;
    }
    if (!mounted) return;
    if (!await askPin(context, s)) return;
    if (!await biometricAuth()) return;
    s.bio = true;
    widget.onChanged();
    if (mounted) setState(() {});
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 4),
        child: Text(t,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Definições',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
            backgroundColor: kGreen,
            foregroundColor: Colors.white,
            child: Text(s.initial)),
        title: Text(s.name),
        subtitle: Text('+${s.phone}'),
      ),
      _section('Aparência'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.palette_outlined),
        title: Text('Tema'),
        subtitle: Text(themeName),
        onTap: pickTheme,
      ),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.language),
        title: Text('Idioma'),
        subtitle: Text(langNames[lang] ?? ''),
        onTap: pickLang,
      ),
      _section('Segurança'),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.lock_outline),
        title: Text('Alterar PIN'),
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => ChangePinPage(store: s))),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: const Icon(Icons.fingerprint),
        title: Text('Desbloqueio biométrico'),
        subtitle: Text('Abrir a app com impressão digital ou rosto'),
        value: s.bio,
        onChanged: toggleBio,
      ),
      _section('Privacidade'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: const Icon(Icons.visibility_off_outlined),
        title: Text('Esconder saldos'),
        value: s.hide,
        onChanged: (v) {
          s.hide = v;
          widget.onChanged();
          setState(() {});
        },
      ),
      _section('Conta'),
      const SizedBox(height: 4),
      OutlinedButton.icon(
          onPressed: widget.onLogout,
          icon: const Icon(Icons.logout),
          label: Text('Terminar sessão')),
      const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('Os saldos ficam guardados no servidor (dinheiro de teste).')),
    ]);
  }
}

/// Alterar o PIN: pede o atual, depois o novo (duas vezes).
class ChangePinPage extends StatefulWidget {
  final Store store;
  const ChangePinPage({super.key, required this.store});
  @override
  State<ChangePinPage> createState() => _ChangePinPageState();
}

class _ChangePinPageState extends State<ChangePinPage> {
  int step = 0; // 0 atual, 1 novo, 2 confirmar
  String first = '';
  String? error;
  bool busy = false;

  Future<void> done(String p) async {
    if (busy) return;
    if (step == 0) {
      if (widget.store.checkPin(p)) {
        setState(() {
          step = 1;
          error = null;
        });
      } else {
        setState(() => error = tr('PIN atual incorreto.'));
      }
      return;
    }
    if (step == 1) {
      setState(() {
        first = p;
        step = 2;
        error = null;
      });
      return;
    }
    if (p != first) {
      setState(() {
        step = 1;
        error = tr('Os PINs não coincidem. Tente de novo.');
      });
      return;
    }
    setState(() => busy = true);
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: p));
      await widget.store
          .setUser(widget.store.name, widget.store.phone, p);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PIN alterado com sucesso.')));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          step = 1;
          error = tr('Não foi possível alterar o PIN. Tente de novo.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = step == 0
        ? 'PIN atual'
        : step == 1
            ? 'Novo PIN'
            : 'Confirme o novo PIN';
    return Scaffold(
      appBar: AppBar(title: Text('Alterar PIN')),
      body: Center(
        child: SingleChildScrollView(
          child: busy
              ? const CircularProgressIndicator()
              : PinPad(
                  key: ValueKey(step),
                  title: title,
                  error: error,
                  onComplete: done),
        ),
      ),
    );
  }
}
