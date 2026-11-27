import 'package:intl/intl.dart';

final _whole = NumberFormat('#,##0', 'en_US');
final _cents = NumberFormat('#,##0.00', 'en_US');
final _qty = NumberFormat('#,##0.###', 'en_US');
final _date = DateFormat('d MMM yyyy');
final _dayName = DateFormat('EEE d MMM yyyy');
final _month = DateFormat('MMMM yyyy');

/// Rs. 10,000 or Rs. 10,000.50
String rs(num v) {
  final neg = v < 0;
  final a = v.abs();
  final t = (a - a.roundToDouble()).abs() < 0.005 ? _whole.format(a.round()) : _cents.format(a);
  return '${neg ? '-' : ''}Rs. $t';
}

String qty(num v) => _qty.format(v);
String fDate(DateTime d) => _date.format(d);
String fDay(DateTime d) => _dayName.format(d);
String fMonth(DateTime d) => _month.format(d);
String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
String hmMin(int minutes) => '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

String title(String v) => v.isEmpty ? v : (v[0].toUpperCase() + v.substring(1)).replaceAll('_', ' ');

String? dateOrNull(dynamic v) {
  if (v == null || '$v'.isEmpty) return null;
  return fDate(DateTime.parse('$v'));
}
