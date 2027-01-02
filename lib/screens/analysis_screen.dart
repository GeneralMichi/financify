import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/category_icons.dart';
import '../widgets/formatters.dart';
import '../widgets/transaction_form_sheet.dart';
import 'credit_bureau_screen.dart';
import 'monthly_analysis_screen.dart';

enum _AnalysisPeriod { month, threeMonths, year }

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> {
  _AnalysisPeriod _period = _AnalysisPeriod.month;
  bool _excludeOwnTransfers = true;

  static List<Color> get _palette => [
    AppColors.primary,
    AppColors.green,
    AppColors.purpleStart,
    AppColors.amber,
    AppColors.cyan,
    AppColors.red,
    const Color(0xFFEC4899),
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

  bool _isOwnTransfer(FinanceProvider provider, FinanceTransaction tx) =>
      provider.isOwnInternalTransfer(tx);

  void _showCategoryDrillDown(
    BuildContext context, {
    required String title,
    required List<FinanceTransaction> items,
    required Color color,
  }) {
    final provider = context.read<FinanceProvider>();
    final hidden = provider.hideBalances;
    final total = items.fold<double>(0.0, (s, t) => s + t.amount);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
              child: Row(
                children: [
                  CategoryAvatar(category: title, size: 38),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${items.length} movimientos • ${Formatters.mxnMaybeHidden(total, hidden)}',
                          style: TextStyle(
                            color: color,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final tx = items[i];
                  final acc = provider.accountById(tx.accountId);
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.pop(ctx);
                      TransactionFormSheet.show(context, existing: tx);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tx.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '${acc?.name ?? 'Cuenta'} • ${Formatters.shortDate(tx.date)}',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            hidden ? '••••' : '-${Formatters.mxn(tx.amount)}',
                            style: TextStyle(
                              color: AppColors.red,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBudgetEditorSheet(
    BuildContext context, {
    String? initialCategory,
  }) async {
    final provider = context.read<FinanceProvider>();
    final categories = <String>{
      'Alimentos',
      'Transporte',
      'Supermercado',
      'Entretenimiento',
      'Compras',
      'Salud',
      'Suscripciones',
      'Servicios',
      'Educación',
      ...provider.categoryBudgets.keys,
    }.toList()..sort();

    final selectedCat = initialCategory ?? categories.first;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _BudgetEditorSheet(
        provider: provider,
        categories: categories,
        initialCategory: selectedCat,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final hidden = provider.hideBalances;
    final cutoff = _cutoffDate();

    final expenses = provider.transactions.where((t) {
      if (t.type != TransactionType.expense) return false;
      if (t.date.isBefore(cutoff)) return false;
      if (_excludeOwnTransfers && _isOwnTransfer(provider, t)) return false;
      return true;
    }).toList();

    final totalSpent = expenses.fold<double>(0.0, (s, t) => s + t.amount);
    final byCategory = <String, List<FinanceTransaction>>{};
    for (final tx in expenses) {
      byCategory.putIfAbsent(tx.category, () => []).add(tx);
    }

    final sortedCategories = byCategory.entries.toList()
      ..sort((a, b) {
        final sa = a.value.fold<double>(0.0, (s, t) => s + t.amount);
        final sb = b.value.fold<double>(0.0, (s, t) => s + t.amount);
        return sb.compareTo(sa);
      });

    // Detector de Gastos Hormiga (< $150)
    final hormigaTxs = expenses
        .where((t) => t.amount > 0 && t.amount < 150)
        .toList();
    final hormigaTotal = hormigaTxs.fold<double>(0.0, (s, t) => s + t.amount);
    final double hormigaMultiplier = switch (_period) {
      _AnalysisPeriod.month => 12.0,
      _AnalysisPeriod.threeMonths => 4.0,
      _AnalysisPeriod.year => 1.0,
    };

    // Current month spend by category for budget progress
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final currentMonthByCat = <String, double>{};
    for (final tx in provider.transactions) {
      if (tx.type == TransactionType.expense &&
          !tx.date.isBefore(monthStart) &&
          (!_excludeOwnTransfers || !_isOwnTransfer(provider, tx))) {
        currentMonthByCat[tx.category] =
            (currentMonthByCat[tx.category] ?? 0.0) + tx.amount;
      }
    }

    final latestScore = provider.latestCreditScore;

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
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // Buró de Crédito summary card with prominent score display
            InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CreditBureauScreen()),
                );
              },
              child: Builder(
                builder: (_) {
                  final score = latestScore?.score;
                  final scoreColor = score == null
                      ? AppColors.primary
                      : (score >= 700
                            ? AppColors.green
                            : (score >= 650
                                  ? AppColors.primary
                                  : (score >= 580
                                        ? AppColors.amber
                                        : AppColors.red)));
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          scoreColor.withValues(alpha: 0.16),
                          AppColors.surface,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: scoreColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: scoreColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.verified_user_outlined,
                            color: scoreColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Buró de Crédito',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                latestScore != null
                                    ? '${latestScore.ratingLabel}${latestScore.utilizationPct != null ? ' • Uso ${latestScore.utilizationPct!.toStringAsFixed(0)}%' : ''}'
                                    : 'Registra tu historial crediticio local',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (latestScore != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: scoreColor.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: scoreColor.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '${latestScore.score}',
                                  style: TextStyle(
                                    color: scoreColor,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 20,
                                    height: 1.0,
                                  ),
                                ),
                                Text(
                                  'pts',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),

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
                ButtonSegment(value: _AnalysisPeriod.year, label: Text('Año')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
            const SizedBox(height: 10),

            // Exclude own transfers toggle
            Wrap(
              children: [
                FilterChip(
                  label: const Text(
                    'Excluir transferencias propias',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12),
                  ),
                  selected: _excludeOwnTransfers,
                  selectedColor: AppColors.primary.withValues(alpha: 0.22),
                  checkmarkColor: AppColors.primary,
                  onSelected: (v) => setState(() => _excludeOwnTransfers = v),
                ),
              ],
            ),
            const SizedBox(height: 12),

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
                                    final sum = sortedCategories[i].value
                                        .fold<double>(
                                          0.0,
                                          (s, t) => s + t.amount,
                                        );
                                    return PieChartSectionData(
                                      value: sum,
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
                            Text(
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
                              Formatters.mxnMaybeHidden(totalSpent, hidden),
                              style: TextStyle(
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

            // Detector de Gastos Hormiga (< $150)
            if (hormigaTxs.isNotEmpty) ...[
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => _showCategoryDrillDown(
                  context,
                  title: 'Gastos Hormiga (< \$150)',
                  items: hormigaTxs,
                  color: AppColors.amber,
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.amber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.local_cafe_outlined,
                          color: AppColors.amber,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Gastos Hormiga (${hormigaTxs.length} compras < \$150)',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${Formatters.mxnMaybeHidden(hormigaTotal, hidden)} en el periodo • ~${Formatters.mxnMaybeHidden(hormigaTotal * hormigaMultiplier, hidden)}/año',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.amber),
                    ],
                  ),
                ),
              ),
            ],

            // Presupuestos por categoría
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Presupuestos del mes',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: TextButton.icon(
                    onPressed: () => _showBudgetEditorSheet(context),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Definir límite',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (provider.categoryBudgets.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Define topes mensuales por categoría (ej. Alimentos \$4,000) para ver tu progreso en semáforo verde, ámbar o rojo.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              )
            else
              ...provider.categoryBudgets.entries.map((b) {
                final spent = currentMonthByCat[b.key] ?? 0.0;
                final ratio = b.value > 0 ? spent / b.value : 0.0;
                final barColor = ratio >= 1.0
                    ? AppColors.red
                    : ratio >= 0.8
                    ? AppColors.amber
                    : AppColors.green;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        _showBudgetEditorSheet(context, initialCategory: b.key),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CategoryAvatar(category: b.key, size: 32),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  b.key,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    '${Formatters.mxnMaybeHidden(spent, hidden)} / ${Formatters.mxnMaybeHidden(b.value, hidden)}',
                                    maxLines: 1,
                                    style: TextStyle(
                                      color: barColor,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio.clamp(0.0, 1.0),
                              minHeight: 6,
                              backgroundColor: AppColors.surfaceElevated,
                              color: barColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),

            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Desglose por categoría',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Toca para ver detalle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            if (sortedCategories.isEmpty)
              Padding(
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
                final catTotal = entry.value.fold<double>(
                  0.0,
                  (s, t) => s + t.amount,
                );
                final pct = totalSpent > 0
                    ? (catTotal / totalSpent) * 100.0
                    : 0.0;
                final color = _palette[i % _palette.length];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _showCategoryDrillDown(
                      context,
                      title: entry.key,
                      items: entry.value,
                      color: color,
                    ),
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
                              CategoryAvatar(category: entry.key, size: 34),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.key,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${entry.value.length} movimientos • ${pct.toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                Formatters.mxnMaybeHidden(catTotal, hidden),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: AppColors.textMuted,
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
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _BudgetEditorSheet extends StatefulWidget {
  final FinanceProvider provider;
  final List<String> categories;
  final String initialCategory;

  const _BudgetEditorSheet({
    required this.provider,
    required this.categories,
    required this.initialCategory,
  });

  @override
  State<_BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends State<_BudgetEditorSheet> {
  late String _selectedCat;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _selectedCat = widget.initialCategory;
    _ctrl = TextEditingController(
      text:
          widget.provider.categoryBudgets[_selectedCat]?.toStringAsFixed(0) ??
          '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Presupuesto mensual por categoría',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _selectedCat,
            decoration: const InputDecoration(labelText: 'Categoría'),
            items: widget.categories
                .map(
                  (c) => DropdownMenuItem(
                    value: c,
                    child: Text(
                      c,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() {
                  _selectedCat = v;
                  _ctrl.text =
                      widget.provider.categoryBudgets[v]?.toStringAsFixed(0) ??
                      '';
                });
              }
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Límite mensual (MXN)',
              prefixText: '\$ ',
              hintText: 'Deja vacío o 0 para quitar límite',
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () async {
              final val =
                  double.tryParse(_ctrl.text.replaceAll(',', '').trim()) ?? 0.0;
              await widget.provider.setCategoryBudget(
                _selectedCat,
                val > 0 ? val : null,
              );
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Guardar presupuesto'),
          ),
        ],
      ),
    );
  }
}
