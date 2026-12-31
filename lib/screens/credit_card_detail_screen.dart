import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/formatters.dart';
import '../widgets/transaction_form_sheet.dart';

class CreditCardDetailScreen extends StatelessWidget {
  final String accountId;

  const CreditCardDetailScreen({super.key, required this.accountId});

  Future<void> _showPayCardDialog(BuildContext context, Account card) async {
    final ctrl = TextEditingController(
      text: (card.noInterestPayment > 0
              ? card.noInterestPayment
              : card.balance)
          .toStringAsFixed(2),
    );
    final provider = context.read<FinanceProvider>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('Pagar ${card.name}'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Monto a abonar (MXN)',
            prefixText: '\$ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final amt = double.tryParse(ctrl.text.replaceAll(',', '')) ?? 0;
              if (amt > 0) {
                await provider.registerCreditCardPayment(
                  card: card,
                  amount: amt,
                );
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Registrar pago'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final card = provider.accountById(accountId);

    if (card == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de Tarjeta')),
        body: const Center(child: Text('Cuenta no encontrada.')),
      );
    }

    final txs = provider.transactionsForAccount(card.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de Tarjeta'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Agregar movimiento manual',
            onPressed: () =>
                TransactionFormSheet.show(context, initialAccountId: card.id),
          ),
          PopupMenuButton<String>(
            color: AppColors.surfaceElevated,
            onSelected: (value) async {
              if (value == 'edit') {
                await AccountFormSheet.show(context, existing: card);
              } else if (value == 'delete') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: AppColors.surface,
                    title: const Text('Eliminar cuenta'),
                    content: Text(
                      '¿Eliminar "${card.name}" y todos sus movimientos locales?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancelar'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text(
                          'Eliminar',
                          style: TextStyle(color: AppColors.red),
                        ),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await provider.deleteAccount(card.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Editar cuenta')),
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          AccountCardWidget(account: card),
          const SizedBox(height: 16),

          // Payment Summary Card + PAGAR TARJETA
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InfoRow(
                  label: 'Pago para no generar intereses',
                  value: Formatters.mxn(card.noInterestPayment),
                  highlight: true,
                ),
                const Divider(height: 22),
                _InfoRow(
                  label: 'Pago mínimo',
                  value: Formatters.mxn(card.minimumPayment),
                ),
                const SizedBox(height: 8),
                _InfoRow(
                  label: 'Fecha límite de pago',
                  value: 'Día ${card.paymentDueDay} de cada mes',
                ),
                if (card.annualInterestRate > 0) ...[
                  const SizedBox(height: 8),
                  _InfoRow(
                    label: 'Tasa / CAT anual',
                    value: '${card.annualInterestRate.toStringAsFixed(1)}%',
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: card.balance > 0
                      ? () => _showPayCardDialog(context, card)
                      : null,
                  child: const Text('PAGAR TARJETA'),
                ),
              ],
            ),
          ),

          // Adaptive mutually-exclusive Rewards Section (Cashback OR Points)
          if (card.rewardType != RewardType.none) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      card.rewardType == RewardType.cashback
                          ? Icons.monetization_on_outlined
                          : Icons.stars_rounded,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.rewardType == RewardType.cashback
                              ? 'Recompensas • Cashback aproximado'
                              : 'Recompensas • Puntos disponibles',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          card.rewardType == RewardType.cashback
                              ? Formatters.mxn(card.accumulatedRewards)
                              : '${card.accumulatedRewards.toStringAsFixed(0)} pts',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (card.rewardRate > 0)
                          Text(
                            card.rewardType == RewardType.cashback
                                ? 'Tasa estimada: ${card.rewardRate.toStringAsFixed(1)}% por compra'
                                : 'Acumulación: ${card.rewardRate.toStringAsFixed(1)} pts por cada \$100',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Movimientos',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Toca para corregir o eliminar',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (txs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Sin movimientos registrados en esta tarjeta.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...txs.map((tx) {
              final isPayment = tx.type == TransactionType.creditPayment ||
                  tx.type == TransactionType.income;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    tx.source == TransactionSource.notification
                        ? Icons.notifications_active_outlined
                        : Icons.credit_card_rounded,
                    color: isPayment ? AppColors.green : AppColors.primary,
                  ),
                  title: Text(tx.title),
                  subtitle: Text(
                    '${tx.category} • ${Formatters.shortDate(tx.date)}',
                  ),
                  trailing: Text(
                    '${isPayment ? '+' : '-'}${Formatters.mxn(tx.amount)}',
                    style: TextStyle(
                      color: isPayment ? AppColors.green : AppColors.red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => TransactionFormSheet.show(context, existing: tx),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _InfoRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        Text(
          value,
          style: TextStyle(
            color: highlight ? AppColors.primary : AppColors.textPrimary,
            fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            fontSize: highlight ? 17 : 14,
          ),
        ),
      ],
    );
  }
}
