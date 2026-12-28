import 'package:flutter/material.dart';
import 'package:iwayplus_scanner/iwayplus_scanner.dart';
import 'dashboard_controller.dart';
import 'scan_type.dart';
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() =>
      _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {

  // CONTROLLER

  final DashboardController _controller =
  DashboardController();

// ────────── SCANNER STATE ──────────

bool get _scanning => _controller.scanning;

bool get _loading => _controller.loading;

String? get _error => _controller.error;

int get _eventCount => _controller.eventCount;

// ────────── BLE DATA ──────────

Set<String> get _devices =>
    _controller.devices.keys.toSet();

int get _bleReadings => _controller.bleReadings;

BleReading? get _strongest => _controller.strongest;

// ────────── GPS DATA ──────────

GpsPayload? get _gps => _controller.gps;

// ────────── HEADING DATA ──────────

HeadingPayload? get _heading => _controller.heading;

// ────────── ACCELEROMETER DATA ──────────

AccelSample? get _accel => _controller.accel;

int get _accelSamples => _controller.accelSamples;

// ────────── INITIALIZATION ──────────

@override
void initState() {
  super.initState();

  _controller.addListener(_onControllerChanged);

  _controller.initialize();
}

// ────────── CONTROLLER LISTENER ──────────

void _onControllerChanged() {
  if (mounted) {
    setState(() {});
  }
}

// ────────── START / STOP SCANNING ──────────

Future<void> _toggleScanning() async {
  if (_controller.loading) return;

  if (_controller.scanning) {
    await _controller.stopScanning();
  } else {
    await _controller.startScanning(
      ScanType.beaconStats,
      5000,
    );
  }
}

// ────────── RESOURCE CLEANUP ──────────

@override
void dispose() {
  _controller.removeListener(_onControllerChanged);

  _controller.dispose();

  super.dispose();
}

  // ────────── REUSABLE SENSOR CARD ──────────

  Widget _sensorCard(
    String title,
    IconData icon,
    Color color,
    List<Widget> children,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),

      child: Padding(
        padding: const EdgeInsets.all(16),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 28),

                const SizedBox(width: 10),

                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),

            const Divider(),

            ...children,
          ],
        ),
      ),
    );
  }

  // ────────── REUSABLE DATA ROW ──────────

  Widget _dataRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),

      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),

          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ────────── DASHBOARD UI ──────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('IWAYPLUS Dashboard')),

      body: ListView(
        padding: const EdgeInsets.all(16),

        children: [
          // ───── SCANNER STATUS ─────

          Center(
            child: Text(
              _loading
                  ? 'Please wait...'
                  : _scanning
                  ? 'Scanning Active'
                  : 'Scanner is idle',

              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _scanning ? Colors.greenAccent : Colors.grey,
              ),
            ),
          ),

          const SizedBox(height: 10),

          Center(
            child: Text(
              'Total Events: $_eventCount',
              style: const TextStyle(fontSize: 16),
            ),
          ),

          const SizedBox(height: 20),

          // ───── BLE SCANNER CARD ─────
          _sensorCard('BLE Scanner', Icons.bluetooth, Colors.blue, [
            _dataRow('Unique devices', '${_devices.length}'),

            _dataRow('Total readings', '$_bleReadings'),

            _dataRow(
              'Strongest RSSI',
              _strongest == null ? '-' : '${_strongest!.rssi} dBm',
            ),
          ]),

          // ───── GPS CARD ─────
          _sensorCard('GPS', Icons.location_on, Colors.green, [
            _dataRow('Latitude', _gps?.latitude.toStringAsFixed(6) ?? '-'),

            _dataRow('Longitude', _gps?.longitude.toStringAsFixed(6) ?? '-'),

            _dataRow(
              'Accuracy',
              _gps == null ? '-' : '${_gps!.accuracy.toStringAsFixed(2)} m',
            ),
          ]),

          // ───── HEADING CARD ─────
          _sensorCard('Heading', Icons.explore, Colors.orange, [
            _dataRow(
              'Direction',
              _heading == null
                  ? '-'
                  : '${_heading!.heading.toStringAsFixed(1)}°',
            ),
          ]),

          // ───── ACCELEROMETER CARD ─────
          _sensorCard('Accelerometer', Icons.sensors, Colors.purple, [
            _dataRow('X-axis', _accel?.x.toStringAsFixed(2) ?? '-'),

            _dataRow('Y-axis', _accel?.y.toStringAsFixed(2) ?? '-'),

            _dataRow('Z-axis', _accel?.z.toStringAsFixed(2) ?? '-'),

            _dataRow('Total samples', '$_accelSamples'),
          ]),

          // ───── ERROR MESSAGE ─────
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),

              child: Text(
                _error!,
                textAlign: TextAlign.center,

                style: const TextStyle(color: Colors.red, fontSize: 15),
              ),
            ),

          // ───── START / STOP BUTTON ─────
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _scanning
                  ? Colors.red.shade700
                  : Colors.blue.shade700,

              foregroundColor: Colors.white,

              padding: const EdgeInsets.all(18),
            ),

            onPressed: _loading ? null : _toggleScanning,

            child: Text(
              _loading
                  ? 'Please wait...'
                  : _scanning
                  ? 'Stop Scanning'
                  : 'Start Scanning',

              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
