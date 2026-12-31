import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';
import 'monthly_analysis_screen.dart';

enum _AnalysisPeriod { month, threeMonths, year }

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  _AnalysisPeriod _period = _AnalysisPeriod.month;

  static const List<Color> _palette = [
    AppColors.primary,
    AppColors.green,
    AppColors.purpleStart,
    AppColors.amber,
    AppColors.cyan,
    AppColors.red,
    Color(0xFFEC4899),
  ];

  DateTime _cutoffDate() {
    final now = DateTime.now();
    switch (_period) {
      case _AnalysisPeriod.month:
        return DateTime(now.year, now.month, 1);
      case _AnalysisPeriod.threeMonths:
        return DateTime(now.year, now.month - 2, 1);
      case _AnalysisPeriod.year:
        return DateTime(now.year, 1, 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final cutoff = _cutoffDate();

    final expenses = provider.transactions
        .where(
          (t) =>
              t.type == TransactionType.expense &&
              !t.date.isBefore(cutoff),
        )
        .toList();

    final totalSpent = expenses.fold<double>(0.0, (s, t) => s + t.amount);
    final byCategory = <String, double>{};
    for (final tx in expenses) {
      byCategory[tx.category] = (byCategory[tx.category] ?? 0.0) + tx.amount;
    }

    final sortedCategories = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Análisis'),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const MonthlyAnalysisScreen(),
                ),
              );
            },
            icon: const Icon(Icons.calendar_month_rounded, size: 18),
            label: const Text('Calendario'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Period selector
          SegmentedButton<_AnalysisPeriod>(
            segments: const [
              ButtonSegment(
                value: _AnalysisPeriod.month,
                label: Text('Este mes'),
              ),
              ButtonSegment(
                value: _AnalysisPeriod.threeMonths,
                label: Text('3 meses'),
              ),
              ButtonSegment(
                value: _AnalysisPeriod.year,
                label: Text('Año'),
              ),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 20),

          // Donut Chart Card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          centerSpaceRadius: 68,
                          sectionsSpace: 3,
                          sections: sortedCategories.isEmpty
                              ? [
                                  PieChartSectionData(
                                    value: 1,
                                    color: AppColors.border,
                                    radius: 24,
                                    showTitle: false,
                                  ),
                                ]
                              : List.generate(sortedCategories.length, (i) {
                                  final entry = sortedCategories[i];
                                  return PieChartSectionData(
                                    value: entry.value,
                                    color: _palette[i % _palette.length],
                                    radius: 26,
                                    showTitle: false,
                                  );
                                }),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'TOTAL GASTADO',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            Formatters.mxn(totalSpent),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const MonthlyAnalysisScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  label: const Text('Ver Análisis Mensual profundo'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          const Text(
            'Desglose por categoría',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          if (sortedCategories.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'No hay gastos registrados en este periodo.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...List.generate(sortedCategories.length, (i) {
              final entry = sortedCategories[i];
              final pct =
                  totalSpent > 0 ? (entry.value / totalSpent) * 100.0 : 0.0;
              final color = _palette[i % _palette.length];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              entry.key,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${pct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            Formatters.mxn(entry.value),
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: (pct / 100.0).clamp(0.0, 1.0),
                          minHeight: 5,
                          backgroundColor: AppColors.surfaceElevated,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
