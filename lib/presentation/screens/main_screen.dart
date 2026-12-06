import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'analyze_screen.dart';
import 'charts_screen.dart';
import 'ai_chat_screen.dart';
import 'signals_screen.dart';
import 'converter_screen.dart';
import 'home_market_screen.dart';
import 'scalp_scanner_screen.dart';
import 'auto_trader_screen.dart';
import 'analytics_screen.dart';
import 'settings_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  // Default to Tab 1 (الرسوم البيانية) or Tab 0 (تحليل) as in the screenshots
  int _currentIndex = 1; // Charts tab by default like Screenshot 1

  final List<Widget> _screens = const [
    AnalyzeScreen(),       // 0: تحليل (Screenshot 2)
    ChartsScreen(),        // 1: الرسوم البيانية (Screenshot 1)
    AiChatScreen(),        // 2: محادثة الذكاء
    SignalsScreen(),       // 3: الإشارات
    ConverterScreen(),     // 4: محول العملات
    MoreToolsScreen(),     // 5: المزيد
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF0A0A0A),
          border: Border(top: BorderSide(color: Color(0xFF1F1F1F), width: 1)),
        ),
        child: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (index) => setState(() => _currentIndex = index),
          backgroundColor: const Color(0xFF0A0A0A),
          selectedItemColor: AppTheme.gold,
          unselectedItemColor: const Color(0xFF6B6B6B),
          type: BottomNavigationBarType.fixed,
          elevation: 0,
          selectedFontSize: 11,
          unselectedFontSize: 10.5,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.document_scanner_outlined, size: 22),
              activeIcon: Icon(Icons.document_scanner_rounded, size: 23),
              label: 'تحليل',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.candlestick_chart_outlined, size: 22),
              activeIcon: Icon(Icons.candlestick_chart_rounded, size: 23),
              label: 'الرسوم البيانية',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline_rounded, size: 22),
              activeIcon: Icon(Icons.chat_bubble_rounded, size: 23),
              label: 'محادثة الذكاء',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.podcasts_outlined, size: 22),
              activeIcon: Icon(Icons.podcasts_rounded, size: 23),
              label: 'الإشارات',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.swap_horiz_rounded, size: 22),
              activeIcon: Icon(Icons.swap_horizontal_circle_rounded, size: 23),
              label: 'محول العملات',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.more_horiz_rounded, size: 22),
              activeIcon: Icon(Icons.more_horiz_rounded, size: 23),
              label: 'المزيد',
            ),
          ],
        ),
      ),
    );
  }
}

class MoreToolsScreen extends StatelessWidget {
  const MoreToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('المزيد من الأدوات والتفضيلات'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildOptionTile(
            context,
            icon: Icons.smart_toy_rounded,
            title: 'روبوت التداول التلقائي وربط MT5 🤖',
            subtitle: 'تنفيذ وإدارة وإلغاء الصفقات آلياً (Paper / MetaApi / جسر .mq5)',
            destination: const AutoTraderScreen(),
          ),
          const SizedBox(height: 12),
          _buildOptionTile(
            context,
            icon: Icons.flash_on_rounded,
            title: 'ماسح السكالبينج الفوري (1m / 3m / 5m) ⚡',
            subtitle: 'تشغيل 4 استراتيجيات سكالبينج احترافية + مستويات SL/TP1-3 الدقيقة',
            destination: const ScalpScannerScreen(),
          ),
          const SizedBox(height: 12),
          _buildOptionTile(
            context,
            icon: Icons.insights_rounded,
            title: 'لوحة تحليلات الأداء والتعلّم الذاتي 📊',
            subtitle: 'منحنى نمو المحفظة، خريطة الجلسات، وأوزان التعلّم الذاتي المباشرة',
            destination: const AnalyticsScreen(),
          ),
          const SizedBox(height: 12),
          _buildOptionTile(
            context,
            icon: Icons.show_chart_rounded,
            title: 'قائمة الأسعار المباشرة الكاملة',
            subtitle: 'استعراض كل أزواج الكريبتو والمعادن والفوركس الحية',
            destination: const HomeMarketScreen(),
          ),
          const SizedBox(height: 12),
          _buildOptionTile(
            context,
            icon: Icons.tune_rounded,
            title: 'إعدادات نموذج الذكاء الاصطناعي (AI Keys)',
            subtitle: 'ربط مفتاح OpenAI GPT-4o أو Google Gemini 1.5 Pro للتحليل الخارق',
            destination: const SettingsScreen(),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget destination,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF242424)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => destination));
        },
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppTheme.gold.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppTheme.gold, size: 24),
        ),
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5)),
        subtitle: Text(subtitle, style: const TextStyle(color: Color(0xFF888888), fontSize: 12)),
        trailing: const Icon(Icons.arrow_forward_ios_rounded, color: Color(0xFF555555), size: 16),
      ),
    );
  }
}
