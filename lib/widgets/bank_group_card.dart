import 'package:material_ui/material_ui.dart';

import '../models/account.dart';
import '../screens/account_detail_pager_screen.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'bank_emblem.dart';
import 'formatters.dart';

/// Collapsible card for a bank/fintech ecosystem (DiDi, Revolut, ...).
///
/// Collapsed it shows only the bank and its net total (in favor / owed). Tapping
/// the chevron unfolds every product: debit, savings, credit cards, loans and
/// pockets ("apartados").
class BankGroupCard extends StatefulWidget {
  final BankEcosystemGroup group;
  final FinanceProvider provider;

  const BankGroupCard({super.key, required this.group, required this.provider});

  @override
  State<BankGroupCard> createState() => _BankGroupCardState();
}

class _BankGroupCardState extends State<BankGroupCard> {
  bool _expanded = false;

  void _open(Account acc) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AccountDetailPagerScreen(initialAccountId: acc.id),
      ),
    );
  }

  String _subtitle(Account acc, int subs, bool hide) {
    switch (acc.type) {
      case AccountType.loan:
        return acc.minimumPayment > 0
            ? '${acc.paymentScheduleShortLabel} • ${Formatters.mxnMaybeHidden(acc.minimumPayment, hide)}'
            : 'Préstamo • ${acc.paymentScheduleShortLabel}';
      case AccountType.creditCard:
        return 'TDC •••• ${acc.lastFourDigits} • Corte día ${acc.effectiveCutDay}';
      default:
        return '${acc.type.shortLabel}${subs > 0 ? ' • $subs apartados' : ''}';
    }
  }

  Widget _row(Account acc, {bool isSub = false}) {
    final provider = widget.provider;
    final hide = provider.hideBalances;
    final subs = provider.subAccountsFor(acc.id);
    final balance = acc.hasCreditFavorBalance
        ? acc.creditFavorAmount
        : (isSub ? acc.balance : acc.balance);
    final isOwed = acc.type.isDebt && !acc.hasCreditFavorBalance;
    return Padding(
      padding: EdgeInsets.only(top: 8, left: isSub ? 18 : 0),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _open(acc),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
                      acc.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSub ? 'Apartado' : _subtitle(acc, subs.length, hide),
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
              Text(
                Formatters.mxnMaybeHidden(balance, hide),
                style: TextStyle(
                  color: isOwed ? AppColors.red : AppColors.green,
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final provider = widget.provider;
    final hide = provider.hideBalances;
    final net = group.totalAssets - group.totalDebt;
    final subCount = group.accounts
        .fold<int>(0, (n, a) => n + provider.subAccountsFor(a.id).length);
    final products = group.accounts.length + subCount;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Row(
                children: [
                  BankEmblem(institution: group.bankName, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.bankName,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '$products ${products == 1 ? 'producto' : 'productos'}'
                          '${group.totalAssets > 0 && group.totalDebt > 0 ? ' • ${Formatters.mxnMaybeHidden(group.totalAssets, hide)} a favor / ${Formatters.mxnMaybeHidden(group.totalDebt, hide)} deuda' : ''}',
                          maxLines: 2,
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
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${net < 0 ? '-' : ''}${Formatters.mxnMaybeHidden(net.abs(), hide)}',
                        style: TextStyle(
                          color: net < 0 ? AppColors.red : AppColors.green,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        net < 0 ? 'Deuda neta' : 'A favor',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
                        for (final acc in group.accounts) ...[
                          _row(acc),
                          for (final sub in provider.subAccountsFor(acc.id))
                            _row(sub, isSub: true),
                        ],
                      ],
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
