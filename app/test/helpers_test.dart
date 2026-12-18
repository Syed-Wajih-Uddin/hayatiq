import 'package:flutter_test/flutter_test.dart';
import 'package:hayatiq/core/api.dart';
import 'package:hayatiq/core/config.dart';
import 'package:hayatiq/core/pick.dart';
import 'package:hayatiq/screens/patient/result_screen.dart';
import 'package:hayatiq/widgets/common.dart';
import 'package:hayatiq/widgets/emergency_widgets.dart';

void main() {
  group('dates and times', () {
    test('dateKey and fmtTime pad with zeros', () {
      expect(dateKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(fmtTime(DateTime(2026, 1, 1, 9, 5)), '09:05');
    });

    test('fmtDateTime and fmtApptTime', () {
      expect(fmtDateTime('2026-12-09T10:05:00'), '09 Dec 2026, 10:05');
      expect(fmtApptTime('2026-12-09T10:05:00'), 'Wed 9 Dec, 10:05');
      expect(fmtDateTime('garbage'), '');
    });

    test('timeAgo', () {
      String ago(Duration d) =>
          timeAgo(DateTime.now().subtract(d).toIso8601String());
      expect(ago(const Duration(seconds: 10)), 'just now');
      expect(ago(const Duration(minutes: 5, seconds: 10)), '5 min ago');
      expect(ago(const Duration(hours: 3, minutes: 1)), '3 h ago');
      expect(ago(const Duration(days: 2, hours: 1)), '2 d ago');
    });

    test('timeLeft', () {
      String left(Duration d) =>
          timeLeft(DateTime.now().add(d).toIso8601String());
      expect(
        left(const Duration(hours: 2, minutes: 30, seconds: 30)),
        contains('2h'),
      );
      expect(
        left(const Duration(minutes: 20, seconds: 30)),
        contains('20 min'),
      );
      expect(left(const Duration(minutes: -1)), 'expired');
    });

    test('ageFromDob handles birthdays that have not happened yet', () {
      final now = DateTime.now();
      expect(
        ageFromDob(
          DateTime(now.year - 30, now.month, now.day).toIso8601String(),
        ),
        30,
      );
      // born 30 years ago minus one day: the birthday is still tomorrow, so the person is 29
      // (Dart rolls day+1 over month/year ends, so this is safe on every date)
      expect(
        ageFromDob(
          DateTime(now.year - 30, now.month, now.day + 1).toIso8601String(),
        ),
        29,
      );
      expect(ageFromDob(null), isNull);
    });
  });

  group('labels and colours', () {
    test('drName never doubles the title', () {
      expect(drName('Ali Khan'), 'Dr. Ali Khan');
      expect(drName('Dr. Ali Khan'), 'Dr. Ali Khan');
      expect(drName('dr ali'), 'dr ali');
    });

    test('risk colours differ and unknown levels are safe', () {
      expect(riskColor('high'), isNot(riskColor('low')));
      expect(riskColor('moderate'), riskColor('medium'));
      expect(riskColor('whatever'), riskColor('low'));
    });

    test('blood request labels', () {
      expect(urgencyLabel('emergency'), 'Emergency');
      expect(responseLabel('can_donate'), 'Can donate');
      expect(responseLabel('partial'), 'Partly available');
      expect(urgencyColor('emergency'), isNot(urgencyColor('planned')));
    });

    test('errText shows API messages and hides unknown errors', () {
      expect(
        errText(ApiException('Slot already booked')),
        'Slot already booked',
      );
      expect(
        errText(Exception('stack trace noise')),
        'Something went wrong. Please try again.',
      );
    });

    test('maps link', () {
      expect(
        mapsLinkFor(25.39, 68.35),
        'https://www.google.com/maps?q=25.39,68.35',
      );
    });
  });

  group('config and lists', () {
    test('origin strips the /api suffix', () {
      expect(AppConfig.origin.endsWith('/api'), isFalse);
      expect('${AppConfig.origin}/api', AppConfig.baseUrl);
    });

    test('asMapList copes with null and nested maps', () {
      expect(asMapList(null), isEmpty);
      final l = asMapList([
        {'a': 1},
        {'b': 2},
      ]);
      expect(l.length, 2);
      expect(l.first['a'], 1);
    });
  });

  group('ScreeningResult', () {
    final fresh = <String, dynamic>{
      'task': 'skin',
      'prediction': {'label': 'mel', 'name': 'Melanoma', 'confidence': 0.81},
      'probabilities': [
        {'label': 'mel', 'name': 'Melanoma', 'probability': 0.81},
        {'label': 'nv', 'name': 'Nevus', 'probability': 0.19},
      ],
      'risk_level': 'high',
      'key_metric': {'name': 'skin_cancer_concern_probability', 'value': 0.82},
      'recommendation': 'See a dermatologist soon.',
      'warnings': ['Image is dark'],
      'imageUrl': '/api/files/images/a.jpg',
      'heatmapUrl': '/api/files/heatmaps/a.png',
      'model': {'arch': 'efficientnet_b2'},
    };

    test('fromScreen reads the upload response', () {
      final r = ScreeningResult.fromScreen(fresh);
      expect(r.label, 'mel');
      expect(r.labelName, 'Melanoma');
      expect(r.confidence, 0.81);
      expect(r.riskLevel, 'high');
      expect(r.probs.length, 2);
      expect(r.warnings, ['Image is dark']);
      expect(r.imageUrl, '/api/files/images/a.jpg');
      expect(r.keyMetric['value'], 0.82);
    });

    test('fromStored reads a saved prediction', () {
      final r = ScreeningResult.fromStored({
        'task': 'chest',
        'label': 'PNEUMONIA',
        'labelName': 'Possible pneumonia pattern',
        'confidence': 0.9,
        'riskLevel': 'medium',
        'recommendation': 'See a doctor.',
        'probabilities': [
          {
            'label': 'PNEUMONIA',
            'name': 'Possible pneumonia pattern',
            'probability': 0.9,
          },
        ],
        'warnings': <dynamic>[],
        'keyMetric': {'name': 'pneumonia_pattern_probability', 'value': 0.9},
        'modelInfo': {'arch': 'efficientnet_b0'},
        'imageUrl': null,
      });
      expect(r.task, 'chest');
      expect(r.riskLevel, 'medium');
      expect(r.model['arch'], 'efficientnet_b0');
      expect(r.imageUrl, isNull);
    });

    test('missing optional fields do not crash', () {
      final r = ScreeningResult.fromScreen({
        'task': 'eye',
        'prediction': {'label': 'a', 'name': 'A', 'confidence': 1},
        'risk_level': 'low',
        'recommendation': '',
      });
      expect(r.probs, isEmpty);
      expect(r.warnings, isEmpty);
      expect(r.keyMetric, isEmpty);
    });
  });

  group('file types for uploads', () {
    test('mimeFor recognises images and PDFs, case-insensitively', () {
      expect(mimeFor('/data/report.PDF'), 'application/pdf');
      expect(mimeFor('scan.png'), 'image/png');
      expect(mimeFor('photo.WEBP'), 'image/webp');
      expect(mimeFor('camera.jpg'), 'image/jpeg');
      expect(
        mimeFor('no_extension'),
        'image/jpeg',
        reason: 'photos from the camera are JPEG by default',
      );
    });
  });
}
