import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../services/local_prefs_service.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/bank_emblem.dart';
import '../widgets/bank_group_card.dart';
import '../widgets/best_card_helper_sheet.dart';
import '../widgets/disclaimer_banner.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/text_controller_scope.dart';
import 'account_detail_pager_screen.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  Future<void> _showSavingsGoalSheet(
    BuildContext context, {
    SavingsGoal? existing,
  }) async {
    final provider = context.read<FinanceProvider>();
    final initialName = existing?.name ?? '';
    final initialTarget = existing != null
        ? existing.targetAmount.toStringAsFixed(0)
        : '';
    String? accountId = existing?.accountId;
    String? validationError;
    final savingsAccounts = provider.accounts
        .where((a) => !a.type.isDebt)
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: [initialName, initialTarget],
        builder: (ctx, controllers) {
          final nameCtrl = controllers[0];
          final targetCtrl = controllers[1];
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
              return Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null ? 'Nueva meta de ahorro' : 'Editar meta',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      onChanged: (_) {
                        if (validationError != null) {
                          setModalState(() => validationError = null);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Nombre de la meta',
                        hintText: 'Ej. Fondo de emergencia, Viaje, Enganche',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: targetCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) {
                        if (validationError != null) {
                          setModalState(() => validationError = null);
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'Monto objetivo (MXN)',
                        prefixText: '\$ ',
                      ),
                    ),
                    if (savingsAccounts.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue:
                            savingsAccounts.any((a) => a.id == accountId)
                            ? accountId
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Cuenta vinculada (opcional)',
                        ),
                        dropdownColor: AppColors.surfaceElevated,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Suma total de ahorros e inversiones',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...savingsAccounts.map(
                            (a) => DropdownMenuItem<String?>(
                              value: a.id,
                              child: Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) => setModalState(() => accountId = v),
                      ),
                    ],
                    if (validationError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        validationError!,
                        style: TextStyle(
                          color: AppColors.red,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        if (existing != null) ...[
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.red,
                              side: BorderSide(
                                color: AppColors.red.withValues(alpha: 0.5),
                              ),
                            ),
                            onPressed: () async {
                              await provider.deleteSavingsGoal(existing.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: const Text('Eliminar'),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              final name = nameCtrl.text.trim();
                              final target =
                                  double.tryParse(
                                    targetCtrl.text.replaceAll(',', '').trim(),
                                  ) ??
                                  0.0;
                              if (name.isEmpty) {
                                setModalState(
                                  () => validationError =
                                      'Ingresa un nombre para la meta.',
                                );
                                return;
                              }
                              if (target <= 0) {
                                setModalState(
                                  () => validationError =
                                      'Ingresa un monto objetivo mayor a \$0.',
                                );
                                return;
                              }
                              await provider.saveSavingsGoal(
                                SavingsGoal(
                                  id: existing?.id ?? const Uuid().v4(),
                                  name: name,
                                  targetAmount: target,
                                  accountId: accountId,
                                  createdAt:
                                      existing?.createdAt ?? DateTime.now(),
                                ),
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            },
                            child: const Text('Guardar meta'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final accounts = provider.accounts;
    final hidden = provider.hideBalances;
    final hasCreditCards = accounts.any(
      (a) => a.type == AccountType.creditCard,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis Cuentas'),
        actions: [
          IconButton(
            icon: Icon(
              hidden
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: hidden ? AppColors.primary : null,
            ),
            tooltip: hidden ? 'Mostrar saldos' : 'Ocultar saldos (Privacidad)',
            onPressed: () => provider.toggleHideBalances(),
          ),
          IconButton(
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Subir estado de cuenta (PDF/CSV)',
            onPressed: () => StatementImportSheet.show(context),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Agregar cuenta',
            onPressed: () => AccountFormSheet.show(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // Consolidated Balance Header
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: AppColors.isDark
                      ? const [Color(0xFF1A2236), Color(0xFF121723)]
                      : [AppColors.surface, AppColors.surfaceElevated],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Patrimonio neto (activos − deudas)',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    Formatters.mxnMaybeHidden(
                      provider.netConsolidatedBalance,
                      hidden,
                    ),
                    style: TextStyle(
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
                          value: Formatters.mxnMaybeHidden(
                            provider.totalAssets,
                            hidden,
                          ),
                          color: AppColors.green,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MiniMetric(
                          label: 'Deuda total',
                          value: Formatters.mxnMaybeHidden(
                            provider.totalDebt,
                            hidden,
                          ),
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            if (hasCreditCards) ...[
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => BestCardHelperSheet.show(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.green.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        color: AppColors.green,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '¿Con qué tarjeta me conviene pagar hoy?',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Calcula mejor cashback + días de financiamiento según tu corte',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.green),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Accounts List grouped by Bank Ecosystem (e.g. DiDi -> DiDiCard + DiDi Préstamos + DiDi Cuenta)
            ...provider.bankEcosystemGroups.map((group) {
              final hasPockets = group.accounts.any(
                (a) => provider.subAccountsFor(a.id).isNotEmpty,
              );
              if (group.isMultiProduct || hasPockets) {
                return BankGroupCard(group: group, provider: provider);
              }

              final acc = group.accounts.first;
              final gradient = CardStyles.gradientFor(acc);
              final accentColor = gradient.first;
              final subs = provider.subAccountsFor(acc.id);
              final displayBalance = acc.hasCreditFavorBalance
                  ? acc.creditFavorAmount
                  : provider.consolidatedBalanceFor(acc);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            AccountDetailPagerScreen(initialAccountId: acc.id),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          gradient.first.withValues(alpha: 0.88),
                          gradient.last.withValues(alpha: 0.94),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: acc.colorHex == 0xFF1F2937
                            ? Colors.white.withValues(alpha: 0.16)
                            : accentColor.withValues(alpha: 0.45),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: gradient.last.withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        BankEmblem(
                          institution: acc.institution,
                          fallbackName: acc.name,
                          size: 46,
                          onCard: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                acc.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${acc.institution.isNotEmpty ? '${acc.institution} • ' : ''}${acc.type.label}${acc.lastFourDigits != '0000' ? ' •••• ${acc.lastFourDigits}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.82),
                                  fontSize: 12,
                                ),
                              ),
                              if (subs.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  'Disp: ${Formatters.mxnMaybeHidden(acc.balance, hidden)} • ${subs.length} ${subs.length == 1 ? 'apartado' : 'apartados'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFD1FAE5),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ] else if (acc.type.isInvestmentOrSavings &&
                                  acc.annualInterestRate > 0) ...[
                                const SizedBox(height: 5),
                                Text(
                                  '${acc.annualInterestRate.toStringAsFixed(2)}% anual • ~${Formatters.mxnMaybeHidden(acc.estimatedMonthlyYield, hidden)}/mes aprox.',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFD1FAE5),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ] else if (acc.hasCreditFavorBalance) ...[
                                const SizedBox(height: 5),
                                const Text(
                                  'Saldo a favor disponible',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Color(0xFFA7F3D0),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ] else if (acc.type.isDebt) ...[
                                const SizedBox(height: 5),
                                Text(
                                  'Recomendado: ${Formatters.mxnMaybeHidden(acc.recommendedPayment, hidden)} • Día ${acc.paymentDueDay}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Color(0xFFFEF3C7),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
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
                                            : '+${Formatters.mxn(displayBalance)}')
                                      : Formatters.mxnMaybeHidden(
                                          displayBalance,
                                          hidden,
                                        ),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: acc.hasCreditFavorBalance
                                        ? const Color(0xFFA7F3D0)
                                        : Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                if (acc.type.isDebt &&
                                    !acc.hasCreditFavorBalance)
                                  Text(
                                    acc.type == AccountType.creditCard &&
                                            acc.creditLimit > 0 &&
                                            acc.balance > acc.creditLimit
                                        ? 'Sobregirada'
                                        : 'Deuda',
                                    maxLines: 1,
                                    style: TextStyle(
                                      color:
                                          acc.type == AccountType.creditCard &&
                                              acc.creditLimit > 0 &&
                                              acc.balance > acc.creditLimit
                                          ? const Color(0xFFFCA5A5)
                                          : Colors.white.withValues(
                                              alpha: 0.78,
                                            ),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  color: Colors.white.withValues(alpha: 0.78),
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),

            // Metas de ahorro
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Metas de ahorro',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showSavingsGoalSheet(context),
                  icon: const Icon(Icons.flag_outlined, size: 16),
                  label: const Text('Nueva meta'),
                ),
              ],
            ),
            if (provider.savingsGoals.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Crea metas como Fondo de emergencia o Viaje y vincúlalas a tus cuentas de ahorro o inversión.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              )
            else
              ...provider.savingsGoals.map((goal) {
                final linked = goal.accountId != null
                    ? provider.accountById(goal.accountId!)
                    : null;
                final current = linked != null
                    ? linked.balance
                    : provider.totalSavingsAndInvestments;
                final pct = goal.targetAmount > 0
                    ? (current / goal.targetAmount).clamp(0.0, 1.0)
                    : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _showSavingsGoalSheet(context, existing: goal),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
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
                                  goal.name,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              Text(
                                '${(pct * 100).toStringAsFixed(0)}%',
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${Formatters.mxnMaybeHidden(current, hidden)} de ${Formatters.mxnMaybeHidden(goal.targetAmount, hidden)}'
                            '${linked != null ? ' • ${linked.name}' : ' • Total ahorros'}',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: pct,
                              minHeight: 7,
                              backgroundColor: AppColors.surfaceElevated,
                              color: pct >= 1.0
                                  ? AppColors.green
                                  : AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),

            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => StatementImportSheet.show(context),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Subir estado de cuenta (PDF / CSV)'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => AccountFormSheet.show(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.primary),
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
            style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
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
