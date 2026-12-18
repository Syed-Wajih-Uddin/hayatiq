import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../core/pick.dart';
import '../../widgets/common.dart';
import 'records_screen.dart';
import 'risk_screen.dart';
import 'report_screen.dart';
import 'result_screen.dart';

class ScreeningTab extends StatelessWidget {
  const ScreeningTab({super.key});

  Future<void> _screen(BuildContext context, String task) async {
    final file = await chooseImage(context);
    if (file == null || !context.mounted) return;
    final res = await withLoading<Map<String, dynamic>>(
      context,
      'Analysing your image… this can take up to 20 seconds.',
      () => Api.I.upload('/ai/screen/$task', file.path, mimeFor(file.path)),
    );
    if (res == null || !context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ResultScreen(result: ScreeningResult.fromScreen(res)),
      ),
    );
  }

  Future<void> _report(BuildContext context) async {
    final doc = await chooseReportFile(context);
    if (doc == null || !context.mounted) return;
    final res = await withLoading<Map<String, dynamic>>(
      context,
      'Reading your report…',
      () => Api.I.upload('/ai/reports', doc.path, doc.mime),
    );
    if (res == null || !context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReportScreen(report: res)),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget card(
      IconData icon,
      String title,
      String desc,
      String tip,
      VoidCallback onTap,
    ) => NavRow(icon: icon, title: title, subtitle: '$desc. $tip', onTap: onTap);

    return Scaffold(
      appBar: AppBar(title: const Text('Screening')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          const Text(
            'Upload an image and the AI shows what it found, where it looked and how soon to see a doctor.',
          ),
          const SectionTitle('Image screening'),
          RowGroup(
            children: [
              card(
                Icons.healing_outlined,
                'Skin lesion',
                'Moles, spots and skin changes',
                'Use a close-up photo taken in daylight.',
                () => _screen(context, 'skin'),
              ),
              card(
                Icons.air,
                'Chest X-ray',
                'Possible pneumonia pattern (trained on children’s X-rays)',
                'Use a clear photo of the film.',
                () => _screen(context, 'chest'),
              ),
              card(
                Icons.remove_red_eye_outlined,
                'Eye (retina)',
                'Diabetic retinopathy screening from a retinal photo',
                'Needs a retina image from an eye clinic.',
                () => _screen(context, 'eye'),
              ),
            ],
          ),
          const SectionTitle('Health risk estimates'),
          RowGroup(
            children: [
              card(
                Icons.bloodtype_outlined,
                'Diabetes risk',
                'Estimate your chance of diabetes from a few numbers',
                'Have your sugar, BMI and blood pressure ready.',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RiskScreen(kind: 'diabetes'),
                  ),
                ),
              ),
              card(
                Icons.monitor_heart_outlined,
                'Heart disease risk',
                'Estimate from ECG and stress-test results',
                'Have your ECG and stress-test report ready.',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RiskScreen(kind: 'heart'),
                  ),
                ),
              ),
            ],
          ),
          const SectionTitle('Lab reports'),
          RowGroup(
            children: [
              card(
                Icons.description_outlined,
                'Understand my lab report',
                'Upload a photo or PDF and read it in plain words',
                'PDF files work best.',
                () => _report(context),
              ),
            ],
          ),
          const SectionTitle('Records'),
          RowGroup(
            children: [
              card(
                Icons.timeline,
                'My health timeline',
                'Past screenings, reports, visits and requests',
                'Open any item again.',
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const RecordsScreen()),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Screening results are not a diagnosis. Always confirm with a doctor.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
