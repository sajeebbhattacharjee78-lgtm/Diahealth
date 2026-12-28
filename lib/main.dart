// DiaScreen — uncertainty-aware diabetes screening (single file, live API).
//
// Paste this whole file into lib/main.dart of a Flutter project and run.
// No extra packages needed. It calls the DiaScreen API hosted on Modal.
// For a release APK, add <uses-permission android:name="android.permission.INTERNET"/>
// to android/app/src/main/AndroidManifest.xml (debug runs already have it).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const DiaScreenApp());
}

class DiaScreenApp extends StatelessWidget {
  const DiaScreenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.light, // keep screenshots consistent
      home: const HomeScreen(),
    );
  }
}

class AppConfig {
  static const String apiBaseUrl = 'https://sajeeb-codes--diascreen-api.us-east.modal.run';

  /// 0.10 = 90% guaranteed coverage per class (the paper's operating point).
  static const double alpha = 0.10;

  /// Generous timeout: the first request after idle wakes the server (cold start).
  static const Duration requestTimeout = Duration(seconds: 40);
  static const String appName = 'DiaScreen';
}

// ===================== models/screening_input.dart =====================
enum Gender { male, female }

enum GlucoseUnit { mmolL, mgdL }

/// Everything the user enters on the form.
class ScreeningInput {
  final int age;
  final Gender gender;
  final double heightCm;
  final double weightKg;
  final int pulseRate;
  final int systolicBp;
  final int diastolicBp;

  /// Null when the user has no glucose reading (the API then uses the
  /// glucose-free pre-test model).
  final double? glucose;
  final GlucoseUnit glucoseUnit;

  final bool familyDiabetes;
  final bool hypertensive;
  final bool familyHypertension;
  final bool cardiovascularDisease;
  final bool stroke;

  const ScreeningInput({
    required this.age,
    required this.gender,
    required this.heightCm,
    required this.weightKg,
    required this.pulseRate,
    required this.systolicBp,
    required this.diastolicBp,
    required this.glucose,
    required this.glucoseUnit,
    required this.familyDiabetes,
    required this.hypertensive,
    required this.familyHypertension,
    required this.cardiovascularDisease,
    required this.stroke,
  });

  double get bmi => weightKg / ((heightCm / 100) * (heightCm / 100));

  /// Glucose in mmol/L, the unit the model was trained on.
  double? get glucoseMmolL {
    if (glucose == null) return null;
    return glucoseUnit == GlucoseUnit.mgdL ? glucose! / 18.0 : glucose;
  }

  /// JSON body for POST /predict. Units are converted here so the
  /// server never has to guess (height in metres, glucose in mmol/L).
  Map<String, dynamic> toJson({double? alpha}) {
    final body = <String, dynamic>{
      'age': age,
      'gender': gender == Gender.male ? 'Male' : 'Female',
      'pulse_rate': pulseRate,
      'systolic_bp': systolicBp,
      'diastolic_bp': diastolicBp,
      'height': double.parse((heightCm / 100).toStringAsFixed(3)),
      'weight': weightKg,
      'family_diabetes': familyDiabetes ? 1 : 0,
      'hypertensive': hypertensive ? 1 : 0,
      'family_hypertension': familyHypertension ? 1 : 0,
      'cardiovascular_disease': cardiovascularDisease ? 1 : 0,
      'stroke': stroke ? 1 : 0,
    };
    final g = glucoseMmolL;
    if (g != null) body['glucose'] = double.parse(g.toStringAsFixed(2));
    if (alpha != null) body['alpha'] = alpha;
    return body;
  }
}

// ===================== models/screening_result.dart =====================
/// The three app outcomes produced by the Mondrian conformal layer.
enum Decision { ruleOut, refer, flag }

class ScreeningResult {
  final Decision decision;
  final String message;
  final List<String> predictionSet;

  /// Raw model score. NOT a calibrated probability, so it is never shown
  /// to users as a "% chance" (see the paper's reliability analysis).
  final double riskScore;
  final String modelUsed; // "with_glucose" | "without_glucose"
  final double targetCoverage;
  final double? bmi;
  final String disclaimer;

  const ScreeningResult({
    required this.decision,
    required this.message,
    required this.predictionSet,
    required this.riskScore,
    required this.modelUsed,
    required this.targetCoverage,
    required this.bmi,
    required this.disclaimer,
  });

  bool get usedGlucose => modelUsed == 'with_glucose';

  factory ScreeningResult.fromJson(Map<String, dynamic> json) {
    final d = json['decision'] as String? ?? 'refer';
    return ScreeningResult(
      decision: d == 'rule_out'
          ? Decision.ruleOut
          : (d == 'flag' ? Decision.flag : Decision.refer),
      message: json['message'] as String? ?? '',
      predictionSet: (json['prediction_set'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      riskScore: (json['risk_score'] as num?)?.toDouble() ?? 0,
      modelUsed: json['model_used'] as String? ?? '',
      targetCoverage: (json['target_coverage'] as num?)?.toDouble() ?? 0.9,
      bmi: (json['bmi'] as num?)?.toDouble(),
      disclaimer: json['disclaimer'] as String? ??
          'Screening aid only, not a diagnosis.',
    );
  }
}

// ===================== Example patients (quick fill) =====================
class SamplePatient {
  final String label;
  final String description;
  final ScreeningInput input;
  const SamplePatient({required this.label, required this.description, required this.input});
}

const List<SamplePatient> samplePatients = [
  SamplePatient(
    label: 'Example A',
    description: 'Female, 35 y, BP 118/76, glucose 5.2',
    input: ScreeningInput(
      age: 35, gender: Gender.female, heightCm: 155, weightKg: 55,
      pulseRate: 76, systolicBp: 118, diastolicBp: 76,
      glucose: 5.2, glucoseUnit: GlucoseUnit.mmolL,
      familyDiabetes: false, hypertensive: false, familyHypertension: false,
      cardiovascularDisease: false, stroke: false,
    ),
  ),
  SamplePatient(
    label: 'Example B',
    description: 'Male, 45 y, BP 135/88, glucose 7.4, family history',
    input: ScreeningInput(
      age: 45, gender: Gender.male, heightCm: 168, weightKg: 74,
      pulseRate: 80, systolicBp: 135, diastolicBp: 88,
      glucose: 7.4, glucoseUnit: GlucoseUnit.mmolL,
      familyDiabetes: true, hypertensive: false, familyHypertension: false,
      cardiovascularDisease: false, stroke: false,
    ),
  ),
  SamplePatient(
    label: 'Example C',
    description: 'Male, 60 y, BP 165/100, glucose 14, hypertensive',
    input: ScreeningInput(
      age: 60, gender: Gender.male, heightCm: 160, weightKg: 80,
      pulseRate: 80, systolicBp: 165, diastolicBp: 100,
      glucose: 14, glucoseUnit: GlucoseUnit.mmolL,
      familyDiabetes: false, hypertensive: true, familyHypertension: false,
      cardiovascularDisease: false, stroke: false,
    ),
  ),
];

// ===================== services/screening_exception.dart =====================
class ScreeningException implements Exception {
  final String message;
  ScreeningException(this.message);
  @override
  String toString() => message;
}

// ===================== services/screening_service.dart =====================
/// Calls the hosted DiaScreen API (FastAPI on Modal).
class ScreeningService {
  Future<ScreeningResult> predict(ScreeningInput input) async {
    try {
      final res = await http
          .post(
        Uri.parse('${AppConfig.apiBaseUrl}/predict'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(input.toJson(alpha: AppConfig.alpha)),
      )
          .timeout(AppConfig.requestTimeout);

      if (res.statusCode == 200) {
        return ScreeningResult.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
      }
      if (res.statusCode == 422) {
        throw ScreeningException('Some values were not accepted. Please check the form.');
      }
      throw ScreeningException('Server error (${res.statusCode}). Please try again.');
    } on TimeoutException {
      throw ScreeningException('The server is taking too long. Please try again in a moment.');
    } on ScreeningException {
      rethrow;
    } on http.ClientException {
      throw ScreeningException('No internet connection, or the server cannot be reached.');
    } catch (e) {
      debugPrint('API error: $e');
      throw ScreeningException('Could not reach the server: $e');
    }
  }
}

// ===================== theme.dart =====================
const Color _seed = Color(0xFF1B64BE);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
    brightness == Brightness.light ? const Color(0xFFF6F7F9) : scheme.surface,
    cardTheme: CardTheme(
      elevation: 0,
      color: (brightness == Brightness.light ? Colors.white : scheme.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withOpacity(0.6)),
      ),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: (brightness == Brightness.light ? const Color(0xFFEFF1F5) : const Color(0xFF2A2D33)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
  );
}

/// Colours and wording for each of the three outcomes.
class DecisionStyle {
  final Color color;
  final Color background;
  final IconData icon;
  final String title;
  final String shortLabel;

  const DecisionStyle({
    required this.color,
    required this.background,
    required this.icon,
    required this.title,
    required this.shortLabel,
  });

  static DecisionStyle of(Decision d, Brightness b) {
    final dark = b == Brightness.dark;
    switch (d) {
      case Decision.ruleOut:
        return DecisionStyle(
          color: const Color(0xFF00936F),
          background: dark ? const Color(0xFF0F3B30) : const Color(0xFFDDF4EC),
          icon: Icons.check_circle_rounded,
          title: 'Low likelihood of diabetes',
          shortLabel: 'RULE OUT',
        );
      case Decision.refer:
        return DecisionStyle(
          color: const Color(0xFFD9601E),
          background: dark ? const Color(0xFF45240F) : const Color(0xFFFDE8DC),
          icon: Icons.science_rounded,
          title: 'Uncertain — please get tested',
          shortLabel: 'REFER',
        );
      case Decision.flag:
        return DecisionStyle(
          color: const Color(0xFFC93C3D),
          background: dark ? const Color(0xFF4A1717) : const Color(0xFFFBE3E3),
          icon: Icons.warning_rounded,
          title: 'High likelihood of diabetes',
          shortLabel: 'FLAG',
        );
    }
  }
}

// ===================== widgets/form_widgets.dart =====================
/// A titled card that groups related form fields.
class SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;
  final List<Widget> children;

  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Numeric text field with unit suffix and range validation.
class NumberField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String unit;
  final double min;
  final double max;
  final bool allowDecimal;
  final bool required;
  final ValueChanged<String>? onChanged;
  final String? Function(double value)? extraValidator;

  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    required this.unit,
    required this.min,
    required this.max,
    this.allowDecimal = false,
    this.required = true,
    this.onChanged,
    this.extraValidator,
  });

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: TextInputType.numberWithOptions(decimal: allowDecimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
            allowDecimal ? RegExp(r'^\d*\.?\d{0,2}') : RegExp(r'^\d*')),
      ],
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(labelText: label, suffixText: unit),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (text) {
        if (text == null || text.trim().isEmpty) {
          return required ? 'Required' : null;
        }
        final v = double.tryParse(text.trim());
        if (v == null) return 'Enter a number';
        if (v < min || v > max) return 'Enter ${_fmt(min)}–${_fmt(max)}';
        return extraValidator?.call(v);
      },
    );
  }
}

/// A switch row for yes/no history questions.
class YesNoTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const YesNoTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile.adaptive(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: onChanged,
    );
  }
}

// ===================== screens/home_screen.dart =====================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _api = ScreeningService();

  final _age = TextEditingController();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _pulse = TextEditingController();
  final _systolic = TextEditingController();
  final _diastolic = TextEditingController();
  final _glucose = TextEditingController();

  Gender _gender = Gender.male;
  bool _hasGlucose = true;
  GlucoseUnit _glucoseUnit = GlucoseUnit.mmolL;
  bool _familyDiabetes = false;
  bool _hypertensive = false;
  bool _familyHypertension = false;
  bool _cvd = false;
  bool _stroke = false;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_age, _height, _weight, _pulse, _systolic, _diastolic, _glucose]) {
      c.dispose();
    }
    super.dispose();
  }

  double? get _bmi {
    final h = double.tryParse(_height.text);
    final w = double.tryParse(_weight.text);
    if (h == null || w == null || h < 100 || h > 230 || w < 25 || w > 300) return null;
    return w / ((h / 100) * (h / 100));
  }

  void _reset() {
    _formKey.currentState?.reset();
    for (final c in [_age, _height, _weight, _pulse, _systolic, _diastolic, _glucose]) {
      c.clear();
    }
    setState(() {
      _gender = Gender.male;
      _hasGlucose = true;
      _glucoseUnit = GlucoseUnit.mmolL;
      _familyDiabetes = _hypertensive = _familyHypertension = _cvd = _stroke = false;
    });
  }

  void _loadSample(SamplePatient p) {
    final i = p.input;
    String n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
    setState(() {
      _age.text = '${i.age}';
      _gender = i.gender;
      _height.text = n(i.heightCm);
      _weight.text = n(i.weightKg);
      _pulse.text = '${i.pulseRate}';
      _systolic.text = '${i.systolicBp}';
      _diastolic.text = '${i.diastolicBp}';
      _hasGlucose = i.glucose != null;
      _glucoseUnit = i.glucoseUnit;
      _glucose.text = i.glucose == null ? '' : n(i.glucose!);
      _familyDiabetes = i.familyDiabetes;
      _hypertensive = i.hypertensive;
      _familyHypertension = i.familyHypertension;
      _cvd = i.cardiovascularDisease;
      _stroke = i.stroke;
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please correct the highlighted fields.')),
      );
      return;
    }
    debugPrint('Check my result pressed');
    final input = ScreeningInput(
      age: int.parse(_age.text),
      gender: _gender,
      heightCm: double.parse(_height.text),
      weightKg: double.parse(_weight.text),
      pulseRate: int.parse(_pulse.text),
      systolicBp: int.parse(_systolic.text),
      diastolicBp: int.parse(_diastolic.text),
      glucose: _hasGlucose ? double.parse(_glucose.text) : null,
      glucoseUnit: _glucoseUnit,
      familyDiabetes: _familyDiabetes,
      hypertensive: _hypertensive,
      familyHypertension: _familyHypertension,
      cardiovascularDisease: _cvd,
      stroke: _stroke,
    );

    setState(() => _loading = true);
    try {
      final result = await _api.predict(input);
      if (!mounted) return;
      final startNew = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => ResultScreen(input: input, result: result)),
      );
      if (startNew == true) _reset();
    } on ScreeningException catch (e) {
      if (!mounted) return;
      _showError(e.message);
    } catch (e, st) {
      debugPrint('Screening failed: $e\n$st');
      if (!mounted) return;
      _showError('Something went wrong: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String msg) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.cloud_off_rounded),
        title: const Text('Could not get a result'),
        content: Text(msg),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final bmi = _bmi;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.health_and_safety_rounded, color: scheme.primary),
            const SizedBox(width: 8),
            const Text(AppConfig.appName, style: TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        actions: [
          PopupMenuButton<SamplePatient>(
            tooltip: 'Fill an example patient',
            icon: const Icon(Icons.people_alt_rounded),
            onSelected: _loadSample,
            itemBuilder: (_) => [
              for (final p in samplePatients)
                PopupMenuItem(
                  value: p,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(p.label),
                    subtitle: Text(p.description),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
            children: [
              Text('Diabetes risk screening',
                  style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                'Enter the measurements below. The app tells you whether diabetes is '
                    'unlikely, likely, or uncertain — and when it is uncertain, it says so '
                    'and recommends a test instead of guessing.',
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),

              SectionCard(
                title: 'About you',
                icon: Icons.person_rounded,
                children: [
                  NumberField(controller: _age, label: 'Age', unit: 'years', min: 18, max: 100),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<Gender>(
                      segments: const [
                        ButtonSegment(value: Gender.male, label: Text('Male'), icon: Icon(Icons.male)),
                        ButtonSegment(value: Gender.female, label: Text('Female'), icon: Icon(Icons.female)),
                      ],
                      selected: {_gender},
                      onSelectionChanged: (s) => setState(() => _gender = s.first),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SectionCard(
                title: 'Body measurements',
                icon: Icons.straighten_rounded,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: NumberField(
                          controller: _height, label: 'Height', unit: 'cm',
                          min: 100, max: 230, allowDecimal: true,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NumberField(
                          controller: _weight, label: 'Weight', unit: 'kg',
                          min: 25, max: 300, allowDecimal: true,
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                  if (bmi != null) ...[
                    const SizedBox(height: 12),
                    _BmiChip(bmi: bmi),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              SectionCard(
                title: 'Vital signs',
                icon: Icons.monitor_heart_rounded,
                children: [
                  NumberField(controller: _pulse, label: 'Pulse rate', unit: 'bpm', min: 30, max: 220),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: NumberField(
                          controller: _systolic, label: 'Systolic BP', unit: 'mmHg',
                          min: 70, max: 260,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NumberField(
                          controller: _diastolic, label: 'Diastolic BP', unit: 'mmHg',
                          min: 40, max: 160,
                          extraValidator: (v) {
                            final s = double.tryParse(_systolic.text);
                            if (s != null && v >= s) return 'Must be below systolic';
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              SectionCard(
                title: 'Blood glucose',
                icon: Icons.bloodtype_rounded,
                subtitle: _hasGlucose
                    ? 'A random or fasting finger-prick reading.'
                    : 'No reading: the app will use its pre-test model, which refers more people for testing.',
                children: [
                  YesNoTile(
                    title: 'I have a glucose reading',
                    value: _hasGlucose,
                    onChanged: (v) => setState(() => _hasGlucose = v),
                  ),
                  if (_hasGlucose) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<GlucoseUnit>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: GlucoseUnit.mmolL, label: Text('mmol/L')),
                          ButtonSegment(value: GlucoseUnit.mgdL, label: Text('mg/dL')),
                        ],
                        selected: {_glucoseUnit},
                        onSelectionChanged: (s) => setState(() => _glucoseUnit = s.first),
                      ),
                    ),
                    const SizedBox(height: 12),
                    NumberField(
                      key: ValueKey(_glucoseUnit),
                      controller: _glucose,
                      label: 'Glucose',
                      unit: _glucoseUnit == GlucoseUnit.mmolL ? 'mmol/L' : 'mg/dL',
                      min: _glucoseUnit == GlucoseUnit.mmolL ? 2 : 36,
                      max: _glucoseUnit == GlucoseUnit.mmolL ? 40 : 720,
                      allowDecimal: true,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              SectionCard(
                title: 'Health history',
                icon: Icons.history_edu_rounded,
                children: [
                  YesNoTile(
                    title: 'Diabetes in the family',
                    subtitle: 'Parent or sibling',
                    value: _familyDiabetes,
                    onChanged: (v) => setState(() => _familyDiabetes = v),
                  ),
                  YesNoTile(
                    title: 'Diagnosed with high blood pressure',
                    value: _hypertensive,
                    onChanged: (v) => setState(() => _hypertensive = v),
                  ),
                  YesNoTile(
                    title: 'High blood pressure in the family',
                    value: _familyHypertension,
                    onChanged: (v) => setState(() => _familyHypertension = v),
                  ),
                  YesNoTile(
                    title: 'Heart disease',
                    value: _cvd,
                    onChanged: (v) => setState(() => _cvd = v),
                  ),
                  YesNoTile(
                    title: 'Previous stroke',
                    value: _stroke,
                    onChanged: (v) => setState(() => _stroke = v),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Screening aid only, not a diagnosis.',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: _loading ? null : _submit,
          icon: _loading
              ? const SizedBox(
              width: 20, height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4))
              : const Icon(Icons.analytics_rounded),
          label: Text(_loading ? 'Checking…' : 'Check my result'),
        ),
      ),
    );
  }
}

class _BmiChip extends StatelessWidget {
  final double bmi;
  const _BmiChip({required this.bmi});

  // WHO Asian cut-offs, commonly used in Bangladesh.
  String _label() {
    if (bmi < 18.5) return 'Underweight';
    if (bmi < 23) return 'Normal';
    if (bmi < 27.5) return 'Overweight';
    return 'Obese';
  }

  Color _color() {
    if (bmi < 18.5) return const Color(0xFF257DE0);
    if (bmi < 23) return const Color(0xFF00936F);
    if (bmi < 27.5) return const Color(0xFFD9601E);
    return const Color(0xFFC93C3D);
  }

  @override
  Widget build(BuildContext context) {
    final label = _label();
    final color = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.scale_rounded, size: 16, color: color),
          const SizedBox(width: 6),
          Text('BMI ${bmi.toStringAsFixed(1)} · $label',
              style: TextStyle(color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ===================== screens/result_screen.dart =====================
class ResultScreen extends StatelessWidget {
  final ScreeningInput input;
  final ScreeningResult result;

  const ResultScreen({super.key, required this.input, required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = theme.textTheme;
    final style = DecisionStyle.of(result.decision, theme.brightness);

    return Scaffold(
      appBar: AppBar(title: const Text('Your result')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            // ---- Main outcome card ----
            Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              decoration: BoxDecoration(
                color: style.background,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: style.color.withOpacity(0.5), width: 1.2),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: style.color.withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(style.icon, size: 44, color: style.color),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: style.color,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(style.shortLabel,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            fontSize: 12)),
                  ),
                  const SizedBox(height: 10),
                  Text(style.title,
                      textAlign: TextAlign.center,
                      style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(result.message,
                      textAlign: TextAlign.center,
                      style: text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ---- About this result ----
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('About this result',
                        style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    _InfoRow(
                      icon: Icons.bloodtype_rounded,
                      label: 'Model',
                      value: result.usedGlucose
                          ? 'With glucose reading'
                          : 'Pre-test model (no glucose)',
                    ),
                    _InfoRow(
                      icon: Icons.verified_user_rounded,
                      label: 'Screening level',
                      value: '${(result.targetCoverage * 100).round()}% guaranteed coverage',
                    ),
                    if (result.bmi != null)
                      _InfoRow(
                        icon: Icons.scale_rounded,
                        label: 'BMI',
                        value: result.bmi!.toStringAsFixed(1),
                      ),
                    _InfoRow(
                      icon: Icons.favorite_rounded,
                      label: 'Blood pressure',
                      value: '${input.systolicBp}/${input.diastolicBp} mmHg',
                    ),
                    const SizedBox(height: 4),
                    Text(
                      result.decision == Decision.refer
                          ? 'Both outcomes are still plausible for these measurements, so the '
                          'app recommends a laboratory test rather than guessing.'
                          : 'The screening level means that, across patients like those in the '
                          'study data, at least this share of people in each group is '
                          'classified correctly or referred.',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ---- Disclaimer ----
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEEF0F3),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${result.disclaimer} This tool was developed from Bangladeshi '
                          'screening data and does not replace a doctor\'s assessment.',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('New screening'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.of(context).pop(false),
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Edit measurements'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
          const SizedBox(width: 12),
          Text(value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}