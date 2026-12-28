
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:iwayplus_scanner/iwayplus_scanner.dart';
import 'scan_type.dart';
import 'websocket_service.dart';
import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:math';
import 'dart:convert';
class DashboardController extends ChangeNotifier {
// ────────── WEBSOCKET STATE ──────────

  final WebSocketService _webSocket = WebSocketService();

  static const String _webSocketUrl =
      'https://maps.iwayplus.in/';

  bool get isWebSocketConnected => _webSocket.isConnected;

// ────────── SCAN TYPE STATE ──────────

  ScanType? _selectedType;
  String? _deviceId;
  ScanType? get selectedType => _selectedType;

  // Buffer for collecting scanner events
  final List<Map<String, dynamic>> _scanBuffer = [];
  static const int _maxBufferSize = 1000;

  int _droppedBufferedEvents = 0;

// Timer for periodic WebSocket transmission
  Timer? _transmissionTimer;

// Calculated transmission interval
  Duration? _transmissionInterval;
  // ────────── SCANNER STATE ──────────

  bool loading = false;
  String? error;

  bool _disposed = false;

  StreamSubscription<ScannerEnvelope>? _subscription;
  Timer? _timer;

  final Set<ScannerStream> _running = {};

  bool get scanning => _running.isNotEmpty;

  int get activeStreams => _running.length;

  bool isRunning(ScannerStream stream) {
    return _running.contains(stream);
  }

  int eventCount = 0;

  DateTime? startedAt;

  Duration elapsed = Duration.zero;

  // ────────── ADAPTER STATE ──────────

  AdapterState? adapter;

  // ────────── BLE DATA ──────────

  final Map<String, BleReading> devices = {};

  int bleReadings = 0;

  int droppedReadings = 0;

  BleReading? strongest;

  int get uniqueDevices => devices.length;

  List<BleReading> get sortedDevices {
    return devices.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
  }

  // ────────── GPS DATA ──────────

  GpsPayload? gps;

  GpsStatusPayload? gpsStatus;

  DateTime? gpsLastUpdated;

  int gpsFixes = 0;

  // ────────── HEADING DATA ──────────

  HeadingPayload? heading;

  // ────────── ACCELEROMETER DATA ──────────

  AccelSample? accel;

  int accelSamples = 0;

  final List<AccelSample> accelHistory = [];

  static const int maxHistory = 100;

  // ────────── INITIALIZATION ──────────

  void initialize() {
    if (_disposed || _subscription != null) return;

    _subscription = IwayplusScanner.events.listen(
      _onEvent,
      onError: (Object e) {
        error = e.toString();
        _update();
      },
    );

    unawaited(refreshAdapter());

    _timer = Timer.periodic(
      const Duration(seconds: 1),
          (_) {
        if (scanning && startedAt != null) {
          elapsed = DateTime.now().difference(startedAt!);
        }

        _update();
      },
    );

  }
  // ────────── CONNECT WEBSOCKET ──────────

  Future<void> connectWebSocket() async {
    if (_disposed) return;

    try {
      await _webSocket.connect(_webSocketUrl);

      debugPrint('WebSocket connection established');

    } catch (e) {
      error = 'WebSocket connection failed: $e';

      debugPrint(error);
      rethrow;

    } finally {
      _update();
    }
  }

  // ────────── NOTIFY UI ──────────

  void _update() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  // ────────── ADAPTER STATUS ──────────

  Future<void> refreshAdapter() async {
    try {
      final state = await IwayplusScanner.getState();

      if (_disposed) return;

      adapter = state;

      _update();
    } catch (e) {
      error = e.toString();
      _update();
    }
  }
  //// ────────── GET Device ID──────────
  Future<String?> _getDeviceId() async {
    try {
      final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();

      if (kIsWeb) {
        final webInfo = await deviceInfo.webBrowserInfo;
        return 'web_${webInfo.userAgent.hashCode}';
      } else if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        return androidInfo.id;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        return iosInfo.identifierForVendor;
      } else if (Platform.isMacOS) {
        final macInfo = await deviceInfo.macOsInfo;
        return macInfo.systemGUID;
      } else if (Platform.isWindows) {
        final windowsInfo = await deviceInfo.windowsInfo;
        return windowsInfo.deviceId;
      } else if (Platform.isLinux) {
        final linuxInfo = await deviceInfo.linuxInfo;
        return linuxInfo.machineId;
      }

      return _generateFallbackId();

    } catch (e) {
      debugPrint('Error getting device ID: $e');
      return _generateFallbackId();
    }
  }

  String _generateFallbackId() {
    debugPrint('Fallback ID');

    final random = Random.secure();

    final values = List<int>.generate(
      16,
          (i) => random.nextInt(256),
    );

    return base64UrlEncode(values).substring(0, 22);
  }
//// ────────── BUFFER FILTERED SCANNER DATA ──────────

  void _bufferScannerData(ScannerEnvelope event) {
    final type = _selectedType;

    if (_disposed || type == null) return;

    // Only process BLE events.
    if (event.type != 'ble') return;

    final batch = BlePayload.fromJson(event.payload);

    for (final reading in batch.readings) {

      // Maintain the buffer size limit.
      if (_scanBuffer.length >= _maxBufferSize) {
        _scanBuffer.removeAt(0);
        _droppedBufferedEvents++;
      }

      _scanBuffer.add({
        'packetHex': reading.packetHex,
        'timestamp': reading.timestamp,
        'rssi': reading.rssi,
      });
    }
  }
  // ────────── TRANSMIT BUFFERED DATA ──────────

  void _flushBuffer() {
    final type = _selectedType;

    if (_disposed || type == null) return;
    if (_scanBuffer.isEmpty) return;
    if (!_webSocket.isConnected) return;

    final batch = List<Map<String, dynamic>>.of(_scanBuffer);

    if (_deviceId == null) return;

    final sent = _webSocket.sendData({
      'type': type.name,
      'deviceId': _deviceId,
      'payload': batch,
    });
    if (sent) {
      debugPrint(
        'Type: ${type.name} | '
            'Interval: ${_transmissionInterval?.inMilliseconds} ms | '
            'Batch transmitted: ${batch.length} readings | '
            'Dropped readings: $_droppedBufferedEvents',
      );

      _scanBuffer.clear();
      _droppedBufferedEvents = 0;
    }
  }
  // ────────── START TRANSMISSION TIMER ──────────

  void _startTransmissionTimer() {
    _transmissionTimer?.cancel();

    final interval = _transmissionInterval;

    if (_disposed || interval == null) return;

    _transmissionTimer = Timer.periodic(
      interval,
          (_) {
        _flushBuffer();
      },
    );

    debugPrint(
      'Transmission timer started: ${interval.inMilliseconds} ms',
    );
  }

  // ────────── STOP TRANSMISSION TIMER ──────────

  void _stopTransmissionTimer() {
    _transmissionTimer?.cancel();
    _transmissionTimer = null;

    debugPrint('Transmission timer stopped');
  }
  // ────────── RECEIVE EVENTS ──────────

  void _onEvent(ScannerEnvelope event) {
    if (_disposed) return;

    eventCount++;

    try {
      switch (event.type) {

        case 'adapter':
          adapter = AdapterState.fromJson(event.payload);
          break;

        case 'ble':
          final batch = BlePayload.fromJson(event.payload);

          bleReadings += batch.readings.length;
          droppedReadings += batch.dropped;

          for (final reading in batch.readings) {

            devices[reading.device] = reading;

            if (strongest == null ||
                reading.rssi > strongest!.rssi) {
              strongest = reading;
            }
          }
          break;

        case 'gps':
          gps = GpsPayload.fromJson(event.payload);

          gpsLastUpdated = DateTime.now();

          gpsFixes++;
          break;

        case 'gpsStatus':
          gpsStatus = GpsStatusPayload.fromJson(
            event.payload,
          );
          break;

        case 'heading':
          heading = HeadingPayload.fromJson(event.payload);
          break;

        case 'accel':
          final samples =
              AccelPayload.fromJson(event.payload).samples;

          accelSamples += samples.length;

          if (samples.isNotEmpty) {
            accel = samples.last;

            accelHistory.addAll(samples);

            if (accelHistory.length > maxHistory) {
              accelHistory.removeRange(
                0,
                accelHistory.length - maxHistory,
              );
            }
          }
          break;

        case 'error':
          final payload = ErrorPayload.fromJson(
            event.payload,
          );

          error = '${payload.code}: ${payload.message}';
          break;
      }
      _bufferScannerData(event);
    } catch (e) {
      error = 'Event parsing error: $e';
    }

    _update();
  }

  // ────────── RESET SESSION ──────────

  void resetData() {
    eventCount = 0;
    _droppedBufferedEvents = 0;
    devices.clear();
    bleReadings = 0;
    droppedReadings = 0;
    strongest = null;

    gps = null;
    gpsStatus = null;
    gpsLastUpdated = null;
    gpsFixes = 0;

    heading = null;

    accel = null;
    accelSamples = 0;
    accelHistory.clear();

    startedAt = null;
    elapsed = Duration.zero;

    error = null;

    _update();
  }
// ────────── REQUIRED SCANNER STREAMS ──────────

  List<ScannerStream> getRequiredStreams(ScanType type) {
    switch (type) {
      case ScanType.heatMap:
      case ScanType.liveLocation:
      case ScanType.parking:
        return [
          ScannerStream.ble,
          ScannerStream.gps,
        ];

      case ScanType.proximityNotification:
      case ScanType.beaconStats:
        return [
          ScannerStream.ble,
        ];
    }
  }

  Duration _calculateTransmissionInterval(int intervalMs) {
    if (intervalMs < 1 || intervalMs > 86400000) {
      throw ArgumentError(
        'Transmission interval must be between 1 ms and 24 hours',
      );
    }

    return Duration(milliseconds: intervalMs);
  }
  // ────────── TYPE BASED SCANNING ──────────

  Future<void> startScanning(ScanType type, int intervalMs) async {
    if (loading || _disposed) return;

// Validate frequency before changing the current session.
    final Duration interval;

    try {
      interval = _calculateTransmissionInterval(intervalMs);
    } catch (e) {
      error = 'Invalid transmission interval: $e';
      _update();
      return;
    }

    initialize();

    loading = true;
    error = null;
    _update();

    try {

      final granted = await requestScannerPermissions();

      if (_disposed) return;

      if (!granted) {
        error = 'Scanner permissions denied';
        return;
      }

      // Stop any previous scanning session.
      _stopTransmissionTimer();

// Send remaining data from the previous session.
      _flushBuffer();

      _selectedType = null;

// Prevent old data from mixing with the new session.
      _scanBuffer.clear();

      await IwayplusScanner.stopAll();

      _running.clear();

      if (_disposed) return;

      resetData();

      _deviceId ??= (await _getDeviceId()) ?? _generateFallbackId();

      if (_disposed) return;

      debugPrint('Device ID: $_deviceId');

      await connectWebSocket();

      if (_disposed) {
        await _webSocket.disconnect();
        return;
      }

      // Identify required scanner streams.
      final streams = getRequiredStreams(type);

      _selectedType = type;
      _transmissionInterval = interval;

      // Start only the required scanners.
      await IwayplusScanner.start(streams);

      if (_disposed) {
        await IwayplusScanner.stopAll();
        return;
      }

      _running.addAll(streams);

      startedAt = DateTime.now();

      _startTransmissionTimer();

      debugPrint('Scanning type: ${type.name}');
      debugPrint('Active streams: $streams');

      debugPrint(
        'Transmission interval: ${_transmissionInterval!.inMilliseconds} ms',
      );

      await refreshAdapter();

    } catch (e) {
      _stopTransmissionTimer();

      _selectedType = null;
      _scanBuffer.clear();


      _transmissionInterval = null;

      try {
        await IwayplusScanner.stopAll();
        _running.clear();
      } catch (cleanupError) {
        debugPrint('Scanner cleanup error: $cleanupError');
      }

      await _webSocket.disconnect();

      error = 'Failed to start scanning: $e';

    } finally {
      loading = false;
      _update();
    }
  }
  // ────────── STOP TYPE BASED SCANNING ──────────

  Future<void> stopScanning() async {
    if (loading || _disposed) return;

    loading = true;
    error = null;

    _stopTransmissionTimer();
    _flushBuffer();

    _selectedType = null;
    _scanBuffer.clear();
    _transmissionInterval = null;

    _update();

    try {
      await IwayplusScanner.stopAll();

      if (startedAt != null) {
        elapsed = DateTime.now().difference(startedAt!);
      }

      _running.clear();
      startedAt = null;

      await refreshAdapter();

      debugPrint('Scanning stopped');

    } catch (e) {
      error = 'Failed to stop scanning: $e';

    } finally {
      try {
        await _webSocket.disconnect();
      } catch (e) {
        debugPrint('WebSocket disconnect error: $e');
      }

      loading = false;
      _update();
    }
  }
  // ────────── START ALL STREAMS ──────────

  Future<void> startAll() async {
    if (_selectedType != null) return;
    if (loading || _disposed) return;

    loading = true;
    error = null;

    _update();

    try {
      final granted = await requestScannerPermissions();

      if (_disposed) return;

      if (!granted) {
        error = 'Scanner permissions denied';
        return;
      }

      if (!scanning) {
        resetData();
      }

      final pending = ScannerStream.values
          .where((stream) => !_running.contains(stream))
          .toList();

      if (pending.isEmpty) return;

      try {
        await IwayplusScanner.start(pending);
      } catch (_) {
        // Attempt cleanup of partially started streams.
        try {
          await IwayplusScanner.stop(pending);
        } catch (_) {}
        rethrow;
      }

      if (_disposed) {
        await IwayplusScanner.stopAll();
        return;
      }

      _running.addAll(pending);

      startedAt ??= DateTime.now();

      await refreshAdapter();

    } catch (e) {
      error = e.toString();

    } finally {
      loading = false;
      _update();
    }
  }

  // ────────── STOP ALL STREAMS ──────────

  Future<void> stopAll() async {
    if (_selectedType != null) {
      await stopScanning();
      return;
    }
    if (loading || _disposed) return;

    loading = true;
    error = null;

    _update();

    try {
      await IwayplusScanner.stopAll();

      if (startedAt != null) {
        elapsed = DateTime.now().difference(startedAt!);
      }

      _running.clear();
      startedAt = null;

      await refreshAdapter();

    } catch (e) {
      error = e.toString();

    } finally {
      loading = false;
      _update();
    }
  }

  // ────────── TOGGLE ALL SCANNERS ──────────

  Future<void> toggleScanning() async {
    if (scanning) {
      await stopAll();
    } else {
      await startAll();
    }
  }

  // ────────── INDIVIDUAL SCANNER CONTROL ──────────

  Future<void> toggleStream(ScannerStream stream) async {
    if (_selectedType != null) return;
    if (loading || _disposed) return;

    loading = true;
    error = null;

    _update();

    try {
      if (_running.contains(stream)) {

        await IwayplusScanner.stop([stream]);

        _running.remove(stream);

        if (_running.isEmpty) {
          if (startedAt != null) {
            elapsed = DateTime.now().difference(startedAt!);
          }
          startedAt = null;
        }

      } else {

        final granted = await requestScannerPermissions();

        if (_disposed) return;

        if (!granted) {
          error = 'Scanner permissions denied';
          return;
        }

        if (!scanning) {
          resetData();
        }

        await IwayplusScanner.start([stream]);

        if (_disposed) {
          await IwayplusScanner.stop([stream]);
          return;
        }

        _running.add(stream);

        startedAt ??= DateTime.now();
      }

      await refreshAdapter();

    } catch (e) {
      error = e.toString();

    } finally {
      loading = false;
      _update();
    }
  }

  // ────────── OPEN SYSTEM SETTINGS ──────────

  Future<void> openSettings() async {
    try {
      await IwayplusScanner.openSettings();
    } catch (e) {
      error = e.toString();
      _update();
    }
  }

  // ────────── FORMATTED SCANNING DURATION ──────────

  String get formattedDuration {
    final hours = elapsed.inHours.toString().padLeft(2, '0');

    final minutes = (elapsed.inMinutes % 60)
        .toString()
        .padLeft(2, '0');

    final seconds = (elapsed.inSeconds % 60)
        .toString()
        .padLeft(2, '0');

    return '$hours:$minutes:$seconds';
  }

  // ────────── GPS UPDATE TIME ──────────

  String get gpsUpdateText {
    if (gpsLastUpdated == null) {
      return 'Waiting for GPS fix';
    }

    final seconds = DateTime.now()
        .difference(gpsLastUpdated!)
        .inSeconds;

    if (seconds < 1) {
      return 'Updated just now';
    }

    return 'Updated $seconds seconds ago';
  }

  // ────────── COMPASS DIRECTION ──────────

  String get compassDirection {
    if (heading == null) return '-';

    const directions = [
      'N', 'NE', 'E', 'SE',
      'S', 'SW', 'W', 'NW',
    ];

    final degrees = heading!.heading;

    if (!degrees.isFinite) return '-';

    final index = ((degrees + 22.5) / 45).floor() % 8;

    return directions[index];
  }

  // ────────── CLEANUP ──────────

  Future<void> _cleanup() async {
    _selectedType = null;

    try {
      await _subscription?.cancel();
    } catch (e) {
      debugPrint('Subscription cleanup error: $e');
    }

    try {
      await IwayplusScanner.stopAll();
    } catch (e) {
      debugPrint('Scanner cleanup error: $e');
    }

    try {
      await _webSocket.disconnect();
    } catch (e) {
      debugPrint('WebSocket cleanup error: $e');
    }
  }

  @override
  void dispose() {
    _disposed = true;

    _timer?.cancel();

    _stopTransmissionTimer();

    _scanBuffer.clear();

    unawaited(_cleanup());

    super.dispose();
  }
}

