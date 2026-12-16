import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'i18n.dart' show tr, trTx;
import 'models.dart';

String _amt(Tx t) {
  final sign = t.amt < 0 ? '-' : '+';
  return t.cur == 'BTC'
      ? '$sign${t.amt.abs().toStringAsFixed(5)} BTC'
      : '$sign${num2(t.amt)} ${t.cur}';
}

pw.Widget _row(String k, String v) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(
            width: 120,
            child: pw.Text(k,
                style: pw.TextStyle(color: PdfColors.grey700, fontSize: 11))),
        pw.Expanded(child: pw.Text(v, style: pw.TextStyle(fontSize: 11))),
      ]),
    );

/// Comprovativo de uma operação, em PDF, para guardar ou partilhar.
Future<void> shareReceipt(Tx t, String name, String phone) async {
  final doc = pw.Document();
  doc.addPage(pw.Page(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.all(36),
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Text('M-Pay',
          style: pw.TextStyle(
              fontSize: 28,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.green700)),
      pw.SizedBox(height: 4),
      pw.Text(tr('Comprovativo'), style: pw.TextStyle(fontSize: 16)),
      pw.Divider(),
      pw.SizedBox(height: 8),
      _row(tr('Operação'), trTx(t.title)),
      _row(tr('Valor'), _amt(t)),
      _row(tr('Data'), fmtDateTime(t.when)),
      _row(tr('Referência'), t.id),
      _row(tr('Titular'), name),
      _row(tr('Telemóvel'), '+$phone'),
      _row(tr('Estado'), tr('Concluído')),
      pw.SizedBox(height: 28),
      pw.Text(tr('Documento de teste: dinheiro fictício.'),
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
    ]),
  ));
  final short = t.id.length >= 8 ? t.id.substring(0, 8) : t.id;
  await Printing.sharePdf(
      bytes: await doc.save(), filename: 'comprovativo-$short.pdf');
}

/// Extrato com a lista de operações do período escolhido.
Future<void> shareStatement(
    List<Tx> list, String name, String phone, String period) async {
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: pw.EdgeInsets.all(36),
    build: (ctx) => [
      pw.Text('M-Pay',
          style: pw.TextStyle(
              fontSize: 28,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.green700)),
      pw.Text('${tr('Extrato')} - $period', style: pw.TextStyle(fontSize: 14)),
      pw.Text('$name - +$phone', style: pw.TextStyle(fontSize: 11)),
      pw.Divider(),
      for (final t in list)
        pw.Padding(
          padding: pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(children: [
            pw.SizedBox(
                width: 105,
                child: pw.Text(fmtDateTime(t.when),
                    style: pw.TextStyle(fontSize: 9))),
            pw.Expanded(
                child: pw.Text(trTx(t.title), style: pw.TextStyle(fontSize: 10))),
            pw.Text(_amt(t),
                style: pw.TextStyle(
                    fontSize: 10, fontWeight: pw.FontWeight.bold)),
          ]),
        ),
      pw.SizedBox(height: 16),
      pw.Text(tr('Documento de teste: dinheiro fictício.'),
          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
    ],
  ));
  await Printing.sharePdf(bytes: await doc.save(), filename: 'extrato-mpay.pdf');
}
