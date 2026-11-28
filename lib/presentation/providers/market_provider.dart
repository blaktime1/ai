import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../data/models/market_item.dart';
import '../../data/services/market_data_service.dart';

enum MarketFilter { all, cryptos, commodities, forex }

class MarketProvider extends ChangeNotifier {
  final MarketDataService _service = MarketDataService();

  List<MarketItem> _cryptos = [];
  List<MarketItem> _traditional = [];
  bool _isLoading = false;
  String _searchQuery = '';
  MarketFilter _activeFilter = MarketFilter.all;
  Timer? _pollingTimer;

  List<MarketItem> get allItems => [..._cryptos, ..._traditional];

  List<MarketItem> get filteredItems {
    final List<MarketItem> base;
    switch (_activeFilter) {
      case MarketFilter.cryptos:
        base = _cryptos;
        break;
      case MarketFilter.commodities:
        base = _traditional.where((i) => i.category == 'Commodity').toList();
        break;
      case MarketFilter.forex:
        base = _traditional.where((i) => i.category == 'Forex').toList();
        break;
      case MarketFilter.all:
        base = allItems;
        break;
    }

    if (_searchQuery.trim().isEmpty) return base;
    return base.where((item) {
      final q = _searchQuery.toLowerCase();
      return item.symbol.toLowerCase().contains(q) || item.name.toLowerCase().contains(q);
    }).toList();
  }

  bool get isLoading => _isLoading;
  MarketFilter get activeFilter => _activeFilter;
  String get searchQuery => _searchQuery;

  MarketProvider() {
    loadMarketData();
    // Auto-refresh prices every 15 seconds
    _pollingTimer = Timer.periodic(const Duration(seconds: 15), (_) => refreshPrices());
  }

  void setFilter(MarketFilter filter) {
    _activeFilter = filter;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> loadMarketData() async {
    _isLoading = true;
    notifyListeners();

    await Future.wait([
      _service.fetchPopularCryptos().then((res) {
        if (res.isNotEmpty) _cryptos = res;
      }),
      _service.fetchTraditionalAssets().then((res) {
        if (res.isNotEmpty) _traditional = res;
      }),
    ]);

    _isLoading = false;
    notifyListeners();
  }

  Future<void> refreshPrices() async {
    final newCryptos = await _service.fetchPopularCryptos();
    if (newCryptos.isNotEmpty) _cryptos = newCryptos;

    final newTraditional = await _service.fetchTraditionalAssets();
    if (newTraditional.isNotEmpty) _traditional = newTraditional;

    notifyListeners();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}
