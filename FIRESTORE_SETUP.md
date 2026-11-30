# Healthbook v3 — UI System, Demo Mode & Firebase Spark Setup

## 1. Run Immediately in Demo Mode (Default)
`lib/services/auth_service.dart` starts with `const bool kUseDemoMode = true;`, and all 4 seeded doctors come pre-loaded with studio portraits in `assets/doctors/`.

```bash
flutter clean
flutter pub get
flutter test
flutter run
```
On the Login screen, tap **Patient** or **Doctor** under **Quick Demo Login**.

---

## 2. Three Intentional Page Color Profiles
- **Black – Blue – White** (`#0D1117`, `#1A64F6`, `#F4F6FA`, `#FFFFFF`): Onboarding, Patient Home, Doctor Directory, Doctor Profile, Appointments, Privacy Access.
- **Dark Indigo – White** (`#131A3C`, `#1E295E`, `#FFFFFF`): Login, Registration, Email OTP, Doctor Portal, Payment Checkout & Receipts.
- **Orange – White** (`#F26522`, `#F7F6F3`, `#FFFFFF`): Health Records tab, BMI & Body Vitals, Prescriptions, Test Results, Checkup Reports, Medical History.

All icons use crisp Apple iOS `CupertinoIcons` without solid colored background boxes.

---

## 3. Switch to Live Firebase & Firestore (Free Spark Plan)
1. Set `const bool kUseDemoMode = false;` in `lib/services/auth_service.dart`.
2. In Firebase Console → **Firestore Database → Rules**, publish:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
    match /doctors/{doctorId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && request.auth.uid == doctorId;
    }
    match /email_otps/{email} {
      allow read, write: if true;
    }
    match /payments/{paymentId} {
      allow read: if request.auth != null &&
        (resource.data.patientId == request.auth.uid ||
         resource.data.doctorId == request.auth.uid);
      allow create: if request.auth != null &&
        request.resource.data.patientId == request.auth.uid;
      allow update: if request.auth != null &&
        (resource.data.patientId == request.auth.uid ||
         resource.data.doctorId == request.auth.uid);
    }
  }
}
```

3. For live Email OTP inbox delivery via EmailJS (200 free emails/mo), replace the 3 placeholder IDs in `lib/services/email_otp_service.dart`. Until then, debug builds show a 1-tap **Debug OTP** auto-fill banner.
