import 'package:flutter_test/flutter_test.dart';
import 'package:gastroroute_ai/core/services/route_tracking_manager.dart';

void main() {
  test('una posición antigua es un salto imposible; rodar y un túnel no', () {
    const benicassim = <num>[40.0, 0.06, 1000, 5];
    // 193 km en 26 s.
    expect(RouteTrackingManager.isImpossibleJump([41.657, -0.876, 974, 5], benicassim), isTrue);
    // 222 m en 10 s.
    expect(RouteTrackingManager.isImpossibleJump(benicassim, [40.002, 0.06, 1010, 5]), isFalse);
    // 3 km en 3 min.
    expect(RouteTrackingManager.isImpossibleJump(benicassim, [40.027, 0.06, 1180, 5]), isFalse);
  });
}
