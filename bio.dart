import 'package:local_auth/local_auth.dart';

import 'i18n.dart';

final _la = LocalAuthentication();

/// O telemóvel tem biometria (impressão digital ou rosto) configurada?
Future<bool> biometricAvailable() async {
  try {
    if (!await _la.isDeviceSupported()) return false;
    final list = await _la.getAvailableBiometrics();
    return list.isNotEmpty;
  } catch (_) {
    return false;
  }
}

/// Pede a biometria ao Android. A app nunca vê a tua cara nem a impressão:
/// só recebe "sim" ou "não".
Future<bool> biometricAuth() async {
  try {
    return await _la.authenticate(
      localizedReason: tr('Confirme a sua identidade'),
      options: const AuthenticationOptions(
          biometricOnly: true, stickyAuth: true),
    );
  } catch (_) {
    return false;
  }
}
