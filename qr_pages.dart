import 'package:flutter/material.dart' hide Text;
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'i18n.dart';
import 'models.dart';
import 'pdf_docs.dart';
import 'storage.dart';

/// Texto que vai dentro do QR: mpay://pay?to=NUMERO&cur=AOA&amt=5000
/// Só leva o número (público) e, se quiseres, a moeda e o valor.
String qrPayload(String phone, {String? cur, double? amt}) {
  final q = <String, String>{'to': phone};
  if (cur != null && amt != null && amt > 0) {
    q['cur'] = cur;
    q['amt'] = amt.toString();
  }
  return Uri(scheme: 'mpay', host: 'pay', queryParameters: q).toString();
}

class QrPay {
  final String phone;
  final String? cur;
  final double? amt;
  QrPay(this.phone, this.cur, this.amt);
}

/// Lê o texto de um QR. Devolve null se não for um código M-Pay válido.
QrPay? parseQr(String raw) {
  final u = Uri.tryParse(raw.trim());
  if (u == null || u.scheme != 'mpay' || u.host != 'pay') return null;
  final to =
      (u.queryParameters['to'] ?? '').replaceAll(RegExp(r'[^0-9]'), '');
  if (to.length < 11 || to.length > 15) return null;
  final cur = u.queryParameters['cur'];
  final amt = double.tryParse(u.queryParameters['amt'] ?? '');
  return QrPay(
    to,
    (cur != null && rate.containsKey(cur)) ? cur : null,
    (amt != null && amt > 0) ? amt : null,
  );
}

/// Mostra o QR para receber dinheiro (com valor opcional) e o cartaz em PDF.
class ReceiveQrPage extends StatefulWidget {
  final Store store;
  final List<Acc> accs;
  const ReceiveQrPage({super.key, required this.store, required this.accs});
  @override
  State<ReceiveQrPage> createState() => _ReceiveQrPageState();
}

class _ReceiveQrPageState extends State<ReceiveQrPage> {
  String cur = 'AOA';
  final amtC = TextEditingController();

  @override
  void dispose() {
    amtC.dispose();
    super.dispose();
  }

  double? get amt {
    final v = double.tryParse(amtC.text.replaceAll(',', '.'));
    return (v != null && v > 0) ? v : null;
  }

  String get payload => qrPayload(widget.store.phone, cur: cur, amt: amt);

  String? get amountLine {
    final v = amt;
    if (v == null) return null;
    return cur == 'BTC'
        ? '${v.toStringAsFixed(5)} BTC'
        : '${num2(v)} $cur';
  }

  Future<void> poster() async {
    try {
      await shareQrPoster(
          widget.store.name, widget.store.phone, payload, amountLine);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não foi possível gerar o PDF.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Receber por QR')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: QrImageView(
              data: payload,
              version: QrVersions.auto,
              size: 240,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Center(
            child: Text(widget.store.name,
                style: Theme.of(context).textTheme.titleMedium)),
        Center(child: Text('+${widget.store.phone}')),
        const SizedBox(height: 8),
        Center(
            child: Text('Quem ler este código pode pagar-lhe com a M-Pay.',
                textAlign: TextAlign.center)),
        const SizedBox(height: 18),
        Text('Moeda'),
        const SizedBox(height: 6),
        Wrap(spacing: 8, children: [
          for (final a in widget.accs)
            ChoiceChip(
                label: Text(a.code),
                selected: cur == a.code,
                onSelected: (_) => setState(() => cur = a.code)),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: amtC,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: '${tr('Valor (opcional)')} · $cur'),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: poster,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text('Cartaz em PDF'),
        ),
      ]),
    );
  }
}

/// Abre a câmara, lê um QR M-Pay e devolve um [QrPay].
class ScanQrPage extends StatefulWidget {
  const ScanQrPage({super.key});
  @override
  State<ScanQrPage> createState() => _ScanQrPageState();
}

class _ScanQrPageState extends State<ScanQrPage> {
  bool done = false;
  String? error;

  void onCode(BarcodeCapture capture) {
    if (done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v == null) continue;
      final p = parseQr(v);
      if (p == null) {
        if (error == null) {
          setState(() => error = 'QR inválido. Só são aceites códigos M-Pay.');
        }
        continue;
      }
      done = true;
      Navigator.pop(context, p);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Pagar por QR')),
      body: Stack(children: [
        MobileScanner(
          onDetect: onCode,
          errorBuilder: (ctx, e, _) => Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                      'Não foi possível abrir a câmara. Permita o acesso à câmara.',
                      textAlign: TextAlign.center))),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 40,
          child: Center(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12)),
              child: Text(error ?? 'Aponte a câmara ao QR Code',
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center),
            ),
          ),
        ),
      ]),
    );
  }
}
