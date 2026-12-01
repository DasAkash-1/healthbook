import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/medical_history.dart';
import '../services/auth_service.dart';
import '../services/medical_history_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/bmi.dart';
import '../widgets/app_ui.dart';

// Orange - White BMI & Body Vitals screen (inspired by editorial vitals UI)
class BmiScreen extends StatefulWidget {
  const BmiScreen({super.key});

  @override
  State<BmiScreen> createState() => _BmiScreenState();
}

class _BmiScreenState extends State<BmiScreen> {
  final _heightCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  BmiResult? _result;
  String? _error;
  String? _notice;

  String get _patientId => authService.currentUser?.id ?? '';

  // The height and weight saved in the patient's medical history, if there is one.
  MedicalHistory? get _savedHistory {
    try {
      return medicalHistoryStore.historyFor(_patientId, _patientId);
    } on MedicalHistoryException {
      return null;
    }
  }

  // 170.0 shows as "170", 68.5 stays "68.5".
  String _numberText(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();

  @override
  void initState() {
    super.initState();
    // Start from the saved values, so this screen matches the home screen and the profile.
    final saved = _savedHistory;
    if (saved?.heightCm != null) _heightCtrl.text = _numberText(saved!.heightCm!);
    if (saved?.weightKg != null) _weightCtrl.text = _numberText(saved!.weightKg!);
    if (_heightCtrl.text.isNotEmpty && _weightCtrl.text.isNotEmpty) _calculate();
  }

  @override
  void dispose() {
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  // Works out the BMI. With [save] set, the new height and weight are also saved in
  // the medical history, which is where the home screen and the profile read them from.
  void _calculate({bool save = false}) {
    final h = double.tryParse(_heightCtrl.text.trim());
    final w = double.tryParse(_weightCtrl.text.trim());
    final err = validateHeightCm(h) ?? validateWeightKg(w);

    String? saveError;
    String? notice;
    if (err == null && save) {
      final saved = _savedHistory;
      if (saved == null) {
        // The history needs allergies filled in first, so there is nothing to save into yet.
        notice = 'Fill in your medical history to keep these values.';
      } else {
        try {
          medicalHistoryStore.save(
            patientId: _patientId,
            editorId: _patientId,
            history: saved.copyWith(heightCm: h, weightKg: w, updatedAt: DateTime.now()),
          );
          notice = 'Saved. Your home screen now shows this BMI.';
        } on MedicalHistoryException catch (e) {
          saveError = e.message;
        }
      }
    }

    setState(() {
      _error = err ?? saveError;
      _notice = notice;
      _result = err == null ? calculateBmi(heightCm: h!, weightKg: w!) : null;
    });
  }

  String _tipFor(BmiCategory c) => switch (c) {
        BmiCategory.underweight => 'Below healthy range (18.5–24.9). Discuss balanced nutrition with your doctor.',
        BmiCategory.normal => 'Your BMI sits comfortably inside the healthy WHO adult range (18.5–24.9).',
        BmiCategory.overweight => 'Slightly above healthy range (25.0–29.9). Regular activity and diet guidance help.',
        BmiCategory.obese => 'Above 30.0. Schedule a general checkup for a personalized health plan.',
      };

  @override
  Widget build(BuildContext context) {
    final bmi = _result;

    return Scaffold(
      backgroundColor: kWarmCanvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            // minimalist iOS top bar (<  Body Vitals)
            Row(
              children: [
                IosCircleButton(
                  icon: CupertinoIcons.chevron_back,
                  onTap: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    'Body Vitals & BMI',
                    textAlign: TextAlign.center,
                    style: AppTheme.display(fontSize: 19, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 42),
              ],
            ),
            const SizedBox(height: 18),

            // Big editorial readout (matching "95 bmp" style in orange-white reference)
            const Text('Your BMI Summary', style: TextStyle(fontSize: 14.5, color: kTextSub, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  bmi != null ? bmi.value.toStringAsFixed(1) : '--',
                  style: AppTheme.display(
                    fontSize: 52,
                    fontWeight: FontWeight.w700,
                    color: kTextDark,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(width: 8),
                const Text('kg/m²', style: TextStyle(fontSize: 16, color: kTextSub, fontWeight: FontWeight.w600)),
                const Spacer(),
                if (bmi != null)
                  StatusPill(label: bmi.categoryLabel, bg: kOrangeSoft, fg: kOrange),
              ],
            ),
            const SizedBox(height: 16),

            // Orange vertical capsule visualizer card (matching orange-white reference chart!)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('BMI Range Scale', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kTextSub)),
                        const Spacer(),
                        Text(
                          bmi != null ? '${bmi.value.toStringAsFixed(1)} idx' : 'Enter values',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: kTextDark),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 82,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _OrangeScalePainter(bmiValue: bmi?.value ?? 22.0),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('15', style: TextStyle(fontSize: 11.5, color: kTextMuted)),
                        Text('18.5', style: TextStyle(fontSize: 11.5, color: kTextMuted)),
                        Text('25', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: kTextDark)),
                        Text('30', style: TextStyle(fontSize: 11.5, color: kTextMuted)),
                        Text('38', style: TextStyle(fontSize: 11.5, color: kTextMuted)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // 2 crisp metric input cards side-by-side
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Height (cm)', style: TextStyle(fontSize: 12, color: kTextSub, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _heightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              fillColor: kWarmCanvas,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Weight (kg)', style: TextStyle(fontSize: 12, color: kTextSub, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _weightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              fillColor: kWarmCanvas,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kTextDanger, fontWeight: FontWeight.w700),
                ),
              ),

            if (_notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _notice!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kTextSub, fontWeight: FontWeight.w600),
                ),
              ),

            ElevatedButton(
              onPressed: () => _calculate(save: true),
              style: ElevatedButton.styleFrom(backgroundColor: kInkBlack),
              child: const Text('Update BMI'),
            ),

            if (bmi != null) ...[
              const SizedBox(height: 16),
              // Signature Orange rounded insight callout pill (from orange-white screen idea.jpeg!)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: kOrange,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    const Icon(CupertinoIcons.info_circle_fill, color: Colors.white, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _tipFor(bmi.category),
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// draws clean orange vertical capsule bars highlighting where the user's BMI sits
class _OrangeScalePainter extends CustomPainter {
  final double bmiValue;
  _OrangeScalePainter({required this.bmiValue});

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 22;
    final norm = ((bmiValue - 15) / 23).clamp(0.0, 1.0);
    final activeIdx = (norm * (bars - 1)).round();
    final step = size.width / bars;

    for (int i = 0; i < bars; i++) {
      final dist = (i - activeIdx).abs();
      final isFocus = dist <= 1;
      final hRatio = isFocus ? 0.92 : (0.35 + ((i * 7) % 5) * 0.11);
      final barH = size.height * hRatio;
      final top = (size.height - barH) * 0.5;
      final x = i * step + step * 0.28;
      final w = step * 0.44;

      final paint = Paint()
        ..color = isFocus
            ? kOrange
            : kOrange.withValues(alpha: dist <= 4 ? 0.55 : 0.24)
        ..style = PaintingStyle.fill;

      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, top, w, barH), const Radius.circular(6)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrangeScalePainter old) => old.bmiValue != bmiValue;
}
