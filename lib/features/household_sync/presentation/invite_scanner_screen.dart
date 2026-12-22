import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:opennutritracker/features/household_sync/domain/household_invite.dart';
import 'package:opennutritracker/features/household_sync/presentation/household_strings.dart';

/// Reads an invitation QR code and pops with it.
class InviteScannerScreen extends StatefulWidget {
  const InviteScannerScreen({super.key});

  static Route<HouseholdInvite> route() =>
      MaterialPageRoute(builder: (_) => const InviteScannerScreen());

  @override
  State<InviteScannerScreen> createState() => _InviteScannerScreenState();
}

class _InviteScannerScreenState extends State<InviteScannerScreen> {
  final _camera = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;
  String? _lastRefused;

  @override
  void dispose() {
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final text = capture.barcodes.firstOrNull?.rawValue;
    if (_done || text == null || text == _lastRefused) return;
    final invite = HouseholdInvite.tryParse(text);
    if (invite == null) {
      _lastRefused = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(HouseholdStrings.of(context).notAnInvite)),
      );
      return;
    }
    _done = true;
    Navigator.of(context).pop(invite);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(HouseholdStrings.of(context).scanInvite)),
    body: MobileScanner(controller: _camera, onDetect: _onDetect),
  );
}
