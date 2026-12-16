import 'package:flutter/material.dart' hide Text;

import 'i18n.dart';
import 'models.dart';
import 'pdf_docs.dart';
import 'storage.dart';

/// Histórico de operações com filtros (24 h, dia, mês, ano) e PDF.
class HistoryPage extends StatefulWidget {
  final List<Tx> txs;
  final List<Acc> accs;
  final Store store;
  const HistoryPage(
      {super.key, required this.txs, required this.accs, required this.store});
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  String mode = 'all'; // 24h, day, month, year, all
  DateTime? picked;

  List<Tx> get list {
    final now = DateTime.now();
    final d = picked ?? now;
    return widget.txs.where((t) {
      final w = t.when;
      switch (mode) {
        case '24h':
          return !w.isBefore(now.subtract(const Duration(hours: 24)));
        case 'day':
          return w.year == d.year && w.month == d.month && w.day == d.day;
        case 'month':
          return w.year == d.year && w.month == d.month;
        case 'year':
          return w.year == d.year;
        default:
          return true;
      }
    }).toList();
  }

  String get period {
    final d = picked ?? DateTime.now();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    switch (mode) {
      case '24h':
        return '24 h';
      case 'day':
        return '$dd/$mm/${d.year}';
      case 'month':
        return '$mm/${d.year}';
      case 'year':
        return '${d.year}';
      default:
        return tr('Tudo');
    }
  }

  Future<void> select(String k) async {
    if (k == 'day' || k == 'month' || k == 'year') {
      final now = DateTime.now();
      final d = await showDatePicker(
        context: context,
        initialDate: picked ?? now,
        firstDate: DateTime(2024),
        lastDate: now,
      );
      if (d == null) return;
      setState(() {
        picked = d;
        mode = k;
      });
    } else {
      setState(() => mode = k);
    }
  }

  Acc _acc(String code) => widget.accs.firstWhere((a) => a.code == code,
      orElse: () => widget.accs.first);

  Future<void> _pdf(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não foi possível gerar o PDF.')));
      }
    }
  }

  void detail(Tx t) {
    final a = _acc(t.cur);
    final amount = '${t.amt > 0 ? '+' : '−'}${fmt(a, t.amt)}';
    Widget row(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 110, child: Text(k)),
            Expanded(child: Text(v, style: const TextStyle(fontWeight: FontWeight.w600))),
          ]),
        );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Comprovativo', style: Theme.of(ctx).textTheme.titleLarge),
          const SizedBox(height: 10),
          row(tr('Operação'), trTx(t.title)),
          row(tr('Valor'), amount),
          row(tr('Data'), fmtDateTime(t.when)),
          row(tr('Referência'), t.id),
          row(tr('Estado'), tr('Concluído')),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => _pdf(() =>
                  shareReceipt(t, widget.store.name, widget.store.phone)),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('Comprovativo em PDF'),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = list;
    const kinds = [
      ['24h', '24 h'],
      ['day', 'Dia'],
      ['month', 'Mês'],
      ['year', 'Ano'],
      ['all', 'Tudo'],
    ];
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Histórico',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, children: [
        for (final k in kinds)
          ChoiceChip(
              label: Text(k[1]),
              selected: mode == k[0],
              onSelected: (_) => select(k[0])),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Text('$period · ${items.length}')),
        TextButton.icon(
          onPressed: items.isEmpty
              ? null
              : () => _pdf(() => shareStatement(
                  items, widget.store.name, widget.store.phone, period)),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text('Extrato em PDF'),
        ),
      ]),
      if (items.isEmpty)
        const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Sem movimentos neste período.')),
      for (final t in items)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(child: Text(t.emoji)),
          title: Text(trTx(t.title),
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${fmtDateTime(t.when)} · ${t.cur}'),
          trailing: Text(
              widget.store.hide
                  ? '••••'
                  : '${t.amt > 0 ? '+' : '−'}${fmt(_acc(t.cur), t.amt)}',
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: t.amt > 0 ? kGreen : null)),
          onTap: () => detail(t),
        ),
    ]);
  }
}
