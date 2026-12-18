import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hayatiq/core/theme.dart';
import 'package:hayatiq/screens/auth/login_screen.dart';
import 'package:hayatiq/screens/patient/screening_tab.dart';
import 'package:hayatiq/state/auth_state.dart';
import 'package:hayatiq/widgets/common.dart';
import 'package:hayatiq/widgets/emergency_widgets.dart';
import 'package:hayatiq/widgets/ui.dart';
import 'package:provider/provider.dart';

/// A small phone with the system text size turned up.
Future<void> pumpSmall(WidgetTester t, Widget child) async {
  await t.binding.setSurfaceSize(const Size(320, 640));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    ChangeNotifierProvider<AuthState>(
      create: (_) => AuthState(),
      child: MaterialApp(
        theme: buildTheme(),
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: w!,
        ),
        home: child,
      ),
    ),
  );
  await t.pump();
}

void main() {
  test('no emojis or pictogram characters in the app source', () {
    final symbols = RegExp(
      '[\\u{1F000}-\\u{1FAFF}\\u{2190}-\\u{21FF}\\u{25A0}-\\u{27BF}\\u{2B00}-\\u{2BFF}]',
      unicode: true,
    );
    final bad = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            symbols.hasMatch(f.readAsStringSync()))
          f.path,
    ];
    expect(bad, isEmpty);
  });

  test('emojis are removed from server and AI text, Urdu is kept', () {
    expect(cleanText('Verified \u{2705}'), 'Verified');
    expect(cleanText('\u{1F6A8} Blood needed'), 'Blood needed');
    expect(cleanText('بخار ہے'), 'بخار ہے');
  });

  test('initials skip the Dr title', () {
    expect(PersonAvatar.initials('Dr. Ayesha Khan'), 'AK');
    expect(PersonAvatar.initials('Ali'), 'A');
    expect(PersonAvatar.initials(''), '?');
  });

  testWidgets('sign-in fits a small phone with large text', (t) async {
    await pumpSmall(t, const LoginScreen());
    expect(find.text('Welcome to HayatIQ'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('screening fits a small phone with large text', (t) async {
    await pumpSmall(t, const ScreeningTab());
    expect(find.text('Skin lesion'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('shared components fit a small phone with large text', (t) async {
    await pumpSmall(
      t,
      Scaffold(
        body: ListView(
          children: [
            const Notice('A long notice that wraps.', title: 'Title'),
            const ResultBanner(
              title: 'Moderate risk',
              subtitle: 'Estimated chance',
              figure: '100%',
              color: AppColors.caution,
            ),
            const Stars(4),
            statusChip('pending'),
            const AmbulanceTile(
              a: {
                'name': 'Edhi Ambulance Service Hyderabad',
                'distanceKm': 2.4,
                'provider': 'Edhi Foundation',
                'phone': '115',
              },
            ),
          ],
        ),
      ),
    );
    expect(t.takeException(), isNull);
  });
}
