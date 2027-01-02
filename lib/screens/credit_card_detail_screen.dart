import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/mexican_bank_catalog.dart';
import '../models/account.dart';
import '../services/cashback_screenshot_parser.dart';
import '../services/native_bridge.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card_widget.dart';
import '../widgets/account_form_sheet.dart';
import '../widgets/cashback_category_picker_sheet.dart';
import '../widgets/formatters.dart';
import '../widgets/statement_import_sheet.dart';
import '../widgets/text_controller_scope.dart';
import '../widgets/transaction_filter_list.dart';
import '../widgets/transaction_form_sheet.dart';

class CreditCardDetailScreen extends StatelessWidget {
  final String accountId;

  const CreditCardDetailScreen({super.key, required this.accountId});

  Future<void> _showEditCashbackTiersSheet(
    BuildContext context,
    Account card,
  ) async {
    final provider = context.read<FinanceProvider>();
    final tiers = List<CashbackTier>.from(card.rewardTiers);
    final initialAccum = card.accumulatedRewards > 0
        ? (card.accumulatedRewards % 1 == 0
              ? card.accumulatedRewards.toStringAsFixed(0)
              : card.accumulatedRewards.toStringAsFixed(2))
        : '';
    var rewardType = card.rewardType == RewardType.none
        ? RewardType.cashback
        : card.rewardType;
    bool scanning = false;
    bool remindMonthly = provider.shouldRemindMonthlyCashback(card);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: ['', '5', initialAccum],
        builder: (ctx, controllers) {
          final labelCtrl = controllers[0];
          final rateCtrl = controllers[1];
          final accumCtrl = controllers[2];
          return StatefulBuilder(
            builder: (ctx, setModalState) => Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Recompensas y Categorías',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Sube una captura de tus categorías o saldo de cashback/puntos (RappiCard, Plata, DiDi, BBVA, Santander, etc.).',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: scanning
                          ? null
                          : () async {
                              setModalState(() => scanning = true);
                              try {
                                final picked = await FilePicker.pickFiles(
                                  type: FileType.image,
                                );
                                final path = picked.isNotEmpty
                                    ? picked.first.path
                                    : null;
                                if (path == null) {
                                  if (ctx.mounted) {
                                    setModalState(() => scanning = false);
                                  }
                                  return;
                                }
                                final ocr =
                                    (await NativeBridge.recognizeTextFromImage(
                                      path,
                                    )) ??
                                    '';
                                final parsed =
                                    CashbackScreenshotParser.parseRewardsScreenshot(
                                      ocr,
                                    );
                                if (!ctx.mounted) return;
                                if (parsed.hasAnything) {
                                  setModalState(() {
                                    if (parsed.tiers.isNotEmpty) {
                                      tiers
                                        ..clear()
                                        ..addAll(parsed.tiers);
                                    }
                                    if (parsed.detectedRewardType != null) {
                                      rewardType = parsed.detectedRewardType!;
                                    }
                                    if (parsed.accumulatedRewards != null) {
                                      final v = parsed.accumulatedRewards!;
                                      accumCtrl.text = v % 1 == 0
                                          ? v.toStringAsFixed(0)
                                          : v.toStringAsFixed(2);
                                    }
                                    scanning = false;
                                  });
                                } else {
                                  setModalState(() => scanning = false);
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'No se detectaron categorías ni saldo de cashback/puntos. Intenta con otra captura o edítalo abajo.',
                                      ),
                                    ),
                                  );
                                }
                              } catch (_) {
                                if (ctx.mounted) {
                                  setModalState(() => scanning = false);
                                }
                              }
                            },
                      icon: scanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(
                              Icons.document_scanner_outlined,
                              size: 18,
                            ),
                      label: Text(
                        scanning
                            ? 'Leyendo captura...'
                            : 'Escanear captura de cashback / puntos',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: accumCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: rewardType == RewardType.points
                            ? 'Puntos acumulados actuales'
                            : 'Cashback acumulado actual (MXN)',
                        prefixText: rewardType == RewardType.points
                            ? ''
                            : '\$ ',
                        suffixText: rewardType == RewardType.points
                            ? 'pts'
                            : null,
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (tiers.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: List.generate(tiers.length, (i) {
                          final t = tiers[i];
                          return InputChip(
                            label: Text(
                              '${t.rate.toStringAsFixed(t.rate % 1 == 0 ? 0 : 1)}% ${t.label}',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                              ),
                            ),
                            backgroundColor: AppColors.surfaceElevated,
                            deleteIconColor: AppColors.red,
                            onDeleted: () =>
                                setModalState(() => tiers.removeAt(i)),
                          );
                        }),
                      ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: labelCtrl,
                            readOnly: true,
                            onTap: () async {
                              final picked =
                                  await CashbackCategoryPickerSheet.show(ctx);
                              if (picked != null) {
                                setModalState(() {
                                  labelCtrl.text = picked.label;
                                });
                              }
                            },
                            decoration: InputDecoration(
                              labelText: 'Categoría',
                              hintText: 'Seleccionar...',
                              suffixIcon: Icon(
                                Icons.arrow_drop_down_rounded,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: rateCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '%',
                              suffixText: '%',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.onPrimary,
                          ),
                          icon: const Icon(Icons.add_rounded),
                          onPressed: () {
                            final lbl = labelCtrl.text.trim();
                            final r =
                                double.tryParse(
                                  rateCtrl.text.replaceAll(',', '.'),
                                ) ??
                                0;
                            if (lbl.isEmpty || r <= 0) return;
                            final spec = CashbackCategoryCatalog.findByLabel(
                              lbl,
                            );
                            setModalState(() {
                              tiers.add(
                                CashbackTier(
                                  label: lbl,
                                  rate: r,
                                  keywords:
                                      spec?.keywords ?? [lbl.toLowerCase()],
                                ),
                              );
                              labelCtrl.clear();
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Recordarme cambiar categorías cada mes',
                        style: TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        'Útil para tarjetas como Plata Card que renuevan categorías mes a mes',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                      value: remindMonthly,
                      onChanged: (v) => setModalState(() => remindMonthly = v),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () async {
                        final pendingLbl = labelCtrl.text.trim();
                        final pendingRate =
                            double.tryParse(
                              rateCtrl.text.replaceAll(',', '.').trim(),
                            ) ??
                            0;
                        if (pendingLbl.isNotEmpty && pendingRate > 0) {
                          final spec = CashbackCategoryCatalog.findByLabel(
                            pendingLbl,
                          );
                          final normPending = FinanceProvider.normalizeText(
                            pendingLbl,
                          );
                          final existingIdx = tiers.indexWhere(
                            (t) =>
                                FinanceProvider.normalizeText(t.label) ==
                                normPending,
                          );
                          final newTier = CashbackTier(
                            label: pendingLbl,
                            rate: pendingRate,
                            keywords:
                                spec?.keywords ?? [pendingLbl.toLowerCase()],
                          );
                          if (existingIdx >= 0) {
                            tiers[existingIdx] = newTier;
                          } else {
                            tiers.add(newTier);
                          }
                        }
                        final now = DateTime.now();
                        final ym =
                            '${now.year}-${now.month.toString().padLeft(2, '0')}';
                        final parsedAccum = double.tryParse(
                          accumCtrl.text.replaceAll(',', '').trim(),
                        );
                        await provider.saveAccount(
                          card.copyWith(
                            rewardType: rewardType,
                            accumulatedRewards:
                                parsedAccum ?? card.accumulatedRewards,
                            rewardTiers: tiers,
                            cashbackCategoriesMonth: ym,
                          ),
                        );
                        await provider.setMonthlyCashbackReminderForAccount(
                          card.id,
                          remindMonthly,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Guardar recompensas'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showPayCardDialog(BuildContext context, Account card) async {
    final initialAmount =
        (card.recommendedPayment > 0 ? card.recommendedPayment : card.balance)
            .toStringAsFixed(2);
    final provider = context.read<FinanceProvider>();
    final fundingAccounts = provider.accounts
        .where((a) => !a.type.isDebt)
        .toList();
    String? sourceAccountId = fundingAccounts.isNotEmpty
        ? fundingAccounts.first.id
        : null;

    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: [initialAmount],
        builder: (ctx, controllers) {
          final ctrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setDlgState) => AlertDialog(
              backgroundColor: AppColors.surface,
              title: Text('Pagar ${card.name}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: ctrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monto a abonar (MXN)',
                      prefixText: '\$ ',
                    ),
                  ),
                  if (fundingAccounts.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String?>(
                      isExpanded: true,
                      initialValue: sourceAccountId,
                      decoration: const InputDecoration(
                        labelText: 'Descontar de cuenta',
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
                        ...fundingAccounts.map(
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
                    final amt =
                        double.tryParse(ctrl.text.replaceAll(',', '')) ?? 0;
                    if (amt <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Ingresa un monto mayor a \$0.'),
                        ),
                      );
                      return;
                    }
                    await provider.registerCreditCardPayment(
                      card: card,
                      amount: amt,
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
            icon: const Icon(Icons.upload_file_rounded),
            tooltip: 'Subir estado de cuenta (PDF/CSV)',
            onPressed: () =>
                StatementImportSheet.show(context, targetAccountId: card.id),
          ),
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
                        child: Text(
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
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Editar cuenta')),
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
              account: card,
              onTap: () => AccountFormSheet.show(context, existing: card),
            ),
            const SizedBox(height: 16),

            // Credit Line Utilization Card (Total, Ocupado / Saldo a favor, Libre)
            if (card.creditLimit > 0) ...[
              Builder(
                builder: (_) {
                  final used = card.debtOwedAmount.clamp(0.0, card.creditLimit);
                  final available = card.availableCredit;
                  final ratio = (card.debtOwedAmount / card.creditLimit).clamp(
                    0.0,
                    1.0,
                  );
                  final barColor = ratio > 0.7
                      ? AppColors.red
                      : ratio > 0.3
                      ? AppColors.amber
                      : AppColors.green;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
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
                                'Línea de crédito',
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
                                card.hasCreditFavorBalance
                                    ? (provider.hideBalances
                                          ? 'Saldo a favor: ••••••'
                                          : 'Saldo a favor: +${Formatters.mxn(card.creditFavorAmount)}')
                                    : '${(ratio * 100).toStringAsFixed(0)}% ocupado',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  color: card.hasCreditFavorBalance
                                      ? AppColors.green
                                      : barColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 8,
                            backgroundColor: AppColors.surfaceElevated,
                            color: barColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _LimitMetric(
                                label: 'Línea total',
                                value: Formatters.mxnMaybeHidden(
                                  card.creditLimit,
                                  provider.hideBalances,
                                ),
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Expanded(
                              child: _LimitMetric(
                                label: 'Ocupado',
                                value: Formatters.mxnMaybeHidden(
                                  used,
                                  provider.hideBalances,
                                ),
                                color: card.balance > card.creditLimit
                                    ? AppColors.red
                                    : AppColors.textPrimary,
                              ),
                            ),
                            Expanded(
                              child: _LimitMetric(
                                label: 'Disponible',
                                value: Formatters.mxnMaybeHidden(
                                  available,
                                  provider.hideBalances,
                                ),
                                color: AppColors.green,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
            ],

            // Payment Summary Card + Recommended Payment + PAGAR TARJETA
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
                  if (card.balance > 0) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.green.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Pago recomendado',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                Formatters.mxnMaybeHidden(
                                  card.recommendedPayment,
                                  provider.hideBalances,
                                ),
                                style: TextStyle(
                                  color: AppColors.green,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 17,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            Formatters.maskAmounts(
                              card.recommendedPaymentReason,
                              provider.hideBalances,
                            ),
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  _InfoRow(
                    label: 'Pago para no generar intereses',
                    value: Formatters.mxnMaybeHidden(
                      card.noInterestPayment,
                      provider.hideBalances,
                    ),
                    highlight: true,
                  ),
                  const Divider(height: 22),
                  _InfoRow(
                    label: 'Pago mínimo',
                    value: Formatters.mxnMaybeHidden(
                      card.minimumPayment,
                      provider.hideBalances,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _InfoRow(
                    label: 'Día de corte',
                    value: 'Día ${card.effectiveCutDay} de cada mes',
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
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => StatementImportSheet.show(
                      context,
                      targetAccountId: card.id,
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 18),
                    label: const Text('Actualizar desde estado de cuenta'),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                card.rewardType == RewardType.cashback
                                    ? Formatters.mxnMaybeHidden(
                                        card.accumulatedRewards,
                                        provider.hideBalances,
                                      )
                                    : (provider.hideBalances
                                          ? '•••• pts'
                                          : '${card.accumulatedRewards.toStringAsFixed(0)} pts'),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (card.rewardRate > 0 &&
                                  card.rewardTiers.isEmpty)
                                Text(
                                  card.rewardType == RewardType.cashback
                                      ? 'Tasa base estimada: ${card.rewardRate.toStringAsFixed(1)}% por compra'
                                      : 'Acumulación: ${card.rewardRate.toStringAsFixed(1)} pts por cada \$100',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.edit_outlined,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          tooltip: 'Actualizar Cashback / Puntos',
                          onPressed: () async {
                            final initialRewards = card.accumulatedRewards
                                .toStringAsFixed(
                                  card.rewardType == RewardType.cashback
                                      ? 2
                                      : 0,
                                );
                            await showDialog<void>(
                              context: context,
                              builder: (_) => TextControllerScope(
                                initialTexts: [initialRewards],
                                builder: (ctx, controllers) {
                                  final ctrl = controllers[0];
                                  return AlertDialog(
                                    backgroundColor: AppColors.surface,
                                    title: Text(
                                      card.rewardType == RewardType.cashback
                                          ? 'Actualizar Cashback'
                                          : 'Actualizar Puntos',
                                    ),
                                    content: TextField(
                                      controller: ctrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      decoration: InputDecoration(
                                        labelText:
                                            card.rewardType ==
                                                RewardType.cashback
                                            ? 'Cashback disponible (MXN)'
                                            : 'Puntos disponibles',
                                        prefixText:
                                            card.rewardType ==
                                                RewardType.cashback
                                            ? '\$ '
                                            : null,
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('Cancelar'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () async {
                                          final val = double.tryParse(
                                            ctrl.text.replaceAll(',', ''),
                                          );
                                          if (val != null && val >= 0) {
                                            await provider.saveAccount(
                                              card.copyWith(
                                                accumulatedRewards: val,
                                              ),
                                            );
                                          }
                                          if (ctx.mounted) Navigator.pop(ctx);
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
                    if (card.rewardType == RewardType.cashback) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ...card.rewardTiers.map(
                            (t) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                '${t.rate.toStringAsFixed(t.rate % 1 == 0 ? 0 : 1)}% ${t.label}',
                                style: TextStyle(
                                  color: AppColors.primaryBright,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          ActionChip(
                            avatar: Icon(
                              Icons.tune_rounded,
                              size: 14,
                              color: AppColors.primary,
                            ),
                            label: Text(
                              'Categorías del mes',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            backgroundColor: AppColors.primary.withValues(
                              alpha: 0.12,
                            ),
                            side: BorderSide(
                              color: AppColors.primary.withValues(alpha: 0.35),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                _showEditCashbackTiersSheet(context, card),
                          ),
                        ],
                      ),
                      if (provider.shouldRemindMonthlyCashback(card) &&
                          card.needsMonthlyCashbackUpdate(DateTime.now())) ...[
                        const SizedBox(height: 10),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              _showEditCashbackTiersSheet(context, card),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: AppColors.amber.withValues(alpha: 0.38),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.event_repeat_rounded,
                                  size: 16,
                                  color: AppColors.amber,
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Nuevo mes: toca aquí para actualizar tus categorías/comercios de cashback.',
                                    style: TextStyle(
                                      color: AppColors.amber,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Movimientos',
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
                      color: AppColors.textSecondary.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TransactionFilterList(
              transactions: txs,
              accountType: card.type,
              emptyLabel: 'Sin movimientos registrados en esta tarjeta.',
            ),
          ],
        ),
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
              color: highlight ? AppColors.primary : AppColors.textPrimary,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              fontSize: highlight ? 17 : 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _LimitMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _LimitMetric({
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
