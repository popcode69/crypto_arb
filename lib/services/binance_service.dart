import 'dart:convert';
import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';

class BinanceService {
  WebSocketChannel? _channel;
  final Function(String symbol, double price, double change, double changePercent) onData;
  final Function(String error) onError;
  List<String> _currentSymbols = [];
  Timer? _pingTimer;
  bool _isConnecting = false;

  BinanceService({required this.onData, required this.onError});

  void connect(List<String> symbols) {
    if (_isConnecting) {
      print("Binance: Already connecting, skipping...");
      return;
    }

    disconnect();
    _currentSymbols = symbols;
    _isConnecting = true;

    // Binance combined stream URL
    // Format: wss://stream.binance.com:9443/stream?streams=btcusdt@ticker/ethusdt@ticker
    List<String> streams = _currentSymbols.map((s) => '${s.toLowerCase()}usdt@ticker').toList();
    final wsUrl = Uri.parse('wss://stream.binance.com:9443/stream?streams=${streams.join("/")}');

    print("Binance Connecting to: $wsUrl");

    try {
      _channel = WebSocketChannel.connect(wsUrl);

      // Setup heartbeat to keep connection alive
      _pingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
        if (_channel != null) {
          // Binance expects pong frames, but WebSocketChannel handles this
          print("Binance: Keeping connection alive");
        }
      });

      final currentChannel = _channel;
      currentChannel!.stream.listen(
            (message) {
          final data = jsonDecode(message);

          // Combined stream data is wrapped in 'data' field
          dynamic tickerData;
          if (data['data'] != null) {
            tickerData = data['data'];
          } else {
            tickerData = data;
          }

          // Check if this is a ticker update
          if (tickerData['e'] == '24hrTicker' && tickerData['s'] != null) {
            String fullSymbol = tickerData['s'].toString();
            String symbol = fullSymbol.replaceAll('USDT', '');
            double price = double.tryParse(tickerData['c'].toString()) ?? 0.0;
            double change = double.tryParse(tickerData['p'].toString()) ?? 0.0;
            double changePercent = double.tryParse(tickerData['P'].toString()) ?? 0.0;

            onData(symbol, price, change, changePercent);
          }
        },
        onError: (error) {
          debugPrint('Binance WS Error: $error');
          onError(error.toString());
          _isConnecting = false;
          _reconnect();
        },
        onDone: () {
          debugPrint('Binance WS Closed');
          _isConnecting = false;
          if (_channel == currentChannel) {
            _reconnect();
          }
        },
      );

      _isConnecting = false;
    } catch (e) {
      print("Binance Connection error: $e");
      onError(e.toString());
      _isConnecting = false;
      _reconnect();
    }
  }

  void _reconnect() {
    if (_currentSymbols.isNotEmpty && !_isConnecting) {
      print("Binance: Reconnecting in 5 seconds...");
      Future.delayed(const Duration(seconds: 5), () {
        if (_currentSymbols.isNotEmpty) {
          connect(_currentSymbols);
        }
      });
    }
  }

  void disconnect() {
    print("Binance: Disconnecting...");
    _currentSymbols = [];
    _pingTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
    _isConnecting = false;
  }
}