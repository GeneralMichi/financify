import 'package:material_ui/material_ui.dart';

import '../models/account.dart';
import '../theme/app_theme.dart';
import 'formatters.dart';

class AccountCardWidget extends StatelessWidget {
  final Account account;
  final VoidCallback? onTap;

  const AccountCardWidget({
    super.key,
    required this.account,
    this.onTap,
  });

  List<Color> _gradientForAccount() {
    switch (account.type) {
      case AccountType.creditCard:
        return const [Color(0xFF7C3AED), Color(0xFF3B1A7A)];
      case AccountType.loan:
        return const [Color(0xFFB45309), Color(0xFF451A03)];
      case AccountType.cetes:
        return const [Color(0xFF059669), Color(0xFF064E3B)];
      case AccountType.savings:
        return const [Color(0xFF0284C7), Color(0xFF0C4A6E)];
      case AccountType.debit:
      case AccountType.other:
        return const [Color(0xFF7B9BFF), Color(0xFF4A69D6)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final gradient = _gradientForAccount();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        account.institution.isNotEmpty
                            ? account.institution
                            : account.type.shortLabel,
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
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    account.type.shortLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.type.isDebt ? 'Saldo actual (deuda)' : 'Saldo disponible',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  Formatters.mxn(account.balance),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '•••• ${account.lastFourDigits}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
                if (account.type.isInvestmentOrSavings &&
                    account.annualInterestRate > 0)
                  Text(
                    '${account.annualInterestRate.toStringAsFixed(2)}% anual',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else if (account.type.isDebt)
                  Text(
                    'Corte/Pago día ${account.paymentDueDay}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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
