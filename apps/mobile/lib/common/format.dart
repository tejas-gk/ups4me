import 'package:intl/intl.dart';

/// Single source of truth for money/date formatting — replaces the ~22 private
/// `_money` and ~18 `_df`/`_dateTimeFmt` declarations scattered across screens.
final NumberFormat _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final DateFormat _date = DateFormat('d MMM yyyy');
final DateFormat _dateTime = DateFormat('d MMM yyyy, h:mm a');

/// ₹1,23,456 (no paise).
String formatMoney(num? v) => _inr.format(v ?? 0);

/// Compact ₹ for chart axes/labels — ₹6.8L, ₹1.2Cr.
String formatMoneyCompact(num v) {
  if (v >= 10000000) return '₹${(v / 10000000).toStringAsFixed(1).replaceAll('.0', '')}Cr';
  if (v >= 100000) return '₹${(v / 100000).toStringAsFixed(1).replaceAll('.0', '')}L';
  if (v >= 1000) return '₹${(v / 1000).toStringAsFixed(1).replaceAll('.0', '')}k';
  return '₹${v.round()}';
}

/// 8 Aug 2026 (renders in local time).
String formatDate(DateTime? d) => d == null ? '—' : _date.format(d.toLocal());

/// 8 Aug 2026, 3:30 PM (renders in local time).
String formatDateTime(DateTime? d) => d == null ? '—' : _dateTime.format(d.toLocal());

final DateFormat _short = DateFormat('d MMM');
final DateFormat _shortYear = DateFormat('d MMM yy');
final DateFormat _shortTime = DateFormat('d MMM, h:mm a');

/// "8 Aug" this year, "8 Aug 25" otherwise — for dense list cards.
String formatShortDate(DateTime? d) {
  if (d == null) return '—';
  final l = d.toLocal();
  return (l.year == DateTime.now().year ? _short : _shortYear).format(l);
}

/// "8 Aug, 3:30 PM" — a slot or visit time on a list card.
String formatShortDateTime(DateTime? d) => d == null ? '—' : _shortTime.format(d.toLocal());

/// "today" / "tomorrow" / "yesterday" / "3 days overdue" / "8 Aug" for a due date.
String formatDue(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final l = d.toLocal();
  final days = DateTime(l.year, l.month, l.day).difference(today).inDays;
  if (days == 0) return 'today';
  if (days == 1) return 'tomorrow';
  if (days == -1) return 'yesterday';
  if (days < 0) return '${-days} days overdue';
  return formatShortDate(d);
}
