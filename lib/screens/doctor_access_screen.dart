import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/clinic_store.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';

// Black-Blue-White privacy access control screen
class DoctorAccessScreen extends StatefulWidget {
  final String patientId;
  const DoctorAccessScreen({super.key, required this.patientId});

  @override
  State<DoctorAccessScreen> createState() => _DoctorAccessScreenState();
}

class _DoctorAccessScreenState extends State<DoctorAccessScreen> {
  void _toggle(String doctorId, bool grant) {
    try {
      if (grant) {
        prescriptionStore.grantAccess(widget.patientId, doctorId);
      } else {
        prescriptionStore.revokeAccess(widget.patientId, doctorId);
      }
      setState(() {});
    } on PrescriptionException catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = prescriptionStore.eligibleDoctorIds(widget.patientId);

    return Scaffold(
      appBar: AppBar(title: const Text('Doctor Access')),
      body: ids.isEmpty
          ? const EmptyStateBox(
              icon: CupertinoIcons.shield_lefthalf_fill,
              title: 'No eligible doctors yet',
              subtitle: 'You can grant access to a doctor after they approve an appointment with you.',
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Doctors with access can view your medical history and update prescriptions. Revoke anytime.',
                  style: TextStyle(color: kTextSub, fontSize: 13.5),
                ),
                const SizedBox(height: 14),
                for (final id in ids)
                  Builder(builder: (_) {
                    final doc = clinicStore.doctorById(id);
                    final has = prescriptionStore.hasAccess(widget.patientId, id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: SwitchListTile.adaptive(
                          secondary: ProfileAvatar(
                            name: doc?.name ?? id,
                            photoPath: doc?.profilePhotoPath,
                            radius: 22,
                          ),
                          title: Text(doc?.name ?? id, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(has ? 'Access granted' : 'No access',
                              style: TextStyle(color: has ? kTextSuccess : kTextMuted)),
                          value: has,
                          activeTrackColor: kPrimaryBlue,
                          onChanged: (v) => _toggle(id, v),
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
