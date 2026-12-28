import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

class WebSocketService {
  io.Socket? _socket;

  bool get isConnected => _socket?.connected ?? false;

  Future<void> connect(String url) async {
    if (isConnected) return;

    const apiKey = String.fromEnvironment('BEACON_API_KEY');

    if (apiKey.isEmpty) {
      throw StateError('API key is missing');
    }

    _socket?.dispose();

    final completer = Completer<void>();

    final socket = io.io(
      url,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableForceNew()
          .setAuth({'apikey': apiKey})
          .build(),
    );

    _socket = socket;

    socket.onConnect((_) {
      debugPrint('Socket.IO connected');

      if (!completer.isCompleted) {
        completer.complete();
      }
    });

    socket.onConnectError((error) {
      debugPrint('Socket.IO connection failed: $error');

      if (!completer.isCompleted) {
        completer.completeError(
          StateError('Socket.IO connection failed'),
        );
      }
    });

    socket.onDisconnect((_) {
      debugPrint('Socket.IO disconnected');
    });

    socket.onError((error) {
      debugPrint('Socket.IO error: $error');
    });

    socket.connect();

    try {
      await completer.future.timeout(
        const Duration(seconds: 15),
      );
    } catch (e) {
      socket.dispose();

      if (identical(_socket, socket)) {
        _socket = null;
      }

      rethrow;
    }
  }

  bool sendData(Map<String, dynamic> data) {
    final socket = _socket;

    if (socket == null || !socket.connected) {
      debugPrint('Socket.IO is not connected');
      return false;
    }

    try {
      socket.emit('send-beacon-stream', data);

      debugPrint(
        'Data emitted | Type: ${data['type']}',
      );

      return true;
    } catch (e) {
      debugPrint('Failed to emit data: $e');
      return false;
    }
  }

  Future<void> disconnect() async {
    _socket?.dispose();
    _socket = null;

    debugPrint('Socket.IO closed');
  }
}