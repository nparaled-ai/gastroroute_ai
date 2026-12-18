import 'package:easy_localization/easy_localization.dart';
import 'package:dio/dio.dart';
import '../../../core/api/api_client.dart';

class RouteShareService {
  static Future<Map<String, dynamic>> share(
    int routeId, {
    required String visibility,
    List<int>? friendIds,
  }) async {
    try {
      final data = <String, dynamic>{'visibility': visibility};
      if (friendIds != null && friendIds.isNotEmpty) {
        data['friend_ids'] = friendIds;
      }
      final response = await ApiClient.dio.post('/rider/routes/$routeId/share', data: data);
      return {
        'success': true,
        'message': response.data['message'],
        'notified_count': response.data['notified_count'],
      };
    } on DioException catch (e) {
      final msg = e.response?.data?['message'] ?? e.message ?? 'errors.share'.tr();
      return {'error': msg};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> join(int routeId) async {
    try {
      final response = await ApiClient.dio.post('/rider/routes/$routeId/join');

      // No hay que programar nada: el aviso de salida lo manda el servidor por
      // push a los participantes con status 'confirmed', que es justo en lo que
      // te convierte esta llamada.
      return {'success': true, 'message': response.data['message']};
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'errors.join'.tr()};
    }
  }

  static Future<Map<String, dynamic>> leave(int routeId) async {
    try {
      await ApiClient.dio.delete('/rider/routes/$routeId/join');

      // Nada que cancelar: al dejar de ser participante confirmado, el servidor
      // deja de incluirte en el aviso de salida.
      return {'success': true};
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }

  static Future<Map<String, dynamic>> dismiss(int routeId) async {
    try {
      final response = await ApiClient.dio.post('/rider/routes/$routeId/dismiss');
      return {'success': true, 'message': response.data['message']};
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }

  static Future<Map<String, dynamic>> decline(int routeId) async {
    try {
      final response = await ApiClient.dio.post('/rider/routes/$routeId/decline');
      return {'success': true, 'message': response.data['message']};
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }

  static Future<Map<String, dynamic>> getParticipants(int routeId) async {
    try {
      final response = await ApiClient.dio.get('/rider/routes/$routeId/participants');
      return {
        'confirmed':  List<Map<String, dynamic>>.from(response.data['confirmed'] ?? []),
        'declined':   List<Map<String, dynamic>>.from(response.data['declined']  ?? []),
        'pending':    List<Map<String, dynamic>>.from(response.data['pending']   ?? []),
        'count':      response.data['count']     ?? 0,
        'is_joined':  response.data['is_joined']  ?? false,
        'is_declined':response.data['is_declined'] ?? false,
        'is_owner':   response.data['is_owner']   ?? false,
      };
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }

  /// Quedadas: el creador cambia la salida (día, hora, antelación, sitio). El servidor avisa a los apuntados.
  static Future<Map<String, dynamic>> updateMeetup(int routeId, Map<String, dynamic> data) async {
    try {
      final response = await ApiClient.dio.patch('/rider/routes/$routeId/meetup', data: data);
      return {'message': response.data['message'], 'route': response.data['route']};
    } on DioException catch (e) {
      return {'error': e.response?.data?['message'] ?? 'errors.save'.tr()};
    }
  }

  /// Quedadas: aviso del creador al grupo. `kind`: delay | place | cancelled | custom (con `text`).
  static Future<Map<String, dynamic>> sendNotice(int routeId, String kind, {String? text}) async {
    try {
      final response = await ApiClient.dio.post('/rider/routes/$routeId/notice',
          data: {'kind': kind, 'text': ?text});
      return {'message': response.data['message']};
    } on DioException catch (e) {
      return {'error': e.response?.data?['message'] ?? 'errors.save'.tr()};
    }
  }

  static Future<Map<String, dynamic>> getRoute(int routeId) async {
    try {
      final response = await ApiClient.dio.get('/rider/routes/$routeId/view');
      return {'route': response.data};
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }
}
