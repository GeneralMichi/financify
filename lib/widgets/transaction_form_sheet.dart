import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../models/transaction.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'formatters.dart';

class TransactionFormSheet extends StatefulWidget {
  final FinanceTransaction? existing;
  final String? initialAccountId;

  const TransactionFormSheet({
    super.key,
    this.existing,
    this.initialAccountId,
  });

  static Future<void> show(
    BuildContext context, {
    FinanceTransaction? existing,
    String? initialAccountId,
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

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null ? e.amount.toStringAsFixed(2) : '',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _type = e?.type ?? TransactionType.expense;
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
                  Text(
                    widget.existing == null
                        ? 'Nuevo movimiento'
                        : 'Editar movimiento',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (widget.existing != null)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: AppColors.red),
                      tooltip: 'Eliminar movimiento',
                      onPressed: () async {
                        await provider.deleteTransaction(widget.existing!);
                        if (context.mounted) Navigator.pop(context);
                      },
                    ),
                ],
              ),
              if (widget.existing?.source == TransactionSource.notification)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Capturado automáticamente por notificación bancaria. Puedes corregir cualquier dato aquí.',
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              SegmentedButton<TransactionType>(
                segments: const [
                  ButtonSegment(
                    value: TransactionType.expense,
                    label: Text('Egreso'),
                  ),
                  ButtonSegment(
                    value: TransactionType.income,
                    label: Text('Ingreso'),
                  ),
                  ButtonSegment(
                    value: TransactionType.creditPayment,
                    label: Text('Pago TDC'),
                  ),
                ],
                selected: {_type == TransactionType.interestYield ? TransactionType.income : _type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Concepto o comercio',
                  hintText: 'Ej. Starbucks, Nómina, Supermercado',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Ingresa un concepto' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
                  initialValue: _accountId,
                  decoration: const InputDecoration(labelText: 'Cuenta'),
                  dropdownColor: AppColors.surfaceElevated,
                  items: accounts
                      .map(
                        (a) => DropdownMenuItem(
                          value: a.id,
                          child: Text('${a.name} (${a.type.shortLabel})'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _accountId = v),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: DefaultCategories.all.contains(_category)
                    ? _category
                    : DefaultCategories.all.first,
                decoration: const InputDecoration(labelText: 'Categoría'),
                dropdownColor: AppColors.surfaceElevated,
                items: DefaultCategories.all
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppColors.border),
                ),
                tileColor: AppColors.surfaceElevated,
                title: const Text('Fecha'),
                trailing: Text(
                  Formatters.shortDate(_date),
                  style: const TextStyle(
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
                  if (picked != null) {
                    setState(() => _date = picked);
                  }
                },
              ),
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
                  if (!_formKey.currentState!.validate() || _accountId == null) {
                    return;
                  }
                  final amount =
                      double.parse(_amountCtrl.text.replaceAll(',', ''));
                  final tx = FinanceTransaction(
                    id: widget.existing?.id ?? const Uuid().v4(),
                    accountId: _accountId!,
                    title: _titleCtrl.text.trim(),
                    amount: amount,
                    type: _type,
                    category: _category,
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
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(
                  widget.existing == null
                      ? 'Guardar movimiento'
                      : 'Actualizar movimiento',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
