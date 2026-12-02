////
// [validators.dart] email, password, name, BD phone, DOB, 6-digit OTP, bKash/Nagad wallet ar card input validator gula
//
// registration, login, OTP ar payment form validate korar shared helper class
// sob form screen er common input validation rules (email, password, BD phone, OTP, card)
class Validators {
  Validators._();

  static const int minimumAge = 13;

  static String? email(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Email is required';
    if (!RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$').hasMatch(text)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? password(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Password is required';
    if (text.length < 8) return 'Use at least 8 characters';
    if (!RegExp(r'[A-Z]').hasMatch(text)) return 'Include an uppercase letter';
    if (!RegExp(r'[a-z]').hasMatch(text)) return 'Include a lowercase letter';
    if (!RegExp(r'[0-9]').hasMatch(text)) return 'Include a number';
    return null;
  }

  static String? confirmPassword(String? value, String original) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != original) return 'Passwords do not match';
    return null;
  }

  static String? name(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Name is required';
    if (text.length < 2) return 'Name is too short';
    if (!RegExp(r"^[\p{L}\s.'-]+$", unicode: true).hasMatch(text)) {
      return 'Name can only contain letters';
    }
    return null;
  }

  static String? phone(String? value) {
    final text = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (text.isEmpty) return 'Phone number is required';
    if (!RegExp(r'^\+?\d{10,15}$').hasMatch(text)) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  static String? dateOfBirth(DateTime? dob) {
    if (dob == null) return 'Date of birth is required';
    final today = DateTime.now();
    if (dob.isAfter(today)) return 'Date cannot be in the future';

    var age = today.year - dob.year;
    final hadBirthday = today.month > dob.month ||
        (today.month == dob.month && today.day >= dob.day);
    if (!hadBirthday) age--;

    if (age < minimumAge) return 'You must be at least $minimumAge years old';
    return null;
  }

  static String? otpCode(String? value) {
    final text = (value ?? '').trim();
    if (!RegExp(r'^\d{6}$').hasMatch(text)) return 'Enter the 6-digit code';
    return null;
  }

  // BD mobile wallet number check (bKash / Nagad / Rocket)
  static String? bdWalletNumber(String? value) {
    final text = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(text)) {
      return 'Enter a valid 11-digit number (e.g. 017XXXXXXXX)';
    }
    return null;
  }

  static String? cardNumber(String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^\d{16}$').hasMatch(digits)) {
      return 'Enter a valid 16-digit card number';
    }
    return null;
  }

  static String? cardExpiry(String? value) {
    final m = RegExp(r'^(0[1-9]|1[0-2])\/(\d{2})$').firstMatch((value ?? '').trim());
    if (m == null) return 'Use MM/YY format';
    final expiry = DateTime(2000 + int.parse(m.group(2)!), int.parse(m.group(1)!) + 1, 0, 23, 59);
    if (expiry.isBefore(DateTime.now())) return 'Card has expired';
    return null;
  }

  static String? cardCvv(String? value) {
    if (!RegExp(r'^\d{3,4}$').hasMatch((value ?? '').trim())) {
      return 'Enter 3 or 4 digits';
    }
    return null;
  }
}
