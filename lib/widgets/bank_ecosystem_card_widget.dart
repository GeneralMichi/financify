import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import 'account_card_widget.dart';
import 'bank_emblem.dart';
import 'formatters.dart';

/// Clean short display name for a bank ecosystem (e.g. "DiDi (Card / Cuenta / Préstamos)" -> "DiDi").
String cleanEcosystemBankName(String raw) {
  final idx = raw.indexOf('(');
  if (idx > 0) {
    final trimmed = raw.substring(0, idx).trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return raw.trim();
}

/// Single unified card for a multi-product bank ecosystem (e.g. DiDi -> DiDiCard
/// + Préstamo Personal + DiDi Cuenta), visually matching Revolut's consolidated
/// card without extra chips underneath.
class BankEcosystemCardWidget extends StatelessWidget {
  final BankEcosystemGroup group;
  final FinanceProvider provider;
  final VoidCallback? onTap;

  const BankEcosystemCardWidget({
    super.key,
    required this.group,
    required this.provider,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    bool hide = provider.hideBalances;
    try {
      hide = context.select<FinanceProvider, bool>((p) => p.hideBalances);
    } catch (_) {}

    final primary = group.accounts.first;
    final gradient = CardStyles.gradientFor(primary);
    final bankTitle = cleanEcosystemBankName(group.bankName);
    final subCount = group.accounts.fold<int>(
      0,
      (n, a) => n + provider.subAccountsFor(a.id).length,
    );
    final totalProducts = group.accounts.length + subCount;

    final hasAssets = group.totalAssets > 0;
    final hasDebt = group.totalDebt > 0;
    final net = group.totalAssets - group.totalDebt;

    final prodLabel = totalProducts == 1 ? 'producto' : 'productos';
    final String balanceLabel;
    final String balanceText;
    if (hasAssets && hasDebt) {
      balanceLabel = net < 0
          ? 'Deuda neta ($totalProducts $prodLabel)'
          : 'Balance neto ($totalProducts $prodLabel)';
      balanceText = Formatters.mxnMaybeHidden(net.abs(), hide);
    } else if (hasDebt) {
      balanceLabel = 'Deuda total ($totalProducts $prodLabel)';
      balanceText = Formatters.mxnMaybeHidden(group.totalDebt, hide);
    } else {
      balanceLabel = 'Saldo total ($totalProducts $prodLabel)';
      balanceText = Formatters.mxnMaybeHidden(group.totalAssets, hide);
    }

    final uniqueTypes = <String>[];
    for (final a in group.accounts) {
      final t = a.type.shortLabel;
      if (!uniqueTypes.contains(t)) uniqueTypes.add(t);
    }
    final typesSummary = uniqueTypes.join(' • ');

    final pillText = hasAssets && hasDebt
        ? 'Favor: ${Formatters.mxnMaybeHidden(group.totalAssets, hide)} • Deuda: ${Formatters.mxnMaybeHidden(group.totalDebt, hide)}'
        : '$totalProducts $prodLabel • Ver detalle';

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
          border: primary.colorHex == 0xFF1F2937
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
                  institution: group.bankName,
                  fallbackName: bankTitle,
                  size: 36,
                  onCard: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ecosistema',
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
                        bankTitle,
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
                    color: Colors.black.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$totalProducts prod.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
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
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    balanceText,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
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
                Expanded(
                  child: Text(
                    typesSummary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.24),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      pillText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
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
