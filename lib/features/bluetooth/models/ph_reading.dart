class PhReading {
  final double rawValue;
  final double calibratedValue;
  final double temperature;
  final DateTime timestamp;

  const PhReading({
    required this.rawValue,
    required this.calibratedValue,
    required this.temperature,
    required this.timestamp,
  });

  String get phCategory {
    if (calibratedValue < 4) return 'Strong Acid';
    if (calibratedValue < 6) return 'Weak Acid';
    if (calibratedValue < 6.5) return 'Slightly Acidic';
    if (calibratedValue <= 7.5) return 'Neutral';
    if (calibratedValue <= 9) return 'Slightly Alkaline';
    if (calibratedValue <= 11) return 'Weak Base';
    return 'Strong Base';
  }
}
