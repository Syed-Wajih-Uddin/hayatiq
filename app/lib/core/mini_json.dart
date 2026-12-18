/// Small hand-written JSON parser (does not use dart:convert's jsonDecode).
/// Objects become Map<String, dynamic>, arrays List<dynamic>, numbers int/double.
dynamic parseJson(String text) {
  final p = _JsonParser(text);
  p.skipWs();
  final v = p.readValue();
  p.skipWs();
  if (p.pos != text.length) {
    throw FormatException('Unexpected data at position ${p.pos}');
  }
  return v;
}

class _JsonParser {
  final String s;
  int pos = 0;
  _JsonParser(this.s);

  Never _fail(String msg) => throw FormatException('$msg at position $pos');

  void skipWs() {
    while (pos < s.length) {
      final c = s.codeUnitAt(pos);
      if (c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09) {
        pos++;
      } else {
        break;
      }
    }
  }

  dynamic readValue() {
    if (pos >= s.length) _fail('Unexpected end');
    final c = s[pos];
    if (c == '{') return _readObject();
    if (c == '[') return _readArray();
    if (c == '"') return _readString();
    if (c == 't') return _readWord('true', true);
    if (c == 'f') return _readWord('false', false);
    if (c == 'n') return _readWord('null', null);
    return _readNumber();
  }

  dynamic _readWord(String word, dynamic value) {
    if (s.startsWith(word, pos)) {
      pos += word.length;
      return value;
    }
    _fail('Invalid literal');
  }

  Map<String, dynamic> _readObject() {
    pos++; // {
    final map = <String, dynamic>{};
    skipWs();
    if (pos < s.length && s[pos] == '}') {
      pos++;
      return map;
    }
    while (true) {
      skipWs();
      if (pos >= s.length || s[pos] != '"') _fail('Expected string key');
      final key = _readString();
      skipWs();
      if (pos >= s.length || s[pos] != ':') _fail('Expected :');
      pos++;
      skipWs();
      map[key] = readValue();
      skipWs();
      if (pos >= s.length) _fail('Unterminated object');
      if (s[pos] == ',') {
        pos++;
        continue;
      }
      if (s[pos] == '}') {
        pos++;
        return map;
      }
      _fail('Expected , or }');
    }
  }

  List<dynamic> _readArray() {
    pos++; // [
    final list = <dynamic>[];
    skipWs();
    if (pos < s.length && s[pos] == ']') {
      pos++;
      return list;
    }
    while (true) {
      skipWs();
      list.add(readValue());
      skipWs();
      if (pos >= s.length) _fail('Unterminated array');
      if (s[pos] == ',') {
        pos++;
        continue;
      }
      if (s[pos] == ']') {
        pos++;
        return list;
      }
      _fail('Expected , or ]');
    }
  }

  String _readString() {
    pos++; // opening quote
    final b = StringBuffer();
    while (true) {
      if (pos >= s.length) _fail('Unterminated string');
      final c = s.codeUnitAt(pos++);
      if (c == 0x22) break;
      if (c != 0x5C) {
        b.writeCharCode(c);
        continue;
      }
      if (pos >= s.length) _fail('Bad escape');
      final e = s[pos++];
      switch (e) {
        case '"':
          b.write('"');
        case '\\':
          b.write('\\');
        case '/':
          b.write('/');
        case 'b':
          b.writeCharCode(8);
        case 'f':
          b.writeCharCode(12);
        case 'n':
          b.write('\n');
        case 'r':
          b.write('\r');
        case 't':
          b.write('\t');
        case 'u':
          if (pos + 4 > s.length) _fail('Bad unicode escape');
          final code = int.tryParse(s.substring(pos, pos + 4), radix: 16);
          if (code == null) _fail('Bad unicode escape');
          b.writeCharCode(code);
          pos += 4;
        default:
          _fail('Bad escape character');
      }
    }
    return b.toString();
  }

  dynamic _readNumber() {
    final start = pos;
    while (pos < s.length) {
      final c = s.codeUnitAt(pos);
      final isNumChar =
          (c >= 0x30 && c <= 0x39) ||
          c == 0x2D ||
          c == 0x2B ||
          c == 0x2E ||
          c == 0x65 ||
          c == 0x45;
      if (!isNumChar) break;
      pos++;
    }
    final t = s.substring(start, pos);
    if (t.isEmpty) _fail('Unexpected character');
    final asInt = int.tryParse(t);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(t);
    if (asDouble == null) _fail('Invalid number');
    return asDouble;
  }
}
