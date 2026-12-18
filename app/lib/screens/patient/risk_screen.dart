import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../widgets/ui.dart';
import '../../core/theme.dart';
import '../../core/api.dart';
import '../../state/auth_state.dart';
import '../../widgets/common.dart';

class _Field {
  final String key;
  final String label;
  final String? hint;
  final bool integer;
  final Map<int, String>? options; // when set, a dropdown is shown
  const _Field(
    this.key,
    this.label, {
    this.hint,
    this.integer = false,
    this.options,
  });
}

const _diabetesFields = [
  _Field('Age', 'Age (years)', integer: true),
  _Field('Pregnancies', 'Number of pregnancies', integer: true),
  _Field(
    'Glucose',
    'Blood sugar 2 hours after a glucose drink (mg/dL)',
    hint: 'A fasting or random sugar gives only an approximate result',
  ),
  _Field(
    'BloodPressure',
    'Diastolic blood pressure (mmHg)',
    hint: 'The lower number, e.g. 80',
  ),
  _Field(
    'BMI',
    'Body mass index (BMI)',
    hint: 'Weight in kg ÷ height in metres squared',
  ),
  _Field(
    'DiabetesPedigreeFunction',
    'Family history score',
    hint: 'Roughly 0.1 (none) to 2.5 (strong). Leave blank if unsure',
  ),
  _Field(
    'SkinThickness',
    'Triceps skin fold (mm)',
    hint: 'Leave blank if unknown',
  ),
  _Field('Insulin', '2-hour insulin (mu U/ml)', hint: 'Leave blank if unknown'),
];

const _heartFields = [
  _Field('age', 'Age (years)', integer: true),
  _Field('sex', 'Sex', options: {1: 'Male', 0: 'Female'}),
  _Field(
    'cp',
    'Chest pain type',
    options: {
      0: 'Typical angina',
      1: 'Atypical angina',
      2: 'Non-anginal pain',
      3: 'No chest pain',
    },
  ),
  _Field('trestbps', 'Resting blood pressure (mmHg)', hint: 'The upper number'),
  _Field('chol', 'Cholesterol (mg/dL)'),
  _Field(
    'fbs',
    'Fasting blood sugar above 120 mg/dL?',
    options: {1: 'Yes', 0: 'No'},
  ),
  _Field(
    'restecg',
    'Resting ECG result',
    options: {
      0: 'Normal',
      1: 'ST-T wave abnormality',
      2: 'Left ventricular hypertrophy',
    },
  ),
  _Field('thalach', 'Highest heart rate reached in a stress test'),
  _Field('exang', 'Chest pain during exercise?', options: {1: 'Yes', 0: 'No'}),
  _Field(
    'oldpeak',
    'ST depression in the stress ECG',
    hint: 'From your stress-test report',
  ),
  _Field(
    'slope',
    'Slope of the ST segment',
    options: {0: 'Upsloping', 1: 'Flat', 2: 'Downsloping'},
  ),
  _Field('ca', 'Major vessels coloured by fluoroscopy (0–4)', integer: true),
  _Field(
    'thal',
    'Thallium test',
    options: {1: 'Fixed defect', 2: 'Normal', 3: 'Reversible defect'},
  ),
];

class RiskScreen extends StatefulWidget {
  final String kind; // diabetes | heart
  const RiskScreen({super.key, required this.kind});
  @override
  State<RiskScreen> createState() => _RiskScreenState();
}

class _RiskScreenState extends State<RiskScreen> {
  late final List<_Field> _fields;
  final Map<String, TextEditingController> _ctl = {};
  final Map<String, int?> _pick = {};
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _fields = widget.kind == 'diabetes' ? _diabetesFields : _heartFields;
    for (final f in _fields) {
      if (f.options == null) _ctl[f.key] = TextEditingController();
    }
    final auth = context.read<AuthState>();
    final age = ageFromDob(auth.patient['dob']);
    final ageKey = widget.kind == 'diabetes' ? 'Age' : 'age';
    if (age != null) _ctl[ageKey]?.text = '$age';
    if (widget.kind == 'heart') {
      final g = auth.patient['gender'];
      if (g == 'male') _pick['sex'] = 1;
      if (g == 'female') _pick['sex'] = 0;
    }
  }

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    final body = <String, dynamic>{};
    for (final f in _fields) {
      if (f.options != null) {
        final v = _pick[f.key];
        if (v != null) body[f.key] = v;
      } else {
        final t = _ctl[f.key]!.text.trim();
        if (t.isEmpty) continue;
        final n = f.integer ? int.tryParse(t) : double.tryParse(t);
        if (n == null) {
          snack(context, 'Check the value for “${f.label}”', error: true);
          return;
        }
        body[f.key] = n;
      }
    }
    if (body.length < 2) {
      snack(
        context,
        'Fill in at least a few fields for a meaningful estimate',
        error: true,
      );
      return;
    }
    final r = await withLoading<Map<String, dynamic>>(
      context,
      'Calculating…',
      () => Api.I.post('/ai/risk/${widget.kind}', body),
    );
    if (r != null && mounted) {
      setState(() {
        _result = r;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isD = widget.kind == 'diabetes';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          isD ? 'Diabetes risk estimate' : 'Heart disease risk estimate',
        ),
      ),
      body: ListView(
        padding: pagePadding(context),
        children: [
          if (_result != null) ..._resultView(_result!),
          Notice(
            isD
                ? 'Based on a model trained on women aged 21+ (Pima dataset). Leave unknown fields blank. This is an educational estimate, not a diagnosis.'
                : 'This model needs results from ECG and stress tests. Leave anything you do not know blank. It is an educational estimate, not a clinical tool.',
            tone: Tone.caution,
          ),
          const SizedBox(height: 14),
          for (final f in _fields) ...[
            if (f.options != null)
              DropdownButtonFormField<int?>(
                isExpanded: true,
                initialValue: _pick[f.key],
                decoration: InputDecoration(labelText: f.label),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Not sure / skip'),
                  ),
                  for (final e in f.options!.entries)
                    DropdownMenuItem<int?>(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) {
                  setState(() {
                    _pick[f.key] = v;
                  });
                },
              )
            else
              TextField(
                controller: _ctl[f.key],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: f.label,
                  helperText: f.hint,
                  helperMaxLines: 2,
                ),
              ),
            const SizedBox(height: 12),
          ],
          BusyButton(
            label: _result == null ? 'Calculate my risk' : 'Recalculate',
            icon: Icons.calculate_outlined,
            onPressed: _submit,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  List<Widget> _resultView(Map<String, dynamic> r) {
    final level = '${r['risk_level']}';
    final p = ((r['risk_probability'] as num?) ?? 0).toDouble();
    final flags = (r['flags'] as List? ?? []).map((e) => '$e').toList();
    final notes = (r['notes'] as List? ?? []).map((e) => '$e').toList();
    final missing =
        (r['missing_inputs_filled_with_typical_values'] as List? ?? []).length;
    final info = Map<String, dynamic>.from((r['model_info'] ?? {}) as Map);
    final label =
        {
          'low': 'Low risk',
          'moderate': 'Moderate risk',
          'high': 'High risk',
        }[level] ??
        level;
    return [
      ResultBanner(
        title: label,
        subtitle: 'Estimated chance',
        figure: '${(p * 100).toStringAsFixed(0)}%',
        color: riskColor(level),
      ),
      if (missing > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            '$missing value(s) were left blank, so typical values were assumed. The estimate is less reliable.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (flags.isNotEmpty) ...[
        const SectionTitle('Things that raise risk'),
        for (final f in flags) DetailLine(Icons.arrow_upward, f),
      ],
      const SectionTitle('What to do next'),
      Panel(child: Text('${r['recommendation']}')),
      const SizedBox(height: 6),
      Text(
        'Model: ${info['algorithm'] ?? ''}, test AUC ${info['test_auc'] ?? ''}, trained on ${info['n_train'] ?? ''} records',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      for (final n in notes)
        Text(n, style: Theme.of(context).textTheme.bodySmall),
      const Divider(height: 32),
    ];
  }
}
