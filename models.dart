import 'package:flutter/material.dart';

import 'i18n.dart' show tr;

const kGreen = Color(0xFF12B76A);

class Acc {
  final String code, sym;
  final Color color;
  double bal;
  Acc(this.code, this.sym, this.color, this.bal);
}

class Tx {
  final String id, kind, cur, title, emoji;
  final double amt;
  final DateTime when;
  Tx(this.id, this.kind, this.cur, this.title, this.amt, this.when, this.emoji);

  String get date {
    final n = DateTime.now();
    final diff = DateTime(n.year, n.month, n.day)
        .difference(DateTime(when.year, when.month, when.day))
        .inDays;
    if (diff <= 0) return tr('Hoje');
    if (diff == 1) return tr('Ontem');
    final d = when.day.toString().padLeft(2, '0');
    final m = when.month.toString().padLeft(2, '0');
    return '$d/$m/${when.year}';
  }

  /// Linha vinda do servidor (tabela transactions com wallets(currency)).
  factory Tx.fromRow(Map r) {
    final kind = r['kind'] as String;
    final emoji = {'topup': '➕', 'send': '↗️', 'receive': '↙️'}[kind] ?? '⇄';
    return Tx(
      r['id'].toString(),
      kind,
      (r['wallets'] as Map)['currency'] as String,
      r['title'] as String,
      double.parse(r['amount'].toString()),
      DateTime.parse(r['created_at'] as String).toLocal(),
      emoji,
    );
  }
}

// Taxas só para a pré-visualização da troca (o servidor usa a tabela rates).
const rate = {
  'AOA': 0.0011,
  'USD': 1.0,
  'EUR': 1.08,
  'GBP': 1.27,
  'BTC': 97000.0,
};

String num2(double v) {
  final p = v.abs().toStringAsFixed(2).split('.');
  final i = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return '$i.${p[1]}';
}

String fmt(Acc a, double v) {
  if (a.code == 'BTC') return '₿${v.abs().toStringAsFixed(5)}';
  if (a.code == 'AOA') return 'Kz ${num2(v)}';
  return '${a.sym}${num2(v)}';
}

List<Acc> defaultAccs() => [
      Acc('AOA', 'Kz', const Color(0xFFC8102E), 0),
      Acc('USD', r'$', const Color(0xFF2775CA), 0),
      Acc('EUR', '€', const Color(0xFF4F46E5), 0),
      Acc('GBP', '£', const Color(0xFF7C3AED), 0),
      Acc('BTC', '₿', const Color(0xFFF7931A), 0),
    ];

String fmtDateTime(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}
