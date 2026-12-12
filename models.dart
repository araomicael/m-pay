import 'package:flutter/material.dart';

const kGreen = Color(0xFF12B76A);

class Acc {
  final String code, sym;
  final Color color;
  double bal;
  Acc(this.code, this.sym, this.color, this.bal);
}

class Tx {
  final String cur, title, emoji;
  final double amt;
  final DateTime when;
  Tx(this.cur, this.title, this.amt, this.when, this.emoji);

  String get date {
    final n = DateTime.now();
    final diff = DateTime(n.year, n.month, n.day)
        .difference(DateTime(when.year, when.month, when.day))
        .inDays;
    if (diff <= 0) return 'Hoje';
    if (diff == 1) return 'Ontem';
    final d = when.day.toString().padLeft(2, '0');
    final m = when.month.toString().padLeft(2, '0');
    return '$d/$m/${when.year}';
  }

  Map<String, dynamic> toJson() => {
        'cur': cur,
        'title': title,
        'amt': amt,
        'when': when.millisecondsSinceEpoch,
        'emoji': emoji,
      };

  factory Tx.fromJson(Map<String, dynamic> j) => Tx(
        j['cur'] as String,
        j['title'] as String,
        (j['amt'] as num).toDouble(),
        DateTime.fromMillisecondsSinceEpoch(j['when'] as int),
        j['emoji'] as String,
      );
}

// Taxas simuladas (valor em USD). Mais tarde podem vir de uma API.
const rate = {'USD': 1.0, 'EUR': 1.08, 'GBP': 1.27, 'BTC': 97000.0};

String num2(double v) {
  final p = v.abs().toStringAsFixed(2).split('.');
  final i = p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  return '$i.${p[1]}';
}

String fmt(Acc a, double v) =>
    a.code == 'BTC' ? '₿${v.abs().toStringAsFixed(5)}' : '${a.sym}${num2(v)}';

List<Acc> defaultAccs() => [
      Acc('USD', r'$', const Color(0xFF2775CA), 1021.65),
      Acc('EUR', '€', const Color(0xFF4F46E5), 2742.10),
      Acc('GBP', '£', const Color(0xFF7C3AED), 915.40),
      Acc('BTC', '₿', const Color(0xFFF7931A), 0.0423),
    ];

List<Tx> defaultTxs() {
  DateTime ago(int d) => DateTime.now().subtract(Duration(days: d));
  return [
    Tx('USD', 'Supermercado', -42.30, ago(0), '🛒'),
    Tx('USD', 'Salário', 850, ago(1), '💼'),
    Tx('USD', 'Streaming', -9.99, ago(1), '🎬'),
    Tx('EUR', 'Voo Lisboa', -210, ago(3), '✈️'),
    Tx('GBP', 'Livraria', -24.50, ago(5), '📚'),
    Tx('BTC', 'Compra BTC', 0.0012, ago(6), '₿'),
  ];
}
