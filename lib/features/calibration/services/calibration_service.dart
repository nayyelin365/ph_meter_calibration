import '../models/calibration_point.dart';

/// Two-point or three-point linear calibration for pH electrodes.
///
/// The electrode's raw reading is linearly mapped to corrected pH
/// using the calibration points collected from known buffer solutions.
class CalibrationService {
  final List<CalibrationPoint> _points = [];

  List<CalibrationPoint> get points => List.unmodifiable(_points);

  bool get isCalibrated => _points.isNotEmpty;

  void addPoint(CalibrationPoint point) {
    // Remove existing point for same buffer
    _points.removeWhere((p) => p.bufferPh == point.bufferPh);
    _points.add(point);
    _points.sort((a, b) => a.bufferPh.compareTo(b.bufferPh));
  }

  void clear() => _points.clear();

  /// Apply calibration correction to a raw reading.
  /// Falls back to identity if no calibration points exist.
  double applyCorrectedPh(double rawPh) {
    if (_points.isEmpty) return rawPh;
    if (_points.length == 1) {
      // Single-point: offset correction
      final offset = _points[0].bufferPh - _points[0].rawVoltageOrReading;
      return (rawPh + offset).clamp(0.0, 14.0);
    }

    // Multi-point: piecewise linear interpolation
    if (rawPh <= _points.first.rawVoltageOrReading) {
      return _linearInterp(_points[0], _points[1], rawPh);
    }
    if (rawPh >= _points.last.rawVoltageOrReading) {
      final n = _points.length;
      return _linearInterp(_points[n - 2], _points[n - 1], rawPh);
    }

    for (int i = 0; i < _points.length - 1; i++) {
      final lo = _points[i];
      final hi = _points[i + 1];
      if (rawPh >= lo.rawVoltageOrReading && rawPh <= hi.rawVoltageOrReading) {
        return _linearInterp(lo, hi, rawPh).clamp(0.0, 14.0);
      }
    }

    return rawPh.clamp(0.0, 14.0);
  }

  double _linearInterp(CalibrationPoint lo, CalibrationPoint hi, double raw) {
    final rawRange = hi.rawVoltageOrReading - lo.rawVoltageOrReading;
    if (rawRange == 0) return lo.bufferPh;
    final t = (raw - lo.rawVoltageOrReading) / rawRange;
    return lo.bufferPh + t * (hi.bufferPh - lo.bufferPh);
  }

  /// Slope in pH units per raw unit (indicates electrode health).
  /// Healthy electrode: near 1.0 for two-point with same-scale raw values.
  double? get slopePercent {
    if (_points.length < 2) return null;
    final rawRange =
        _points.last.rawVoltageOrReading - _points.first.rawVoltageOrReading;
    final phRange = _points.last.bufferPh - _points.first.bufferPh;
    if (rawRange == 0) return null;
    return (phRange / rawRange) * 100.0;
  }
}
