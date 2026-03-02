import 'dart:async';
import 'package:flutter/material.dart';
import '../../bluetooth/models/ph_reading.dart';
import '../../bluetooth/services/ble_service.dart';
import '../../calibration/services/calibration_service.dart';
import '../../calibration/screens/calibration_screen.dart';
import '../widgets/ph_gauge_widget.dart';
import '../widgets/ph_history_widget.dart';

class DashboardScreen extends StatefulWidget {
  final BleService bleService;

  const DashboardScreen({super.key, required this.bleService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  PhReading? _latestReading;
  final List<PhReading> _history = [];
  StreamSubscription<PhReading>? _readingSub;
  StreamSubscription<BleConnectionState>? _connSub;
  BleConnectionState _connState = BleConnectionState.connected;

  // Shared calibration service — passed to calibration screen
  final CalibrationService _calibrationService = CalibrationService();

  @override
  void initState() {
    super.initState();
    _readingSub = widget.bleService.readings.listen(_onReading);
    _connSub = widget.bleService.connectionState.listen((s) {
      if (mounted) setState(() => _connState = s);
    });
  }

  void _onReading(PhReading r) {
    if (!mounted) return;
    setState(() {
      _latestReading = r;
      _history.add(r);
      if (_history.length > 100) _history.removeAt(0);
    });
  }

  @override
  void dispose() {
    _readingSub?.cancel();
    _connSub?.cancel();
    super.dispose();
  }

  Color _phColor(double ph) {
    if (ph < 4) return const Color(0xFFFF1744);
    if (ph < 6) return const Color(0xFFFF6D00);
    if (ph < 6.5) return const Color(0xFFFFD600);
    if (ph <= 7.5) return const Color(0xFF00E676);
    if (ph <= 9) return const Color(0xFF40C4FF);
    if (ph <= 11) return const Color(0xFF7C4DFF);
    return const Color(0xFF6200EA);
  }

  @override
  Widget build(BuildContext context) {
    final ph = _latestReading?.calibratedValue ?? 7.0;
    final temp = _latestReading?.temperature ?? 0;
    final isConnected = _connState == BleConnectionState.connected;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1B2A),
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'pH Monitor',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          _ConnectionDot(isConnected: isConnected),
          const SizedBox(width: 16),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Gauge
            Center(
              child: _latestReading != null
                  ? PhGaugeWidget(phValue: ph)
                  : _buildWaiting(),
            ),
            const SizedBox(height: 20),

            // Info cards row
            Row(
              children: [
                Expanded(
                  child: _InfoCard(
                    label: 'Temperature',
                    value:
                        temp > 0 ? '${temp.toStringAsFixed(1)}°C' : '--°C',
                    icon: Icons.thermostat,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InfoCard(
                    label: 'Category',
                    value: _latestReading?.phCategory ?? '---',
                    icon: Icons.science,
                    color: _phColor(ph),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InfoCard(
                    label: 'Readings',
                    value: '${_history.length}',
                    icon: Icons.bar_chart,
                    color: const Color(0xFF00BFA5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Calibration status
            _CalibrationStatusCard(
              calibrationService: _calibrationService,
              onCalibrate: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CalibrationScreen(
                    bleService: widget.bleService,
                    calibrationService: _calibrationService,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // History chart
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1A2F44),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('History',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 15)),
                      if (_history.isNotEmpty)
                        TextButton(
                          onPressed: () => setState(() => _history.clear()),
                          child: const Text('Clear',
                              style:
                                  TextStyle(color: Colors.red, fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  PhHistoryWidget(readings: _history),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Disconnect
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await widget.bleService.disconnect();
                  if (context.mounted) Navigator.of(context).pop();
                },
                icon: const Icon(Icons.bluetooth_disabled, color: Colors.red),
                label: const Text('Disconnect',
                    style: TextStyle(color: Colors.red)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Colors.red),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWaiting() {
    return Column(
      children: [
        SizedBox(
          width: 260,
          height: 260,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircularProgressIndicator(color: Color(0xFF00BFA5)),
                const SizedBox(height: 16),
                Text(
                  'Waiting for data...',
                  style: TextStyle(color: Colors.grey[500]),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ConnectionDot extends StatelessWidget {
  final bool isConnected;
  const _ConnectionDot({required this.isConnected});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: isConnected ? const Color(0xFF00E676) : Colors.red,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          isConnected ? 'Connected' : 'Disconnected',
          style: TextStyle(
            color: isConnected ? const Color(0xFF00E676) : Colors.red,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _InfoCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(color: Colors.grey[500], fontSize: 11)),
        ],
      ),
    );
  }
}

class _CalibrationStatusCard extends StatelessWidget {
  final CalibrationService calibrationService;
  final VoidCallback onCalibrate;

  const _CalibrationStatusCard({
    required this.calibrationService,
    required this.onCalibrate,
  });

  @override
  Widget build(BuildContext context) {
    final isCalibrated = calibrationService.isCalibrated;
    final pointCount = calibrationService.points.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCalibrated
              ? const Color(0xFF00BFA5).withValues(alpha: 0.4)
              : Colors.orange.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isCalibrated ? Icons.verified : Icons.warning_amber_rounded,
            color: isCalibrated ? const Color(0xFF00BFA5) : Colors.orange,
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCalibrated
                      ? 'Calibrated ($pointCount point${pointCount > 1 ? 's' : ''})'
                      : 'Not calibrated',
                  style: TextStyle(
                    color: isCalibrated
                        ? const Color(0xFF00BFA5)
                        : Colors.orange,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  isCalibrated
                      ? 'Data is corrected for accuracy.'
                      : 'Calibrate for accurate readings.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 12),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onCalibrate,
            style: ElevatedButton.styleFrom(
              backgroundColor: isCalibrated
                  ? const Color(0xFF00BFA5)
                  : Colors.orange,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(isCalibrated ? 'Recalibrate' : 'Calibrate'),
          ),
        ],
      ),
    );
  }
}
