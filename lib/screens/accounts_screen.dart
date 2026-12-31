import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/disclaimer_banner.dart';
import '../widgets/formatters.dart';
import 'credit_card_detail_screen.dart';
import 'investment_detail_screen.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  IconData _iconForType(AccountType type) {
    switch (type) {
      case AccountType.creditCard:
        return Icons.credit_card_rounded;
      case AccountType.loan:
        return Icons.account_balance_rounded;
      case AccountType.savings:
        return Icons.savings_rounded;
      case AccountType.cetes:
        return Icons.trending_up_rounded;
      case AccountType.debit:
        return Icons.account_balance_wallet_rounded;
      case AccountType.other:
        return Icons.widgets_outlined;
    }
  }

  Color _colorForType(AccountType type) {
    switch (type) {
      case AccountType.creditCard:
        return AppColors.purpleStart;
      case AccountType.loan:
        return AppColors.amber;
      case AccountType.savings:
        return AppColors.cyan;
      case AccountType.cetes:
        return AppColors.green;
      case AccountType.debit:
        return AppColors.primary;
      case AccountType.other:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final accounts = provider.accounts;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis Cuentas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Agregar cuenta',
            onPressed: () => AccountFormSheet.show(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Consolidated Balance Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A2236), Color(0xFF121723)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Balance Total Consolidado (Neto)',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  Formatters.mxn(provider.netConsolidatedBalance),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _MiniMetric(
                        label: 'Activos totales',
                        value: Formatters.mxn(provider.totalAssets),
                        color: AppColors.green,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MiniMetric(
                        label: 'Deuda total',
                        value: Formatters.mxn(provider.totalDebt),
                        color: AppColors.red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Accounts List
          ...accounts.map((acc) {
            final color = _colorForType(acc.type);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  if (acc.type.isDebt) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            CreditCardDetailScreen(accountId: acc.id),
                      ),
                    );
                  } else if (acc.type.isInvestmentOrSavings) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            InvestmentDetailScreen(accountId: acc.id),
                      ),
                    );
                  } else {
                    AccountFormSheet.show(context, existing: acc);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(_iconForType(acc.type), color: color),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              acc.name,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${acc.institution.isNotEmpty ? '${acc.institution} • ' : ''}${acc.type.label}',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            if (acc.type.isInvestmentOrSavings &&
                                acc.annualInterestRate > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                '${acc.annualInterestRate.toStringAsFixed(2)}% anual • ~${Formatters.mxn(acc.estimatedMonthlyYield)}/mes aprox.',
                                style: const TextStyle(
                                  color: AppColors.green,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ] else if (acc.type.isDebt &&
                                acc.annualInterestRate > 0) ...[
                              const SizedBox(height: 4),
                              Text(
                                'CAT/Tasa ${acc.annualInterestRate.toStringAsFixed(1)}% • Pago día ${acc.paymentDueDay}',
                                style: const TextStyle(
                                  color: AppColors.amber,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            Formatters.mxn(acc.balance),
                            style: TextStyle(
                              color: acc.type.isDebt
                                  ? AppColors.red
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textMuted,
                            size: 18,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),

          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => AccountFormSheet.show(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Agregar nueva cuenta o inversión',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 16),
          const DisclaimerBanner(),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
