import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda no telemóvel só o que é local: bloqueio por PIN (só o hash) e
/// preferências. Os saldos e movimentos vivem no servidor (Supabase).
class Store {
  final SharedPreferences _p;
  Store._(this._p);

  String name = '', phone = '';
  String _salt = '', _hash = '';
  bool hide = false, frozen = false, showNum = false, bio = false;
  String lang = 'pt';
  bool? dark; // null = seguir o sistema

  bool get hasUser => _hash.isNotEmpty;
  String get initial => name.isEmpty ? 'C' : name[0].toUpperCase();

  static Future<Store> load() async {
    final s = Store._(await SharedPreferences.getInstance());
    final p = s._p;
    s.name = p.getString('name') ?? '';
    s.phone = p.getString('phone') ?? '';
    s._salt = p.getString('salt') ?? '';
    s._hash = p.getString('hash') ?? '';
    s.hide = p.getBool('hide') ?? false;
    s.frozen = p.getBool('frozen') ?? false;
    s.showNum = p.getBool('showNum') ?? false;
    s.bio = p.getBool('bio') ?? false;
    s.lang = p.getString('lang') ?? 'pt';
    if (p.containsKey('dark')) s.dark = p.getBool('dark');
    return s;
  }

  Future<void> save() async {
    await _p.setBool('hide', hide);
    await _p.setBool('frozen', frozen);
    await _p.setBool('showNum', showNum);
    await _p.setBool('bio', bio);
    await _p.setString('lang', lang);
    if (dark == null) {
      await _p.remove('dark');
    } else {
      await _p.setBool('dark', dark!);
    }
  }

  String _h(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  Future<void> setUser(String n, String ph, String pin) async {
    final r = Random.secure();
    name = n;
    phone = ph;
    _salt = base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    _hash = _h(pin, _salt);
    await _p.setString('name', name);
    await _p.setString('phone', phone);
    await _p.setString('salt', _salt);
    await _p.setString('hash', _hash);
  }

  bool checkPin(String pin) => _h(pin, _salt) == _hash;

  Future<void> resetAll() async {
    await _p.clear();
    await _p.setString('lang', lang);
    name = '';
    phone = '';
    _salt = '';
    _hash = '';
    hide = false;
    frozen = false;
    showNum = false;
    bio = false;
    dark = null;
  }
}
