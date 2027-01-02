import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/bank_ecosystem_card_widget.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/transaction_form_sheet.dart';
import 'account_detail_pager_screen.dart';
import 'debit_account_detail_screen.dart';
import 'investment_detail_screen.dart';

/// Unified detail screen for a multi-product bank ecosystem (e.g. DiDi ->
/// DiDiCard + Préstamo Personal + DiDi Cuenta), modeled directly after
/// [DebitAccountDetailScreen] (Revolut MXN).
class BankEcosystemDetailScreen extends StatelessWidget {
  final String bankKey;

  const BankEcosystemDetailScreen({super.key, required this.bankKey});

  IconData _iconFor(AccountType type) {
    switch (type) {
      case AccountType.creditCard:
        return Icons.credit_card_rounded;
      case AccountType.loan:
        return Icons.receipt_long_rounded;
      case AccountType.revolutSavings:
        return Icons.bolt_rounded;
      case AccountType.savings:
      case AccountType.cetes:
        return Icons.savings_outlined;
      case AccountType.debit:
      case AccountType.other:
        return Icons.account_balance_wallet_outlined;
    }
  }

  Color _accentFor(Account acc) {
    if (acc.type == AccountType.loan) return AppColors.amber;
    if (acc.type == AccountType.creditCard) return AppColors.primary;
    return AppColors.green;
  }

  String _subtitleFor(Account acc, int subsCount, bool hidden) {
    switch (acc.type) {
      case AccountType.loan:
        return acc.minimumPayment > 0
            ? '${acc.paymentScheduleShortLabel} • Cuota ${Formatters.mxnMaybeHidden(acc.minimumPayment, hidden)}'
            : 'Préstamo • ${acc.paymentScheduleShortLabel}';
      case AccountType.creditCard:
        final digits = acc.lastFourDigits != '0000'
            ? ' •••• ${acc.lastFourDigits}'
            : '';
        return 'TDC$digits • Corte día ${acc.effectiveCutDay}';
      case AccountType.revolutSavings:
      case AccountType.savings:
      case AccountType.cetes:
        return acc.annualInterestRate > 0
            ? '${acc.annualInterestRate.toStringAsFixed(2)}% anual • ~${Formatters.mxnMaybeHidden(acc.estimatedMonthlyYield, hidden)}/mes'
            : acc.type.label;
      default:
        return '${acc.type.label}${subsCount > 0 ? ' • $subsCount ${subsCount == 1 ? 'apartado' : 'apartados'}' : ''}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final hidden = provider.hideBalances;
    final group = provider.bankEcosystemGroups
        .where((g) => g.bankKey == bankKey)
        .firstOrNull;

    if (group == null || group.accounts.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ecosistema')),
        body: const Center(child: Text('No se encontraron productos.')),
      );
    }

    final bankTitle = cleanEcosystemBankName(group.bankName);
    final primaryAccount = group.accounts.first;

    // Collect all account IDs (top-level + any sub-accounts) in this ecosystem
    final ecoAccountIds = <String>{};
    for (final acc in group.accounts) {
      ecoAccountIds.add(acc.id);
      for (final sub in provider.subAccountsFor(acc.id)) {
        ecoAccountIds.add(sub.id);
      }
    }

    final txs =
        provider.transactions
            .where((t) => ecoAccountIds.contains(t.accountId))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    final subCount = group.accounts.fold<int>(
      0,
      (n, a) => n + provider.subAccountsFor(a.id).length,
    );
    final totalProducts = group.accounts.length + subCount;

    return Scaffold(
      appBar: AppBar(
        title: Text(bankTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Importar estado de cuenta',
            onPressed: () => StatementImportSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Registrar movimiento',
            onPressed: () => TransactionFormSheet.show(
              context,
              initialAccountId: primaryAccount.id,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            BankEcosystemCardWidget(group: group, provider: provider),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => TransactionFormSheet.show(
                      context,
                      initialAccountId: primaryAccount.id,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Movimiento'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => TransactionFormSheet.show(
                      context,
                      initialAccountId: primaryAccount.id,
                      initialType: TransactionType.transfer,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Transferir'),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Productos de $bankTitle ($totalProducts)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => AccountFormSheet.show(
                    context,
                    initialInstitution: bankTitle,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text(
                    'Nuevo producto',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            for (final acc in group.accounts) ...[
              Builder(
                builder: (_) {
                  final subs = provider.subAccountsFor(acc.id);
                  final accent = _accentFor(acc);
                  final isOwed = acc.type.isDebt && !acc.hasCreditFavorBalance;
                  final displayBal = acc.hasCreditFavorBalance
                      ? acc.creditFavorAmount
                      : provider.consolidatedBalanceFor(acc);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AccountDetailPagerScreen(
                              initialAccountId: acc.id,
                            ),
                          ),
                        );
                      },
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
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _iconFor(acc.type),
                                color: accent,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    acc.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _subtitleFor(acc, subs.length, hidden),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              flex: 2,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      acc.hasCreditFavorBalance
                                          ? (hidden
                                                ? '••••••'
                                                : '+${Formatters.mxn(displayBal)}')
                                          : Formatters.mxnMaybeHidden(
                                              displayBal,
                                              hidden,
                                            ),
                                      maxLines: 1,
                                      style: TextStyle(
                                        color:
                                            (acc.type ==
                                                    AccountType.creditCard &&
                                                acc.creditLimit > 0 &&
                                                acc.balance > acc.creditLimit)
                                            ? AppColors.red
                                            : (isOwed
                                                  ? AppColors.textPrimary
                                                  : AppColors.green),
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (acc.type == AccountType.creditCard &&
                                        acc.creditLimit > 0 &&
                                        acc.balance > acc.creditLimit)
                                      Text(
                                        'Sobregirada',
                                        style: TextStyle(
                                          color: AppColors.red,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      )
                                    else if (isOwed)
                                      Text(
                                        'Deuda',
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 10.5,
                                        ),
                                      )
                                    else if (acc.hasCreditFavorBalance)
                                      Text(
                                        'Saldo a favor',
                                        style: TextStyle(
                                          color: AppColors.green,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textMuted,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              for (final sub in provider.subAccountsFor(acc.id))
                Padding(
                  padding: const EdgeInsets.only(left: 18, bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => sub.type.isInvestmentOrSavings
                              ? InvestmentDetailScreen(accountId: sub.id)
                              : DebitAccountDetailScreen(accountId: sub.id),
                        ),
                      );
                    },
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
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.savings_outlined,
                              color: AppColors.green,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sub.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                ),
                                Text(
                                  sub.annualInterestRate > 0
                                      ? '${sub.annualInterestRate.toStringAsFixed(2)}% anual • ~${Formatters.mxnMaybeHidden(sub.estimatedMonthlyYield, hidden)}/mes'
                                      : 'Apartado',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            Formatters.mxnMaybeHidden(sub.balance, hidden),
                            style: TextStyle(
                              color: AppColors.green,
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textMuted,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],

            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Movimientos de $bankTitle',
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
                Text(
                  'Toca para editar',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TransactionFilterList(
              transactions: txs,
              accountTypeResolver: (tx) =>
                  provider.accountById(tx.accountId)?.type,
              showAccountName: true,
              emptyLabel: 'Sin movimientos registrados en $bankTitle.',
            ),
          ],
        ),
      ),
    );
  }
}
