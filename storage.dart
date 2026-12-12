import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Guarda tudo no telemóvel (SharedPreferences): conta, PIN, saldos,
/// movimentos e definições. O PIN nunca é guardado em texto: só o hash.
class Store {
  final SharedPreferences _p;
  Store._(this._p);

  String name = '';
  String _salt = '', _hash = '';
  bool hide = false, frozen = false, showNum = false;
  bool? dark; // null = seguir o sistema
  List<Acc> accs = defaultAccs();
  List<Tx> txs = defaultTxs();

  bool get hasUser => _hash.isNotEmpty;
  String get initial => name.isEmpty ? 'C' : name[0].toUpperCase();

  static Future<Store> load() async {
    final s = Store._(await SharedPreferences.getInstance());
    final p = s._p;
    s.name = p.getString('name') ?? '';
    s._salt = p.getString('salt') ?? '';
    s._hash = p.getString('hash') ?? '';
    s.hide = p.getBool('hide') ?? false;
    s.frozen = p.getBool('frozen') ?? false;
    s.showNum = p.getBool('showNum') ?? false;
    if (p.containsKey('dark')) s.dark = p.getBool('dark');
    final raw = p.getString('data');
    if (raw != null) {
      try {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        final bal = (m['bal'] as Map).cast<String, dynamic>();
        for (final a in s.accs) {
          if (bal[a.code] != null) a.bal = (bal[a.code] as num).toDouble();
        }
        s.txs = (m['txs'] as List)
            .map((e) => Tx.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
      } catch (_) {
        // Dados corrompidos: fica com os valores de demonstração.
      }
    }
    return s;
  }

  Future<void> save() async {
    await _p.setBool('hide', hide);
    await _p.setBool('frozen', frozen);
    await _p.setBool('showNum', showNum);
    if (dark == null) {
      await _p.remove('dark');
    } else {
      await _p.setBool('dark', dark!);
    }
    await _p.setString(
      'data',
      jsonEncode({
        'bal': {for (final a in accs) a.code: a.bal},
        'txs': txs.take(200).map((t) => t.toJson()).toList(),
      }),
    );
  }

  String _h(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<void> setUser(String n, String pin) async {
    final r = Random.secure();
    name = n;
    _salt = base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    _hash = _h(pin, _salt);
    await _p.setString('name', name);
    await _p.setString('salt', _salt);
    await _p.setString('hash', _hash);
    await save();
  }

  bool checkPin(String pin) => _h(pin, _salt) == _hash;

  Future<void> resetAll() async {
    await _p.clear();
    name = '';
    _salt = '';
    _hash = '';
    hide = false;
    frozen = false;
    showNum = false;
    dark = null;
    accs = defaultAccs();
    txs = defaultTxs();
  }
}
