import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'bank_emblem.dart';
import 'formatters.dart';

class CardStyleOption {
  final int colorHex;
  final String name;
  final List<Color> gradient;

  const CardStyleOption({
    required this.colorHex,
    required this.name,
    required this.gradient,
  });
}

class CardStyles {
  static const List<CardStyleOption> presets = [
    CardStyleOption(
      colorHex: 0xFF7B9BFF,
      name: 'Azul Financify',
      gradient: [Color(0xFF7B9BFF), Color(0xFF4A69D6)],
    ),
    CardStyleOption(
      colorHex: 0xFF6E35E8,
      name: 'Morado Nu',
      gradient: [Color(0xFF7C3AED), Color(0xFF3B1A7A)],
    ),
    CardStyleOption(
      colorHex: 0xFF1F2937,
      name: 'Negro Metal',
      gradient: [Color(0xFF27303F), Color(0xFF0F131A)],
    ),
    CardStyleOption(
      colorHex: 0xFFD97706,
      name: 'Oro',
      gradient: [Color(0xFFD97706), Color(0xFF78350F)],
    ),
    CardStyleOption(
      colorHex: 0xFF059669,
      name: 'Esmeralda',
      gradient: [Color(0xFF059669), Color(0xFF064E3B)],
    ),
    CardStyleOption(
      colorHex: 0xFF0F766E,
      name: 'Turquesa Revolut',
      gradient: [Color(0xFF0F766E), Color(0xFF1E3A8A)],
    ),
    CardStyleOption(
      colorHex: 0xFFEA580C,
      name: 'Naranja DiDi',
      gradient: [Color(0xFFEA580C), Color(0xFF9A3412)],
    ),
    CardStyleOption(
      colorHex: 0xFF64748B,
      name: 'Plata Titanio',
      gradient: [Color(0xFF64748B), Color(0xFF334155)],
    ),
  ];

  static List<Color> gradientFor(Account account) {
    for (final p in presets) {
      if (p.colorHex == account.colorHex) return p.gradient;
    }
    switch (account.type) {
      case AccountType.creditCard:
        return presets[1].gradient;
      case AccountType.loan:
        return presets[3].gradient;
      case AccountType.cetes:
        return presets[4].gradient;
      case AccountType.revolutSavings:
        return presets[5].gradient;
      case AccountType.savings:
        return const [Color(0xFF0284C7), Color(0xFF0C4A6E)];
      case AccountType.debit:
      case AccountType.other:
        return presets[0].gradient;
    }
  }
}

class AccountCardWidget extends StatelessWidget {
  final Account account;
  final VoidCallback? onTap;
  final double? displayBalanceOverride;
  final int subAccountCount;

  const AccountCardWidget({
    super.key,
    required this.account,
    this.onTap,
    this.displayBalanceOverride,
    this.subAccountCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final gradient = CardStyles.gradientFor(account);
    bool hide = false;
    try {
      hide = context.select<FinanceProvider, bool>((p) => p.hideBalances);
    } catch (_) {}

    final isFavor = account.hasCreditFavorBalance;
    final shownBalance =
        displayBalanceOverride ??
        (isFavor ? account.creditFavorAmount : account.balance);
    final balanceLabel = isFavor
        ? 'Saldo a favor'
        : (account.type.isDebt
              ? 'Saldo actual (deuda)'
              : (subAccountCount > 0
                    ? 'Saldo total (con apartados)'
                    : 'Saldo disponible'));

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: account.colorHex == 0xFF1F2937
              ? Border.all(color: Colors.white.withValues(alpha: 0.14))
              : null,
          boxShadow: [
            BoxShadow(
              color: gradient.first.withValues(alpha: 0.28),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                BankEmblem(
                  institution: account.institution,
                  fallbackName: account.name,
                  size: 36,
                  onCard: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.institution.isNotEmpty
                            ? account.institution
                            : account.type.shortLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        account.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isFavor
                        ? AppColors.green.withValues(alpha: 0.28)
                        : Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isFavor ? 'A favor' : account.type.shortLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isFavor ? const Color(0xFFA7F3D0) : Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  balanceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isFavor
                        ? const Color(0xFFA7F3D0)
                        : Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                    fontWeight: isFavor ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Formatters.mxnMaybeHidden(shownBalance, hide),
                    maxLines: 1,
                    style: TextStyle(
                      color: isFavor ? const Color(0xFFA7F3D0) : Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    account.type == AccountType.loan
                        ? (account.minimumPayment > 0
                              ? 'Cuota (${account.paymentFrequency.shortSuffix}): ${Formatters.mxnMaybeHidden(account.minimumPayment, hide)}'
                              : account.paymentScheduleShortLabel)
                        : (account.type.isInvestmentOrSavings ||
                                  account.lastFourDigits == '0000'
                              ? account.type.shortLabel
                              : '•••• ${account.lastFourDigits}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing:
                          account.type == AccountType.loan ||
                              account.type.isInvestmentOrSavings ||
                              account.lastFourDigits == '0000'
                          ? 0.2
                          : 1.2,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (subAccountCount > 0)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Base: ${Formatters.mxnMaybeHidden(account.balance, hide)} • $subAccountCount ${subAccountCount == 1 ? 'apartado' : 'apartados'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else if (account.type.isInvestmentOrSavings &&
                    account.annualInterestRate > 0)
                  Flexible(
                    child: Text(
                      '${account.annualInterestRate.toStringAsFixed(2)}% anual',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (account.type == AccountType.loan &&
                    account.creditLimit > 0)
                  Flexible(
                    child: Text(
                      'Liquidado: ${(((account.creditLimit - account.balance).clamp(0.0, account.creditLimit) / account.creditLimit) * 100).round()}%',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFA7F3D0),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (account.type == AccountType.creditCard &&
                    account.creditLimit > 0)
                  Flexible(
                    child: Text(
                      'Libre: ${Formatters.mxnMaybeHidden(account.availableCredit, hide)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                else if (account.type.isDebt)
                  Flexible(
                    child: Text(
                      'Pago día ${account.paymentDueDay}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
