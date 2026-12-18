import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../core/api/api_client.dart';

/// Asistente para crear rutas: convierte una frase del motero en campos.
///
/// El formulario pide más de veinte datos para algo que se piensa en una frase.
/// Esto no lo sustituye —sigue ahí para quien lo prefiera— sino que le pone otra
/// puerta delante.
class RouteAssistantService {
  /// Interpreta la frase.
  ///
  /// Devuelve `understood: false` con un motivo cuando no hay que seguir: la
  /// frase no habla de una ruta, o pide un viaje de varios días, que de momento
  /// queda fuera.
  /// [lat] y [lng] son la posición del motero, si se tiene.
  ///
  /// Hacen falta para cuando dice que sale "desde casa": la IA no sabe dónde
  /// vive, así que marca el campo y el servidor lo convierte en un sitio con
  /// nombre. Sin posición, el origen se queda vacío y la pantalla lo pide en
  /// rojo, que es lo correcto: inventarlo sería peor.
  static Future<Map<String, dynamic>> interpret(
    String text, {
    double? lat,
    double? lng,
  }) async {
    try {
      final response = await ApiClient.dio.post(
        '/rider/routes/interpret',
        data: {
          'text': text,
          if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
        },
      );

      return Map<String, dynamic>.from(response.data);
    } on DioException catch (e) {
      return {
        'understood': false,
        'reason': 'error',
        'error': e.response?.data?['message'] ?? 'common.connection_error'.tr(),
      };
    } catch (_) {
      return {
        'understood': false,
        'reason': 'error',
        'error': 'common.connection_error'.tr(),
      };
    }
  }

  /// Varias formas de hacer la misma ruta, en titulares.
  ///
  /// Es la fase barata: el servidor pregunta una vez a la IA y no toca Google,
  /// así que pedir otras tres cuesta céntimos y no gasta cupo del motero. La
  /// ruta de verdad se calcula después, solo con la que elija.
  ///
  /// Pueden venir menos de tres, o ninguna: con el destino puesto o con los
  /// puntos ya elegidos a mano puede no haber tres formas distintas de verdad.
  static Future<Map<String, dynamic>> options(Map<String, dynamic> payload) async {
    try {
      final response = await ApiClient.dio.post(
        '/rider/routes/options',
        data: payload,
        // 90 s y no los 30 por defecto: el servidor consulta a la IA y verifica los sitios en Google, y una
        // petición larga se cortaba en la app con «error de conexión» mientras el servidor seguía gastando.
        options: Options(receiveTimeout: const Duration(seconds: 90)),
      );

      return {
        'options': List<Map<String, dynamic>>.from(
          (response.data['options'] as List? ?? const [])
              .map((o) => Map<String, dynamic>.from(o)),
        ),
        'note': response.data['note'],
        // «Dame otras» sin sitios nuevos que ofrecer: la pantalla se queda con las tarjetas que ya tenía.
        'exhausted': response.data['exhausted'] == true,
        // Dónde sale. Se quedaba fuera al reenviar la respuesta y el mapa
        // encuadraba solo los hitos, dejando el punto de salida fuera de
        // pantalla: la ruta parecía empezar en mitad del campo.
        'origin': response.data['origin'],
        'destination': response.data['destination'],
      };
    } on DioException catch (e) {
      return {
        'options': const <Map<String, dynamic>>[],
        'error': e.response?.data?['message'] ?? 'common.connection_error'.tr(),
        // 422: lo pedido no puede salir (salida que no existe, destino demasiado lejos). Reintentar no sirve.
        'invalid': e.response?.statusCode == 422,
      };
    } catch (_) {
      return {
        'options': const <Map<String, dynamic>>[],
        'error': 'common.connection_error'.tr(),
      };
    }
  }

  /// La ruta directa de A a B, sin pasar por la IA.
  ///
  /// Es el camino corto: lo que devuelve Google y punto. Tarda un segundo en
  /// vez de los 20-90 de generar, no gasta cupo de rutas con IA —porque no la
  /// usa— y sus kilómetros son los de verdad, no una estimación.
  ///
  /// El título viaja desde aquí porque la app es la que sabe en qué idioma va
  /// el motero.
  static Future<Map<String, dynamic>> direct(Map<String, dynamic> payload) async {
    try {
      final response = await ApiClient.dio.post(
        '/rider/routes/direct',
        data: payload,
      );

      return {'result': response.data};
    } on DioException catch (e) {
      return {
        'error': e.response?.data?['message'] ?? 'common.connection_error'.tr(),
      };
    } catch (_) {
      return {'error': 'common.connection_error'.tr()};
    }
  }

  /// La zona del motero, para los ejemplos: "Pirineo Aragonés", "Sierra de
  /// Madrid"...
  ///
  /// Devuelve null si no hay ninguna cerca, y entonces los ejemplos van sin
  /// zona. No es un error: en media España no hay un POI destacado a menos de
  /// 150 km.
  static Future<String?> zone(double lat, double lng) async {
    try {
      final response = await ApiClient.dio.get(
        '/rider/routes/assistant-zone',
        queryParameters: {'lat': lat, 'lng': lng},
      );

      return response.data['zone'];
    } catch (_) {
      return null;
    }
  }

  /// Las zonas de su entorno, para ofrecerlas como dirección de la ruta.
  ///
  /// Son las mismas de `zone`, pero varias y sin repetir: tres destacados del
  /// Pirineo dan "Pirineo Aragonés" una vez, no tres. Lista vacía si no hay
  /// ninguna cerca, y entonces solo quedan "que decida la IA" y escribirla.
  static Future<List<String>> zones(double lat, double lng) async {
    try {
      final response = await ApiClient.dio.get(
        '/rider/routes/assistant-zone',
        queryParameters: {'lat': lat, 'lng': lng},
      );

      return List<String>.from(response.data['zones'] ?? const []);
    } catch (_) {
      return const [];
    }
  }
}
