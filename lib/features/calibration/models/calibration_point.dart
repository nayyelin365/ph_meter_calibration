class CalibrationPoint {
  final double bufferPh;
  final double rawVoltageOrReading;
  final DateTime timestamp;

  const CalibrationPoint({
    required this.bufferPh,
    required this.rawVoltageOrReading,
    required this.timestamp,
  });
}

/// Standard pH buffer solutions
class PhBuffer {
  static const List<double> values = [4.01, 7.00, 10.01];

  static String label(double ph) {
    if (ph == 4.01) return 'pH 4.01 (Acid)';
    if (ph == 7.00) return 'pH 7.00 (Neutral)';
    if (ph == 10.01) return 'pH 10.01 (Base)';
    return 'pH $ph';
  }
}
