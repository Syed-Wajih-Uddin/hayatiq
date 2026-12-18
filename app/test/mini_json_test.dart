import 'package:flutter_test/flutter_test.dart';
import 'package:hayatiq/core/mini_json.dart';

void main() {
  group('parseJson', () {
    test('objects, arrays and scalars', () {
      expect(
        parseJson('{"a":1,"b":[true,false,null,"x"],"c":{"d":2.5,"e":-3}}'),
        {
          'a': 1,
          'b': [true, false, null, 'x'],
          'c': {'d': 2.5, 'e': -3},
        },
      );
    });

    test('numbers: ints stay ints, exponents become doubles', () {
      expect(parseJson('42'), 42);
      expect(parseJson('42') is int, isTrue);
      expect(parseJson('1.5'), 1.5);
      expect(parseJson('1e3'), 1000);
      expect(parseJson('-0.25'), -0.25);
    });

    test('whitespace is ignored', () {
      expect(parseJson('  \n { "a" :\t [ 1 , 2 ] }  '), {
        'a': [1, 2],
      });
    });

    test('string escapes and unicode', () {
      expect(
        parseJson(r'"line\nbreak \"q\" back\\slash \/"'),
        'line\nbreak "q" back\\slash /',
      );
      expect(parseJson(r'"caf\u00e9"'), 'café');
      expect(
        parseJson(r'"\ud83d\ude00"'),
        '😀',
        reason: 'surrogate pairs combine into one emoji',
      );
      expect(parseJson('"日本語 ñ"'), '日本語 ñ');
    });

    test('the lines our AI service actually streams', () {
      final token =
          parseJson('{"type": "token", "text": "Hello \\u2014 hi"}') as Map;
      expect(token['type'], 'token');
      expect(token['text'], 'Hello — hi');
      final emergency = parseJson(
        '{"type":"emergency","numbers":[{"name":"Rescue 1122","number":"1122"}],"actions":["call_emergency"]}',
      ) as Map;
      expect((emergency['numbers'] as List).first['number'], '1122');
      expect(parseJson('{"type":"done","cached":true}'), {
        'type': 'done',
        'cached': true,
      });
    });

    test('empty containers', () {
      expect(parseJson('{}'), isEmpty);
      expect(parseJson('[]'), isEmpty);
      expect(parseJson('[[],{}]'), [[], {}]);
    });

    test('deep nesting', () {
      final deep = '${'[' * 200}1${']' * 200}';
      dynamic v = parseJson(deep);
      for (var i = 0; i < 200; i++) {
        v = (v as List).first;
      }
      expect(v, 1);
    });

    test('invalid JSON throws FormatException', () {
      for (final bad in [
        '',
        '{',
        '{"a":}',
        '[1,2',
        '"abc',
        'tru',
        '{"a" 1}',
        '12abc x',
        '{"a":1,}',
        '[1 2]',
        "{'a':1}",
        '{"a":1} extra',
      ]) {
        expect(
          () => parseJson(bad),
          throwsFormatException,
          reason: 'should reject: $bad',
        );
      }
    });
  });
}
