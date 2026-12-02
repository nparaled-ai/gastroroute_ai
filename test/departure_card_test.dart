import 'package:flutter_test/flutter_test.dart';
import 'package:gastroroute_ai/features/rider/screens/rider_home_screen.dart';

void main() {
  final departure = DateTime(2026, 12, 2, 10, 0);
  DateTime before(int minutes) => departure.subtract(Duration(minutes: minutes));

  test('en la salida, desde 30 minutos antes', () {
    expect(departureCardDue(before(31), departure, 500), isFalse);
    expect(departureCardDue(before(30), departure, 500), isTrue);
  });

  test('lejos, un minuto más por cada km', () {
    expect(departureCardDue(before(97), departure, 66000), isFalse);
    expect(departureCardDue(before(96), departure, 66000), isTrue);
  });
}
