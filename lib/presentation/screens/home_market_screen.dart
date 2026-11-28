import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/market_item.dart';
import '../providers/market_provider.dart';
import '../providers/settings_provider.dart';
import 'chart_webview_screen.dart';

class HomeMarketScreen extends StatelessWidget {
  const HomeMarketScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketProvider>();
    final settings = context.watch<SettingsProvider>();
    final currencyFormat = NumberFormat('#,##0.00', 'en_US');

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/icon/app_icon.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.candlestick_chart_rounded, color: AppTheme.primary, size: 24),
              ),
            ),
            const SizedBox(width: 10),
            const Text('AI TRADEX TRADING'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => market.refreshPrices(),
            tooltip: 'تحديث الأسعار',
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.primary,
        backgroundColor: AppTheme.surface,
        onRefresh: () => market.loadMarketData(),
        child: CustomScrollView(
          slivers: [
            // Top Overview Card
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF131D2D), Color(0xFF17243B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.primary.withOpacity(0.3), width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withOpacity(0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'حالة السوق والذكاء الاصطناعي',
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Row(
                              children: [
                                CircleAvatar(radius: 3, backgroundColor: AppTheme.primary),
                                SizedBox(width: 5),
                                Text(
                                  'مباشر',
                                  style: TextStyle(color: AppTheme.primary, fontSize: 11, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'أسعار لحظية مباشرة من Binance و Yahoo Finance مع ربط فوري بمحرك TradingView و OpenAI.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Search Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: TextField(
                    onChanged: (val) => market.setSearchQuery(val),
                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
                    decoration: const InputDecoration(
                      hintText: 'ابحث عن زوج أو عملة (مثال: BTC, XAU, EUR)...',
                      hintStyle: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                      prefixIcon: Icon(Icons.search_rounded, color: AppTheme.textSecondary, size: 20),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ),
            ),

            // Category Filter Pills
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                child: Row(
                  children: [
                    _buildFilterChip(context, 'الكل', MarketFilter.all, market),
                    const SizedBox(width: 8),
                    _buildFilterChip(context, 'العملات الرقمية', MarketFilter.cryptos, market),
                    const SizedBox(width: 8),
                    _buildFilterChip(context, 'المعادن والسلع', MarketFilter.commodities, market),
                    const SizedBox(width: 8),
                    _buildFilterChip(context, 'الفوركس', MarketFilter.forex, market),
                  ],
                ),
              ),
            ),

            // Market Items List
            if (market.isLoading && market.filteredItems.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                ),
              )
            else if (market.filteredItems.isEmpty)
              const SliverFillRemaining(
                child: Center(
                  child: Text(
                    'لا توجد أزواج تطابق البحث.',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = market.filteredItems[index];
                      return _buildMarketCard(context, item, currencyFormat, settings);
                    },
                    childCount: market.filteredItems.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(BuildContext context, String title, MarketFilter filter, MarketProvider market) {
    final isSelected = market.activeFilter == filter;
    return InkWell(
      onTap: () => market.setFilter(filter),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppTheme.primary : AppTheme.border,
          ),
        ),
        child: Text(
          title,
          style: TextStyle(
            color: isSelected ? Colors.black : AppTheme.textSecondary,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildMarketCard(
    BuildContext context,
    MarketItem item,
    NumberFormat currencyFormat,
    SettingsProvider settings,
  ) {
    final isFav = settings.isFavorite(item.symbol);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border, width: 1),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChartWebviewScreen(
                symbol: item.symbol,
                displayName: '${item.name} (${item.symbol})',
              ),
            ),
          );
        },
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              item.name.isNotEmpty ? item.name.substring(0, item.name.length > 3 ? 3 : item.name.length) : '—',
              style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ),
        ),
        title: Row(
          children: [
            Text(
              item.name,
              style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                item.category,
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w600),
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: () => settings.toggleFavorite(item.symbol),
              child: Icon(
                isFav ? Icons.star_rounded : Icons.star_border_rounded,
                color: isFav ? AppTheme.warning : AppTheme.textMuted,
                size: 18,
              ),
            ),
          ],
        ),
        subtitle: Text(
          item.symbol,
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '\$${currencyFormat.format(item.currentPrice)}',
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: item.isPositive ? AppTheme.primary.withOpacity(0.15) : AppTheme.danger.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${item.isPositive ? '+' : ''}${item.priceChangePercent24h.toStringAsFixed(2)}%',
                style: TextStyle(
                  color: item.isPositive ? AppTheme.primary : AppTheme.danger,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
