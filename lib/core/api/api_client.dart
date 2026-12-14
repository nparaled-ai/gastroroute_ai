import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// Callback que el router registra al iniciarse para redirigir al login sin dependencia circular
void Function()? onUnauthorized;

/// Cupo de rutas con IA agotado (403 con `quota_reached`): la app enseña un aviso claro, con la fecha en que se repone.
void Function(Map data)? onQuotaReached;

/// El servidor exige una versión más nueva (426): la app pasa a la pantalla de actualizar, sin salida.
void Function(Map data)? onUpdateRequired;

class ApiClient {
  static const String baseUrl = 'http://192.168.1.25:8000/api/v1';

  /// Versión instalada (ej. "1.0.0") y plataforma; los fija main.dart al arrancar y van en cada petición.
  static String? appVersion;
  static String appPlatform = 'android';

  static final _storage = FlutterSecureStorage();

  /// Idioma con el que se está mostrando la app (lo fija main.dart cada vez que cambia).
  /// Es lo que se manda al servidor: así los textos que devuelve coinciden con la pantalla.
  static String? appLanguage;

  static Dio get dio {
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: 'access_token');
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          // Enviar idioma al backend para mensajes de error localizados
          // El de la interfaz (appLanguage) manda; el guardado es solo el respaldo.
          final lang = appLanguage ?? await _storage.read(key: 'language') ?? 'es';
          options.headers['Accept-Language'] = lang;
          if (appVersion != null) {
            options.headers['X-App-Version'] = appVersion;
            options.headers['X-App-Platform'] = appPlatform;
          }
          return handler.next(options);
        },
        onError: (error, handler) async {
          // Actualización obligatoria: el servidor ya no acepta esta versión.
          final body = error.response?.data;
          if (error.response?.statusCode == 426 && body is Map && body['update_required'] == true) {
            onUpdateRequired?.call(body);
          }
          if (error.response?.statusCode == 401) {
            await _storage.delete(key: 'access_token');
            onUnauthorized?.call();
          }
          // Cuenta BLOQUEADA por moderación (con la sesión abierta): se cierra la sesión y se vuelve al login.
          final d = error.response?.data;
          if (error.response?.statusCode == 403 && d is Map && d['blocked'] == true &&
              !['/auth/login', '/auth/register', '/auth/google'].any(error.requestOptions.path.startsWith)) {
            await _storage.delete(key: 'access_token');
            onUnauthorized?.call();
          }
          if (error.response?.statusCode == 403 && d is Map && d['quota_reached'] == true) {
            onQuotaReached?.call(d);
          }
          return handler.next(error);
        },
      ),
    );

    return dio;
  }

  static Future<void> saveToken(String token) async {
    await _storage.write(key: 'access_token', value: token);
  }

  static Future<void> deleteToken() async {
    await _storage.delete(key: 'access_token');
  }

  static Future<String?> getToken() async {
    return await _storage.read(key: 'access_token');
  }
}
