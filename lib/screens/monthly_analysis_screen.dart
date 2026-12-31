import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';
import '../widgets/transaction_form_sheet.dart';

class MonthlyAnalysisScreen extends StatefulWidget {
  const MonthlyAnalysisScreen({super.key});

  @override
  State<MonthlyAnalysisScreen> createState() => _MonthlyAnalysisScreenState();
}

class _MonthlyAnalysisScreenState extends State<MonthlyAnalysisScreen> {
  late DateTime _displayedMonth;
  int? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _displayedMonth = DateTime(now.year, now.month, 1);
  }

  int _daysInMonth(DateTime m) => DateTime(m.year, m.month + 1, 0).day;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final daysInMonth = _daysInMonth(_displayedMonth);
    final firstWeekday = _displayedMonth.weekday; // 1 = Mon .. 7 = Sun

    final monthExpenses = provider.transactions
        .where(
          (t) =>
              t.type == TransactionType.expense &&
              t.date.year == _displayedMonth.year &&
              t.date.month == _displayedMonth.month,
        )
        .toList();

    final Map<int, double> spendByDay = {};
    for (final tx in monthExpenses) {
      spendByDay[tx.date.day] = (spendByDay[tx.date.day] ?? 0.0) + tx.amount;
    }

    final totalMonthSpent =
        monthExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
    final dailyAverage = totalMonthSpent / daysInMonth;

    int peakDay = 1;
    double peakAmount = 0.0;
    spendByDay.forEach((day, amount) {
      if (amount > peakAmount) {
        peakAmount = amount;
        peakDay = day;
      }
    });

    final selectedDayTxs = _selectedDay == null
        ? monthExpenses
        : monthExpenses.where((t) => t.date.day == _selectedDay).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Análisis Mensual'),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Exportar histórico CSV local',
            onPressed: () async {
              final path = await provider.exportMonthlyCsvToLocalFile(
                month: _displayedMonth,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Histórico exportado localmente en:\n$path'),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Month Navigation
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded),
                      onPressed: () => setState(() {
                        _displayedMonth = DateTime(
                          _displayedMonth.year,
                          _displayedMonth.month - 1,
                          1,
                        );
                        _selectedDay = null;
                      }),
                    ),
                    Text(
                      Formatters.monthYear(_displayedMonth),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded),
                      onPressed: () => setState(() {
                        _displayedMonth = DateTime(
                          _displayedMonth.year,
                          _displayedMonth.month + 1,
                          1,
                        );
                        _selectedDay = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _WeekdayLabel('L'),
                    _WeekdayLabel('M'),
                    _WeekdayLabel('M'),
                    _WeekdayLabel('J'),
                    _WeekdayLabel('V'),
                    _WeekdayLabel('S'),
                    _WeekdayLabel('D'),
                  ],
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: (firstWeekday - 1) + daysInMonth,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemBuilder: (context, index) {
                    if (index < firstWeekday - 1) {
                      return const SizedBox.shrink();
                    }
                    final day = index - (firstWeekday - 1) + 1;
                    final hasSpend = (spendByDay[day] ?? 0) > 0;
                    final isSelected = _selectedDay == day;
                    final isPeak = peakAmount > 0 && day == peakDay;

                    return GestureDetector(
                      onTap: () => setState(() {
                        _selectedDay = isSelected ? null : day;
                      }),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isSelected
                              ? AppColors.primary
                              : isPeak
                                  ? AppColors.red.withValues(alpha: 0.22)
                                  : hasSpend
                                      ? AppColors.surfaceElevated
                                      : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          border: isPeak && !isSelected
                              ? Border.all(color: AppColors.red)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$day',
                              style: TextStyle(
                                color: isSelected
                                    ? const Color(0xFF0B0E14)
                                    : AppColors.textPrimary,
                                fontWeight: isSelected || hasSpend
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                fontSize: 13,
                              ),
                            ),
                            if (hasSpend)
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF0B0E14)
                                      : AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Stats Row: Total, Promedio diario, Día de mayor gasto
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Total del mes',
                  value: Formatters.mxn(totalMonthSpent),
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Promedio diario',
                  value: Formatters.mxn(dailyAverage),
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _StatCard(
            label: 'Día de mayor gasto',
            value: peakAmount > 0
                ? 'Día $peakDay • ${Formatters.mxn(peakAmount)}'
                : 'Sin gastos registrados',
            color: AppColors.red,
          ),

          const SizedBox(height: 16),

          // Daily Spend Trend LineChart
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tendencia diaria de gastos',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 140,
                  child: LineChart(
                    LineChartData(
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: List.generate(
                            daysInMonth,
                            (i) => FlSpot(
                              (i + 1).toDouble(),
                              spendByDay[i + 1] ?? 0.0,
                            ),
                          ),
                          isCurved: true,
                          color: AppColors.primary,
                          barWidth: 2.5,
                          dotData: FlDotData(
                            show: true,
                            checkToShowDot: (spot, _) =>
                                peakAmount > 0 && spot.x.toInt() == peakDay,
                          ),
                          belowBarData: BarAreaData(
                            show: true,
                            color: AppColors.primary.withValues(alpha: 0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _selectedDay == null
                    ? 'Movimientos del mes (${selectedDayTxs.length})'
                    : 'Movimientos del día $_selectedDay',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              if (_selectedDay != null)
                TextButton(
                  onPressed: () => setState(() => _selectedDay = null),
                  child: const Text('Ver todo el mes'),
                ),
            ],
          ),
          ...selectedDayTxs.map(
            (tx) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(tx.title),
                subtitle: Text('${tx.category} • ${Formatters.shortDate(tx.date)}'),
                trailing: Text(
                  '-${Formatters.mxn(tx.amount)}',
                  style: const TextStyle(
                    color: AppColors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () => TransactionFormSheet.show(context, existing: tx),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekdayLabel extends StatelessWidget {
  final String text;
  const _WeekdayLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textMuted,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}
