import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/formatters.dart';
import '../widgets/transaction_form_sheet.dart';
import 'credit_card_detail_screen.dart';
import 'investment_detail_screen.dart';
import 'profile_settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _pageController = PageController(viewportFraction: 0.9);
  int _selectedCardIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  List<FlSpot> _trendSpotsForAccount(
    Account account,
    List<FinanceTransaction> txs,
  ) {
    final accountTxs = txs.where((t) => t.accountId == account.id).toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    if (accountTxs.isEmpty) {
      final b = account.balance;
      return [
        FlSpot(0, b * 0.92),
        FlSpot(1, b * 0.95),
        FlSpot(2, b * 0.94),
        FlSpot(3, b * 0.98),
        FlSpot(4, b * 0.97),
        FlSpot(5, b),
      ];
    }

    var running = account.balance;
    final reversedPoints = <double>[running];
    for (final tx in accountTxs.reversed.take(5)) {
      if (tx.type == TransactionType.income ||
          tx.type == TransactionType.interestYield) {
        running = (running - tx.amount).clamp(0.0, double.infinity);
      } else {
        running += tx.amount;
      }
      reversedPoints.add(running);
    }

    final ordered = reversedPoints.reversed.toList();
    return List.generate(
      ordered.length,
      (i) => FlSpot(i.toDouble(), ordered[i]),
    );
  }

  void _openAccountDetail(BuildContext context, Account account) {
    if (account.type.isDebt) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CreditCardDetailScreen(accountId: account.id),
        ),
      );
    } else if (account.type.isInvestmentOrSavings) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InvestmentDetailScreen(accountId: account.id),
        ),
      );
    } else {
      TransactionFormSheet.show(context, initialAccountId: account.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final accounts = provider.accounts;
    final transactions = provider.transactions;

    final safeIndex = accounts.isEmpty
        ? 0
        : _selectedCardIndex.clamp(0, accounts.length - 1);
    final selectedAccount = accounts.isNotEmpty ? accounts[safeIndex] : null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.trending_up_rounded, color: AppColors.primary, size: 24),
            SizedBox(width: 8),
            Text('Financify'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'Registrar movimiento manual',
            onPressed: () => TransactionFormSheet.show(context),
          ),
          IconButton(
            icon: const CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.surfaceElevated,
              child: Icon(
                Icons.person_outline_rounded,
                color: AppColors.primary,
                size: 19,
              ),
            ),
            tooltip: 'Perfil y Ajustes',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ProfileSettingsScreen(),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          const SizedBox(height: 8),
          // 1. Swipeable account carousel
          if (accounts.isNotEmpty) ...[
            SizedBox(
              height: 196,
              child: PageView.builder(
                controller: _pageController,
                itemCount: accounts.length,
                onPageChanged: (i) => setState(() => _selectedCardIndex = i),
                itemBuilder: (context, index) {
                  final acc = accounts[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: AccountCardWidget(
                      account: acc,
                      onTap: () => _openAccountDetail(context, acc),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                accounts.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 6,
                  width: i == safeIndex ? 20 : 6,
                  decoration: BoxDecoration(
                    color: i == safeIndex
                        ? AppColors.primary
                        : AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ],

          // 2. Smooth balance/trend line chart for selected account
          if (selectedAccount != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: Container(
                padding: const EdgeInsets.all(16),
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
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Flujo Mensual',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'Tendencia de ${selectedAccount.name}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          Formatters.mxn(selectedAccount.balance),
                          style: const TextStyle(
                            color: AppColors.green,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 125,
                      child: LineChart(
                        LineChartData(
                          gridData: const FlGridData(show: false),
                          titlesData: const FlTitlesData(show: false),
                          borderData: FlBorderData(show: false),
                          lineBarsData: [
                            LineChartBarData(
                              spots: _trendSpotsForAccount(
                                selectedAccount,
                                transactions,
                              ),
                              isCurved: true,
                              curveSmoothness: 0.35,
                              color: AppColors.green,
                              barWidth: 3,
                              dotData: const FlDotData(show: false),
                              belowBarData: BarAreaData(
                                show: true,
                                gradient: LinearGradient(
                                  colors: [
                                    AppColors.green.withValues(alpha: 0.28),
                                    AppColors.green.withValues(alpha: 0.0),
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
                  ],
                ),
              ),
            ),

          // 3. 4-block monthly summary: Ingresos, Egresos, Créditos, Ahorros
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.75,
              children: [
                _SummaryBlock(
                  label: 'Ingresos (mes)',
                  amount: Formatters.mxn(provider.currentMonthIncome),
                  icon: Icons.arrow_downward_rounded,
                  color: AppColors.green,
                ),
                _SummaryBlock(
                  label: 'Egresos (mes)',
                  amount: Formatters.mxn(provider.currentMonthExpense),
                  icon: Icons.arrow_upward_rounded,
                  color: AppColors.red,
                ),
                _SummaryBlock(
                  label: 'Créditos',
                  amount: Formatters.mxn(provider.totalDebt),
                  icon: Icons.credit_card_rounded,
                  color: AppColors.amber,
                ),
                _SummaryBlock(
                  label: 'Ahorros / Inv.',
                  amount: Formatters.mxn(provider.totalSavingsAndInvestments),
                  icon: Icons.savings_outlined,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),

          // 4. Recent history (tap any item to edit/correct)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Historial Reciente',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'Toca para editar',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
          if (transactions.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Aún no hay movimientos registrados.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...transactions.take(10).map((tx) {
              final acc = provider.accountById(tx.accountId);
              final isPositive = tx.type == TransactionType.income ||
                  tx.type == TransactionType.interestYield;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => TransactionFormSheet.show(context, existing: tx),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: (isPositive
                                    ? AppColors.green
                                    : AppColors.primary)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            tx.source == TransactionSource.notification
                                ? Icons.notifications_active_outlined
                                : Icons.receipt_long_rounded,
                            color: isPositive
                                ? AppColors.green
                                : AppColors.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tx.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${acc?.name ?? 'Cuenta'} • ${tx.category} • ${Formatters.shortDate(tx.date)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${isPositive ? '+' : '-'}${Formatters.mxn(tx.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: isPositive ? AppColors.green : AppColors.red,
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
    );
  }
}

class _SummaryBlock extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;

  const _SummaryBlock({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          Text(
            amount,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
