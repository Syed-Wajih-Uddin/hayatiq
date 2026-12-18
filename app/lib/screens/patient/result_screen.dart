import 'package:flutter/material.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../widgets/auth_image.dart';
import '../../widgets/common.dart';

double _num(dynamic v) => v is num ? v.toDouble() : 0.0;

/// One screening result, built either from a fresh upload or from a saved record.
class ScreeningResult {
  final String task, label, labelName, riskLevel, recommendation;
  final double confidence;
  final List<Map<String, dynamic>> probs;
  final List<String> warnings;
  final String? imageUrl, heatmapUrl;
  final Map<String, dynamic> keyMetric, model;

  ScreeningResult({
    required this.task,
    required this.label,
    required this.labelName,
    required this.riskLevel,
    required this.recommendation,
    required this.confidence,
    required this.probs,
    required this.warnings,
    required this.imageUrl,
    required this.heatmapUrl,
    required this.keyMetric,
    required this.model,
  });

  static List<Map<String, dynamic>> _list(dynamic v) => (v as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
  static Map<String, dynamic> _map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  /// Response of POST /ai/screen/:task
  factory ScreeningResult.fromScreen(Map<String, dynamic> m) {
    final p = _map(m['prediction']);
    return ScreeningResult(
      task: '${m['task']}',
      label: '${p['label']}',
      labelName: '${p['name']}',
      riskLevel: '${m['risk_level']}',
      recommendation: '${m['recommendation']}',
      confidence: _num(p['confidence']),
      probs: _list(m['probabilities']),
      warnings: (m['warnings'] as List? ?? []).map((e) => '$e').toList(),
      imageUrl: m['imageUrl'] as String?,
      heatmapUrl: m['heatmapUrl'] as String?,
      keyMetric: _map(m['key_metric']),
      model: _map(m['model']),
    );
  }

  /// A saved prediction from GET /ai/predictions/:id
  factory ScreeningResult.fromStored(Map<String, dynamic> m) => ScreeningResult(
    task: '${m['task']}',
    label: '${m['label']}',
    labelName: '${m['labelName']}',
    riskLevel: '${m['riskLevel']}',
    recommendation: '${m['recommendation'] ?? ''}',
    confidence: _num(m['confidence']),
    probs: _list(m['probabilities']),
    warnings: (m['warnings'] as List? ?? []).map((e) => '$e').toList(),
    imageUrl: m['imageUrl'] as String?,
    heatmapUrl: m['heatmapUrl'] as String?,
    keyMetric: _map(m['keyMetric']),
    model: _map(m['modelInfo']),
  );
}

const _titles = {
  'skin': 'Skin lesion screening',
  'chest': 'Chest X-ray screening',
  'eye': 'Eye (retina) screening',
};
const _metricNames = {
  'skin_cancer_concern_probability':
      'Chance this lesion needs specialist review',
  'pneumonia_pattern_probability': 'Chance of a pneumonia pattern',
  'referable_retinopathy_probability':
      'Chance of retinopathy needing an eye specialist',
};

class ResultScreen extends StatelessWidget {
  final ScreeningResult result;
  const ResultScreen({super.key, required this.result});

  @override
  Widget build(BuildContext context) {
    final r = result;
    final color = riskColor(r.riskLevel);
    final metric = r.keyMetric;
    final tm = Map<String, dynamic>.from(
      (r.model['test_metrics'] ?? {}) as Map,
    );
    final riskText =
        {
          'high': 'High concern',
          'medium': 'Medium concern',
          'low': 'Low concern',
        }[r.riskLevel] ??
        r.riskLevel;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_titles[r.task] ?? 'Result')),
      body: ListView(
        padding: pagePadding(context),
        children: [
          ResultBanner(
            title: riskText,
            subtitle: r.labelName,
            color: color,
            icon: r.riskLevel == 'low'
                ? Icons.check_circle_outline
                : Icons.warning_amber_rounded,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    AuthImage(r.imageUrl, height: 170),
                    const SizedBox(height: 4),
                    const Text('Your image', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    AuthImage(r.heatmapUrl, height: 170),
                    const SizedBox(height: 4),
                    const Text(
                      'Where the AI looked',
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Warm colours (red/yellow) show the areas that influenced the AI most. This explains the result; it is not a diagnosis.',
            style: theme.textTheme.bodySmall,
          ),
          for (final w in r.warnings)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Notice(w, tone: Tone.caution),
            ),
          const SectionTitle('What the AI found'),
          Text(
            '${r.labelName}: ${(r.confidence * 100).toStringAsFixed(0)}% confidence',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: r.confidence.clamp(0.0, 1.0),
            minHeight: 8,
            borderRadius: BorderRadius.circular(6),
          ),
          if (metric.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '${_metricNames[metric['name']] ?? metric['name']}: ${(_num(metric['value']) * 100).toStringAsFixed(0)}%',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
          const SectionTitle('All possibilities'),
          for (final p in r.probs.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('${p['name']}')),
                      Text(
                        '${(_num(p['probability']) * 100).toStringAsFixed(1)}%',
                      ),
                    ],
                  ),
                  LinearProgressIndicator(
                    value: _num(p['probability']).clamp(0.0, 1.0),
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ],
              ),
            ),
          const SectionTitle('What to do next'),
          Panel(child: Text(r.recommendation)),
          const SectionTitle('About this AI model'),
          Text(
            '${r.model['arch'] ?? ''}, trained on ${r.model['dataset'] ?? 'public medical data'}'
            '${tm.isEmpty ? '' : ', test accuracy ${(_num(tm['accuracy']) * 100).toStringAsFixed(0)}%, AUC ${_num(tm['auc_macro_ovr']).toStringAsFixed(2)}'}',
            style: theme.textTheme.bodySmall,
          ),
          if (r.model['note'] != null)
            Text('${r.model['note']}', style: theme.textTheme.bodySmall),
          const SizedBox(height: 14),
          Text(
            'HayatIQ gives AI-generated screening information, not a medical diagnosis. Please consult a qualified doctor. In an emergency call 1122.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
