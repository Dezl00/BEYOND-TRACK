import 'package:flutter/services.dart';

/// Opens the app's native iOS date wheel inside a draggable sheet.
class NativeWheelDatePicker {
  static const _channel = MethodChannel('native_liquid_tab_bar');

  static Future<String?> show({
    required DateTime initialDate,
    required DateTime firstDate,
    required DateTime lastDate,
    required bool arabic,
    required bool dark,
  }) => _channel.invokeMethod<String>('showWheelDatePicker', {
    'initialDate': _dateOnly(initialDate),
    'firstDate': _dateOnly(firstDate),
    'lastDate': _dateOnly(lastDate),
    'locale': arabic ? 'ar' : 'en',
    'dark': dark,
  });

  static String _dateOnly(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}
