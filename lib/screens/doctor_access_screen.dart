////
// [doctor_access_screen.dart] patient er privacy control screen — approved doctor der medical records access ON/OFF kore (Firestore arrayUnion/arrayRemove)
//
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../services/clinic_store.dart';
import '../services/clinical_sync_service.dart';
import '../services/prescription_store.dart';
import '../utils/app_colors.dart';
import '../widgets/app_ui.dart';

// Black-Blue-White privacy access control screen (auto-syncs latest approved visits from Firestore)
class DoctorAccessScreen extends StatefulWidget {
  final String patientId;
  const DoctorAccessScreen({super.key, required this.patientId});

  @override
  State<DoctorAccessScreen> createState() => _DoctorAccessScreenState();
}

class _DoctorAccessScreenState extends State<DoctorAccessScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  Future<void> _sync() async {
    await Future.wait([
      clinicStore.loadDoctors(),
      clinicStore.loadAppointmentsForUser(widget.patientId, isDoctor: false),
      clinicalSyncService.loadForPatient(widget.patientId),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  // switch toggle korle atomic arrayUnion/arrayRemove diye doctor er record access ON/OFF kore
  Future<void> _toggle(String doctorId, bool grant) async {
    try {
      if (grant) {
        prescriptionStore.grantAccess(widget.patientId, doctorId);
      } else {
        prescriptionStore.revokeAccess(widget.patientId, doctorId);
      }
      setState(() {});
      final err = await clinicalSyncService.setDoctorAccessInCloud(widget.patientId, doctorId, grant: grant);
      if (!mounted) return;
      final name = clinicStore.doctorById(doctorId)?.name ?? 'Doctor';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ??
              (grant
                  ? '$name can now view your medical history & prescribe medicines.'
                  : 'Revoked record access for $name.')),
        ),
      );
    } on PrescriptionException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ids = prescriptionStore.eligibleDoctorIds(widget.patientId);

    return Scaffold(
      appBar: AppBar(title: const Text('Doctor Access')),
      body: _loading && ids.isEmpty
          ? const Center(child: CircularProgressIndicator(color: kPrimaryBlue))
          : RefreshIndicator(
              color: kPrimaryBlue,
              onRefresh: _sync,
              child: ids.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        EmptyStateBox(
                          icon: CupertinoIcons.shield_lefthalf_fill,
                          title: 'No eligible doctors yet',
                          subtitle: 'You can grant access to a doctor after they approve an appointment with you.',
                        ),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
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
            ),
    );
  }
}
