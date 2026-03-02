import 'package:flutter/material.dart';
import 'features/bluetooth/services/ble_service.dart';
import 'features/bluetooth/screens/scan_screen.dart';
import 'features/calibration/services/calibration_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PhMeterApp());
}

class PhMeterApp extends StatelessWidget {
  const PhMeterApp({super.key});

  @override
  Widget build(BuildContext context) {
    final calibrationService = CalibrationService();
    final bleService = BleService(calibrationService: calibrationService);

    return MaterialApp(
      title: 'pH Meter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1B2A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF00BFA5),
          secondary: Color(0xFF00BFA5),
          surface: Color(0xFF1A2F44),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0D1B2A),
          elevation: 0,
        ),
      ),
      home: ScanScreen(bleService: bleService),
    );
  }
}
