import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'category_icons.dart';
import 'formatters.dart';

class TransactionFormSheet extends StatefulWidget {
  final FinanceTransaction? existing;
  final String? initialAccountId;
  final TransactionType? initialType;

  const TransactionFormSheet({
    super.key,
    this.existing,
    this.initialAccountId,
    this.initialType,
  });

  static Future<void> show(
    BuildContext context, {
    FinanceTransaction? existing,
    String? initialAccountId,
    TransactionType? initialType,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TransactionFormSheet(
        existing: existing,
        initialAccountId: initialAccountId,
        initialType: initialType,
      ),
    );
  }

  @override
  State<TransactionFormSheet> createState() => _TransactionFormSheetState();
}

class _TransactionFormSheetState extends State<TransactionFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;

  late TransactionType _type;
  late String _category;
  late DateTime _date;
  String? _accountId;
  String? _destinationAccountId;
  String? _linkedOwnAccountId;
  bool _reflectInLinkedAccount = false;
  bool _applyCategoryToAll = false;
  bool _dismissedDestinationPrompt = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null ? e.amount.toStringAsFixed(2) : '',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _type = e?.type ?? widget.initialType ?? TransactionType.expense;
    _category = e?.category ?? DefaultCategories.all.first;
    _date = e?.date ?? DateTime.now();
    _accountId = e?.accountId ?? widget.initialAccountId;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final accounts = provider.accounts;
    _accountId ??= accounts.isNotEmpty ? accounts.first.id : null;
    if (_type == TransactionType.transfer &&
        _destinationAccountId == null &&
        accounts.length >= 2) {
      _destinationAccountId = accounts
          .firstWhere((a) => a.id != _accountId, orElse: () => accounts.last)
          .id;
    }

    final isTransfer =
        widget.existing == null && _type == TransactionType.transfer;
    final personCandidate =
        widget.existing != null && provider.bankHolderName.isEmpty
        ? FinanceProvider.extractPersonNameFromTransferTitle(
            widget.existing!.title,
          )
        : null;
    final isOwnTransfer =
        widget.existing != null &&
        provider.isOwnInternalTransfer(widget.existing!);
    final showDestinationPrompt =
        widget.existing != null &&
        !_dismissedDestinationPrompt &&
        provider.bankHolderName.isNotEmpty &&
        isOwnTransfer &&
        !provider.hasLinkedCounterpartTransfer(widget.existing!) &&
        accounts.length >= 2;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      widget.existing == null
                          ? (isTransfer
                                ? 'Transferencia interna'
                                : 'Nuevo movimiento')
                          : 'Editar movimiento',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (widget.existing != null)
                    IconButton(
                      icon: Icon(Icons.delete_outline, color: AppColors.red),
                      tooltip: 'Eliminar movimiento',
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppColors.surface,
                            title: const Text('Eliminar movimiento'),
                            content: Text(
                              '¿Eliminar "${widget.existing!.title}"?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancelar'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.red,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Eliminar'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await provider.deleteTransaction(widget.existing!);
                          if (context.mounted) Navigator.pop(context);
                        }
                      },
                    ),
                ],
              ),
              if (personCandidate != null)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.person_pin_circle_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '¿"$personCandidate" eres tú?',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Solo se pregunta una vez. Si confirmas, tus traspasos a tu nombre dejarán de contar como gasto o ingreso.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            await provider.setBankHolderName(personCandidate);
                            if (!mounted) return;
                            setState(() {
                              _type = TransactionType.transfer;
                              _category = 'Transferencia';
                            });
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Guardado: "$personCandidate" es tu nombre bancario. No volveremos a preguntarlo.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: const Text('Sí, esta persona soy yo'),
                        ),
                      ),
                    ],
                  ),
                ),
              if (showDestinationPrompt)
                Container(
                  margin: const EdgeInsets.only(top: 6, bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.swap_horiz_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '¿A qué cuenta enviaste este traspaso?',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Aplica solo a este movimiento. Se reflejará en la cuenta destino sin duplicar si ya estaba importado.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          ...accounts
                              .where((a) => a.id != _accountId)
                              .map(
                                (dest) => ActionChip(
                                  avatar: CircleAvatar(
                                    backgroundColor: Color(dest.colorHex),
                                    radius: 6,
                                  ),
                                  label: Text(
                                    dest.name,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () async {
                                    final created = await provider
                                        .linkOwnTransferToDestination(
                                          sourceTx: widget.existing!,
                                          destinationAccount: dest,
                                        );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          created
                                              ? 'Traspaso vinculado y reflejado en ${dest.name}.'
                                              : 'Traspaso marcado hacia ${dest.name} (ya existía el movimiento espejo).',
                                        ),
                                      ),
                                    );
                                    Navigator.pop(context);
                                  },
                                ),
                              ),
                          ActionChip(
                            label: const Text(
                              'Cuenta externa / No vincular',
                              style: TextStyle(fontSize: 12),
                            ),
                            onPressed: () => setState(
                              () => _dismissedDestinationPrompt = true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (widget.existing != null)
                Builder(
                  builder: (_) {
                    final snap = provider.balanceSnapshotFor(widget.existing!);
                    final txAcc = provider.accountById(
                      widget.existing!.accountId,
                    );
                    if (snap == null || txAcc == null) {
                      return const SizedBox.shrink();
                    }
                    final hide = provider.hideBalances;
                    final titleLabel = txAcc.type.isInvestmentOrSavings
                        ? 'Rendimientos en ${txAcc.name}'
                        : (txAcc.type.isDebt && txAcc.creditLimit > 0
                              ? 'Crédito disponible en ${txAcc.name}'
                              : (txAcc.type.isDebt
                                    ? 'Deuda en ${txAcc.name}'
                                    : 'Saldo en ${txAcc.name}'));
                    return Container(
                      margin: const EdgeInsets.only(top: 6, bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titleLabel,
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Antes',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      hide
                                          ? '••••••'
                                          : Formatters.mxn(snap.displayBefore),
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: AppColors.primary,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      'Después',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      hide
                                          ? '••••••'
                                          : Formatters.mxn(snap.displayAfter),
                                      style: TextStyle(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (txAcc.type.isDebt && txAcc.creditLimit > 0) ...[
                            const SizedBox(height: 6),
                            Text(
                              hide
                                  ? 'Deuda: •••• → ••••'
                                  : 'Deuda: ${Formatters.mxn(snap.balanceBefore)} → ${Formatters.mxn(snap.balanceAfter)}',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              if (widget.existing?.source == TransactionSource.notification)
                Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Capturado automáticamente por notificación bancaria. Puedes corregir cualquier dato aquí.',
                    style: TextStyle(color: AppColors.primary, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 8),
              SegmentedButton<TransactionType>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                segments: [
                  const ButtonSegment(
                    value: TransactionType.expense,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Egreso', maxLines: 1),
                    ),
                  ),
                  const ButtonSegment(
                    value: TransactionType.income,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Ingreso', maxLines: 1),
                    ),
                  ),
                  if ((widget.existing == null && accounts.length >= 2) ||
                      _type == TransactionType.transfer)
                    ButtonSegment(
                      value: TransactionType.transfer,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          widget.existing == null ? 'Transferir' : 'Traspaso',
                          maxLines: 1,
                        ),
                      ),
                    )
                  else
                    const ButtonSegment(
                      value: TransactionType.creditPayment,
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Pago TDC', maxLines: 1),
                      ),
                    ),
                ],
                selected: {
                  _type == TransactionType.interestYield
                      ? TransactionType.income
                      : _type,
                },
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 14),
              if (!isTransfer) ...[
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Concepto o comercio',
                    hintText: 'Ej. Starbucks, Nómina, Supermercado',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Ingresa un concepto'
                      : null,
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monto (MXN)',
                  prefixText: '\$ ',
                ),
                validator: (v) {
                  final parsed = double.tryParse((v ?? '').replaceAll(',', ''));
                  if (parsed == null || parsed <= 0) {
                    return 'Ingresa un monto válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              if (accounts.isNotEmpty)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _accountId,
                  decoration: InputDecoration(
                    labelText: isTransfer ? 'Cuenta origen' : 'Cuenta',
                  ),
                  dropdownColor: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: Color(a.colorHex),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${a.name} (${a.type.shortLabel})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              if (isTransfer && accounts.length >= 2) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _destinationAccountId,
                  decoration: const InputDecoration(
                    labelText:
                        'Cuenta destino (ej. Apartado Revolut / Cetes / TDC)',
                  ),
                  dropdownColor: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: Color(a.colorHex),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${a.name} (${a.type.shortLabel})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _destinationAccountId = v),
                ),
              ],
              if (!isTransfer) ...[
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () async {
                    final picked = await CategoryPickerSheet.show(
                      context,
                      selectedCategory: _category,
                    );
                    if (picked != null && mounted) {
                      setState(() => _category = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        CategoryAvatar(category: _category, size: 36),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Categoría',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                              Text(
                                _category,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Builder(
                  builder: (_) {
                    final matchCount = provider
                        .countMatchingMerchantTransactions(_titleCtrl.text);
                    if (matchCount < 2 && widget.existing == null) {
                      return const SizedBox.shrink();
                    }
                    final effectiveCount = matchCount > 0 ? matchCount : 1;
                    if (effectiveCount < 2) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: AppColors.surfaceElevated,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: _applyCategoryToAll
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: SwitchListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          activeThumbColor: AppColors.primary,
                          title: Text(
                            _applyCategoryToAll
                                ? 'Aplicar "$_category" a todas ($effectiveCount)'
                                : 'Solo esta transacción',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Activa para cambiar la categoría en los $effectiveCount movimientos con este mismo nombre.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                          value: _applyCategoryToAll,
                          onChanged: (v) =>
                              setState(() => _applyCategoryToAll = v),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.border),
                  ),
                  tileColor: AppColors.surfaceElevated,
                  title: const Text('Fecha'),
                  trailing: Text(
                    Formatters.shortDate(_date),
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null && mounted) {
                      setState(() => _date = picked);
                    }
                  },
                ),
              ],
              if (!isTransfer && accounts.length >= 2) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _linkedOwnAccountId,
                  decoration: const InputDecoration(
                    labelText: 'Vincular a cuenta propia destino (opcional)',
                    helperText: 'Ej. si esta transferencia a tu nombre fue a Plata, Rappi o DiDi',
                  ),
                  dropdownColor: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(16),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('No vincular'),
                    ),
                    ...accounts
                        .where((a) => a.id != _accountId)
                        .map(
                          (a) => DropdownMenuItem<String?>(
                            value: a.id,
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: Color(a.colorHex),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${a.name} (${a.type.shortLabel})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                  ],
                  onChanged: (v) => setState(() {
                    _linkedOwnAccountId = v;
                    if (v == null) _reflectInLinkedAccount = false;
                  }),
                ),
                if (_linkedOwnAccountId != null)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: AppColors.primary,
                    value: _reflectInLinkedAccount,
                    onChanged: (v) =>
                        setState(() => _reflectInLinkedAccount = v ?? false),
                    title: const Text(
                      'También reflejar el abono/pago en la cuenta destino',
                      style: TextStyle(fontSize: 12.5),
                    ),
                    subtitle: Text(
                      'Déjalo desmarcado si luego vas a importar el PDF/captura del otro banco.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Notas (opcional)',
                ),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: () async {
                  if (!_formKey.currentState!.validate() ||
                      _accountId == null) {
                    return;
                  }
                  final amount = double.parse(
                    _amountCtrl.text.replaceAll(',', ''),
                  );

                  if (isTransfer) {
                    final from = provider.accountById(_accountId!);
                    final to = _destinationAccountId != null
                        ? provider.accountById(_destinationAccountId!)
                        : null;
                    if (from != null && to != null && from.id != to.id) {
                      await provider.transferBetweenAccounts(
                        from: from,
                        to: to,
                        amount: amount,
                        notes: _notesCtrl.text.trim(),
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                    return;
                  }

                  final srcAcc = provider.accountById(_accountId!);
                  final linkedAcc = _linkedOwnAccountId != null
                      ? provider.accountById(_linkedOwnAccountId!)
                      : null;
                  final finalTitle = linkedAcc != null && srcAcc != null
                      ? '${srcAcc.name} → ${linkedAcc.name}'
                      : _titleCtrl.text.trim();
                  final finalCategory = linkedAcc != null
                      ? (linkedAcc.type.isDebt
                            ? 'Pago de Tarjeta'
                            : 'Transferencia')
                      : _category;

                  final tx = FinanceTransaction(
                    id: widget.existing?.id ?? const Uuid().v4(),
                    accountId: _accountId!,
                    title: finalTitle,
                    amount: amount,
                    type: _type,
                    category: finalCategory,
                    date: _date,
                    source: widget.existing?.source ?? TransactionSource.manual,
                    notes: _notesCtrl.text.trim(),
                    rawNotification: widget.existing?.rawNotification,
                  );

                  if (widget.existing == null) {
                    await provider.addTransaction(tx);
                  } else {
                    await provider.updateTransaction(widget.existing!, tx);
                  }
                  if (linkedAcc != null && _reflectInLinkedAccount) {
                    await provider.addTransaction(
                      FinanceTransaction(
                        id: const Uuid().v4(),
                        accountId: linkedAcc.id,
                        title: srcAcc != null
                            ? 'Desde ${srcAcc.name}'
                            : 'Transferencia recibida',
                        amount: amount,
                        type: linkedAcc.type.isDebt
                            ? TransactionType.creditPayment
                            : TransactionType.income,
                        category: linkedAcc.type.isDebt
                            ? 'Pago de Tarjeta'
                            : 'Transferencia',
                        date: _date,
                        source: TransactionSource.manual,
                        notes: 'Reflejado desde vínculo manual',
                      ),
                    );
                  }
                  if (_applyCategoryToAll) {
                    await provider.updateCategoryForMerchant(
                      tx.title,
                      finalCategory,
                    );
                  }
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(
                  isTransfer
                      ? 'Realizar transferencia'
                      : (widget.existing == null
                            ? 'Guardar movimiento'
                            : 'Actualizar movimiento'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
