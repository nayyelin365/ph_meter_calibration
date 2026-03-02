import 'package:flutter_blue_plus/flutter_blue_plus.dart';

class PhDevice {
  final BluetoothDevice device;
  final int rssi;

  const PhDevice({required this.device, required this.rssi});

  String get name =>
      device.platformName.isNotEmpty ? device.platformName : 'Unknown Device';

  String get id => device.remoteId.str;
}
