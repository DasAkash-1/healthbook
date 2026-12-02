////
// [formatters.dart] date, slot, BDT taka (৳), OTP countdown, email masking ar doctor name ("Dr." prefix, first name, A-Z sort key) helper
//
import '../models/app_models.dart';

// date ar time slot sundor kore format korar jonno helper gula
const List<String> _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String two(int n) => n.toString().padLeft(2, '0');

String formatDay(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String formatSlot(DateTime start) {
  final end = start.add(kSlotLength);
  return '${two(start.hour)}:${two(start.minute)} – '
      '${two(end.hour)}:${two(end.minute)}';
}

String formatDateTime(DateTime d) =>
    '${formatDay(d)} ${two(d.hour)}:${two(d.minute)}';

// BDT taka format kore, jemon 1200 -> "৳1,200"
String formatBdt(num amount) {
  final rounded = amount.round();
  final digits = rounded.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  return '${rounded < 0 ? '-৳' : '৳'}$buf';
}

// OTP resend timer format kore, jemon 65 -> "01:05"
String formatCountdown(int sec) {
  final s = sec < 0 ? 0 : sec;
  return '${two(s ~/ 60)}:${two(s % 60)}';
}

// email mask kore dekhanor jonno, jemon "akash@gmail.com" -> "ak***@gmail.com"
String maskEmail(String email) {
  final parts = email.trim().split('@');
  if (parts.length != 2 || parts[0].isEmpty) return email;
  final visible = parts[0].length <= 2 ? parts[0][0] : parts[0].substring(0, 2);
  return '$visible***@${parts[1]}';
}

////
// doctor name formatter (auto "Dr." prefix + quick circle strip er first name + A-Z sort key)
//
String formatDoctorName(String raw) {
  final clean = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.isEmpty) return '';
  final stripped = clean.replaceFirst(RegExp(r'^dr\.?\s+', caseSensitive: false), '');
  return stripped.isEmpty ? clean : 'Dr. $stripped';
}

String doctorFirstName(String name) {
  final stripped = name.trim().replaceFirst(RegExp(r'^dr\.?\s+', caseSensitive: false), '').trim();
  if (stripped.isEmpty) return name.trim();
  return stripped.split(RegExp(r'\s+')).first;
}

String doctorSortKey(String name) =>
    name.trim().replaceFirst(RegExp(r'^dr\.?\s+', caseSensitive: false), '').trim().toLowerCase();
//
