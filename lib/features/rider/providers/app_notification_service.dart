import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/api/api_client.dart';

class AppNotificationService {
  /// Sube cada vez que se marcan como leídos: quien pinte el número de la campana se refresca, se haya llegado
  /// a los avisos por la campana o tocando un push.
  static final ValueNotifier<int> leidos = ValueNotifier(0);

  static Future<Map<String, dynamic>> getNotifications() async {
    try {
      final response = await ApiClient.dio.get('/notifications');
      return {
        'notifications': List<Map<String, dynamic>>.from(response.data['notifications']),
        'unread_count':  response.data['unread_count'],
      };
    } on DioException catch (e) {
      return {'error': e.response?.data['message'] ?? 'Error.'};
    }
  }

  static Future<int> getUnreadCount() async {
    try {
      final response = await ApiClient.dio.get('/notifications/unread');
      return response.data['unread_count'] ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> markAllRead() async {
    try {
      await ApiClient.dio.patch('/notifications/read-all');
      leidos.value++;
    } catch (_) {}
  }

  static Future<void> markRead(int id) async {
    try {
      await ApiClient.dio.patch('/notifications/$id/read');
    } catch (_) {}
  }

  static Future<void> deleteNotification(int id) async {
    try {
      await ApiClient.dio.delete('/notifications/$id');
    } catch (_) {}
  }

  static Future<void> deleteAllNotifications() async {
    try {
      await ApiClient.dio.delete('/notifications/all');
    } catch (_) {}
  }

  /// El móvil, para los avisos: vale con cualquier perfil y una persona puede tener varios.
  static Future<void> registerDevice(String token) async {
    try {
      await ApiClient.dio.post('/devices', data: {'token': token, 'platform': ApiClient.appPlatform});
    } catch (_) {}
  }
}
