import 'package:flutter/material.dart';
import '../services/binance_service.dart';
import '../services/gateio_service.dart';
import '../services/bybit_service.dart';
import '../services/kucoin_service.dart';

class ArbitrageAlertRecord {
  final DateTime timestamp;
  final String symbol;
  final double spreadPercent;
  final double binancePrice;
  final String otherExchange;
  final double otherPrice;

  ArbitrageAlertRecord({
    required this.timestamp,
    required this.symbol,
    required this.spreadPercent,
    required this.binancePrice,
    required this.otherExchange,
    required this.otherPrice,
  });
}

class CoinData {
  final String symbol;
  final String name;
  double binancePrice = 0.0;
  double gateioPrice = 0.0;
  double bybitPrice = 0.0;
  double kucoinPrice = 0.0;
  bool alertShown = false;

  CoinData({required this.symbol, required this.name});

  List<Map<String, dynamic>> get activePrices {
    List<Map<String, dynamic>> prices = [];
    if (binancePrice > 0) prices.add({'exchange': 'Binance', 'price': binancePrice});
    if (gateioPrice > 0) prices.add({'exchange': 'Gate.io', 'price': gateioPrice});
    if (bybitPrice > 0) prices.add({'exchange': 'Bybit', 'price': bybitPrice});
    if (kucoinPrice > 0) prices.add({'exchange': 'KuCoin', 'price': kucoinPrice});
    return prices;
  }

  double get maxPrice {
    final prices = activePrices;
    if (prices.isEmpty) return 0.0;
    return prices.map((p) => p['price'] as double).reduce((a, b) => a > b ? a : b);
  }

  double get minPrice {
    final prices = activePrices;
    if (prices.isEmpty) return 0.0;
    return prices.map((p) => p['price'] as double).reduce((a, b) => a < b ? a : b);
  }

  double get spreadPercent {
    if (activePrices.length < 2) return 0.0;
    // We prioritize Binance vs others, or just max vs min.
    // The user said "binance id our priority" and "compair both exchange into popup".
    // I will calculate max spread across all 4, but the popup will focus on Binance.
    double diff = maxPrice - minPrice;
    return (diff / minPrice) * 100;
  }
  
  double get spreadAmount {
    if (activePrices.length < 2) return 0.0;
    return maxPrice - minPrice;
  }
  
  String get maxExchangeName {
    final prices = activePrices;
    if (prices.isEmpty) return '';
    var maxObj = prices.reduce((a, b) => (a['price'] as double) > (b['price'] as double) ? a : b);
    return maxObj['exchange'];
  }
  
  String get minExchangeName {
    final prices = activePrices;
    if (prices.isEmpty) return '';
    var minObj = prices.reduce((a, b) => (a['price'] as double) < (b['price'] as double) ? a : b);
    return minObj['exchange'];
  }
}

class ExchangePriceProvider extends ChangeNotifier {
  List<CoinData> coinList = [
    CoinData(symbol: 'BTC', name: 'Bitcoin'),
    CoinData(symbol: 'ETH', name: 'Ethereum'),
    CoinData(symbol: 'SOL', name: 'Solana'),
    CoinData(symbol: 'BNB', name: 'BNB'),
    CoinData(symbol: 'XRP', name: 'XRP'),
    CoinData(symbol: 'DOGE', name: 'Dogecoin'),
    CoinData(symbol: 'ADA', name: 'Cardano'),
    CoinData(symbol: 'AVAX', name: 'Avalanche'),
    CoinData(symbol: 'DOT', name: 'Polkadot'),
    CoinData(symbol: 'LINK', name: 'Chainlink'),
    CoinData(symbol: 'MATIC', name: 'Polygon'),
    CoinData(symbol: 'SHIB', name: 'Shiba Inu'),
    CoinData(symbol: 'LTC', name: 'Litecoin'),
    CoinData(symbol: 'TRX', name: 'TRON'),
    CoinData(symbol: 'UNI', name: 'Uniswap'),
    CoinData(symbol: 'ATOM', name: 'Cosmos'),
    CoinData(symbol: 'XMR', name: 'Monero'),
    CoinData(symbol: 'ETC', name: 'Ethereum Classic'),
    CoinData(symbol: 'BCH', name: 'Bitcoin Cash'),
    CoinData(symbol: 'ALGO', name: 'Algorand'),
    CoinData(symbol: 'VET', name: 'VeChain'),
    CoinData(symbol: 'FIL', name: 'Filecoin'),
    CoinData(symbol: 'AAVE', name: 'Aave'),
    CoinData(symbol: 'EGLD', name: 'MultiversX'),
    CoinData(symbol: 'EOS', name: 'EOS'),
    CoinData(symbol: 'XTZ', name: 'Tezos'),
    CoinData(symbol: 'FTM', name: 'Fantom'),
    CoinData(symbol: 'SAND', name: 'The Sandbox'),
    CoinData(symbol: 'MANA', name: 'Decentraland'),
    CoinData(symbol: 'THETA', name: 'Theta Network'),
    CoinData(symbol: 'AXS', name: 'Axie Infinity'),
    CoinData(symbol: 'GALA', name: 'Gala'),
  ];
  
  late Map<String, CoinData> coins;

  late BinanceService _binanceService;
  late GateioService _gateioService;
  late BybitService _bybitService;
  late KucoinService _kucoinService;

  List<ArbitrageAlertRecord> alertHistory = [];

  // Callback to trigger Snackbar in the UI
  Function(CoinData)? onSpreadAlert;
  
  DateTime _lastSortTime = DateTime.now();

  ExchangePriceProvider() {
    coins = { for (var c in coinList) c.symbol : c };
    
    _binanceService = BinanceService(
      onData: (symbol, price, change, changePercent) {
        if (coins.containsKey(symbol)) {
          coins[symbol]!.binancePrice = price;
          _checkSpread(coins[symbol]!);
          _throttledNotifyAndSort();
        }
      },
      onError: (error) => debugPrint('Binance error: $error'),
    );

    _gateioService = GateioService(
      onData: (symbol, price, change, changePercent) {
        if (coins.containsKey(symbol)) {
          coins[symbol]!.gateioPrice = price;
          _checkSpread(coins[symbol]!);
          _throttledNotifyAndSort();
        }
      },
      onError: (error) => debugPrint('Gate.io error: $error'),
    );
    
    _bybitService = BybitService(
      onData: (symbol, price) {
        if (coins.containsKey(symbol)) {
          coins[symbol]!.bybitPrice = price;
          _checkSpread(coins[symbol]!);
          _throttledNotifyAndSort();
        }
      },
      onError: (error) => debugPrint('Bybit error: $error'),
    );

    _kucoinService = KucoinService(
      onData: (symbol, price) {
        if (coins.containsKey(symbol)) {
          coins[symbol]!.kucoinPrice = price;
          _checkSpread(coins[symbol]!);
          _throttledNotifyAndSort();
        }
      },
      onError: (error) => debugPrint('KuCoin error: $error'),
    );

    connectAll();
  }

  void connectAll() {
    final symbols = coins.keys.toList();
    _binanceService.connect(symbols);
    _gateioService.connect(symbols);
    _bybitService.connect(symbols);
    _kucoinService.connect(symbols);
  }

  void clearHistory() {
    alertHistory.clear();
    notifyListeners();
  }

  void _checkSpread(CoinData coin) {
    // Check if spread vs Binance is > 1% since Binance is priority
    if (coin.binancePrice > 0 && coin.activePrices.length > 1) {
      // Find the exchange with the biggest difference compared to Binance
      double maxDiff = 0.0;
      for (var p in coin.activePrices) {
        if (p['exchange'] != 'Binance') {
          double diff = (p['price'] - coin.binancePrice).abs();
          double percent = (diff / coin.binancePrice) * 100;
          if (percent > maxDiff) maxDiff = percent;
        }
      }
      
      if (maxDiff >= 1.0 && !coin.alertShown) {
        coin.alertShown = true;
        
        // Find the specific exchange that triggered the max diff
        String otherExchangeName = '';
        double otherExchangePrice = 0.0;
        for (var p in coin.activePrices) {
          if (p['exchange'] != 'Binance') {
            double diff = (p['price'] - coin.binancePrice).abs();
            double percent = (diff / coin.binancePrice) * 100;
            if (percent == maxDiff) {
              otherExchangeName = p['exchange'];
              otherExchangePrice = p['price'];
              break;
            }
          }
        }

        // Add to history
        alertHistory.insert(0, ArbitrageAlertRecord(
          timestamp: DateTime.now(),
          symbol: coin.symbol,
          spreadPercent: maxDiff,
          binancePrice: coin.binancePrice,
          otherExchange: otherExchangeName,
          otherPrice: otherExchangePrice,
        ));

        if (onSpreadAlert != null) {
          onSpreadAlert!(coin);
        }
        // Reset alert after 30 seconds to avoid spam
        Future.delayed(const Duration(seconds: 30), () {
          coin.alertShown = false;
        });
      }
    }
  }
  
  void _throttledNotifyAndSort() {
    final now = DateTime.now();
    if (now.difference(_lastSortTime).inMilliseconds > 1000) {
      _lastSortTime = now;
      // Sort by spreadPercent descending
      coinList.sort((a, b) => b.spreadPercent.compareTo(a.spreadPercent));
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _binanceService.disconnect();
    _gateioService.disconnect();
    _bybitService.disconnect();
    _kucoinService.disconnect();
    super.dispose();
  }
}
