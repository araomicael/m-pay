import 'package:flutter/material.dart' hide Text;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth.dart';
import 'history.dart';
import 'i18n.dart';
import 'models.dart';
import 'settings.dart';
import 'storage.dart';

// A chave "publishable" é pública por desenho: quem protege os dados são as
// regras (RLS) na base de dados. NUNCA ponhas aqui a chave "secret".
const supabaseUrl = 'https://gmbaufbocglwgmtejwta.supabase.co';
const supabaseKey = 'sb_publishable_VUoaeFfoSRLNcI4JcxvrQg_kkwtMtro';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  final store = await Store.load();
  lang = store.lang;
  runApp(BancoVerde(store: store));
}

Locale localeOf(String c) =>
    c == 'pt_BR' ? const Locale('pt', 'BR') : Locale(c);

class BancoVerde extends StatefulWidget {
  final Store store;
  const BancoVerde({super.key, required this.store});
  @override
  State<BancoVerde> createState() => _BancoVerdeState();
}

class _BancoVerdeState extends State<BancoVerde> {
  bool logged = false;
  Store get s => widget.store;

  void setTheme(bool? dark) {
    setState(() => s.dark = dark);
    s.save();
  }

  void setLang(String l) {
    lang = l;
    s.lang = l;
    s.save();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = Supabase.instance.client.auth.currentSession != null;
    final Widget home;
    if (!hasSession || !s.hasUser) {
      home = AuthScreen(store: s, onDone: () => setState(() => logged = true));
    } else if (!logged) {
      home = LoginScreen(
          store: s,
          onDone: () => setState(() => logged = true),
          onReset: () async {
            await Supabase.instance.client.auth.signOut();
            setState(() {});
          });
    } else {
      home = Shell(
          store: s,
          onTheme: setTheme,
          onLang: setLang,
          onLogout: () async {
            await Supabase.instance.client.auth.signOut();
            await s.resetAll();
            setState(() => logged = false);
          });
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'M-Pay',
      themeMode: s.dark == null
          ? ThemeMode.system
          : (s.dark! ? ThemeMode.dark : ThemeMode.light),
      theme: ThemeData(colorSchemeSeed: kGreen, useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: kGreen,
          useMaterial3: true,
          brightness: Brightness.dark),
      locale: localeOf(lang),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('pt'),
        Locale('pt', 'BR'),
        Locale('en'),
        Locale('fr'),
        Locale('es'),
      ],
      home: home,
    );
  }
}

class Shell extends StatefulWidget {
  final Store store;
  final ValueChanged<bool?> onTheme;
  final ValueChanged<String> onLang;
  final VoidCallback onLogout;
  const Shell(
      {super.key,
      required this.store,
      required this.onTheme,
      required this.onLang,
      required this.onLogout});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final accs = defaultAccs();
  List<Tx> txs = [];
  final _db = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  /// Vai buscar saldos e movimentos ao servidor.
  Future<void> refresh() async {
    try {
      final dynamic w = await _db.from('wallets').select('currency,balance');
      for (final r in (w as List)) {
        final i = accs.indexWhere((x) => x.code == r['currency']);
        if (i >= 0) accs[i].bal = double.parse(r['balance'].toString());
      }
      final dynamic t = await _db
          .from('transactions')
          .select('id,kind,amount,title,created_at,wallets(currency)')
          .order('created_at', ascending: false)
          .limit(500);
      txs = (t as List).map((e) => Tx.fromRow(e as Map)).toList();
    } catch (_) {
      if (mounted) msg('Não foi possível atualizar. Verifique a ligação.');
    }
    if (mounted) setState(() {});
  }
  int cur = 0, tab = 0;
  bool get hide => widget.store.hide;
  set hide(bool v) => widget.store.hide = v;
  bool get frozen => widget.store.frozen;
  set frozen(bool v) => widget.store.frozen = v;
  bool get showNum => widget.store.showNum;
  set showNum(bool v) => widget.store.showNum = v;

  // Cada vez que o ecrã muda, os dados são guardados no telemóvel.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.store.save();
  }

  Acc get a => accs[cur];
  String money(Acc x) => hide ? '${x.sym}••••' : fmt(x, x.bal);

  void msg(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> open(String mode) async {
    if (mode == 'send') {
      final ok = await askPin(context, widget.store);
      if (!ok || !mounted) return;
    }
    final from = a;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            18, 4, 18, 18 + MediaQuery.of(ctx).viewInsets.bottom),
        child: ActionSheet(
          mode: mode,
          from: from,
          all: accs,
          run: (who, v, to) async {
            try {
              if (mode == 'top') {
                await _db.rpc('demo_topup',
                    params: {'p_currency': from.code, 'p_amount': v});
                msg('${tr('Conta carregada (teste)')}: ${fmt(from, v)}');
              } else if (mode == 'send') {
                final p = normalizePhone(who);
                if (p == null) return 'Número de destino inválido.';
                await _db.rpc('send_money', params: {
                  'p_to_phone': p,
                  'p_currency': from.code,
                  'p_amount': v
                });
                msg('${tr('Enviado')}: ${fmt(from, v)}');
              } else {
                final dest = to!;
                await _db.rpc('exchange_money', params: {
                  'p_from': from.code,
                  'p_to': dest.code,
                  'p_amount': v
                });
                setState(() => cur = accs.indexOf(dest));
                msg('Troca feita');
              }
              await refresh();
              return null;
            } on PostgrestException catch (e) {
              return tr(e.message);
            } catch (_) {
              return 'Sem ligação ao servidor.';
            }
          },
        ),
      ),
    );
  }

  // ---------- Páginas ----------
  Widget home() {
    final cs = Theme.of(context).colorScheme;
    final list = txs.where((t) => t.cur == a.code).toList();
    return ListView(padding: const EdgeInsets.all(18), children: [
      Row(children: [
        CircleAvatar(
            backgroundColor: kGreen,
            foregroundColor: Colors.white,
            child: Text(widget.store.initial)),
        const SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Boa tarde', style: Theme.of(context).textTheme.bodySmall),
          Text('${tr('Olá')}, ${widget.store.name}',
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        ]),
        const Spacer(),
        IconButton(
            onPressed: () => setState(() => hide = !hide),
            icon: Icon(hide ? Icons.visibility_off : Icons.visibility)),
      ]),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
              colors: [Color(0xFF19C576), Color(0xFF0A8A4F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${tr('Saldo disponível')} · ${a.code}',
              style: const TextStyle(color: Color(0xD9FFFFFF))),
          const SizedBox(height: 4),
          Text(money(a),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 14),
          Row(children: [
            _act(Icons.add, 'Carregar', () => open('top')),
            _act(Icons.arrow_upward, 'Enviar', () => open('send')),
            _act(Icons.swap_horiz, 'Trocar', () => open('fx')),
            _act(Icons.bar_chart, 'Análises', () => setState(() => tab = 3)),
          ]),
        ]),
      ),
      const SizedBox(height: 22),
      const Text('Contas',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.6,
        children: [
          for (var i = 0; i < accs.length; i++)
            Material(
              color: i == cur ? cs.inverseSurface : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() => cur = i),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        CircleAvatar(
                            radius: 13,
                            backgroundColor: accs[i].color,
                            child: Text(accs[i].sym,
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: accs[i].sym.length > 1 ? 9 : 12))),
                        Text(money(accs[i]),
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: i == cur
                                    ? cs.onInverseSurface
                                    : cs.onSurface)),
                      ]),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 22),
      Text('${tr('Movimentos')} · ${a.code}',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      if (list.isEmpty)
        const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('Ainda sem movimentos. Carregue a conta para começar.')),
      for (final t in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(child: Text(t.emoji)),
          title: Text(trTx(t.title),
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(t.date),
          trailing: Text(
              hide ? '••••' : '${t.amt > 0 ? '+' : '−'}${fmt(a, t.amt)}',
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: t.amt > 0 ? kGreen : null)),
        ),
    ]);
  }

  Widget _act(IconData icon, String label, VoidCallback onTap) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: const Color(0xF2FFFFFF),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(children: [
                  Icon(icon, color: const Color(0xFF0A6B3C)),
                  const SizedBox(height: 2),
                  Text(label,
                      style: const TextStyle(
                          color: Color(0xFF0A6B3C),
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget stats() {
    const week = [40.0, 75.0, 30.0, 90.0, 55.0, 120.0, 65.0];
    const days = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    const cats = [
      ['🍽️ Comida', 38],
      ['🚌 Transporte', 22],
      ['🛍️ Compras', 25],
      ['🎬 Lazer', 15]
    ];
    final mx = week.reduce((x, y) => x > y ? x : y);
    final total = week.reduce((x, y) => x + y) / rate[a.code]!;
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Análises',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        for (var i = 0; i < accs.length; i++)
          ChoiceChip(
              label: Text(accs[i].code),
              selected: i == cur,
              onSelected: (_) => setState(() => cur = i)),
      ]),
      const SizedBox(height: 16),
      const Text('Gastos nos últimos 7 dias'),
      Text(fmt(a, total),
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      SizedBox(
        height: 130,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final v in week)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Container(
                  height: 130 * v / mx,
                  decoration: BoxDecoration(
                      color: v == mx ? kGreen : const Color(0x6012B76A),
                      borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
        ]),
      ),
      Row(children: [
        for (final d in days)
          Expanded(child: Center(child: Text(d, style: const TextStyle(fontSize: 11))))
      ]),
      const SizedBox(height: 20),
      const Text('Por categoria',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
      for (final c in cats)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(c[0] as String),
              Text('${c[1]}%',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 5),
            LinearProgressIndicator(
                value: (c[1] as int) / 100,
                minHeight: 8,
                color: kGreen,
                borderRadius: BorderRadius.circular(9)),
          ]),
        ),
      const SizedBox(height: 12),
      const Text('Valores de exemplo, com taxas simuladas.'),
    ]);
  }

  Widget cards() {
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Cartões',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 190,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
              colors: frozen
                  ? [const Color(0xFF444444), const Color(0xFF777777)]
                  : [const Color(0xFF10231A), const Color(0xFF1D5A3B)]),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('M-Pay',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w800)),
                Text(frozen ? '❄️ Bloqueado' : 'Virtual',
                    style: const TextStyle(color: Colors.white)),
              ]),
              Text(
                  showNum ? '4821 9034 7712 3056' : '•••• •••• •••• 3056',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 19, letterSpacing: 2)),
              Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(widget.store.name.toUpperCase(),
                        style: const TextStyle(color: Colors.white)),
                    const Text('09/29',
                        style: TextStyle(color: Colors.white)),
                  ]),
            ]),
      ),
      const SizedBox(height: 10),
      SwitchListTile(
          title: const Text('Bloquear cartão'),
          value: frozen,
          onChanged: (v) => setState(() => frozen = v)),
      SwitchListTile(
          title: const Text('Mostrar número'),
          value: showNum,
          onChanged: (v) => setState(() => showNum = v)),
    ]);
  }

  Widget history() => HistoryPage(
      txs: txs, accs: accs, store: widget.store);

  Widget settings() => SettingsPage(
        store: widget.store,
        onTheme: widget.onTheme,
        onLang: widget.onLang,
        onLogout: widget.onLogout,
        onChanged: () => setState(() {}),
      );

  @override
  Widget build(BuildContext context) {
    final pages = [home(), history(), cards(), stats(), settings()];
    return Scaffold(
      body: SafeArea(
          child: RefreshIndicator(onRefresh: refresh, child: pages[tab])),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined), label: tr('Início')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              label: tr('Histórico')),
          NavigationDestination(
              icon: const Icon(Icons.credit_card), label: tr('Cartões')),
          NavigationDestination(
              icon: const Icon(Icons.bar_chart), label: tr('Análises')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              label: tr('Definições')),
        ],
      ),
    );
  }
}

// Folha de baixo para Carregar / Enviar / Trocar.
class ActionSheet extends StatefulWidget {
  final String mode;
  final Acc from;
  final List<Acc> all;
  final Future<String?> Function(String who, double v, Acc? to) run;
  const ActionSheet(
      {super.key,
      required this.mode,
      required this.from,
      required this.all,
      required this.run});
  @override
  State<ActionSheet> createState() => _ActionSheetState();
}

class _ActionSheetState extends State<ActionSheet> {
  final c = TextEditingController();
  final phoneC = TextEditingController();
  String who = '';
  bool busy = false;
  late Acc to = widget.all.firstWhere((x) => x != widget.from);
  String? err;

  double? get value => double.tryParse(c.text.replaceAll(',', '.'));

  Future<void> submit() async {
    if (busy) return;
    final v = value;
    if (v == null || v <= 0) {
      setState(() => err = 'Escreva um valor maior que zero.');
      return;
    }
    setState(() => busy = true);
    final e = await widget.run(widget.mode == 'send' ? phoneC.text : who, v,
        widget.mode == 'fx' ? to : null);
    if (!mounted) return;
    if (e != null) {
      setState(() {
        err = e;
        busy = false;
      });
    } else {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    c.dispose();
    phoneC.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mode;
    final f = widget.from;
    final title = m == 'top'
        ? '${tr('Carregar')} ${f.code}'
        : m == 'send'
            ? '${tr('Enviar')} ${f.code}'
            : '${tr('Trocar')} ${f.code}';
    final v = value ?? 0;
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (m == 'send')
            TextField(
              controller: phoneC,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: tr('Número do destinatário'),
                  prefixText: '+244 '),
            ),
          if (m == 'fx')
            Wrap(spacing: 8, children: [
              for (final x in widget.all.where((x) => x != f))
                ChoiceChip(
                    label: Text(x.code),
                    selected: to == x,
                    onSelected: (_) => setState(() => to = x)),
            ]),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() => err = null),
            decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: '${tr('Valor em')} ${f.code}',
                errorText: err == null ? null : tr(err!)),
          ),
          if (m == 'fx' && v > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  '${tr('Recebe')} ${fmt(to, v * rate[f.code]! / rate[to.code]!)} ${tr('(taxa simulada)')}'),
            ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
                onPressed: busy ? null : submit,
                child: Text(m == 'top'
                    ? 'Carregar conta'
                    : m == 'send'
                        ? 'Enviar agora'
                        : 'Trocar')),
          ),
        ]);
  }
}
