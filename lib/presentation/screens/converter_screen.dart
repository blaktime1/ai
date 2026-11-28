import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/market_data_service.dart';

class ConverterScreen extends StatefulWidget {
  const ConverterScreen({super.key});

  @override
  State<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends State<ConverterScreen> {
  final MarketDataService _service = MarketDataService();
  final TextEditingController _amountController = TextEditingController(text: '1000');

  String _fromCurrency = 'USD';
  String _toCurrency = 'SAR';
  double _conversionResult = 0.0;
  bool _isLoading = false;
  Map<String, double> _rates = {};

  final List<String> _currencies = [
    'USD', 'EUR', 'GBP', 'SAR', 'AED', 'KWD', 'QAR', 'EGP', 'JOD', 'JPY', 'TRY', 'CAD', 'AUD'
  ];

  @override
  void initState() {
    super.initState();
    _fetchRates();
  }

  Future<void> _fetchRates() async {
    setState(() => _isLoading = true);
    final rates = await _service.fetchExchangeRates(_fromCurrency);
    if (mounted) {
      setState(() {
        _rates = rates;
        _isLoading = false;
        _calculateConversion();
      });
    }
  }

  void _calculateConversion() {
    final amount = double.tryParse(_amountController.text) ?? 0.0;
    if (_rates.containsKey(_toCurrency)) {
      final rate = _rates[_toCurrency]!;
      setState(() {
        _conversionResult = amount * rate;
      });
    }
  }

  void _swapCurrencies() {
    setState(() {
      final temp = _fromCurrency;
      _fromCurrency = _toCurrency;
      _toCurrency = temp;
    });
    _fetchRates();
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormat = NumberFormat('#,##0.00', 'en_US');

    return Scaffold(
      appBar: AppBar(
        title: const Text('محول العملات اللحظي'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                children: [
                  // Amount Field
                  TextField(
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 24, fontWeight: FontWeight.w700),
                    decoration: InputDecoration(
                      labelText: 'المبلغ المراد تحويله',
                      labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppTheme.border),
                      ),
                    ),
                    onChanged: (_) => _calculateConversion(),
                  ),

                  const SizedBox(height: 20),

                  // From and To Row
                  Row(
                    children: [
                      Expanded(
                        child: _buildCurrencyDropdown('من', _fromCurrency, (val) {
                          if (val != null) {
                            setState(() => _fromCurrency = val);
                            _fetchRates();
                          }
                        }),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: IconButton(
                          icon: const Icon(Icons.swap_horiz_rounded, color: AppTheme.primary, size: 28),
                          onPressed: _swapCurrencies,
                        ),
                      ),
                      Expanded(
                        child: _buildCurrencyDropdown('إلى', _toCurrency, (val) {
                          if (val != null) {
                            setState(() => _toCurrency = val);
                            _calculateConversion();
                          }
                        }),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Result Box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.primary.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'النتيجة المحسوبة فورياً:',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        if (_isLoading)
                          const CircularProgressIndicator(color: AppTheme.primary)
                        else ...[
                          Text(
                            '${currencyFormat.format(_conversionResult)} $_toCurrency',
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (_rates.containsKey(_toCurrency))
                            Text(
                              '1 $_fromCurrency = ${_rates[_toCurrency]?.toStringAsFixed(4)} $_toCurrency',
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrencyDropdown(String label, String value, ValueChanged<String?> onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      dropdownColor: AppTheme.surfaceLight,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppTheme.border),
        ),
      ),
      items: _currencies.map((c) {
        return DropdownMenuItem(
          value: c,
          child: Text(c, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }
}
