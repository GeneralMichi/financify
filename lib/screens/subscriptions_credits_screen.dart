import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/recurring_item.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';
import '../widgets/text_controller_scope.dart';

class SubscriptionsCreditsScreen extends StatefulWidget {
  const SubscriptionsCreditsScreen({super.key});

  @override
  State<SubscriptionsCreditsScreen> createState() =>
      _SubscriptionsCreditsScreenState();
}

class _SubscriptionsCreditsScreenState
    extends State<SubscriptionsCreditsScreen> {
  RecurringKind _tab = RecurringKind.subscription;

  Future<void> _showMsiSimulator(BuildContext context) async {
    final provider = context.read<FinanceProvider>();
    int months = 12;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: const ['6000'],
        builder: (ctx, controllers) {
          final amountCtrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
              final amount =
                  double.tryParse(amountCtrl.text.replaceAll(',', '').trim()) ??
                  0.0;
              final monthly = months > 0 ? amount / months : 0.0;
              final currentMsi = provider.totalMonthlyInstallments;
              final newMsiTotal = currentMsi + monthly;
              final fixedIncome = provider.totalMonthlyFixedIncome;
              final pctIncome = fixedIncome > 0
                  ? (newMsiTotal / fixedIncome) * 100.0
                  : null;

              return Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Simulador MSI',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    Text(
                      'Calcula cómo impactaría una nueva compra a Meses Sin Intereses en tu flujo mensual.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: amountCtrl,
                      onChanged: (_) => setModalState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Precio de la compra (MXN)',
                        prefixText: '\$ ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      children: [3, 6, 9, 12, 18, 24].map((m) {
                        final sel = months == m;
                        return ChoiceChip(
                          label: Text('$m MSI'),
                          selected: sel,
                          showCheckmark: false,
                          selectedColor: AppColors.primary,
                          onSelected: (_) => setModalState(() => months = m),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Mensualidad nueva:',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${Formatters.mxnMaybeHidden(monthly, provider.hideBalances)} / mes',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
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
                                  'Total MSI + Créditos al mes:',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                Formatters.mxnMaybeHidden(
                                  newMsiTotal,
                                  provider.hideBalances,
                                ),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          if (pctIncome != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Compromiso de tu ingreso fijo:',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                                Text(
                                  '${pctIncome.toStringAsFixed(1)}%',
                                  style: TextStyle(
                                    color: pctIncome > 30
                                        ? AppColors.red
                                        : pctIncome > 20
                                        ? AppColors.amber
                                        : AppColors.green,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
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

  Future<void> _showForm(
    BuildContext context, {
    RecurringItem? existing,
  }) async {
    final provider = context.read<FinanceProvider>();
    final initialTexts = [
      existing?.name ?? '',
      existing != null ? existing.monthlyAmount.toStringAsFixed(2) : '',
      (existing?.billingDay ?? 15).toString(),
      (existing?.secondBillingDay ?? 30).toString(),
      (existing?.totalInstallments ?? 12).toString(),
      (existing?.paidInstallments ?? 0).toString(),
      existing != null && existing.remainingBalance > 0
          ? existing.remainingBalance.toStringAsFixed(2)
          : '',
      existing != null && existing.interestRate > 0
          ? existing.interestRate.toString()
          : '0',
    ];
    var kind = existing?.kind ?? _tab;
    var frequency =
        existing?.frequency ??
        (kind == RecurringKind.fixedIncome
            ? PaymentFrequency.biweekly
            : PaymentFrequency.monthly);
    var biweeklyMode =
        existing?.biweeklyMode ?? BiweeklyScheduleMode.every14Days;
    String? accountId = existing?.accountId;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: initialTexts,
        builder: (ctx, controllers) {
          final nameCtrl = controllers[0];
          final amountCtrl = controllers[1];
          final dayCtrl = controllers[2];
          final secondDayCtrl = controllers[3];
          final totalInstCtrl = controllers[4];
          final paidInstCtrl = controllers[5];
          final remBalCtrl = controllers[6];
          final rateCtrl = controllers[7];
          return StatefulBuilder(
            builder: (ctx, setModalState) => Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 4,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null ? 'Nuevo registro' : 'Editar registro',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<RecurringKind>(
                      segments: const [
                        ButtonSegment(
                          value: RecurringKind.subscription,
                          label: Text(
                            'Suscripción',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment(
                          value: RecurringKind.activeCredit,
                          label: Text(
                            'Crédito/MSI',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment(
                          value: RecurringKind.fixedIncome,
                          label: Text(
                            'Ingreso',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                      selected: {kind},
                      onSelectionChanged: (s) => setModalState(() {
                        kind = s.first;
                        if (kind == RecurringKind.activeCredit &&
                            frequency == PaymentFrequency.daily) {
                          frequency = PaymentFrequency.monthly;
                        }
                      }),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Frecuencia de pago',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<PaymentFrequency>(
                      showSelectedIcon: false,
                      segments: [
                        if (kind != RecurringKind.activeCredit)
                          const ButtonSegment(
                            value: PaymentFrequency.daily,
                            label: Text(
                              'Diario',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        const ButtonSegment(
                          value: PaymentFrequency.weekly,
                          label: Text(
                            'Semanal',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                        const ButtonSegment(
                          value: PaymentFrequency.biweekly,
                          label: Text(
                            'Quincenal',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                        const ButtonSegment(
                          value: PaymentFrequency.monthly,
                          label: Text(
                            'Mensual',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
                      selected: {frequency},
                      onSelectionChanged: (s) =>
                          setModalState(() => frequency = s.first),
                    ),
                    if (frequency == PaymentFrequency.biweekly) ...[
                      const SizedBox(height: 10),
                      SegmentedButton<BiweeklyScheduleMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: BiweeklyScheduleMode.every14Days,
                            label: Text(
                              'Cada 14 días',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                          ButtonSegment(
                            value: BiweeklyScheduleMode.fixedMonthDays,
                            label: Text(
                              '2 días fijos (ej. 15 y 30)',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                        selected: {biweeklyMode},
                        onSelectionChanged: (s) =>
                            setModalState(() => biweeklyMode = s.first),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: switch (kind) {
                          RecurringKind.subscription =>
                            'Servicio (ej. Spotify, Rappi Pro, Revolut Metal)',
                          RecurringKind.activeCredit => 'Concepto (ej. DiDi Préstamos, Kueski, Walmart MSI)',
                          RecurringKind.fixedIncome =>
                            'Concepto (ej. Nómina Quincenal, Salario Mensual)',
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: frequency.amountFieldLabel,
                              prefixText: '\$ ',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: dayCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText:
                                  frequency == PaymentFrequency.biweekly &&
                                      biweeklyMode ==
                                          BiweeklyScheduleMode.fixedMonthDays
                                  ? '1er día (ej. 15)'
                                  : (kind == RecurringKind.fixedIncome
                                        ? 'Día de pago'
                                        : 'Día de cobro'),
                            ),
                          ),
                        ),
                        if (frequency == PaymentFrequency.biweekly &&
                            biweeklyMode ==
                                BiweeklyScheduleMode.fixedMonthDays) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: secondDayCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: '2do día (30)',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (provider.accounts.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: accountId,
                        decoration: InputDecoration(
                          labelText: kind == RecurringKind.fixedIncome
                              ? 'Cuenta donde se deposita (opcional)'
                              : 'Tarjeta / Cuenta asociada (opcional)',
                        ),
                        dropdownColor: AppColors.surfaceElevated,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Sin cuenta específica',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...provider.accounts.map(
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
                    if (kind == RecurringKind.activeCredit) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: paidInstCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Pagos hechos',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: totalInstCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    frequency == PaymentFrequency.biweekly
                                    ? 'Total quincenas'
                                    : frequency == PaymentFrequency.weekly
                                    ? 'Total semanas'
                                    : 'Total de meses',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: remBalCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Saldo pendiente',
                                prefixText: '\$ ',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: rateCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Tasa % (0 = MSI)',
                                suffixText: '%',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    ElevatedButton(
                      onPressed: () async {
                        final name = nameCtrl.text.trim();
                        final amt =
                            double.tryParse(
                              amountCtrl.text.replaceAll(',', ''),
                            ) ??
                            0;
                        if (name.isEmpty || amt <= 0) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                name.isEmpty
                                    ? 'Ingresa un nombre.'
                                    : 'Ingresa un monto mayor a \$0.',
                              ),
                            ),
                          );
                          return;
                        }

                        final totalInst = kind == RecurringKind.activeCredit
                            ? (int.tryParse(totalInstCtrl.text) ?? 12)
                            : 0;
                        final paidInst = kind == RecurringKind.activeCredit
                            ? (int.tryParse(paidInstCtrl.text) ?? 0)
                            : 0;
                        final remBal =
                            double.tryParse(
                              remBalCtrl.text.replaceAll(',', ''),
                            ) ??
                            (totalInst > paidInst
                                ? amt * (totalInst - paidInst)
                                : 0.0);

                        final secondDay =
                            frequency == PaymentFrequency.biweekly &&
                                biweeklyMode ==
                                    BiweeklyScheduleMode.fixedMonthDays
                            ? (int.tryParse(secondDayCtrl.text) ?? 30).clamp(
                                1,
                                31,
                              )
                            : null;

                        final item = RecurringItem(
                          id: existing?.id ?? const Uuid().v4(),
                          name: name,
                          kind: kind,
                          monthlyAmount: amt,
                          frequency: frequency,
                          billingDay: (int.tryParse(dayCtrl.text) ?? 15).clamp(
                            1,
                            31,
                          ),
                          biweeklyMode: biweeklyMode,
                          secondBillingDay: secondDay ?? 30,
                          anchorDate: existing?.anchorDate ?? DateTime.now(),
                          accountId: accountId,
                          category: switch (kind) {
                            RecurringKind.subscription => 'Suscripciones',
                            RecurringKind.activeCredit => 'MSI / Crédito',
                            RecurringKind.fixedIncome =>
                              'Salario / Ingreso fijo',
                          },
                          totalInstallments: totalInst,
                          paidInstallments: paidInst,
                          totalOriginalAmount:
                              existing?.totalOriginalAmount ??
                              (amt * totalInst),
                          remainingBalance: remBal,
                          interestRate:
                              double.tryParse(
                                rateCtrl.text.replaceAll(',', ''),
                              ) ??
                              0.0,
                          isActive: existing?.isActive ?? true,
                          createdAt: existing?.createdAt ?? DateTime.now(),
                        );
                        await provider.saveRecurringItem(item);
                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: const Text('Guardar'),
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

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final items = switch (_tab) {
      RecurringKind.subscription => provider.subscriptions,
      RecurringKind.activeCredit => provider.activeCredits,
      RecurringKind.fixedIncome => provider.fixedIncomes,
    };

    final monthlyTotal = switch (_tab) {
      RecurringKind.subscription => provider.totalMonthlySubscriptions,
      RecurringKind.activeCredit => provider.totalMonthlyInstallments,
      RecurringKind.fixedIncome => provider.totalMonthlyFixedIncome,
    };

    final upcoming7 = provider.upcoming7DaysDueAmount;
    final liquidAssets = provider.totalAssets;
    final liquidityCovered = liquidAssets >= upcoming7;
    final hidden = provider.hideBalances;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pagos e Ingresos Fijos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calculate_outlined),
            tooltip: 'Simulador MSI',
            onPressed: () => _showMsiSimulator(context),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Agregar',
            onPressed: () => _showForm(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<FinanceProvider>().refreshData(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            // Próximos 7 días vs Liquidez disponible
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (liquidityCovered ? AppColors.green : AppColors.red)
                    .withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: (liquidityCovered ? AppColors.green : AppColors.red)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    liquidityCovered
                        ? Icons.check_circle_outline_rounded
                        : Icons.warning_amber_rounded,
                    color: liquidityCovered ? AppColors.green : AppColors.red,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Próximos 7 días vs Liquidez',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Por vencer: ${Formatters.mxnMaybeHidden(upcoming7, hidden)} • Disponible: ${Formatters.mxnMaybeHidden(liquidAssets, hidden)}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (provider.pendingRecurringItems.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.amber.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.amber,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Pendientes de confirmar (${provider.pendingRecurringItems.length})',
                            style: TextStyle(
                              color: AppColors.amber,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...provider.pendingRecurringItems.map((pending) {
                      final isSal = pending.kind == RecurringKind.fixedIncome;
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    pending.name,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  Text(
                                    '${isSal ? 'Posible salario / ingreso' : 'Posible suscripción'} • ${Formatters.mxnMaybeHidden(pending.monthlyAmount, hidden)}/mes',
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () =>
                                  provider.dismissPendingRecurringItem(pending),
                              child: Text(
                                'Descartar',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  provider.confirmPendingRecurringItem(pending),
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.green,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                              ),
                              child: const Text(
                                'Confirmar',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            SegmentedButton<RecurringKind>(
              segments: [
                ButtonSegment(
                  value: RecurringKind.subscription,
                  label: Text(
                    'Suscrip. (${provider.subscriptions.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                ButtonSegment(
                  value: RecurringKind.activeCredit,
                  label: Text(
                    'MSI/Créd. (${provider.activeCredits.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                ButtonSegment(
                  value: RecurringKind.fixedIncome,
                  label: Text(
                    'Ingresos (${provider.fixedIncomes.length})',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
            const SizedBox(height: 16),

            // Monthly commitment / fixed income summary
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          switch (_tab) {
                            RecurringKind.subscription =>
                              'Gasto mensual en suscripciones',
                            RecurringKind.activeCredit =>
                              'Mensualidades activas (MSI / Créditos)',
                            RecurringKind.fixedIncome =>
                              'Ingresos fijos mensuales / Salario',
                          },
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          Formatters.mxnMaybeHidden(monthlyTotal, hidden),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _tab == RecurringKind.fixedIncome
                                ? AppColors.green
                                : AppColors.textPrimary,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'Al año',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      Text(
                        Formatters.mxnMaybeHidden(monthlyTotal * 12, hidden),
                        style: TextStyle(
                          color: _tab == RecurringKind.fixedIncome
                              ? AppColors.green
                              : AppColors.amber,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            if (items.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    Icon(
                      switch (_tab) {
                        RecurringKind.subscription =>
                          Icons.subscriptions_outlined,
                        RecurringKind.activeCredit =>
                          Icons.credit_score_rounded,
                        RecurringKind.fixedIncome =>
                          Icons.account_balance_wallet_outlined,
                      },
                      color: _tab == RecurringKind.fixedIncome
                          ? AppColors.green
                          : AppColors.primary,
                      size: 36,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      switch (_tab) {
                        RecurringKind.subscription =>
                          'Sin suscripciones registradas',
                        RecurringKind.activeCredit =>
                          'Sin créditos o compras a MSI activos',
                        RecurringKind.fixedIncome =>
                          'Sin salario ni ingresos fijos registrados',
                      },
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      switch (_tab) {
                        RecurringKind.subscription => 'Agrega Spotify, Netflix, Rappi Pro, Revolut Metal, etc. para recibir recordatorios antes de cada cobro.',
                        RecurringKind.activeCredit => 'Agrega tus compras a MSI o préstamos, o impórtalos automáticamente al subir tu estado de cuenta PDF.',
                        RecurringKind.fixedIncome => 'Registra tu salario mensual o quincenal para que el Asesor IA calcule tu flujo libre real y cuánto puedes abonar a tus deudas.',
                      },
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () => _showForm(context),
                      icon: const Icon(Icons.add_rounded),
                      label: Text(switch (_tab) {
                        RecurringKind.subscription => 'Agregar suscripción',
                        RecurringKind.activeCredit => 'Agregar crédito / MSI',
                        RecurringKind.fixedIncome =>
                          'Agregar salario / ingreso',
                      }),
                    ),
                  ],
                ),
              )
            else
              ...items.map((item) {
                final acc = item.accountId != null
                    ? provider.accountById(item.accountId!)
                    : null;
                final isIncome = item.kind == RecurringKind.fixedIncome;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${isIncome ? 'Depósito' : 'Pago'}: ${item.scheduleLabel}${acc != null ? ' • ${acc.name}' : ''}${item.kind == RecurringKind.activeCredit ? (item.interestRate == 0 ? ' • MSI' : ' • ${item.interestRate.toStringAsFixed(0)}% anual') : ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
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
                                      hidden
                                          ? '••••••${item.frequency.shortSuffix}'
                                          : '${isIncome ? '+' : ''}${Formatters.mxn(item.monthlyAmount)}${item.frequency.shortSuffix}',
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: isIncome
                                            ? AppColors.green
                                            : AppColors.primary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (item.frequency !=
                                        PaymentFrequency.monthly)
                                      Text(
                                        '≈ ${Formatters.mxnMaybeHidden(item.effectiveMonthlyAmount, hidden)}/mes',
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              color: AppColors.surfaceElevated,
                              onSelected: (v) async {
                                if (v == 'edit') {
                                  await _showForm(context, existing: item);
                                } else if (v == 'delete') {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      backgroundColor: AppColors.surface,
                                      title: const Text('Eliminar registro'),
                                      content: Text(
                                        '¿Seguro que deseas eliminar "${item.name}"?',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancelar'),
                                        ),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppColors.red,
                                            foregroundColor: Colors.white,
                                          ),
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Eliminar'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await provider.deleteRecurringItem(item.id);
                                  }
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Editar'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Eliminar',
                                    style: TextStyle(color: AppColors.red),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (isIncome) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () async {
                                await provider.registerFixedIncomeReceived(
                                  item,
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Depósito de ${Formatters.mxnMaybeHidden(item.monthlyAmount, provider.hideBalances)} registrado${acc != null ? ' en ${acc.name}' : ''}.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: Icon(
                                Icons.add_card_rounded,
                                size: 16,
                                color: AppColors.green,
                              ),
                              label: Text(
                                'Registrar depósito en cuenta',
                                style: TextStyle(color: AppColors.green),
                              ),
                            ),
                          ),
                        ],
                        if (item.kind == RecurringKind.activeCredit &&
                            item.totalInstallments > 0) ...[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Pago ${item.paidInstallments} de ${item.totalInstallments} (${item.remainingInstallments} restantes)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Restante: ${Formatters.mxnMaybeHidden(item.remainingBalance, hidden)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    color: AppColors.amber,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: item.progress,
                              minHeight: 6,
                              backgroundColor: AppColors.surfaceElevated,
                              color: AppColors.green,
                            ),
                          ),
                          if (item.isActive) ...[
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () =>
                                    provider.markInstallmentPaid(item),
                                icon: const Icon(
                                  Icons.check_circle_outline_rounded,
                                  size: 16,
                                ),
                                label: const Text('Marcar mensualidad pagada'),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
