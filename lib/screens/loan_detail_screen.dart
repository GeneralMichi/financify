import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/bank_emblem.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/text_controller_scope.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/transaction_form_sheet.dart';

class LoanDetailScreen extends StatelessWidget {
  final String accountId;

  const LoanDetailScreen({super.key, required this.accountId});

  Future<void> _showPayInstallmentDialog(
    BuildContext context,
    Account loan,
  ) async {
    final provider = context.read<FinanceProvider>();
    final defaultPay = loan.minimumPayment > 0
        ? loan.minimumPayment
        : (loan.balance > 0 ? loan.balance : 0.0);
    final initialAmount = defaultPay > 0 ? defaultPay.toStringAsFixed(2) : '';
    final debitAccounts = provider.accounts
        .where((a) => !a.type.isDebt)
        .toList();
    String? sourceAccountId = debitAccounts.isNotEmpty
        ? debitAccounts.first.id
        : null;

    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: [initialAmount],
        builder: (ctx, controllers) {
          final amountCtrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setDlgState) => AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text('Registrar pago a ${loan.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto pagado (MXN)',
                      prefixText: '\$ ',
                    ),
                  ),
                  if (debitAccounts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: sourceAccountId,
                      decoration: const InputDecoration(
                        labelText: 'Descontar de cuenta (opcional)',
                      ),
                      dropdownColor: AppColors.surfaceElevated,
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            'No descontar de otra cuenta',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        ...debitAccounts.map(
                          (a) => DropdownMenuItem<String?>(
                            value: a.id,
                            child: Text(
                              '${a.name} (${Formatters.mxnMaybeHidden(a.balance, provider.hideBalances)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDlgState(() => sourceAccountId = v),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final amount =
                        double.tryParse(
                          amountCtrl.text.replaceAll(',', '').trim(),
                        ) ??
                        0.0;
                    if (amount <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Ingresa un monto mayor a \$0.'),
                        ),
                      );
                      return;
                    }
                    await provider.registerCreditCardPayment(
                      card: loan,
                      amount: amount,
                      sourceAccountId: sourceAccountId,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Registrar pago'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final loan = provider.accountById(accountId);
    final hide = provider.hideBalances;

    if (loan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de Préstamo')),
        body: const Center(child: Text('Préstamo no encontrado.')),
      );
    }

    final gradient = CardStyles.gradientFor(loan);
    final txs = provider.transactionsForAccount(loan.id);
    final originalAmount = loan.creditLimit > 0
        ? loan.creditLimit
        : loan.balance;
    final paidAmount = (originalAmount - loan.balance).clamp(
      0.0,
      originalAmount,
    );
    final paidProgress = originalAmount > 0
        ? (paidAmount / originalAmount).clamp(0.0, 1.0)
        : 0.0;
    final installment = loan.minimumPayment;
    final estRemainingPayments = loan.estimatedRemainingPayments;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle de Préstamo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Actualizar con captura o estado de cuenta',
            onPressed: () =>
                StatementImportSheet.show(context, targetAccountId: loan.id),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Registrar movimiento',
            onPressed: () =>
                TransactionFormSheet.show(context, initialAccountId: loan.id),
          ),
          PopupMenuButton<String>(
            color: AppColors.surfaceElevated,
            onSelected: (value) async {
              if (value == 'edit') {
                await AccountFormSheet.show(context, existing: loan);
              } else if (value == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: AppColors.surface,
                    title: const Text('Eliminar préstamo'),
                    content: Text(
                      '¿Eliminar "${loan.name}" y todos sus movimientos locales?',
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
                if (ok == true) {
                  await provider.deleteAccount(loan.id);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'edit',
                child: Text('Editar préstamo'),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  'Eliminar préstamo',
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
            // Clean Loan Header Card (NO "•••• 0000", NO "Libre: $0.00")
            Container(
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
                children: [
                  Row(
                    children: [
                      BankEmblem(
                        institution: loan.institution,
                        fallbackName: loan.name,
                        size: 40,
                        onCard: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loan.institution.isNotEmpty
                                  ? loan.institution
                                  : 'Préstamo',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              loan.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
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
                        child: const Text(
                          'Préstamo',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Saldo restante por pagar',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    Formatters.mxnMaybeHidden(loan.balance, hide),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          installment > 0
                              ? 'Cuota (${loan.paymentFrequency.shortSuffix}): ${Formatters.mxnMaybeHidden(installment, hide)}'
                              : loan.paymentScheduleShortLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (originalAmount > 0) ...[
                        const SizedBox(width: 8),
                        Text(
                          '${(paidProgress * 100).round()}% liquidado',
                          style: const TextStyle(
                            color: Color(0xFFA7F3D0),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            if (originalAmount > 0) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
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
                            'Progreso de liquidación',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${(paidProgress * 100).toStringAsFixed(0)}% pagado',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              color: AppColors.green,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: paidProgress,
                        minHeight: 8,
                        backgroundColor: AppColors.surfaceElevated,
                        valueColor: AlwaysStoppedAnimation(AppColors.green),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _LoanMetric(
                            label: 'Monto original',
                            value: Formatters.mxnMaybeHidden(
                              originalAmount,
                              hide,
                            ),
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Expanded(
                          child: _LoanMetric(
                            label: 'Pagado',
                            value: Formatters.mxnMaybeHidden(paidAmount, hide),
                            color: AppColors.green,
                          ),
                        ),
                        Expanded(
                          child: _LoanMetric(
                            label: 'Por pagar',
                            value: Formatters.mxnMaybeHidden(
                              loan.balance,
                              hide,
                            ),
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (installment > 0) ...[
                    _LoanRow(
                      label: loan.paymentFrequency.installmentLabel,
                      value: Formatters.mxnMaybeHidden(installment, hide),
                      valueColor: AppColors.primary,
                    ),
                    const Divider(height: 20),
                  ],
                  _LoanRow(
                    label: 'Frecuencia de pago',
                    value: loan.paymentFrequency.label,
                  ),
                  const SizedBox(height: 10),
                  if (estRemainingPayments != null) ...[
                    _LoanRow(
                      label: 'Pagos restantes estimados',
                      value:
                          '$estRemainingPayments ${loan.paymentFrequency.periodPlural(estRemainingPayments)}',
                    ),
                    const SizedBox(height: 10),
                  ],
                  _LoanRow(
                    label: 'Calendario de pago',
                    value: loan.paymentScheduleLabel,
                  ),
                  const SizedBox(height: 10),
                  _LoanRow(
                    label: 'Próximo vencimiento',
                    value: Formatters.shortDate(
                      loan.nextPaymentDueDate(DateTime.now()),
                    ),
                    valueColor: AppColors.amber,
                  ),
                  const SizedBox(height: 10),
                  _LoanRow(
                    label: 'Tasa / CAT anual',
                    value: '${loan.annualInterestRate.toStringAsFixed(1)}%',
                  ),
                  if (loan.estimatedInterestPerPeriod > 0) ...[
                    const SizedBox(height: 10),
                    _LoanRow(
                      label: 'Interés estimado por periodo',
                      value: Formatters.mxnMaybeHidden(
                        loan.estimatedInterestPerPeriod,
                        hide,
                      ),
                      valueColor: AppColors.red,
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => _showPayInstallmentDialog(context, loan),
                    child: const Text('REGISTRAR PAGO DE CUOTA'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => StatementImportSheet.show(
                      context,
                      targetAccountId: loan.id,
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Actualizar desde captura / estado'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pagos y movimientos',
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
                    'Toca para corregir o eliminar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TransactionFilterList(
              transactions: txs,
              accountType: loan.type,
              emptyLabel: 'Sin pagos registrados aún para este préstamo.',
            ),
          ],
        ),
      ),
    );
  }
}

class _LoanMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _LoanMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }
}

class _LoanRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _LoanRow({required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? AppColors.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
      ],
    );
  }
}
