import 'package:dio/dio.dart';
import '../../../core/api/api_client.dart';

class AppNotificationService {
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
