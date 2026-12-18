import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// NORMA (18-12-2026): TODOS los textos de la app van traducidos a los 6 idiomas, siempre.
///
/// Esta prueba la hace cumplir: si alguien deja un texto escrito a mano en un widget, usa una clave que no
/// existe, o añade una clave a un idioma y no a los otros, `flutter test` falla.
///
///  1. Los 6 idiomas tienen EXACTAMENTE las mismas claves.
///  2. Cada clave tiene los mismos {parametros} en los 6 idiomas (una traducción sin `{km}` enseñaría la llave).
///  3. Toda clave escrita entera en el código ('catalog.title'.tr()) existe.
///  4. Toda clave construida por trozos ('assistant.lunch_kind_$k') casa con alguna clave real, y si está
///     declarada en [_dinamicas] se comprueban todos sus valores en los 6 idiomas.
///  5. Ningún Text(...) ni label/title/hintText/tooltip... lleva un texto escrito a mano sin `.tr()`.
///
/// Sustituye a `tools/check_i18n.py` (que no se podía ejecutar en este portátil: no hay Python).
const _idiomas = ['es', 'en', 'fr', 'de', 'it', 'pt', 'ca'];

/// Claves interpoladas: patrón tal como aparece en el código -> valores que puede tomar.
const _dinamicas = <String, List<String>>{
  'catalog.entry_\$e': ['catalog.entry_nearest', 'catalog.entry_start', 'catalog.entry_end'],
  'catalog.part_\${p[': ['catalog.part_approach', 'catalog.part_route', 'catalog.part_return'],
  'catalog.mod_season_\$t': [
    'catalog.mod_season_unknown',
    'catalog.mod_season_todo_el_ano',
    'catalog.mod_season_cerrado_invierno',
    'catalog.mod_season_ocasional',
  ],
  'assistant.lunch_kind_\$k': ['assistant.lunch_kind_almuerzo', 'assistant.lunch_kind_cafe'],
  'assistant.lunch_kind_\$clase': ['assistant.lunch_kind_almuerzo', 'assistant.lunch_kind_cafe'],
};

/// Nombres propios, siglas y unidades que no se traducen. Se quitan antes de mirar si queda texto.
const _sinTraducir = <String>{
  'GAS', 'AI', 'GAStroRouteAI', 'GastroRouteAI', 'Maps', 'GPX', 'Google', 'WhatsApp', 'Instagram', 'Strava',
  'km', 'h', 'min', 'm', 'kg', 'cc', 'OK',
};

/// Archivos con texto escrito a mano a propósito, con el motivo.
const _excepciones = <String, String>{
  // Texto provisional del canal de Android: se vuelve a crear en el idioma del motero con refreshChannelTexts().
  'lib/core/services/push_notification_service.dart': 'canal de avisos, se rehace con el idioma cargado',
};

Map<String, dynamic> _plano(Map<String, dynamic> d, [String p = '']) {
  final out = <String, dynamic>{};
  d.forEach((k, v) {
    final kk = '$p$k';
    out[kk] = v; // el propio nodo cuenta como existente (plurales, secciones)
    if (v is Map<String, dynamic>) out.addAll(_plano(v, '$kk.'));
  });
  return out;
}

Map<String, Map<String, dynamic>> _cargar() => {
      for (final l in _idiomas)
        l: _plano(jsonDecode(File('assets/translations/$l.json').readAsStringSync()) as Map<String, dynamic>),
    };

List<File> _dart() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList()
  ..sort((a, b) => a.path.compareTo(b.path));

String _ruta(File f) => f.path.replaceAll('\\', '/');

int _linea(String s, int pos) => '\n'.allMatches(s.substring(0, pos)).length + 1;

/// Pasa un patrón con $variable o ${...} a una expresión que case con todas las claves posibles.
RegExp _aRegex(String patron) {
  const marca = '@@MARCA@@';
  final sin = patron.replaceAll(RegExp(r'\$\{[^}]*\}?|\$[A-Za-z_0-9]+'), marca);
  return RegExp('^${RegExp.escape(sin).replaceAll(RegExp.escape(marca), '.+')}\$');
}

/// Posición justo después del literal que empieza en [i] (comilla simple o doble), contando los `${...}` con
/// comillas dentro. Null si no es un literal de una línea.
int? _finLiteral(String s, int i) {
  final q = s[i];
  var j = i + 1;
  while (j < s.length) {
    final c = s[j];
    if (c == r'\') {
      j += 2;
      continue;
    }
    if (c == r'$' && j + 1 < s.length && s[j + 1] == '{') {
      var d = 1;
      j += 2;
      while (j < s.length && d > 0) {
        final ch = s[j];
        if (ch == "'" || ch == '"') {
          final e = _finLiteral(s, j);
          if (e == null) return null;
          j = e;
          continue;
        }
        if (ch == '{') {
          d++;
        } else if (ch == '}') {
          d--;
        }
        j++;
      }
      continue;
    }
    if (c == q) return j + 1;
    if (c == '\n') return null;
    j++;
  }
  return null;
}

/// El texto de un literal sin sus interpolaciones (`$x` y `${...}`).
String _sinInterpolacion(String t) {
  final out = StringBuffer();
  var j = 0;
  while (j < t.length) {
    final c = t[j];
    if (c == r'\') {
      j += 2;
      continue;
    }
    if (c == r'$' && j + 1 < t.length && t[j + 1] == '{') {
      var d = 1;
      j += 2;
      while (j < t.length && d > 0) {
        if (t[j] == '{') {
          d++;
        } else if (t[j] == '}') {
          d--;
        }
        j++;
      }
      continue;
    }
    if (c == r'$') {
      j++;
      while (j < t.length && RegExp(r'[A-Za-z_0-9]').hasMatch(t[j])) {
        j++;
      }
      continue;
    }
    out.write(c);
    j++;
  }
  return out.toString();
}

void main() {
  late Map<String, Map<String, dynamic>> f;
  setUpAll(() => f = _cargar());

  test('los 6 idiomas tienen exactamente las mismas claves', () {
    final errores = <String>[];
    for (final l in _idiomas.skip(1)) {
      for (final k in f['es']!.keys) {
        if (!f[l]!.containsKey(k)) errores.add('[$l] falta la clave $k');
      }
      for (final k in f[l]!.keys) {
        if (!f['es']!.containsKey(k)) errores.add('[$l] sobra la clave $k (no está en es)');
      }
    }
    expect(errores, isEmpty, reason: errores.take(40).join('\n'));
  });

  test('cada traducción lleva los mismos {parametros} que el castellano', () {
    final errores = <String>[];
    final ph = RegExp(r'\{[A-Za-z_0-9]+\}');
    for (final k in f['es']!.keys) {
      final base = f['es']![k];
      if (base is! String) continue;
      final esperados = ph.allMatches(base).map((m) => m.group(0)).toSet();
      for (final l in _idiomas.skip(1)) {
        final v = f[l]![k];
        if (v is! String) continue;
        final tiene = ph.allMatches(v).map((m) => m.group(0)).toSet();
        if (tiene.length != esperados.length || !tiene.containsAll(esperados)) {
          errores.add('[$l] $k: parámetros $tiene, esperados $esperados');
        }
      }
    }
    expect(errores, isEmpty, reason: errores.take(40).join('\n'));
  });

  test('ninguna traducción está vacía', () {
    final errores = <String>[];
    for (final l in _idiomas) {
      f[l]!.forEach((k, v) {
        if (v is String && v.trim().isEmpty) errores.add('[$l] $k está vacía');
      });
    }
    expect(errores, isEmpty, reason: errores.take(40).join('\n'));
  });

  test('toda clave usada en el código existe', () {
    final secciones = {for (final k in f['es']!.keys) k.split('.').first};
    final alt = secciones.map(RegExp.escape).join('|');
    final literal = RegExp("'((?:$alt)\\.[A-Za-z_0-9.]+)'");
    final interpolada = RegExp("'((?:$alt)\\.[A-Za-z_0-9]*\\\$[^']*)'");
    final errores = <String>[];
    final vistas = <String>{};

    for (final file in _dart()) {
      final s = file.readAsStringSync();
      final corto = _ruta(file);
      for (final m in literal.allMatches(s)) {
        final k = m.group(1)!;
        if (k.contains('\$') || f['es']!.containsKey(k)) continue;
        final trozo = s.substring(m.end, (m.end + 14).clamp(0, s.length));
        if (RegExp(r'^\s*\.\s*(tr|plural)\s*\(').hasMatch(trozo)) {
          errores.add('$corto:${_linea(s, m.start)}: la clave $k no existe');
        }
      }
      for (final m in interpolada.allMatches(s)) {
        final patron = m.group(1)!;
        if (!vistas.add(patron)) continue;
        if (_dinamicas.containsKey(patron)) {
          for (final k in _dinamicas[patron]!) {
            for (final l in _idiomas) {
              if (!f[l]!.containsKey(k)) errores.add('$corto: $patron -> falta $k en [$l]');
            }
          }
        } else {
          final re = _aRegex(patron);
          if (!f['es']!.keys.any(re.hasMatch)) {
            errores.add('$corto:${_linea(s, m.start)}: la clave interpolada $patron no casa con ninguna clave');
          }
        }
      }
    }
    expect(errores, isEmpty, reason: errores.take(40).join('\n'));
  });

  test('no hay textos escritos a mano en los widgets (todo va con .tr())', () {
    // Dónde EMPIEZA un literal que es el texto de un widget: Text('..') o label:/title:/hintText:... '..'
    final inicio = RegExp(
      r'''\b(?:Text|(?:labelText|hintText|helperText|errorText|tooltip|semanticLabel|semanticsLabel|label|title|subtitle|message|description)\s*:)\s*\(?\s*(?:const\s+)?(?=['"])''',
    );
    final traducido = RegExp(r'^\s*\.(?:tr|plural)\b');
    final letras = RegExp(r'\p{L}{2,}', unicode: true);
    final errores = <String>[];

    bool hayTexto(String literal) {
      var t = _sinInterpolacion(literal.substring(1, literal.length - 1));
      if (RegExp(r'^(https?:|www\.|assets/)').hasMatch(t)) return false;
      t = t.replaceAll(RegExp(r'\d+\s*(h|min|km|m|kg|cc)\b'), '');
      t = t.replaceAllMapped(RegExp(r'[A-Za-zÁÉÍÓÚáéíóúñÑ]+'), (m) => _sinTraducir.contains(m.group(0)) ? '' : m.group(0)!);
      return letras.hasMatch(t);
    }

    for (final file in _dart()) {
      final corto = _ruta(file);
      if (_excepciones.containsKey(corto)) continue;
      final s = file.readAsStringSync();
      for (final m in inicio.allMatches(s)) {
        // «Text» como parte de otro nombre (SelectableText, TextButton...) no entra: \b delante y «(» detrás.
        if (s.substring(m.start, m.end).startsWith('Text') && !RegExp(r'^Text\s*\(').hasMatch(s.substring(m.start, m.end))) continue;
        final fin = _finLiteral(s, m.end);
        if (fin == null) continue;
        if (traducido.hasMatch(s.substring(fin, (fin + 120).clamp(0, s.length)))) continue;
        final ini = s.lastIndexOf('\n', m.start) + 1;
        if (s.substring(ini, m.start).trimLeft().startsWith('//')) continue;
        final literal = s.substring(m.end, fin);
        if (hayTexto(literal)) errores.add('$corto:${_linea(s, m.start)}: texto a mano $literal');
      }
    }
    expect(errores, isEmpty,
        reason: 'Todos los textos van con .tr() y sus claves en los 6 idiomas:\n${errores.take(40).join('\n')}');
  });

  test('los avisos de permisos de iPhone están en los 6 idiomas', () {
    // Cada NS...UsageDescription del Info.plist debe tener su traducción en <idioma>.lproj/InfoPlist.strings.
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final claves = RegExp(r'<key>(NS\w+UsageDescription)</key>').allMatches(plist).map((m) => m.group(1)!).toSet();
    expect(claves, isNotEmpty);
    final errores = <String>[];
    for (final l in _idiomas) {
      final fichero = File('ios/Runner/$l.lproj/InfoPlist.strings');
      if (!fichero.existsSync()) {
        errores.add('falta ios/Runner/$l.lproj/InfoPlist.strings');
        continue;
      }
      final txt = fichero.readAsStringSync();
      for (final k in claves) {
        if (!RegExp('^"$k"\\s*=\\s*".+";', multiLine: true).hasMatch(txt)) errores.add('[$l] falta $k');
      }
    }
    for (final l in _idiomas) {
      if (!plist.contains('<string>$l</string>')) errores.add('Info.plist: CFBundleLocalizations no incluye $l');
    }
    expect(errores, isEmpty, reason: errores.join('\n'));
  });
}
