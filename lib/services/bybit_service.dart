import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter/foundation.dart';
import 'dart:async';

class BybitService {
  WebSocketChannel? _channel;
  final Function(String symbol, double price) onData;
  final Function(String error) onError;
  List<String> _currentSymbols = [];
  Timer? _pingTimer;

  BybitService({required this.onData, required this.onError});

  void connect(List<String> symbols) {
    disconnect();
    _currentSymbols = symbols;

    List<String> args = _currentSymbols.map((s) => 'tickers.${s}USDT').toList();

    try {
      final wsUrl = Uri.parse('wss://stream.bybit.com/v5/public/spot');
      _channel = WebSocketChannel.connect(wsUrl);

      // Bybit allows max 10 args per request, we use 5 to be extremely safe
      for (var i = 0; i < args.length; i += 5) {
        final chunk = args.sublist(i, i + 5 > args.length ? args.length : i + 5);
        final subscribeMsg = jsonEncode({
          "op": "subscribe",
          "args": chunk
        });
        _channel!.sink.add(subscribeMsg);
      }

      // Bybit requires a ping every 20 seconds
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (timer) {
        if (_channel != null) {
          _channel!.sink.add(jsonEncode({"op": "ping"}));
        }
      });

      final currentChannel = _channel;
      currentChannel!.stream.listen(
        (message) {
          final data = jsonDecode(message);
          if (data['success'] == false && data['op'] == 'subscribe') {
            print("Bybit Subscription error: ${data['ret_msg']}");
            String errMsg = data['ret_msg'].toString();
            // Expected format: "error:invalid topic: tickers.XMRUSDT"
            if (errMsg.contains('tickers.')) {
              String rawTopicEnd = errMsg.split('tickers.').last;
              String cleanTopicEnd = rawTopicEnd.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
              String badTopic = 'tickers.$cleanTopicEnd';
              print("Removing invalid Bybit topic: $badTopic");
              args.remove(badTopic);
              
              if (args.isNotEmpty) {
                for (var i = 0; i < args.length; i += 5) {
                  final chunk = args.sublist(i, i + 5 > args.length ? args.length : i + 5);
                  final retryMsg = jsonEncode({
                    "op": "subscribe",
                    "args": chunk
                  });
                  _channel!.sink.add(retryMsg);
                }
              }
            }
          }

          if (data['topic'] != null && data['data'] != null) {
            String topic = data['topic'].toString();
            if (topic.startsWith('tickers.')) {
              Map<String, dynamic> payload = data['data'];
              if (payload['lastPrice'] != null) {
                String symbol = payload['symbol'].toString().replaceAll('USDT', '');
                double price = double.tryParse(payload['lastPrice'].toString()) ?? 0.0;
                onData(symbol, price);
              }
            }
          }
        },
        onError: (error) {
          debugPrint('Bybit WS Error: $error');
          onError(error.toString());
          _reconnect();
        },
        onDone: () {
          debugPrint('Bybit WS Closed');
          if (_channel == currentChannel) {
            _reconnect();
          }
        },
      );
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
