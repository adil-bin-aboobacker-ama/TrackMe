import 'package:intl/intl.dart';

/// Entry dates are stored as local wall-clock text, so an entry stays on the
/// same calendar day even if the phone's timezone changes.
class DateCodec {
  static final DateFormat _storage = DateFormat("yyyy-MM-dd'T'HH:mm:ss");
  static final DateFormat _display = DateFormat('dd-MM-yyyy');

  static String encode(DateTime d) => _storage.format(d);

  static DateTime decode(String s) => _storage.parseStrict(s);

  static String display(DateTime d) => _display.format(d);
}
