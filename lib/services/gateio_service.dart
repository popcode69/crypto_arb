import 'dart:convert';
import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';

class GateioService {
  WebSocketChannel? _channel;
  final Function(String symbol, double price, double change, double changePercent) onData;
  final Function(String error) onError;
  List<String> _currentSymbols = [];
  Timer? _pingTimer;

  // Map for symbols that have different names on Gate.io
  final Map<String, String> _gateioSymbolMapping = {
    'MATIC': 'POL',     // MATIC was rebranded to POL on Gate.io
    // Add other mappings if needed
  };

  GateioService({required this.onData, required this.onError});

  void connect(List<String> symbols) {
    disconnect();
    _currentSymbols = symbols;

    // Convert symbols to Gate.io format with proper mapping
    List<String> payload = _currentSymbols.map((s) {
      String gateSymbol = _gateioSymbolMapping[s] ?? s;
      return '${gateSymbol.toUpperCase()}_USDT';
    }).toList();

    try {
      final wsUrl = Uri.parse('wss://api.gateio.ws/ws/v4/');
      _channel = WebSocketChannel.connect(wsUrl);


      _channel!.stream.listen(
            (message) {

          final data = jsonDecode(message);

          // Handle subscription confirmation and errors
          if (data['event'] == 'subscribe' && data['channel'] == 'spot.tickers') {
            if (data['error'] != null) {
              print("Gate.io Subscription error: ${data['error']}");
              String errMsg = data['error']['message'].toString();
              if (errMsg.contains('unknown currency pair: ')) {
                 String badSymbol = errMsg.split('unknown currency pair: ').last.trim();
                 print("Removing invalid Gate.io symbol: $badSymbol");
                 payload.remove(badSymbol);
                 
                 if (payload.isNotEmpty) {
                   final retryMsg = {
                     "time": DateTime.now().millisecondsSinceEpoch ~/ 1000,
                     "channel": "spot.tickers",
                     "event": "subscribe",
                     "payload": payload
                   };
                   _channel!.sink.add(jsonEncode(retryMsg));
                 }
              }
            } else {
              print("Gate.io Subscription confirmed");
            }
          }

          // Handle ticker updates
          if (data['channel'] == 'spot.tickers' && data['event'] == 'update') {
            final result = data['result'];
            if (result != null) {
              String rawSymbol = result['currency_pair'].toString();
              String gateSymbol = rawSymbol.split('_')[0];

              // Map back to original symbol if needed
              String symbol = _getOriginalSymbol(gateSymbol);

              double price = double.tryParse(result['last'].toString()) ?? 0.0;
              double changePercent = double.tryParse(result['change_percentage'].toString()) ?? 0.0;

              // Calculate change price
              double oldPrice = price / (1 + (changePercent / 100));
              double change = price - oldPrice;

              onData(symbol, price, change, changePercent);
            }
          }

          // Handle pong responses
          if (data['channel'] == 'spot.pong') {
            print("Gate.io Pong received");
          }
        },
        onError: (error) {
          debugPrint('Gate.io WS Error: $error');
          onError(error.toString());
          _reconnect();
        },
        onDone: () {
          debugPrint('Gate.io WS Closed');
          if (_channel != null) {
            _reconnect();
          }
        },
      );

      // Send subscription message with correct format
      final subscribeMsg = {
        "time": DateTime.now().millisecondsSinceEpoch ~/ 1000,
        "channel": "spot.tickers",
        "event": "subscribe",
        "payload": payload
      };

      print("Gate.io Subscribe message: ${jsonEncode(subscribeMsg)}");
      _channel!.sink.add(jsonEncode(subscribeMsg));

      // Setup ping timer to keep connection alive
      _pingTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
        if (_channel != null) {
          final pingMsg = {
            "time": DateTime.now().millisecondsSinceEpoch ~/ 1000,
            "channel": "spot.ping",
          };
          _channel!.sink.add(jsonEncode(pingMsg));
          print("Gate.io Ping sent");
        }
      });

    } catch (e) {
      print("Gate.io Connection error: $e");
      onError(e.toString());
      _reconnect();
    }
  }

  String _getOriginalSymbol(String gateSymbol) {
    // Find the original symbol if it was mapped
    for (var entry in _gateioSymbolMapping.entries) {
      if (entry.value == gateSymbol) {
        return entry.key;
      }
    }
    return gateSymbol;
  }

  void _reconnect() {
    if (_currentSymbols.isNotEmpty) {
      Future.delayed(const Duration(seconds: 5), () {
        if (_currentSymbols.isNotEmpty) {
          print("Gate.io Reconnecting...");
          connect(_currentSymbols);
        }
      });
    }
  }

  void disconnect() {
    print("Gate.io Disconnecting...");
    _currentSymbols = [];
    _pingTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
  }
}