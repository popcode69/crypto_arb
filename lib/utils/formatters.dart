import 'package:intl/intl.dart';

class Formatters {
  static final NumberFormat currencyFormatter = NumberFormat.currency(
    symbol: '\$',
    decimalDigits: 2,
  );

  static final NumberFormat currencyDetailedFormatter = NumberFormat.currency(
    symbol: '\$',
    decimalDigits: 4,
  );

  static final NumberFormat percentageFormatter = NumberFormat.decimalPattern()
    ..maximumFractionDigits = 2
    ..minimumFractionDigits = 2;

  static String formatPrice(double price) {
    if (price < 1.0) {
      return currencyDetailedFormatter.format(price);
    }
    return currencyFormatter.format(price);
  }

  static String formatPercentage(double percent) {
    String formatted = percentageFormatter.format(percent);
    return percent > 0 ? '+$formatted%' : '$formatted%';
  }
}
