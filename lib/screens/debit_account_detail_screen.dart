import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/text_controller_scope.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/transaction_form_sheet.dart';
import 'investment_detail_screen.dart';

class DebitAccountDetailScreen extends StatelessWidget {
  final String accountId;

  const DebitAccountDetailScreen({super.key, required this.accountId});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final account = provider.accountById(accountId);

    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de Cuenta')),
        body: const Center(child: Text('Cuenta no encontrada.')),
      );
    }

    final txs = provider.transactionsForAccount(account.id);
    final subAccounts = provider.subAccountsFor(account.id);
    final consolidatedBalance = provider.consolidatedBalanceFor(account);
    final hidden = provider.hideBalances;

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
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: AppColors.surface,
                    title: const Text('Eliminar cuenta'),
                    content: Text(
                      '¿Eliminar "${account.name}" y todos sus movimientos locales?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(
                          'Eliminar',
                          style: TextStyle(color: AppColors.red),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await provider.deleteAccount(account.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Text('Editar cuenta / color'),
              ),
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
            AccountCardWidget(
              account: account,
              displayBalanceOverride: subAccounts.isNotEmpty
                  ? consolidatedBalance
                  : null,
              subAccountCount: subAccounts.length,
              onTap: () => AccountFormSheet.show(context, existing: account),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => TransactionFormSheet.show(
                      context,
                      initialAccountId: account.id,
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
                      initialAccountId: account.id,
                      initialType: TransactionType.transfer,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Transferir'),
                  ),
                ),
              ],
            ),

            // Revolut RevPoints / Debit Rewards card
            if (account.rewardType != RewardType.none ||
                account.institution.toLowerCase().contains('revolut') ||
                account.name.toLowerCase().contains('revolut')) ...[
              const SizedBox(height: 14),
              Builder(
                builder: (_) {
                  final isRevolut =
                      account.institution.toLowerCase().contains('revolut') ||
                      account.name.toLowerCase().contains('revolut');
                  final isPoints =
                      account.rewardType == RewardType.points ||
                      (isRevolut && account.rewardType == RewardType.none);
                  final activePlan = isRevolut
                      ? CashbackPresets.revolutPlans
                            .where(
                              (p) =>
                                  (account.rewardRate - p.debitPointsPer100Mxn)
                                      .abs() <
                                  0.01,
                            )
                            .firstOrNull
                      : null;
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(
                                Icons.stars_rounded,
                                color: AppColors.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isRevolut
                                        ? 'RevPoints${activePlan != null ? ' • Plan ${activePlan.name}' : ''}'
                                        : (isPoints
                                              ? 'Puntos acumulados'
                                              : 'Cashback acumulado'),
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    isPoints
                                        ? '${account.accumulatedRewards.toStringAsFixed(0)} ${isRevolut ? 'RevPoints' : 'pts'}'
                                        : Formatters.mxnMaybeHidden(
                                            account.accumulatedRewards,
                                            hidden,
                                          ),
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              tooltip: 'Editar puntos / recompensas',
                              onPressed: () async {
                                final initialRewards = account
                                    .accumulatedRewards
                                    .toStringAsFixed(isPoints ? 0 : 2);
                                await showDialog<void>(
                                  context: context,
                                  builder: (_) => TextControllerScope(
                                    initialTexts: [initialRewards],
                                    builder: (ctx, controllers) {
                                      final ctrl = controllers[0];
                                      return AlertDialog(
                                        backgroundColor: AppColors.surface,
                                        title: Text(
                                          isRevolut
                                              ? 'Actualizar RevPoints'
                                              : 'Actualizar recompensas',
                                        ),
                                        content: TextField(
                                          controller: ctrl,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          decoration: InputDecoration(
                                            labelText: isRevolut
                                                ? 'RevPoints actuales'
                                                : 'Saldo acumulado',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('Cancelar'),
                                          ),
                                          ElevatedButton(
                                            onPressed: () async {
                                              final val =
                                                  double.tryParse(
                                                    ctrl.text
                                                        .replaceAll(',', '')
                                                        .trim(),
                                                  ) ??
                                                  account.accumulatedRewards;
                                              await provider.saveAccount(
                                                account.copyWith(
                                                  rewardType: isPoints
                                                      ? RewardType.points
                                                      : account.rewardType,
                                                  rewardRate:
                                                      account.rewardRate > 0
                                                      ? account.rewardRate
                                                      : (isRevolut ? 0.5 : 0.0),
                                                  accumulatedRewards: val,
                                                ),
                                              );
                                              if (ctx.mounted) {
                                                Navigator.pop(ctx);
                                              }
                                            },
                                            child: const Text('Guardar'),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        if (isRevolut) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: CashbackPresets.revolutPlans.map((plan) {
                              final rate = plan.debitPointsPer100Mxn;
                              final selected =
                                  (account.rewardRate - rate).abs() < 0.01;
                              final rateLabel = rate % 1 == 0
                                  ? '${rate.toStringAsFixed(0)}x'
                                  : '${rate}x';
                              return ChoiceChip(
                                label: Text(
                                  '${plan.name} ($rateLabel)',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                selected: selected,
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                selectedColor: AppColors.primary,
                                onSelected: (_) async {
                                  await provider.saveAccount(
                                    account.copyWith(
                                      rewardType: RewardType.points,
                                      rewardRate: rate,
                                    ),
                                  );
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],

            // Sub-accounts / Apartados / Cajitas section
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    subAccounts.isEmpty
                        ? 'Apartados y Cajitas'
                        : 'Apartados y Rendimientos (${subAccounts.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: TextButton.icon(
                    onPressed: () => AccountFormSheet.show(
                      context,
                      initialParentAccountId: account.id,
                      initialType:
                          account.institution.toLowerCase().contains('revolut')
                          ? AccountType.revolutSavings
                          : AccountType.savings,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text(
                      'Nuevo apartado',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            if (subAccounts.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Agrupa aquí tus apartados de ahorro, Cajitas o rendimientos diarios de este banco para mantener tu inicio limpio.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              )
            else ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.primary,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Disponible en cuenta base',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            'Saldo libre para gastos y transferencias',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary.withValues(
                                alpha: 0.9,
                              ),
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
                        child: Text(
                          Formatters.mxnMaybeHidden(account.balance, hidden),
                          maxLines: 1,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ...subAccounts.map((sub) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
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
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              sub.type == AccountType.revolutSavings
                                  ? Icons.bolt_rounded
                                  : Icons.savings_outlined,
                              color: AppColors.green,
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
                                  sub.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  sub.annualInterestRate > 0
                                      ? '${sub.annualInterestRate.toStringAsFixed(2)}% anual • ~${Formatters.mxnMaybeHidden(sub.estimatedMonthlyYield, hidden)}/mes'
                                      : sub.type.label,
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
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                Formatters.mxnMaybeHidden(sub.balance, hidden),
                                maxLines: 1,
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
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
              }),
            ],

            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Movimientos de la cuenta',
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
                    'Toca para editar',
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
            TransactionFilterList(
              transactions: txs,
              accountType: account.type,
              emptyLabel: 'Sin movimientos registrados en esta cuenta.',
            ),
          ],
        ),
      ),
    );
  }
}
