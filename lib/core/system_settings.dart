import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android: whether battery optimisation may hold back the background
/// check, and a shortcut to the app's system settings (Battery →
/// Unrestricted). No permission needed. Elsewhere: nothing to do.
class SystemSettings {
  const SystemSettings();

  static const _channel = MethodChannel('dreg/system');

  bool get available => !kIsWeb && Platform.isAndroid;

  /// null when unknown or not Android.
  Future<bool?> batteryOptimized() async {
    if (!available) return null;
    try {
      return await _channel.invokeMethod<bool>('batteryOptimized');
    } on Object {
      return null;
    }
  }

  Future<void> openAppSettings() async {
    if (!available) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on Object {
      // Nothing to open.
    }
  }
}
