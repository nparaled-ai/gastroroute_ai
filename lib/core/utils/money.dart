import 'package:intl/intl.dart';

/// Importes en CÉNTIMOS enteros (como los guarda el servidor): nunca decimales, para que las cuentas cuadren.
class Money {
  /// «12,50 €» en castellano, «€12.50» en inglés: como lo escribe quien lo lee.
  static String format(int cents, String currency, String locale) {
    final f = NumberFormat.currency(locale: locale, name: currency, decimalDigits: 2);
    return f.format(cents / 100);
  }

  /// Lo que escribe el usuario («12,5», «12.50», «1.234,56») a céntimos. null si no es un importe válido
  /// (más de dos decimales, letras, vacío o cero).
  static int? parse(String text) {
    var t = text.trim().replaceAll(RegExp(r'\s'), '');
    if (t.isEmpty) return null;

    final coma = t.lastIndexOf(',');
    final punto = t.lastIndexOf('.');
    final dec = coma > punto ? coma : punto;
    String entero, fraccion = '';
    if (dec >= 0 && t.length - dec - 1 <= 2 && t.length - dec - 1 >= 1 && !(t.length - dec - 1 == 3)) {
      entero = t.substring(0, dec);
      fraccion = t.substring(dec + 1);
    } else if (dec >= 0 && t.length - dec - 1 == 3 && RegExp(r'^\d{1,3}([.,]\d{3})+$').hasMatch(t)) {
      entero = t; // «1.234» = mil doscientos treinta y cuatro (separador de miles)
    } else if (dec >= 0) {
      return null; // «12,345»: más de dos decimales
    } else {
      entero = t;
    }
    entero = entero.replaceAll(RegExp(r'[.,]'), '');
    if (!RegExp(r'^\d+$').hasMatch(entero) || (fraccion.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fraccion))) return null;

    final cents = int.parse(entero) * 100 + int.parse(fraccion.padRight(2, '0'));
    return cents > 0 ? cents : null;
  }
}
