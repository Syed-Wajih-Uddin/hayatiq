import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hayatiq/core/theme.dart';
import 'package:hayatiq/screens/auth/login_screen.dart';
import 'package:hayatiq/screens/doctor/doctor_profile_tab.dart';
import 'package:hayatiq/screens/patient/report_screen.dart';
import 'package:hayatiq/screens/patient/result_screen.dart';
import 'package:hayatiq/screens/patient/risk_screen.dart';
import 'package:hayatiq/state/auth_state.dart';
import 'package:hayatiq/widgets/emergency_widgets.dart';
import 'package:provider/provider.dart';

Widget app(Widget child) => ChangeNotifierProvider<AuthState>(
  create: (_) => AuthState(),
  child: MaterialApp(theme: buildTheme(), home: child),
);

Future<void> tall(
  WidgetTester t, {
  double width = 800,
  double height = 3000,
}) async {
  await t.binding.setSurfaceSize(Size(width, height));
  addTearDown(() => t.binding.setSurfaceSize(null));
}

void main() {
  testWidgets(
    'login screen asks for email and password before calling the server',
    (t) async {
      await t.pumpWidget(app(const LoginScreen()));
      await t.ensureVisible(find.text('Sign in'));
      await t.tap(find.text('Sign in'));
      await t.pump();
      expect(find.text('Enter a valid email'), findsOneWidget);
      expect(find.text('Enter your password'), findsOneWidget);
    },
  );

  testWidgets(
    'screening result shows the risk, the finding, the advice and the disclaimer',
    (t) async {
      await tall(t);
      final r = ScreeningResult.fromScreen({
        'task': 'skin',
        'prediction': {'label': 'mel', 'name': 'Melanoma', 'confidence': 0.81},
        'probabilities': [
          {'label': 'mel', 'name': 'Melanoma', 'probability': 0.81},
          {'label': 'nv', 'name': 'Melanocytic nevus', 'probability': 0.19},
        ],
        'risk_level': 'high',
        'key_metric': {
          'name': 'skin_cancer_concern_probability',
          'value': 0.82,
        },
        'recommendation': 'See a dermatologist soon.',
        'warnings': ['The image is very dark.'],
        'model': {
          'arch': 'efficientnet_b2',
          'dataset': 'HAM10000',
          'test_metrics': {'accuracy': 0.81, 'auc_macro_ovr': 0.94},
        },
      });
      await t.pumpWidget(app(ResultScreen(result: r)));
      expect(find.text('High concern'), findsOneWidget);
      expect(find.text('Skin lesion screening'), findsOneWidget);
      expect(find.textContaining('81% confidence'), findsOneWidget);
      expect(find.text('See a dermatologist soon.'), findsOneWidget);
      expect(find.text('The image is very dark.'), findsOneWidget);
      expect(find.textContaining('HAM10000'), findsOneWidget);
      expect(find.textContaining('not a medical diagnosis'), findsOneWidget);
    },
  );

  testWidgets('low risk result uses reassuring wording', (t) async {
    await tall(t);
    final r = ScreeningResult.fromScreen({
      'task': 'chest',
      'prediction': {
        'label': 'NORMAL',
        'name': 'No pneumonia pattern detected',
        'confidence': 0.95,
      },
      'risk_level': 'low',
      'recommendation': 'No clear pattern.',
    });
    await t.pumpWidget(app(ResultScreen(result: r)));
    expect(find.text('Low concern'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  group('lab report screen', () {
    final report = <String, dynamic>{
      '_id': 'r1',
      'title': 'CBC December',
      'findings': [
        {
          'test': 'Hemoglobin',
          'value': 9.5,
          'unit': 'g/dL',
          'reference': [12, 15.5],
          'reference_source': 'typical adult range',
          'status': 'low',
          'urgent': false,
          'note': 'Below the usual range.',
        },
        {
          'test': 'Platelets',
          'value': 42,
          'unit': 'x10^3/uL',
          'reference': [150, 450],
          'reference_source': 'range printed on your report',
          'status': 'low',
          'urgent': true,
          'note': 'Low platelets.',
        },
        {
          'test': 'WBC',
          'value': 7.8,
          'unit': 'x10^3/uL',
          'reference': [4, 11],
          'reference_source': 'typical adult range',
          'status': 'normal',
          'urgent': false,
          'note': 'Within the usual range.',
        },
      ],
      'warnings': ['One or more values may need urgent medical attention.'],
    };

    testWidgets('lists every value with its status and flags urgent ones', (
      t,
    ) async {
      await tall(t);
      await t.pumpWidget(app(ReportScreen(report: report)));
      expect(find.text('CBC December'), findsOneWidget);
      expect(find.text('Hemoglobin'), findsOneWidget);
      expect(find.text('Low'), findsOneWidget);
      expect(find.text('Urgent'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      expect(find.textContaining('3 values read'), findsOneWidget);
      expect(find.textContaining('2 outside the usual range'), findsOneWidget);
      expect(find.textContaining('urgent medical attention'), findsOneWidget);
    });

    testWidgets('patients can ask for an AI explanation, doctors cannot', (
      t,
    ) async {
      await tall(t);
      await t.pumpWidget(app(ReportScreen(report: report)));
      expect(find.text('Explain this report with AI'), findsOneWidget);
      await t.pumpWidget(app(ReportScreen(report: report, canExplain: false)));
      await t.pump();
      expect(find.text('Explain this report with AI'), findsNothing);
    });

    testWidgets('a saved explanation is shown straight away', (t) async {
      await tall(t);
      await t.pumpWidget(
        app(
          ReportScreen(
            report: {...report, 'explanation': 'Your hemoglobin is low.'},
          ),
        ),
      );
      expect(
        find.text('Your hemoglobin is low.', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Explain this report with AI'), findsNothing);
    });
  });

  testWidgets('emergency numbers can be tapped and show their names', (
    t,
  ) async {
    await t.pumpWidget(
      app(
        const Scaffold(
          body: NationalNumbers(
            numbers: [
              {'name': 'Rescue 1122', 'number': '1122'},
              {'name': 'Edhi', 'number': '115'},
              {'name': 'Chhipa', 'number': '1020'},
            ],
          ),
        ),
      ),
    );
    expect(find.text('1122'), findsOneWidget);
    expect(find.text('115'), findsOneWidget);
    expect(find.text('1020'), findsOneWidget);
    expect(
      find.text('Rescue'),
      findsOneWidget,
      reason: 'the number is removed from the label',
    );
  });

  testWidgets('hospital card explains why it is recommended', (t) async {
    await tall(t);
    await t.pumpWidget(
      app(
        const Scaffold(
          body: SingleChildScrollView(
            child: HospitalCard(
              h: {
                'name': 'City Hospital',
                'city': 'Hyderabad',
                'distanceKm': 2.1,
                'hasEmergency': true,
                'beds': {'available': 15},
                'crowdLevel': 'low',
                'recommended': true,
                'reasons': ['2.1 km away', 'Emergency department available'],
                'phone': '0221234567',
                'mapsUrl': 'https://www.google.com/maps?q=25,68',
              },
            ),
          ),
        ),
      ),
    );
    expect(find.text('City Hospital'), findsOneWidget);
    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('Emergency open'), findsOneWidget);
    expect(find.text('Beds: 15'), findsOneWidget);
    expect(find.textContaining('Why: 2.1 km away'), findsOneWidget);
    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Directions'), findsOneWidget);
  });

  testWidgets('risk form refuses an empty submission', (t) async {
    await tall(t);
    await t.pumpWidget(app(const RiskScreen(kind: 'diabetes')));
    expect(find.text('Diabetes risk estimate'), findsOneWidget);
    await t.ensureVisible(find.text('Calculate my risk'));
    await t.tap(find.text('Calculate my risk'));
    await t.pump();
    expect(find.textContaining('at least a few fields'), findsOneWidget);
  });

  testWidgets(
    'doctor availability rows fit on a narrow phone (regression: right overflow)',
    (t) async {
      await tall(t, width: 320, height: 1400);
      final user = <String, dynamic>{
        'name': 'Dr. Test',
        'doctor': {
          'specialty': 'Dermatology',
          'availability': [
            {'day': 1, 'start': '16:00', 'end': '20:00', 'slotMinutes': 20},
            {'day': 3, 'start': '09:30', 'end': '13:45', 'slotMinutes': 45},
            {'day': 5, 'start': '10:00', 'end': '12:00', 'slotMinutes': 15},
          ],
        },
      };
      await t.pumpWidget(
        app(
          Scaffold(
            body: DoctorProfileTab(user: user, onUpdated: (_) {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Wednesday'),
        findsOneWidget,
        reason: 'long day names fit',
      );
      expect(find.text('From 16:00'), findsOneWidget);
      expect(find.text('To 20:00'), findsOneWidget);
      expect(
        t.takeException(),
        isNull,
        reason: 'a RenderFlex overflow would be reported here',
      );
    },
  );
}
