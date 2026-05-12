import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gate.io WebSocket Test', () async {
    var symbols = ['BTC', 'ETH', 'SOL'];
    var gateioPayload = symbols.map((s) => '\${s}_USDT').toList();
    
    var socket = await WebSocket.connect('wss://api.gateio.ws/ws/v4/');
    var completer = dynamic;
    
    socket.listen((msg) {
      print('GATEIO RCV: \$msg');
    });

    var req = {
      'time': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'channel': 'spot.tickers',
      'event': 'subscribe',
      'payload': gateioPayload
    };
    
    socket.add(jsonEncode(req));
    
    await Future.delayed(Duration(seconds: 3));
    socket.close();
  });
}
