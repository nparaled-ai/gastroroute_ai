import 'package:dio/dio.dart';
import 'package:local_auth/local_auth.dart';
import '../api/api_client.dart';
import '../storage/auth_storage.dart';

/// «Entrar con huella»: iniciar sesión sin escribir nada, con la huella (o el patrón / PIN del móvil).
///
/// Al activarlo el servidor da una llave propia de ESTE móvil, que se guarda en el almacén seguro y sobrevive a
/// «Cerrar sesión» (para eso sirve). La pantalla de entrada la usa tras verificar la huella. Con la sesión ya
/// iniciada no se pide nada: la app abre como siempre.
class BiometricLock {
  static final _auth = LocalAuthentication();

  /// Tras «Cerrar sesión» a propósito el login NO pide la huella solo (para poder cambiar de cuenta). Se gasta una vez.
  static bool skipAutoOnce = false;

  /// El motero pulsó «Entrar con huella» sin tenerla: al terminar el login (contraseña, Google o elegir perfil) se activa.
  static bool wantActivation = false;

  /// Si lo pidió y la sesión ya está iniciada, activa la huella (pide la huella una vez). Se gasta al usarla.
  static Future<void> activatePending(String reason) async {
    if (!wantActivation) return;
    wantActivation = false;
    if (await available() && !await enabled()) await enable(reason);
  }

  /// ¿El móvil tiene huella, cara, PIN o patrón? Sin ningún bloqueo no se ofrece.
  static Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  /// ¿Este móvil tiene la llave guardada?
  static Future<bool> enabled() async => (await AuthStorage.getDeviceToken()) != null;

  /// Pide la huella (o el PIN del móvil). Falso si se cancela o falla.
  static Future<bool> verify(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }

  /// Verifica la huella y pide la llave al servidor (hace falta la sesión iniciada). Falso si no se ha podido.
  static Future<bool> enable(String reason) async {
    if (!await verify(reason)) return false;
    try {
      final r = await ApiClient.dio.post('/auth/device-login/enable');
      final llave = r.data is Map ? r.data['device_token'] : null;
      if (llave is! String || llave.isEmpty) return false;
      await AuthStorage.saveDeviceToken(llave);
      return true;
    } on DioException {
      return false;
    }
  }

  /// Anula la llave en el servidor (si hay conexión) y la borra del móvil.
  static Future<void> disable() async {
    final llave = await AuthStorage.getDeviceToken();
    if (llave != null) {
      try {
        await ApiClient.dio.post('/auth/device-login/disable', data: {'device_token': llave});
      } on DioException {
        // Sin conexión o sesión caducada: se borra igual aquí; en el servidor caduca sola a los 60 días.
      }
    }
    await AuthStorage.deleteDeviceToken();
  }
}
