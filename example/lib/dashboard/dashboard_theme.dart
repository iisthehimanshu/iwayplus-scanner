
import 'package:flutter/material.dart';

class DashboardTheme {
  DashboardTheme._();

  // Background colours
  static const Color background = Color(0xFF0B1020);
  static const Color panel = Color(0xFF141B2E);
  static const Color border = Color(0xFF253047);
  static const Color secondaryPanel = Color(0xFF1E293B);

  // Text colours
  static const Color primaryText = Color(0xFFF8FAFC);
  static const Color secondaryText = Color(0xFF8FA0BF);

  // Sensor colours
  static const Color ble = Color(0xFF60A5FA);
  static const Color gps = Color(0xFF4ADE80);
  static const Color heading = Color(0xFFFBBF24);
  static const Color accelerometer = Color(0xFFC084FC);

  // Status colours
  static const Color success = Color(0xFF22C55E);
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);

  // Button colours
  static const Color startButton = Color(0xFF2563EB);
  static const Color stopButton = Color(0xFFB91C1C);

  // Common styling
  static const double cardRadius = 16;
  static const double cardPadding = 16;
  static const double spacing = 12;

  static BoxDecoration cardDecoration = BoxDecoration(
    color: panel,
    borderRadius: BorderRadius.circular(cardRadius),
    border: Border.all(color: border),
  );

  static const TextStyle headingStyle = TextStyle(
    color: primaryText,
    fontSize: 18,
    fontWeight: FontWeight.bold,
  );

  static const TextStyle labelStyle = TextStyle(
    color: secondaryText,
    fontSize: 13,
  );

  static const TextStyle valueStyle = TextStyle(
    color: primaryText,
    fontSize: 24,
    fontWeight: FontWeight.bold,
  );
}

