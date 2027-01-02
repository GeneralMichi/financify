import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../services/financial_engine.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/disclaimer_banner.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/text_controller_scope.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/transaction_form_sheet.dart';

class InvestmentDetailScreen extends StatefulWidget {
  final String accountId;

  const InvestmentDetailScreen({super.key, required this.accountId});

  @override
  State<InvestmentDetailScreen> createState() => _InvestmentDetailScreenState();
}

class _InvestmentDetailScreenState extends State<InvestmentDetailScreen> {
  int _projectionMonths = 6;

  Future<void> _editRateDialog(BuildContext context, Account account) async {
    final initialRate = account.annualInterestRate.toStringAsFixed(2);
    final provider = context.read<FinanceProvider>();

    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: [initialRate],
        builder: (ctx, controllers) {
          final ctrl = controllers[0];
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Editar tasa anual (%)'),
            content: TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Tasa anual estimada',
                suffixText: '%',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final rate = double.tryParse(ctrl.text.replaceAll(',', ''));
                  if (rate != null && rate >= 0) {
                    await provider.saveAccount(
                      account.copyWith(annualInterestRate: rate),
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final account = provider.accountById(widget.accountId);

    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de Inversión')),
        body: const Center(child: Text('Cuenta no encontrada.')),
      );
    }

    final points = FinancialEngine.projectInvestmentGrowth(
      currentBalance: account.balance,
      annualRatePercent: account.annualInterestRate,
      months: _projectionMonths,
    );
    final projectedEnd = points.last;
    final txs = provider.transactionsForAccount(account.id);
    final hidden = provider.hideBalances;
    final gainSoFar = account.estimatedGainSoFar;
    final gainProgress = account.balance > 0
        ? (gainSoFar / account.balance).clamp(0.08, 1.0)
        : 0.1;

    return Scaffold(
      appBar: AppBar(
        title: Text(account.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Actualizar con captura o estado de cuenta',
            onPressed: () =>
                StatementImportSheet.show(context, targetAccountId: account.id),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Registrar movimiento manual',
            onPressed: () => TransactionFormSheet.show(
              context,
              initialAccountId: account.id,
            ),
          ),
          PopupMenuButton<String>(
            color: AppColors.surfaceElevated,
            onSelected: (value) async {
              if (value == 'edit') {
                await AccountFormSheet.show(context, existing: account);
              } else if (value == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: AppColors.surface,
                    title: const Text('Eliminar cuenta'),
                    content: Text(
                      '¿Seguro que deseas eliminar "${account.name}" y todos sus movimientos locales?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Eliminar'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await provider.deleteAccount(account.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Editar cuenta')),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  'Eliminar cuenta',
                  style: TextStyle(color: AppColors.red),
                ),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // Active balance + circular yield ring (tap to edit account)
            InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => AccountFormSheet.show(context, existing: account),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Text(
                      account.institution.isNotEmpty
                          ? account.institution
                          : account.type.label,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      Formatters.mxnMaybeHidden(
                        account.balance,
                        provider.hideBalances,
                      ),
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: 144,
                      height: 144,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 144,
                            height: 144,
                            child: CircularProgressIndicator(
                              value: gainProgress,
                              strokeWidth: 11,
                              backgroundColor: AppColors.surfaceElevated,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                AppColors.green,
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Rendimiento',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                hidden
                                    ? '••••••'
                                    : '+${Formatters.mxn(gainSoFar)}',
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (account.type.accruesDaily) ...[
                      Text(
                        hidden
                            ? 'Rendimiento diario aprox.: ••••••/día'
                            : 'Rendimiento diario aprox.: +${Formatters.mxn(account.estimatedDailyYield)}/día',
                        style: const TextStyle(
                          color: Color(0xFF14B8A6),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _editRateDialog(context, account),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'Tasa anual: ${account.annualInterestRate.toStringAsFixed(2)}%',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.edit_outlined,
                              size: 16,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Projection Chart (1, 3, 6 months)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Proyección',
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
                          hidden
                              ? '••••••'
                              : '+${Formatters.mxn(projectedEnd.earnedInterest)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 1, label: Text('1 mes')),
                      ButtonSegment(value: 3, label: Text('3 meses')),
                      ButtonSegment(value: 6, label: Text('6 meses')),
                    ],
                    selected: {_projectionMonths},
                    onSelectionChanged: (s) =>
                        setState(() => _projectionMonths = s.first),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 145,
                    child: LineChart(
                      LineChartData(
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: points
                                .map(
                                  (p) => FlSpot(p.month.toDouble(), p.balance),
                                )
                                .toList(),
                            isCurved: true,
                            color: AppColors.primary,
                            barWidth: 3,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.primary.withValues(alpha: 0.25),
                                  AppColors.primary.withValues(alpha: 0.0),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Saldo proyectado a $_projectionMonths ${_projectionMonths == 1 ? 'mes' : 'meses'}: ${Formatters.mxnMaybeHidden(projectedEnd.balance, hidden)}',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            Text(
              'Movimientos (Depósitos y Rendimientos)',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TransactionFilterList(
              transactions: txs,
              accountType: account.type,
              emptyLabel: 'Sin movimientos registrados aún.',
            ),

            const SizedBox(height: 12),
            const DisclaimerBanner(
              text: 'Aviso legal: Los rendimientos proyectados y acumulados son cálculos aproximados de referencia y pueden variar según la tasa vigente, impuestos (ISR) y políticas de cada institución.',
            ),
          ],
        ),
      ),
    );
  }
}
