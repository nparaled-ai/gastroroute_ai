import 'package:flutter_test/flutter_test.dart';
import 'package:gastroroute_ai/core/utils/money.dart';

void main() {
  test('importes escritos de varias formas pasan a céntimos', () {
    expect(Money.parse('12'), 1200);
    expect(Money.parse('12,5'), 1250);
    expect(Money.parse('12.50'), 1250);
    expect(Money.parse('0,05'), 5);
    expect(Money.parse('1.234,56'), 123456);
    expect(Money.parse('1,234.56'), 123456);
    expect(Money.parse('1.234'), 123400);
  });

  test('lo que no es un importe válido da null', () {
    for (final t in ['', 'abc', '0', '0,00', '12,3456', '-5', '1,2,3x']) {
      expect(Money.parse(t), isNull, reason: t);
    }
  });
}
