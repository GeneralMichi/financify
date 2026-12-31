import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';

class AccountFormSheet extends StatefulWidget {
  final Account? existing;

  const AccountFormSheet({super.key, this.existing});

  static Future<void> show(BuildContext context, {Account? existing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AccountFormSheet(existing: existing),
    );
  }

  @override
  State<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends State<AccountFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _instCtrl;
  late final TextEditingController _balanceCtrl;
  late final TextEditingController _lastFourCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _creditLimitCtrl;
  late final TextEditingController _noInterestCtrl;
  late final TextEditingController _minPayCtrl;
  late final TextEditingController _dueDayCtrl;
  late final TextEditingController _rewardRateCtrl;
  late final TextEditingController _rewardAccumCtrl;

  late AccountType _type;
  late RewardType _rewardType;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _instCtrl = TextEditingController(text: e?.institution ?? '');
    _balanceCtrl = TextEditingController(
      text: e != null ? e.balance.toStringAsFixed(2) : '',
    );
    _lastFourCtrl = TextEditingController(text: e?.lastFourDigits ?? '0000');
    _rateCtrl = TextEditingController(
      text: e != null && e.annualInterestRate > 0
          ? e.annualInterestRate.toString()
          : '',
    );
    _creditLimitCtrl = TextEditingController(
      text: e != null && e.creditLimit > 0 ? e.creditLimit.toString() : '',
    );
    _noInterestCtrl = TextEditingController(
      text: e != null && e.noInterestPayment > 0
          ? e.noInterestPayment.toString()
          : '',
    );
    _minPayCtrl = TextEditingController(
      text: e != null && e.minimumPayment > 0 ? e.minimumPayment.toString() : '',
    );
    _dueDayCtrl = TextEditingController(text: (e?.paymentDueDay ?? 15).toString());
    _rewardRateCtrl = TextEditingController(
      text: e != null && e.rewardRate > 0 ? e.rewardRate.toString() : '',
    );
    _rewardAccumCtrl = TextEditingController(
      text: e != null && e.accumulatedRewards > 0
          ? e.accumulatedRewards.toString()
          : '',
    );
    _type = e?.type ?? AccountType.debit;
    _rewardType = e?.rewardType ?? RewardType.none;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _instCtrl.dispose();
    _balanceCtrl.dispose();
    _lastFourCtrl.dispose();
    _rateCtrl.dispose();
    _creditLimitCtrl.dispose();
    _noInterestCtrl.dispose();
    _minPayCtrl.dispose();
    _dueDayCtrl.dispose();
    _rewardRateCtrl.dispose();
    _rewardAccumCtrl.dispose();
    super.dispose();
  }

  double _parseDouble(String text) =>
      double.tryParse(text.trim().replaceAll(',', '')) ?? 0.0;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<FinanceProvider>();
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
              Text(
                widget.existing == null ? 'Agregar cuenta' : 'Editar cuenta',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<AccountType>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Tipo de cuenta'),
                dropdownColor: AppColors.surfaceElevated,
                items: AccountType.values
                    .map(
                      (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre de la cuenta',
                  hintText: 'Ej. Tarjeta Nu, Cetes 28 días, Nómina BBVA',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Ingresa un nombre' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _instCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Institución / Banco',
                        hintText: 'BBVA, Nu, Cetesdirecto',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _lastFourCtrl,
                      maxLength: 4,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Últimos 4',
                        counterText: '',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _type.isDebt
                      ? 'Saldo actual adeudado (MXN)'
                      : 'Saldo actual (MXN)',
                  prefixText: '\$ ',
                ),
                validator: (v) {
                  if (double.tryParse((v ?? '').replaceAll(',', '')) == null) {
                    return 'Ingresa un monto válido';
                  }
                  return null;
                },
              ),
              if (_type.isInvestmentOrSavings) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rateCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Tasa de interés anual (%)',
                    hintText: 'Ej. 10.25',
                    suffixText: '%',
                  ),
                ),
              ],
              if (_type.isDebt) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rateCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Tasa / CAT anual (%)',
                          suffixText: '%',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _dueDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Día límite de pago',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _noInterestCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Pago no generar intereses',
                          prefixText: '\$ ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _minPayCtrl,
                        keyboardType:
                            const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Pago mínimo',
                          prefixText: '\$ ',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _creditLimitCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Línea de crédito (opcional)',
                    prefixText: '\$ ',
                  ),
                ),
              ],
              if (_type == AccountType.creditCard) ...[
                const SizedBox(height: 14),
                const Text(
                  'Recompensas de la tarjeta (excluyente)',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<RewardType>(
                  segments: const [
                    ButtonSegment(value: RewardType.none, label: Text('Ninguna')),
                    ButtonSegment(
                      value: RewardType.cashback,
                      label: Text('Cashback'),
                    ),
                    ButtonSegment(
                      value: RewardType.points,
                      label: Text('Puntos'),
                    ),
                  ],
                  selected: {_rewardType},
                  onSelectionChanged: (s) =>
                      setState(() => _rewardType = s.first),
                ),
                if (_rewardType != RewardType.none) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _rewardRateCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: _rewardType == RewardType.cashback
                                ? '% Cashback'
                                : 'Puntos x \$100',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _rewardAccumCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: _rewardType == RewardType.cashback
                                ? 'Acumulado (MXN)'
                                : 'Puntos acumulados',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  if (!_formKey.currentState!.validate()) return;
                  final balance = _parseDouble(_balanceCtrl.text);
                  final dueDay =
                      (int.tryParse(_dueDayCtrl.text.trim()) ?? 15).clamp(1, 31);
                  final account = Account(
                    id: widget.existing?.id ?? const Uuid().v4(),
                    name: _nameCtrl.text.trim(),
                    institution: _instCtrl.text.trim(),
                    type: _type,
                    balance: balance,
                    lastFourDigits: _lastFourCtrl.text.trim().isEmpty
                        ? '0000'
                        : _lastFourCtrl.text.trim(),
                    creditLimit: _parseDouble(_creditLimitCtrl.text),
                    noInterestPayment: _parseDouble(_noInterestCtrl.text),
                    minimumPayment: _parseDouble(_minPayCtrl.text),
                    annualInterestRate: _parseDouble(_rateCtrl.text),
                    paymentDueDay: dueDay,
                    rewardType: _type == AccountType.creditCard
                        ? _rewardType
                        : RewardType.none,
                    rewardRate: _parseDouble(_rewardRateCtrl.text),
                    accumulatedRewards: _parseDouble(_rewardAccumCtrl.text),
                    principalInvested:
                        widget.existing?.principalInvested ?? balance,
                    createdAt: widget.existing?.createdAt ?? DateTime.now(),
                  );
                  await provider.saveAccount(account);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(
                  widget.existing == null
                      ? 'Crear cuenta'
                      : 'Guardar cambios',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
