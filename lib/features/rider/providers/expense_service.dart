import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../core/api/api_client.dart';

/// Repartir gastos del grupo. Cada llamada devuelve `{'data': ...}` o `{'error': mensaje}`.
/// Casi todas devuelven el grupo ENTERO ya recalculado (miembros, gastos, pagos, saldos).
class ExpenseService {
  static Future<Map<String, dynamic>> _go(Future<Response> Function() call) async {
    try {
      final r = await call();
      return {'data': Map<String, dynamic>.from(r.data as Map)};
    } on DioException catch (e) {
      final d = e.response?.data;
      return {'error': d is Map && d['message'] != null ? '${d['message']}' : 'common.connection_error'.tr()};
    }
  }

  /// ¿Hay grupo en esta ruta? `group_id` null = aún no. 404 = no eres de la ruta.
  static Future<Map<String, dynamic>> forRoute(int routeId) =>
      _go(() => ApiClient.dio.get('/rider/routes/$routeId/expense-group'));

  static Future<Map<String, dynamic>> create(int routeId, {String? name, String? currency, List<String>? guests}) => _go(() =>
      ApiClient.dio.post('/rider/routes/$routeId/expense-group', data: {'name': ?name, 'currency': ?currency, 'guests': ?guests}));

  static Future<Map<String, dynamic>> load(int id) => _go(() => ApiClient.dio.get('/rider/expense-groups/$id'));

  static Future<Map<String, dynamic>> update(int id, {String? name, String? currency, bool? closed}) => _go(() =>
      ApiClient.dio.patch('/rider/expense-groups/$id', data: {'name': ?name, 'currency': ?currency, 'closed': ?closed}));

  static Future<Map<String, dynamic>> delete(int id) => _go(() => ApiClient.dio.delete('/rider/expense-groups/$id'));

  static Future<Map<String, dynamic>> addGuest(int id, String name) =>
      _go(() => ApiClient.dio.post('/rider/expense-groups/$id/members', data: {'name': name}));

  static Future<Map<String, dynamic>> removeMember(int id, int memberId) =>
      _go(() => ApiClient.dio.delete('/rider/expense-groups/$id/members/$memberId'));

  /// [expenseId] null = gasto nuevo; si no, se edita.
  static Future<Map<String, dynamic>> saveExpense(int id, Map<String, dynamic> body, {int? expenseId}) => _go(() =>
      expenseId == null
          ? ApiClient.dio.post('/rider/expense-groups/$id/expenses', data: body)
          : ApiClient.dio.put('/rider/expense-groups/$id/expenses/$expenseId', data: body));

  static Future<Map<String, dynamic>> deleteExpense(int id, int expenseId) =>
      _go(() => ApiClient.dio.delete('/rider/expense-groups/$id/expenses/$expenseId'));

  static Future<Map<String, dynamic>> settle(int id, {required int from, required int to, required int amountCents}) =>
      _go(() => ApiClient.dio.post('/rider/expense-groups/$id/settlements',
          data: {'from': from, 'to': to, 'amount_cents': amountCents}));

  static Future<Map<String, dynamic>> deleteSettlement(int id, int settlementId) =>
      _go(() => ApiClient.dio.delete('/rider/expense-groups/$id/settlements/$settlementId'));
}
