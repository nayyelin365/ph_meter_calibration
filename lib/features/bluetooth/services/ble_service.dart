import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../models/ph_device.dart';
import '../models/ph_reading.dart';
import '../../calibration/services/calibration_service.dart';

enum BleConnectionState { disconnected, scanning, connecting, connected }

class BleService {
  final CalibrationService calibrationService;

  BleService({required this.calibrationService});

  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _cmdChar;

  final _connectionStateController =
      StreamController<BleConnectionState>.broadcast();
  final _readingController = StreamController<PhReading>.broadcast();
  final _scanResultsController = StreamController<List<PhDevice>>.broadcast();

  /// Emits raw bytes from every notifiable characteristic — use this to
  /// debug the device's data format in the calibration screen.
  final _rawBytesController = StreamController<List<int>>.broadcast();

  Stream<BleConnectionState> get connectionState =>
      _connectionStateController.stream;
  Stream<PhReading> get readings => _readingController.stream;
  Stream<List<PhDevice>> get scanResults => _scanResultsController.stream;
  Stream<List<int>> get rawBytes => _rawBytesController.stream;

  BleConnectionState _state = BleConnectionState.disconnected;
  final List<PhDevice> _scannedDevices = [];
  StreamSubscription? _scanSub;
  final List<StreamSubscription> _notifySubs = [];

  Future<void> startScan(
      {Duration timeout = const Duration(seconds: 10)}) async {
    _scannedDevices.clear();
    _setState(BleConnectionState.scanning);

    await FlutterBluePlus.stopScan();

    _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        final exists =
            _scannedDevices.any((d) => d.id == r.device.remoteId.str);
        if (!exists) {
          _scannedDevices.add(PhDevice(device: r.device, rssi: r.rssi));
          _scanResultsController.add(List.unmodifiable(_scannedDevices));
        }
      }
    });

    await FlutterBluePlus.startScan(timeout: timeout);
    await Future.delayed(timeout);

    _setState(BleConnectionState.disconnected);
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    _scanSub?.cancel();
    _setState(BleConnectionState.disconnected);
  }

  Future<void> connect(PhDevice phDevice) async {
    _setState(BleConnectionState.connecting);
    await stopScan();

    final device = phDevice.device;

    device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) {
        _connectedDevice = null;
        _cmdChar = null;
        for (final s in _notifySubs) {
          s.cancel();
        }
        _notifySubs.clear();
        _setState(BleConnectionState.disconnected);
      }
    });

    await device.connect(timeout: const Duration(seconds: 15));
    _connectedDevice = device;
    _setState(BleConnectionState.connected);

    await _discoverServices(device);
  }

  Future<void> disconnect() async {
    await _connectedDevice?.disconnect();
    _connectedDevice = null;
    _cmdChar = null;
    for (final s in _notifySubs) {
      s.cancel();
    }
    _notifySubs.clear();
    _setState(BleConnectionState.disconnected);
  }

  /// Subscribes to EVERY notifiable characteristic on EVERY service.
  /// This is intentional — the VA1021B protocol is undocumented, so we
  /// discover which characteristic carries pH data at runtime via raw logs.
  Future<void> _discoverServices(BluetoothDevice device) async {
    final services = await device.discoverServices();

    for (final service in services) {
      final sUuid = service.uuid.str.toLowerCase();
      debugPrint('[BLE] Service: $sUuid');

      for (final char in service.characteristics) {
        final cUuid = char.uuid.str.toLowerCase();
        final canNotify = char.properties.notify || char.properties.indicate;
        final canRead = char.properties.read;

        debugPrint(
            '[BLE]   Char: $cUuid  notify=$canNotify  read=$canRead  write=${char.properties.write}');

        // Track write/cmd characteristic
        if (char.properties.write || char.properties.writeWithoutResponse) {
          if (cUuid.contains('fff3') ||
              cUuid.contains('ffe2') ||
              cUuid.contains('fff2')) {
            _cmdChar = char;
          }
        }

        // Subscribe to every notifiable characteristic
        if (canNotify) {
          try {
            await char.setNotifyValue(true);
            final sub = char.lastValueStream.listen((data) {
              _onDataReceived(data, charUuid: cUuid);
            });
            _notifySubs.add(sub);
            debugPrint('[BLE]   → Subscribed to notifications on $cUuid');
          } catch (e) {
            debugPrint('[BLE]   → Failed to subscribe $cUuid: $e');
          }
        }
      }
    }
  }

  void _onDataReceived(List<int> data, {required String charUuid}) {
    if (data.isEmpty) return;

    // Always emit raw bytes for the debug panel
    _rawBytesController.add(data);

    final hex = data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    debugPrint('[BLE] [$charUuid] ${data.length}B → $hex');

    final raw = _parsePhValue(data);
    if (raw == null) {
      debugPrint('[BLE]   pH parse failed');
      return;
    }

    final temp = _parseTempValue(data) ?? 25.0;
    final calibrated = calibrationService.applyCorrectedPh(raw);

    debugPrint('[BLE]   → pH raw=$raw  calibrated=$calibrated  temp=$temp');

    _readingController.add(PhReading(
      rawValue: raw,
      calibratedValue: calibrated,
      temperature: temp,
      timestamp: DateTime.now(),
    ));
  }

  /// Multi-strategy pH parser for undocumented BLE protocols.
  ///
  /// Strategies are ordered by likelihood for Chinese BLE pH meters.
  /// A valid pH must be in (0.5 … 13.5) — zeros from status/header bytes
  /// and NaN/Inf from float parse are explicitly excluded.
  double? _parsePhValue(List<int> data) {
    try {
      // ── Strategy 1: ASCII text, e.g. "8.79" or "pH:8.79,T:33.0" ──────────
      final str = String.fromCharCodes(data).trim();
      if (str.isNotEmpty && str.codeUnits.every((c) => c < 128)) {
        final matches = RegExp(r'(\d{1,2}\.\d{2})').allMatches(str);
        for (final m in matches) {
          final v = double.tryParse(m.group(1)!);
          if (v != null && v >= 0.5 && v <= 13.5) return v;
        }
      }

      // ── Strategy 2: Int16 big-endian / 100 at offset 0 ───────────────────
      // Common Chinese BLE format: [pH_hi, pH_lo, temp_hi, temp_lo, ...]
      if (data.length >= 2) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(0, 2)))
                .getInt16(0, Endian.big) /
            100.0;
        if (v >= 0.5 && v <= 13.5) return v;
      }

      // ── Strategy 3: Int16 big-endian / 100 at offset 2 ───────────────────
      // Some packets have a 2-byte header before pH
      if (data.length >= 4) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(2, 4)))
                .getInt16(0, Endian.big) /
            100.0;
        if (v >= 0.5 && v <= 13.5) return v;
      }

      // ── Strategy 4: Int16 little-endian / 100 at offset 0 ────────────────
      if (data.length >= 2) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(0, 2)))
                .getInt16(0, Endian.little) /
            100.0;
        if (v >= 0.5 && v <= 13.5) return v;
      }

      // ── Strategy 5: Float32 little-endian at offset 0 ────────────────────
      // Explicitly guard against 0.0 (status/padding bytes)
      if (data.length >= 4) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(0, 4)))
            .getFloat32(0, Endian.little);
        if (v >= 0.5 && v <= 13.5 && !v.isNaN && !v.isInfinite) return v;
      }

      // ── Strategy 6: Float32 little-endian at offset 4 ────────────────────
      if (data.length >= 8) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(4, 8)))
            .getFloat32(0, Endian.little);
        if (v >= 0.5 && v <= 13.5 && !v.isNaN && !v.isInfinite) return v;
      }

      // ── Strategy 7: Float32 big-endian at offset 0 ───────────────────────
      if (data.length >= 4) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(0, 4)))
            .getFloat32(0, Endian.big);
        if (v >= 0.5 && v <= 13.5 && !v.isNaN && !v.isInfinite) return v;
      }
    } catch (_) {}
    return null;
  }

  double? _parseTempValue(List<int> data) {
    try {
      // ASCII: second number in the string
      final str = String.fromCharCodes(data).trim();
      if (str.isNotEmpty && str.codeUnits.every((c) => c < 128)) {
        final matches =
            RegExp(r'(\d{1,3}\.?\d*)').allMatches(str).toList();
        if (matches.length >= 2) {
          final v = double.tryParse(matches[1].group(1)!);
          if (v != null && v >= 0 && v <= 100) return v;
        }
      }

      // Int16 BE / 10 at offset 2 (temp after pH in 2-byte fields)
      if (data.length >= 4) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(2, 4)))
                .getInt16(0, Endian.big) /
            10.0;
        if (v >= 0 && v <= 100) return v;
      }

      // Float32 LE at offset 4
      if (data.length >= 8) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(4, 8)))
            .getFloat32(0, Endian.little);
        if (v >= 0 && v <= 100 && !v.isNaN && !v.isInfinite) return v;
      }

      // Int16 LE / 10 at offset 2
      if (data.length >= 4) {
        final v = ByteData.sublistView(Uint8List.fromList(data.sublist(2, 4)))
                .getInt16(0, Endian.little) /
            10.0;
        if (v >= 0 && v <= 100) return v;
      }
    } catch (_) {}
    return null;
  }

  Future<void> sendCommand(List<int> command) async {
    if (_cmdChar == null) return;
    await _cmdChar!.write(command, withoutResponse: false);
  }

  void _setState(BleConnectionState state) {
    _state = state;
    _connectionStateController.add(state);
  }

  BleConnectionState get currentState => _state;
  bool get isConnected => _state == BleConnectionState.connected;

  void dispose() {
    _scanSub?.cancel();
    for (final s in _notifySubs) {
      s.cancel();
    }
    _connectionStateController.close();
    _readingController.close();
    _scanResultsController.close();
    _rawBytesController.close();
  }
}
