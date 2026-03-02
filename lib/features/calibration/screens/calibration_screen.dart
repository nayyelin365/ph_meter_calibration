import 'dart:async';
import 'package:flutter/material.dart';
import '../models/calibration_point.dart';
import '../services/calibration_service.dart';
import '../../bluetooth/models/ph_reading.dart';
import '../../bluetooth/services/ble_service.dart';

class CalibrationScreen extends StatefulWidget {
  final BleService bleService;
  final CalibrationService calibrationService;

  const CalibrationScreen({
    super.key,
    required this.bleService,
    required this.calibrationService,
  });

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  double? _liveRaw;
  StreamSubscription<PhReading>? _readingSub;
  StreamSubscription<List<int>>? _rawBytesSub;
  bool _isStabilizing = false;
  final List<double> _stabBuffer = [];
  double? _stableValue;
  String _lastRawHex = '---';

  double _selectedBuffer = 7.00;

  @override
  void initState() {
    super.initState();
    _readingSub = widget.bleService.readings.listen(_onReading);
    _rawBytesSub = widget.bleService.rawBytes.listen(_onRawBytes);
  }

  void _onRawBytes(List<int> data) {
    if (!mounted) return;
    final hex =
        data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    setState(() => _lastRawHex = hex);
  }

  void _onReading(PhReading r) {
    if (!mounted) return;
    setState(() => _liveRaw = r.rawValue);

    if (_isStabilizing) {
      _stabBuffer.add(r.rawValue);
      if (_stabBuffer.length >= 5) {
        final avg = _stabBuffer.reduce((a, b) => a + b) / _stabBuffer.length;
        final variance = _stabBuffer
            .map((v) => (v - avg) * (v - avg))
            .reduce((a, b) => a + b) / _stabBuffer.length;
        if (variance < 0.005) {
          setState(() {
            _stableValue = avg;
            _isStabilizing = false;
          });
          _stabBuffer.clear();
        } else if (_stabBuffer.length > 20) {
          // Timeout — use average anyway
          setState(() {
            _stableValue = avg;
            _isStabilizing = false;
          });
          _stabBuffer.clear();
        }
      }
    }
  }

  void _startStabilization() {
    setState(() {
      _isStabilizing = true;
      _stableValue = null;
      _stabBuffer.clear();
    });
  }

  void _acceptCalibrationPoint() {
    if (_stableValue == null) return;
    widget.calibrationService.addPoint(CalibrationPoint(
      bufferPh: _selectedBuffer,
      rawVoltageOrReading: _stableValue!,
      timestamp: DateTime.now(),
    ));
    setState(() => _stableValue = null);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: const Color(0xFF00BFA5),
      content: Text(
        'Calibration point added: pH $_selectedBuffer = ${_stableValue?.toStringAsFixed(3)}',
        style: const TextStyle(color: Colors.black),
      ),
    ));
  }

  @override
  void dispose() {
    _readingSub?.cancel();
    _rawBytesSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calPoints = widget.calibrationService.points;
    final slope = widget.calibrationService.slopePercent;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1B2A),
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Calibration',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          if (calPoints.isNotEmpty)
            TextButton(
              onPressed: () {
                widget.calibrationService.clear();
                setState(() {});
              },
              child: const Text('Reset',
                  style: TextStyle(color: Colors.red, fontSize: 13)),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLiveReading(),
            const SizedBox(height: 12),
            _buildRawBytesDebug(),
            const SizedBox(height: 20),
            _buildBufferSelector(),
            const SizedBox(height: 20),
            _buildStabilizationPanel(),
            const SizedBox(height: 24),
            _buildCalibrationPoints(calPoints),
            if (slope != null) ...[
              const SizedBox(height: 16),
              _buildSlopeCard(slope),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLiveReading() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Text(
            'Live Raw Reading',
            style: TextStyle(color: Colors.grey[400], fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            _liveRaw != null ? _liveRaw!.toStringAsFixed(3) : '---',
            style: const TextStyle(
                color: Color(0xFF00BFA5),
                fontSize: 52,
                fontWeight: FontWeight.bold),
          ),
          Text(
            'pH (uncalibrated)',
            style: TextStyle(color: Colors.grey[500], fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildRawBytesDebug() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1B2A),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.bug_report, color: Colors.grey, size: 14),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Raw BLE bytes (last packet)',
                  style: TextStyle(color: Colors.grey, fontSize: 11),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  _lastRawHex,
                  style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 11,
                    fontFamily: 'monospace',
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBufferSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Buffer Solution',
          style: TextStyle(
              color: Colors.grey[400],
              fontSize: 13,
              fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Row(
          children: PhBuffer.values
              .map((ph) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedBuffer = ph),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: BoxDecoration(
                            color: _selectedBuffer == ph
                                ? const Color(0xFF00BFA5)
                                : const Color(0xFF1A2F44),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _selectedBuffer == ph
                                  ? const Color(0xFF00BFA5)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'pH ${ph.toStringAsFixed(2)}',
                                style: TextStyle(
                                  color: _selectedBuffer == ph
                                      ? Colors.black
                                      : Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                ph == 4.01
                                    ? 'Acid'
                                    : ph == 7.00
                                        ? 'Neutral'
                                        : 'Base',
                                style: TextStyle(
                                  color: _selectedBuffer == ph
                                      ? Colors.black87
                                      : Colors.grey[500],
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }

  Widget _buildStabilizationPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isStabilizing
              ? Colors.orange.withValues(alpha: 0.5)
              : _stableValue != null
                  ? const Color(0xFF00BFA5).withValues(alpha: 0.5)
                  : Colors.transparent,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                _stableValue != null
                    ? Icons.check_circle
                    : _isStabilizing
                        ? Icons.hourglass_top
                        : Icons.science,
                color: _stableValue != null
                    ? const Color(0xFF00BFA5)
                    : _isStabilizing
                        ? Colors.orange
                        : Colors.grey,
              ),
              const SizedBox(width: 10),
              Text(
                _stableValue != null
                    ? 'Reading stable!'
                    : _isStabilizing
                        ? 'Waiting for stable reading...'
                        : 'Place probe in ${PhBuffer.label(_selectedBuffer)}',
                style: TextStyle(
                  color: _stableValue != null
                      ? const Color(0xFF00BFA5)
                      : _isStabilizing
                          ? Colors.orange
                          : Colors.grey[400],
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (_isStabilizing)
                const Padding(
                  padding: EdgeInsets.only(left: 10),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.orange),
                  ),
                ),
            ],
          ),
          if (_stableValue != null) ...[
            const SizedBox(height: 12),
            Text(
              'Stable value: ${_stableValue!.toStringAsFixed(3)}',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_isStabilizing || !widget.bleService.isConnected)
                      ? null
                      : _startStabilization,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Stabilize'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _stableValue == null ? null : _acceptCalibrationPoint,
                  icon: const Icon(Icons.add_task),
                  label: const Text('Accept'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00BFA5),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalibrationPoints(List<CalibrationPoint> points) {
    if (points.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A2F44),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          'No calibration points yet.\nAdd at least 1 point for offset correction,\n2+ for linear calibration.',
          style: TextStyle(color: Colors.grey[500], fontSize: 13),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Calibration Points (${points.length})',
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 10),
        ...points.map((p) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1A2F44),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.circle, color: Color(0xFF00BFA5), size: 10),
                  const SizedBox(width: 12),
                  Text(PhBuffer.label(p.bufferPh),
                      style: const TextStyle(color: Colors.white)),
                  const Spacer(),
                  Text(
                    'raw: ${p.rawVoltageOrReading.toStringAsFixed(3)}',
                    style: TextStyle(color: Colors.grey[400], fontSize: 13),
                  ),
                ],
              ),
            )),
      ],
    );
  }

  Widget _buildSlopeCard(double slope) {
    final healthy = slope >= 95 && slope <= 105;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: (healthy ? Colors.green : Colors.orange).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: (healthy ? Colors.green : Colors.orange).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(healthy ? Icons.check_circle : Icons.warning,
              color: healthy ? Colors.green : Colors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Electrode slope: ${slope.toStringAsFixed(1)}%  '
              '${healthy ? '(Healthy)' : '(Consider replacing electrode)'}',
              style: TextStyle(
                  color: healthy ? Colors.green : Colors.orange, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
