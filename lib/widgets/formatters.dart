import 'package:intl/intl.dart';

class Formatters {
  static final NumberFormat _mxn = NumberFormat.currency(
    locale: 'es_MX',
    symbol: '\$',
    decimalDigits: 2,
  );

  static final NumberFormat _compactMxn = NumberFormat.compactCurrency(
    locale: 'es_MX',
    symbol: '\$',
    decimalDigits: 1,
  );

  static String mxn(double value) => _mxn.format(value);

  static final RegExp _currencyPattern = RegExp(
    r'[+-]?\$\s*[+-]?\d[\d,]*(?:\.\d+)?',
  );

  static String mxnMaybeHidden(double value, bool hidden) =>
      hidden ? '••••••' : _mxn.format(value);

  static String maskAmounts(String text, bool hidden) =>
      hidden ? text.replaceAll(_currencyPattern, '••••••') : text;

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String compactMxn(double value) => _compactMxn.format(value);

  static String shortDate(DateTime date) {
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String monthYear(DateTime date) {
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }
}
