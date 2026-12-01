import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../models/medical_history.dart';
import '../services/auth_service.dart';
import '../services/medical_history_store.dart';
import '../theme/app_theme.dart';
import '../utils/app_colors.dart';
import '../utils/bmi.dart';
import '../widgets/app_ui.dart';

// Orange - White BMI & Body Vitals screen (live preview + saves to MedicalHistoryStore & Firestore)
class BmiScreen extends StatefulWidget {
  const BmiScreen({super.key});

  @override
  State<BmiScreen> createState() => _BmiScreenState();
}

class _BmiScreenState extends State<BmiScreen> {
  late final TextEditingController _heightCtrl;
  late final TextEditingController _weightCtrl;
  BmiResult? _result;
  String? _error;
  bool _saving = false;
  bool _savedNow = false;

  @override
  void initState() {
    super.initState();
    final uid = authService.currentUser?.id;
    final existing = uid != null ? medicalHistoryStore.historyFor(uid, uid) : null;
    final initialH = existing?.heightCm;
    final initialW = existing?.weightKg;

    _heightCtrl = TextEditingController(
      text: initialH != null ? _cleanNum(initialH) : '170',
    );
    _weightCtrl = TextEditingController(
      text: initialW != null ? _cleanNum(initialW) : '68',
    );
    _preview(markUnsaved: false);
  }

  @override
  void dispose() {
    _heightCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  String _cleanNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  void _preview({bool markUnsaved = true}) {
    final h = double.tryParse(_heightCtrl.text.trim());
    final w = double.tryParse(_weightCtrl.text.trim());
    final err = validateHeightCm(h) ?? validateWeightKg(w);
    setState(() {
      _error = err;
      _result = err == null ? calculateBmi(heightCm: h!, weightKg: w!) : null;
      if (markUnsaved) _savedNow = false;
    });
  }

  Future<void> _saveBmi() async {
    final h = double.tryParse(_heightCtrl.text.trim());
    final w = double.tryParse(_weightCtrl.text.trim());
    final err = validateHeightCm(h) ?? validateWeightKg(w);
    if (err != null) {
      setState(() {
        _error = err;
        _result = null;
      });
      return;
    }

    final bmi = calculateBmi(heightCm: h!, weightKg: w!);
    setState(() {
      _error = null;
      _result = bmi;
      _saving = true;
    });

    final user = authService.currentUser;
    if (user != null) {
      final existing = medicalHistoryStore.historyFor(user.id, user.id);
      final updated = MedicalHistory(
        allergies: existing?.allergies ?? 'None known',
        conditions: existing?.conditions ?? 'None',
        surgeries: existing?.surgeries ?? 'None',
        currentMedicines: existing?.currentMedicines ?? 'None',
        bloodGroup: existing?.bloodGroup ?? '',
        emergencyContactName: existing?.emergencyContactName ?? '',
        emergencyContactRelationship: existing?.emergencyContactRelationship ?? '',
        emergencyContactPhone: existing?.emergencyContactPhone ?? '',
        heightCm: h,
        weightKg: w,
        updatedAt: DateTime.now(),
      );

      medicalHistoryStore.save(
        patientId: user.id,
        editorId: user.id,
        history: updated,
      );

      // Persist to Firestore users/{uid}.medicalHistory in live mode
      if (!kUseDemoMode && Firebase.apps.isNotEmpty) {
        try {
          await FirebaseFirestore.instance.collection('users').doc(user.id).set({
            'medicalHistory': {
              'allergies': updated.allergies,
              'conditions': updated.conditions,
              'surgeries': updated.surgeries,
              'currentMedicines': updated.currentMedicines,
              'bloodGroup': updated.bloodGroup,
              'emergencyContactName': updated.emergencyContactName,
              'emergencyContactRelationship': updated.emergencyContactRelationship,
              'emergencyContactPhone': updated.emergencyContactPhone,
              'heightCm': updated.heightCm,
              'weightKg': updated.weightKg,
              'updatedAt': Timestamp.fromDate(updated.updatedAt),
            },
          }, SetOptions(merge: true));
        } catch (e) {
          if (mounted) {
            setState(() => _saving = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Updated locally, cloud sync failed: $e')),
            );
          }
          return;
        }
      }
    }

    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = false;
      _savedNow = true;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'BMI ${bmi.value.toStringAsFixed(1)} (${bmi.categoryLabel}) saved to your profile.',
        ),
      ),
    );
  }

  String _tipFor(BmiCategory c) => switch (c) {
        BmiCategory.underweight =>
          'Below healthy range (18.5–24.9). Discuss balanced nutrition with your doctor.',
        BmiCategory.normal =>
          'Your BMI sits comfortably inside the healthy WHO adult range (18.5–24.9).',
        BmiCategory.overweight =>
          'Slightly above healthy range (25.0–29.9). Regular activity and diet guidance help.',
        BmiCategory.obese =>
          'Above 30.0. Schedule a general checkup for a personalized health plan.',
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

            const Text(
              'Your BMI Summary',
              style: TextStyle(fontSize: 14.5, color: kTextSub, fontWeight: FontWeight.w500),
            ),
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
                const Text(
                  'kg/m²',
                  style: TextStyle(fontSize: 16, color: kTextSub, fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                if (bmi != null)
                  StatusPill(label: bmi.categoryLabel, bg: kOrangeSoft, fg: kOrange),
              ],
            ),
            const SizedBox(height: 16),

            // Orange vertical capsule visualizer card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'BMI Range Scale',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kTextSub),
                        ),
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

            // Live-updating Height & Weight input cards
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Height (cm)',
                            style: TextStyle(fontSize: 12, color: kTextSub, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _heightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => _preview(),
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
                          const Text(
                            'Weight (kg)',
                            style: TextStyle(fontSize: 12, color: kTextSub, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _weightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            onChanged: (_) => _preview(),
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

            ElevatedButton.icon(
              onPressed: _saving ? null : _saveBmi,
              style: ElevatedButton.styleFrom(backgroundColor: kInkBlack),
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                    )
                  : Icon(
                      _savedNow ? CupertinoIcons.checkmark_alt_circle_fill : CupertinoIcons.checkmark_circle,
                      size: 19,
                    ),
              label: Text(_savedNow ? 'Saved to Profile' : 'Save BMI & Vitals'),
            ),

            if (bmi != null) ...[
              const SizedBox(height: 16),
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
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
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
