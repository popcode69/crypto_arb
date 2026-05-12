import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:async';

class KucoinService {
  WebSocketChannel? _channel;
  final Function(String symbol, double price) onData;
  final Function(String error) onError;
  List<String> _currentSymbols = [];
  Timer? _pingTimer;

  KucoinService({required this.onData, required this.onError});

  Future<void> connect(List<String> symbols) async {
    disconnect();
    _currentSymbols = symbols;

    try {
      // 1. Fetch dynamic WebSocket token
      final response = await http.post(
        Uri.parse('https://api.kucoin.com/api/v1/bullet-public'),
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)',
          'Accept': 'application/json',
        },
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['code'] == '200000') {
          final token = data['data']['token'];
          final endpoint = data['data']['instanceServers'][0]['endpoint'];
          
          final wsUrl = Uri.parse('$endpoint?token=$token');
          _channel = WebSocketChannel.connect(wsUrl);

          // 2. Subscribe to market ticker for all coins
          String topicString = _currentSymbols.map((s) => '${s}-USDT').join(',');
          
          final subscribeMsg = jsonEncode({
            "id": DateTime.now().millisecondsSinceEpoch,
            "type": "subscribe",
            "topic": "/market/ticker:$topicString",
            "response": true
          });
          
          _channel!.sink.add(subscribeMsg);

          // KuCoin requires ping interval from instanceServers, usually ~18 seconds
          final pingInterval = data['data']['instanceServers'][0]['pingInterval'] ?? 18000;
          _pingTimer = Timer.periodic(Duration(milliseconds: pingInterval), (timer) {
            if (_channel != null) {
              _channel!.sink.add(jsonEncode({
                "id": DateTime.now().millisecondsSinceEpoch,
                "type": "ping"
              }));
            }
          });

          final currentChannel = _channel;
          currentChannel!.stream.listen(
            (message) {
              final payload = jsonDecode(message);
              if (payload['type'] == 'message' && payload['subject'] == 'trade.ticker') {
                String topic = payload['topic'].toString();
                // topic is like /market/ticker:BTC-USDT
                String rawSymbol = topic.split(':')[1];
                String symbol = rawSymbol.split('-')[0]; // Extract 'BTC'
                
                final tickerData = payload['data'];
                double price = double.tryParse(tickerData['price'].toString()) ?? 0.0;
                
                onData(symbol, price);
              }
            },
            onError: (error) {
              debugPrint('KuCoin WS Error: $error');
              onError(error.toString());
              _reconnect();
            },
            onDone: () {
              debugPrint('KuCoin WS Closed');
              if (_channel == currentChannel) {
                _reconnect();
              }
            },
          );
        } else {
          onError('Failed to get KuCoin token');
          _reconnect();
        }
      }
    } catch (e) {
      onError(e.toString());
      _reconnect();
    }
  }

  void _reconnect() {
    if (_currentSymbols.isNotEmpty) {
      Future.delayed(const Duration(seconds: 3), () {
        if (_currentSymbols.isNotEmpty) {
          connect(_currentSymbols);
        }
      });
    }
  }

  void disconnect() {
    _currentSymbols = [];
    _pingTimer?.cancel();
    _channel?.sink.close();
    _channel = null;
  }
}
