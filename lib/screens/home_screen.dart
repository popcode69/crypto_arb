import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/price_provider.dart';
import '../utils/formatters.dart';
import 'history_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _searchQuery = '';
  // 8438425044
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<ExchangePriceProvider>(context, listen: false);
      provider.onSpreadAlert = (coin) {
        if (!mounted) return;
        
        // Find which exchange has max diff with Binance
        double maxDiff = 0.0;
        String otherExchange = '';
        double otherPrice = 0.0;
        for (var p in coin.activePrices) {
          if (p['exchange'] != 'Binance') {
            double diff = (p['price'] - coin.binancePrice).abs();
            double percent = (diff / coin.binancePrice) * 100;
            if (percent > maxDiff) {
              maxDiff = percent;
              otherExchange = p['exchange'];
              otherPrice = p['price'];
            }
          }
        }
        
        if (maxDiff >= 1.0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⚠️ Arbitrage Alert! ${coin.symbol} spread is ${maxDiff.toStringAsFixed(2)}%',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Binance: ${Formatters.formatPrice(coin.binancePrice)}  |  $otherExchange: ${Formatters.formatPrice(otherPrice)}',
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFFE53935), // Red alert
              duration: const Duration(seconds: 10),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'DISMISS',
                textColor: Colors.white,
                onPressed: () {
                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                },
              ),
            ),
          );
        }
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D0D),
      appBar: AppBar(
        title: const Text('CryptoArb Pro', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1A1A2E),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history, color: Colors.white70),
            tooltip: 'View Alert History',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const HistoryScreen()),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _buildSearchBar(),
            _buildTableHeader(),
            Expanded(
              child: Consumer<ExchangePriceProvider>(
                builder: (context, provider, child) {
                  final coins = provider.coinList.where((c) {
                    final query = _searchQuery.toLowerCase();
                    return c.symbol.toLowerCase().contains(query) || 
                           c.name.toLowerCase().contains(query);
                  }).toList();
                  
                  return ListView.builder(
                    itemCount: coins.length,
                    itemBuilder: (context, index) {
                      return _buildTableRow(coins[index]);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: const Color(0xFF1A1A2E),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: TextField(
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          hintText: 'Search by coin or symbol...',
          hintStyle: const TextStyle(color: Colors.white38),
          prefixIcon: const Icon(Icons.search, color: Colors.white54),
          filled: true,
          fillColor: const Color(0xFF0D0D0D),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
        },
      ),
    );
  }

  Widget _buildTableHeader() {
    const style = TextStyle(color: Colors.white54, fontWeight: FontWeight.bold, fontSize: 11);
    return Container(
      color: const Color(0xFF1A1A2E),
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12.0),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text('Coin', style: style)),
          Expanded(flex: 3, child: Text('Binance', textAlign: TextAlign.right, style: style.copyWith(color: const Color(0xFFF0B90B)))),
          Expanded(flex: 3, child: Text('Gate.io', textAlign: TextAlign.right, style: style.copyWith(color: const Color(0xFF15B876)))),
          Expanded(flex: 3, child: Text('Bybit', textAlign: TextAlign.right, style: style.copyWith(color: const Color(0xFFFFB11A)))),
          Expanded(flex: 3, child: Text('KuCoin', textAlign: TextAlign.right, style: style.copyWith(color: const Color(0xFF00C8A0)))),
          Expanded(flex: 2, child: Text('Diff', textAlign: TextAlign.right, style: style)),
        ],
      ),
    );
  }

  Widget _buildTableRow(CoinData coin) {
    final bool isProfitable = coin.spreadPercent >= 0.1;
    final Color spreadColor = isProfitable ? const Color(0xFF00E676) : Colors.white38;
    const style = TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 10);

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 12.0),
      child: Row(
        children: [
          // Coin Info
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  coin.symbol,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white),
                ),
                Text(
                  coin.name,
                  style: const TextStyle(color: Colors.white54, fontSize: 9),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 3,
                ),
              ],
            ),
          ),
          // Prices
          Expanded(flex: 3, child: Text(coin.binancePrice > 0 ? Formatters.formatPrice(coin.binancePrice) : '...', textAlign: TextAlign.right, style: style)),
          Expanded(flex: 3, child: Text(coin.gateioPrice > 0 ? Formatters.formatPrice(coin.gateioPrice) : '...', textAlign: TextAlign.right, style: style)),
          Expanded(flex: 3, child: Text(coin.bybitPrice > 0 ? Formatters.formatPrice(coin.bybitPrice) : '...', textAlign: TextAlign.right, style: style)),
          Expanded(flex: 3, child: Text(coin.kucoinPrice > 0 ? Formatters.formatPrice(coin.kucoinPrice) : '...', textAlign: TextAlign.right, style: style)),
          // Spread
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: isProfitable ? spreadColor.withOpacity(0.15) : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${coin.spreadPercent.toStringAsFixed(2)}%',
                    style: TextStyle(color: spreadColor, fontWeight: FontWeight.bold, fontSize: 10),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
