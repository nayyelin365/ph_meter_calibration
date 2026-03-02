import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/ph_device.dart';
import '../services/ble_service.dart';
import '../../dashboard/screens/dashboard_screen.dart';

class ScanScreen extends StatefulWidget {
  final BleService bleService;

  const ScanScreen({super.key, required this.bleService});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  List<PhDevice> _devices = [];
  BleConnectionState _connState = BleConnectionState.disconnected;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.bleService.connectionState.listen((s) {
      if (mounted) setState(() => _connState = s);
    });
    widget.bleService.scanResults.listen((devices) {
      if (mounted) setState(() => _devices = devices);
    });
  }

  Future<void> _requestPermissionsAndScan() async {
    setState(() => _error = null);

    // iOS only needs Permission.bluetooth.
    // Android 12+ (API 31+) uses bluetoothScan + bluetoothConnect.
    // The legacy Permission.bluetooth causes "denied" on Android 12+ and must NOT be included.
    final permissions = Platform.isIOS
        ? [Permission.bluetooth]
        : [
            Permission.bluetoothScan,
            Permission.bluetoothConnect,
            Permission.locationWhenInUse,
          ];

    final statuses = await permissions.request();

    final denied = statuses.values.any(
      (s) =>
          s == PermissionStatus.denied ||
          s == PermissionStatus.permanentlyDenied,
    );

    if (denied) {
      final permanent = statuses.values
          .any((s) => s == PermissionStatus.permanentlyDenied);
      setState(() => _error = permanent
          ? 'Bluetooth permissions permanently denied. Enable them in Settings.'
          : 'Bluetooth permissions are required.');
      if (permanent) openAppSettings();
      return;
    }

    final adapterState = await FlutterBluePlus.adapterState.first;
    if (adapterState != BluetoothAdapterState.on) {
      setState(() => _error = 'Please enable Bluetooth.');
      return;
    }

    setState(() => _devices = []);
    widget.bleService.startScan();
  }

  Future<void> _connectTo(PhDevice device) async {
    try {
      await widget.bleService.connect(device);
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => DashboardScreen(bleService: widget.bleService),
          ),
        );
      }
    } catch (e) {
      setState(() => _error = 'Connection failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isScanning = _connState == BleConnectionState.scanning;
    final isConnecting = _connState == BleConnectionState.connecting;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D1B2A),
        title: const Text(
          'pH Meter — Connect',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildStatusCard(isScanning, isConnecting),
            if (_error != null) _buildError(),
            const SizedBox(height: 20),
            Expanded(child: _buildDeviceList()),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: isScanning || isConnecting ? null : _requestPermissionsAndScan,
        backgroundColor: isScanning ? Colors.grey : const Color(0xFF00BFA5),
        icon: isScanning
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2),
              )
            : const Icon(Icons.bluetooth_searching),
        label: Text(isScanning ? 'Scanning...' : 'Scan'),
      ),
    );
  }

  Widget _buildStatusCard(bool isScanning, bool isConnecting) {
    String statusText;
    Color statusColor;
    IconData icon;

    if (isConnecting) {
      statusText = 'Connecting...';
      statusColor = Colors.orange;
      icon = Icons.bluetooth_connected;
    } else if (isScanning) {
      statusText = 'Scanning for devices...';
      statusColor = const Color(0xFF00BFA5);
      icon = Icons.bluetooth_searching;
    } else {
      statusText = 'Ready to scan';
      statusColor = Colors.grey;
      icon = Icons.bluetooth;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, color: statusColor, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(statusText,
                    style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.bold,
                        fontSize: 16)),
                const SizedBox(height: 4),
                Text(
                  'V&A VA1021B pH Meter',
                  style: TextStyle(color: Colors.grey[400], fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 18),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13))),
        ],
      ),
    );
  }

  Widget _buildDeviceList() {
    if (_devices.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.devices_other, color: Colors.grey[600], size: 64),
            const SizedBox(height: 16),
            Text(
              'No devices found yet.\nTap Scan to start.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: _devices.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final d = _devices[i];
        return _DeviceTile(device: d, onConnect: () => _connectTo(d));
      },
    );
  }
}

class _DeviceTile extends StatelessWidget {
  final PhDevice device;
  final VoidCallback onConnect;

  const _DeviceTile({required this.device, required this.onConnect});

  Color _rssiColor(int rssi) {
    if (rssi >= -60) return Colors.green;
    if (rssi >= -75) return Colors.orange;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A2F44),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF00BFA5).withValues(alpha: 0.2)),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF00BFA5).withValues(alpha: 0.15),
          child: const Icon(Icons.device_hub, color: Color(0xFF00BFA5)),
        ),
        title: Text(device.name,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
        subtitle: Text(device.id,
            style: TextStyle(color: Colors.grey[500], fontSize: 11)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.signal_cellular_alt,
                color: _rssiColor(device.rssi), size: 18),
            const SizedBox(width: 4),
            Text('${device.rssi}',
                style: TextStyle(color: _rssiColor(device.rssi), fontSize: 12)),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: onConnect,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00BFA5),
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Connect',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
