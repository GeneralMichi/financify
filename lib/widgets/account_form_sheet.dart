import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../data/mexican_bank_catalog.dart';
import '../models/account.dart';
import '../services/cashback_screenshot_parser.dart';
import '../services/native_bridge.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'account_card_widget.dart';
import 'text_controller_scope.dart';

class AccountFormSheet extends StatefulWidget {
  final Account? existing;
  final String? initialParentAccountId;
  final AccountType? initialType;
  final String? initialInstitution;

  const AccountFormSheet({
    super.key,
    this.existing,
    this.initialParentAccountId,
    this.initialType,
    this.initialInstitution,
  });

  static Future<void> show(
    BuildContext context, {
    Account? existing,
    String? initialParentAccountId,
    AccountType? initialType,
    String? initialInstitution,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AccountFormSheet(
        existing: existing,
        initialParentAccountId: initialParentAccountId,
        initialType: initialType,
        initialInstitution: initialInstitution,
      ),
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
  late final TextEditingController _cutDayCtrl;
  late final TextEditingController _rewardRateCtrl;
  late final TextEditingController _rewardAccumCtrl;

  late final TextEditingController _secondDueDayCtrl;
  late AccountType _type;
  late LoanPaymentFrequency _paymentFrequency;
  late int _weeklyDueWeekday;
  late RewardType _rewardType;
  late List<CashbackTier> _rewardTiers;
  late int _colorHex;
  String? _parentAccountId;
  bool _autoCashbackApplied = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _instCtrl = TextEditingController(
      text: e?.institution ?? widget.initialInstitution ?? '',
    );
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
      text: e != null && e.minimumPayment > 0
          ? e.minimumPayment.toString()
          : '',
    );
    _paymentFrequency = e?.paymentFrequency ?? LoanPaymentFrequency.monthly;
    _weeklyDueWeekday =
        (e != null && e.paymentFrequency == LoanPaymentFrequency.weekly)
        ? e.paymentDueDay.clamp(1, 7)
        : 5;
    _dueDayCtrl = TextEditingController(
      text: (e != null && e.paymentFrequency == LoanPaymentFrequency.weekly)
          ? '15'
          : (e?.paymentDueDay ?? 15).toString(),
    );
    _secondDueDayCtrl = TextEditingController(
      text:
          (e != null && e.secondPaymentDueDay > 0
                  ? e.secondPaymentDueDay
                  : (e != null ? e.effectiveSecondPaymentDay : 30))
              .toString(),
    );
    _cutDayCtrl = TextEditingController(
      text: e != null && e.statementCutDay > 0
          ? e.statementCutDay.toString()
          : '',
    );
    _rewardRateCtrl = TextEditingController(
      text: e != null && e.rewardRate > 0 ? e.rewardRate.toString() : '',
    );
    _rewardAccumCtrl = TextEditingController(
      text: e != null && e.accumulatedRewards > 0
          ? e.accumulatedRewards.toString()
          : '',
    );
    _type = e?.type ?? widget.initialType ?? AccountType.debit;
    _rewardType = e?.rewardType ?? RewardType.none;
    _rewardTiers = List<CashbackTier>.from(e?.rewardTiers ?? const []);
    _colorHex = e?.colorHex ?? 0xFF7B9BFF;
    _parentAccountId = e?.parentAccountId ?? widget.initialParentAccountId;

    _nameCtrl.addListener(_tryAutoFillCashback);
    _instCtrl.addListener(_tryAutoFillCashback);
  }

  bool get _isRevolutAccount {
    final txt = '${_nameCtrl.text} ${_instCtrl.text}'.toLowerCase();
    return txt.contains('revolut');
  }

  void _tryAutoFillCashback() {
    if (_type != AccountType.creditCard && _type != AccountType.debit) return;
    if (_rewardTiers.isNotEmpty || _autoCashbackApplied) return;
    final catalogBank = MexicanBankCatalog.findByName(
      '${_instCtrl.text} ${_nameCtrl.text}',
    );
    if (catalogBank != null) {
      final profile = catalogBank.rewardFor(_type);
      setState(() {
        _autoCashbackApplied = true;
        _rewardType = profile.rewardType;
        _rewardTiers = List<CashbackTier>.from(profile.tiers);
        if (profile.baseRate > 0) {
          _rewardRateCtrl.text = profile.baseRate.toString();
        } else {
          _rewardRateCtrl.clear();
        }
      });
      return;
    }
    final preset = CashbackPresets.forBankName(
      '${_nameCtrl.text} ${_instCtrl.text}',
    );
    if (preset == null) return;
    if (_type == AccountType.debit && preset.rewardType != RewardType.points) {
      return;
    }
    setState(() {
      _autoCashbackApplied = true;
      _rewardType = preset.rewardType;
      _rewardTiers = List<CashbackTier>.from(preset.tiers);
      if (_rewardRateCtrl.text.trim().isEmpty && preset.baseRate > 0) {
        _rewardRateCtrl.text = preset.baseRate.toString();
      }
    });
  }

  void _applyCatalogBank(MexicanBankInfo bank) {
    final profile = bank.rewardFor(_type);
    setState(() {
      _instCtrl.text = bank.name;
      if (_nameCtrl.text.trim().isEmpty) {
        _nameCtrl.text = _type == AccountType.creditCard
            ? '${bank.name} Crédito'
            : (_type.isInvestmentOrSavings
                  ? '${bank.name} Rendimientos'
                  : bank.name);
      }
      if (widget.existing == null) {
        _colorHex = bank.brandColorHex;
      }
      if (_type.isInvestmentOrSavings &&
          bank.typicalSavingsRate > 0 &&
          _rateCtrl.text.trim().isEmpty) {
        _rateCtrl.text = bank.typicalSavingsRate.toString();
      }
      if (_type == AccountType.creditCard || _type == AccountType.debit) {
        _autoCashbackApplied = true;
        _rewardType = profile.rewardType;
        _rewardTiers = List<CashbackTier>.from(profile.tiers);
        _rewardRateCtrl.text = profile.baseRate > 0
            ? profile.baseRate.toString()
            : '';
      }
    });
  }

  Future<void> _showBankPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: const [''],
        builder: (ctx, controllers) {
          final searchCtrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              final filtered = MexicanBankCatalog.search(searchCtrl.text);
              return SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.78,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 16,
                    bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Selecciona tu banco o institución (México)',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: searchCtrl,
                        decoration: const InputDecoration(
                          hintText:
                              'Buscar: Revolut, BBVA, Nu, Santander, Plata...',
                          prefixIcon: Icon(Icons.search_rounded, size: 20),
                          isDense: true,
                        ),
                        onChanged: (_) => setModalState(() {}),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: filtered.length + 1,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            if (idx == filtered.length) {
                              return ListTile(
                                leading: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: AppColors.surfaceElevated,
                                  child: Icon(
                                    Icons.edit_outlined,
                                    size: 16,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                title: Text(
                                  'Otra institución (escribir manualmente)',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13.5,
                                  ),
                                ),
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  await showDialog<void>(
                                    context: context,
                                    builder: (_) => TextControllerScope(
                                      initialTexts: [_instCtrl.text],
                                      builder: (dCtx, dControllers) {
                                        final customCtrl = dControllers[0];
                                        return AlertDialog(
                                          backgroundColor: AppColors.surface,
                                          title: const Text('Otra institución'),
                                          content: TextField(
                                            controller: customCtrl,
                                            autofocus: true,
                                            decoration: const InputDecoration(
                                              labelText: 'Nombre del banco o institución',
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dCtx),
                                              child: const Text('Cancelar'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () {
                                                final v = customCtrl.text
                                                    .trim();
                                                if (v.isNotEmpty) {
                                                  setState(
                                                    () => _instCtrl.text = v,
                                                  );
                                                }
                                                Navigator.pop(dCtx);
                                              },
                                              child: const Text('Usar'),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  );
                                },
                              );
                            }
                            final bank = filtered[idx];
                            final rewardSummary = bank.rewardFor(_type).summary;
                            return ListTile(
                              dense: true,
                              leading: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: Color(bank.brandColorHex),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  bank.name.substring(0, 1).toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              title: Text(
                                bank.name,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${bank.category} • $rewardSummary',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              trailing:
                                  _instCtrl.text.toLowerCase() ==
                                      bank.name.toLowerCase()
                                  ? Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.green,
                                      size: 20,
                                    )
                                  : null,
                              onTap: () {
                                _applyCatalogBank(bank);
                                Navigator.pop(ctx);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _scanCashbackScreenshot() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      final path = picked.isNotEmpty ? picked.first.path : null;
      if (path == null || !mounted) return;
      final ocr = (await NativeBridge.recognizeTextFromImage(path)) ?? '';
      if (!mounted) return;
      final parsed = CashbackScreenshotParser.parseRewardsScreenshot(ocr);
      if (!parsed.hasAnything) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No detectamos categorías ni saldo de cashback/puntos en la captura. Intenta con otra captura o ingrésalo manualmente.',
            ),
          ),
        );
        return;
      }
      setState(() {
        if (parsed.detectedRewardType != null) {
          _rewardType = parsed.detectedRewardType!;
        }
        if (parsed.tiers.isNotEmpty) {
          _rewardTiers = parsed.tiers;
        }
        if (parsed.accumulatedRewards != null) {
          final v = parsed.accumulatedRewards!;
          _rewardAccumCtrl.text = v % 1 == 0
              ? v.toStringAsFixed(0)
              : v.toStringAsFixed(2);
        }
      });
      final parts = <String>[];
      if (parsed.tiers.isNotEmpty) {
        parts.add('${parsed.tiers.length} categorías');
      }
      if (parsed.accumulatedRewards != null) {
        final v = parsed.accumulatedRewards!;
        parts.add(
          parsed.detectedRewardType == RewardType.points
              ? '${v.toStringAsFixed(v % 1 == 0 ? 0 : 1)} pts'
              : '\$${v.toStringAsFixed(2)} cashback',
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Detectado desde captura: ${parts.join(' + ')}.'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error al leer captura: $e')));
      }
    }
  }

  Future<void> _addCustomTierDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: const ['', '', ''],
        builder: (ctx, controllers) {
          final labelCtrl = controllers[0];
          final rateCtrl = controllers[1];
          final kwCtrl = controllers[2];
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Agregar nivel de Cashback'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Categoría o comercio',
                    hintText: 'Ej. Gasolina, Rappi, Telefonía e internet',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Porcentaje (%)',
                    suffixText: '%',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: kwCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Palabras clave (separadas por coma)',
                    hintText: 'Ej. pemex, shell, gasolina',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () {
                  final label = labelCtrl.text.trim();
                  final rate = double.tryParse(
                    rateCtrl.text.replaceAll(',', ''),
                  );
                  if (label.isNotEmpty && rate != null && rate > 0) {
                    final kws = kwCtrl.text
                        .split(',')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList();
                    setState(() {
                      _rewardTiers.add(
                        CashbackTier(label: label, rate: rate, keywords: kws),
                      );
                    });
                    Navigator.pop(ctx);
                  }
                },
                child: const Text('Agregar'),
              ),
            ],
          );
        },
      ),
    );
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
    _secondDueDayCtrl.dispose();
    _cutDayCtrl.dispose();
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
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<AccountType>(
                isExpanded: true,
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Tipo de cuenta'),
                dropdownColor: AppColors.surfaceElevated,
                items: AccountType.values
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(
                          t.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _type = v;
                      if (v == AccountType.revolutSavings &&
                          _rateCtrl.text.isEmpty) {
                        _rateCtrl.text = '13.0';
                      }
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Nombre de la cuenta',
                  hintText: _type == AccountType.revolutSavings
                      ? 'Ej. Apartado Revolut 13%, Cajita Nu'
                      : 'Ej. RappiCard, Plata Card, DiDi Card, Cetes',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Ingresa un nombre'
                    : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _instCtrl,
                      readOnly: true,
                      onTap: _showBankPicker,
                      decoration: const InputDecoration(
                        labelText: 'Institución / Banco',
                        hintText: 'Toca para elegir banco',
                        suffixIcon: Icon(Icons.arrow_drop_down_rounded),
                      ),
                    ),
                  ),
                  if (_type == AccountType.creditCard ||
                      _type == AccountType.debit) ...[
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
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _balanceCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: _type == AccountType.loan
                      ? 'Saldo restante por pagar (MXN)'
                      : (_type.isDebt
                            ? 'Saldo actual adeudado (MXN)'
                            : 'Saldo actual (MXN)'),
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: _type == AccountType.revolutSavings
                        ? 'Tasa anual fija (Revolut: 13% Estándar / 15% Pago)'
                        : 'Tasa de interés anual (%)',
                    hintText: 'Ej. 13.0',
                    suffixText: '%',
                  ),
                ),
              ],
              if (_type.isDebt) ...[
                if (_type == AccountType.loan) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Frecuencia de pago',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<LoanPaymentFrequency>(
                    segments: const [
                      ButtonSegment(
                        value: LoanPaymentFrequency.weekly,
                        label: Text('Semanal'),
                      ),
                      ButtonSegment(
                        value: LoanPaymentFrequency.biweekly,
                        label: Text('Quincenal'),
                      ),
                      ButtonSegment(
                        value: LoanPaymentFrequency.monthly,
                        label: Text('Mensual'),
                      ),
                    ],
                    selected: {_paymentFrequency},
                    onSelectionChanged: (s) =>
                        setState(() => _paymentFrequency = s.first),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Tasa / CAT anual (%)',
                          suffixText: '%',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (_type == AccountType.loan &&
                        _paymentFrequency == LoanPaymentFrequency.weekly)
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          initialValue: _weeklyDueWeekday,
                          decoration: const InputDecoration(
                            labelText: 'Día de pago',
                          ),
                          dropdownColor: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(14),
                          items: List.generate(
                            7,
                            (i) => DropdownMenuItem(
                              value: i + 1,
                              child: Text(
                                LoanPaymentFrequencyX.weekdayName(i + 1),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() => _weeklyDueWeekday = v);
                            }
                          },
                        ),
                      )
                    else
                      Expanded(
                        child: TextFormField(
                          controller: _dueDayCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText:
                                _type == AccountType.loan &&
                                    _paymentFrequency ==
                                        LoanPaymentFrequency.biweekly
                                ? '1er día (ej. 15)'
                                : 'Día límite de pago',
                          ),
                        ),
                      ),
                  ],
                ),
                if (_type == AccountType.loan &&
                    _paymentFrequency == LoanPaymentFrequency.biweekly) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _secondDueDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '2do día de pago quincenal (ej. 30)',
                      hintText: 'Ej. 15 y 30, o 1 y 15',
                    ),
                  ),
                ],
                if (_type == AccountType.creditCard) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cutDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Día de corte (opcional, 1–31)',
                      hintText: 'Ej. 10 (se usa para alertas de corte)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _noInterestCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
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
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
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
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Línea de crédito (opcional)',
                      prefixText: '\$ ',
                    ),
                  ),
                ] else ...[
                  // Loan-specific fields (no "pago no generar intereses" or "línea de crédito")
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _minPayCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: _paymentFrequency.installmentLabel,
                            prefixText: '\$ ',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _creditLimitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Monto original',
                            prefixText: '\$ ',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              if (_type == AccountType.creditCard ||
                  _type == AccountType.debit) ...[
                const SizedBox(height: 14),
                Text(
                  _isRevolutAccount
                      ? 'Recompensas / RevPoints'
                      : 'Recompensas de la tarjeta (excluyente)',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<RewardType>(
                  segments: [
                    const ButtonSegment(
                      value: RewardType.none,
                      label: Text('Ninguna'),
                    ),
                    const ButtonSegment(
                      value: RewardType.cashback,
                      label: Text('Cashback'),
                    ),
                    ButtonSegment(
                      value: RewardType.points,
                      label: Text(_isRevolutAccount ? 'RevPoints' : 'Puntos'),
                    ),
                  ],
                  selected: {_rewardType},
                  onSelectionChanged: (s) =>
                      setState(() => _rewardType = s.first),
                ),
                if (_isRevolutAccount && _rewardType == RewardType.points) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Plan Revolut • ${_type == AccountType.creditCard ? 'Crédito' : 'Débito'} (RevPoints por cada \$100)',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: CashbackPresets.revolutPlans.map((plan) {
                      final planRate = _type == AccountType.creditCard
                          ? plan.creditPointsPer100Mxn
                          : plan.debitPointsPer100Mxn;
                      final currentRate = _parseDouble(_rewardRateCtrl.text);
                      final selected = (currentRate - planRate).abs() < 0.01;
                      final rateLabel = planRate % 1 == 0
                          ? '${planRate.toStringAsFixed(0)}x'
                          : '${planRate}x';
                      return ChoiceChip(
                        label: Text(
                          '${plan.name} ($rateLabel)',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: selected
                                ? AppColors.onPrimary
                                : AppColors.textPrimary,
                          ),
                        ),
                        selected: selected,
                        showCheckmark: false,
                        selectedColor: AppColors.primary,
                        onSelected: (_) {
                          setState(() {
                            _rewardRateCtrl.text = planRate.toString();
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
                if (!_isRevolutAccount && _rewardType == RewardType.cashback)
                  Builder(
                    builder: (_) {
                      final plans = MexicanBankCatalog.plansForBank(
                        _instCtrl.text.isNotEmpty
                            ? _instCtrl.text
                            : _nameCtrl.text,
                      );
                      if (plans.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 10),
                          Text(
                            'Plan / Suscripción del banco',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: plans.map((plan) {
                              return ActionChip(
                                label: Text(
                                  '${plan.name} (${plan.monthlyFee})',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                backgroundColor: AppColors.surfaceElevated,
                                side: BorderSide(color: AppColors.border),
                                onPressed: () {
                                  setState(() {
                                    _rewardRateCtrl.text = plan.baseRate
                                        .toString();
                                    if (plan.allPurchasesTierRate != null) {
                                      // Update any "Todas las compras" tier rate (e.g. Plata 0.5% -> 1%)
                                      _rewardTiers = _rewardTiers.map((t) {
                                        final low = t.label.toLowerCase();
                                        if (low.contains('todas') ||
                                            t.keywords.contains('general')) {
                                          return CashbackTier(
                                            label: t.label,
                                            rate: plan.allPurchasesTierRate!,
                                            keywords: t.keywords,
                                          );
                                        }
                                        return t;
                                      }).toList();
                                    } else if (plan.tiers.isNotEmpty) {
                                      _rewardTiers = List<CashbackTier>.from(
                                        plan.tiers,
                                      );
                                    } else {
                                      _rewardTiers = [];
                                    }
                                  });
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Plan ${plan.name} aplicado: ${plan.summary}',
                                      ),
                                    ),
                                  );
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      );
                    },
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
                                ? '% Base general'
                                : (_isRevolutAccount
                                      ? 'RevPoints x \$100'
                                      : 'Puntos x \$100'),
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
                                : (_isRevolutAccount
                                      ? 'RevPoints acumulados'
                                      : 'Puntos acumulados'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (_rewardType == RewardType.cashback) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Porcentajes adicionales por categoría / comercio',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: Icon(
                          Icons.document_scanner_outlined,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        label: const Text('Escanear captura'),
                        onPressed: _scanCashbackScreenshot,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 16),
                        label: const Text('Agregar %'),
                        onPressed: _addCustomTierDialog,
                      ),
                    ],
                  ),
                  if (_rewardTiers.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(_rewardTiers.length, (i) {
                        final tier = _rewardTiers[i];
                        return InputChip(
                          label: Text(
                            '${tier.rate.toStringAsFixed(tier.rate % 1 == 0 ? 0 : 1)}% ${tier.label}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          onDeleted: () =>
                              setState(() => _rewardTiers.removeAt(i)),
                        );
                      }),
                    ),
                  ],
                ],
              ],
              if (!_type.isDebt) ...[
                Builder(
                  builder: (_) {
                    final eligibleParents = provider.topLevelAccounts
                        .where(
                          (a) => !a.type.isDebt && a.id != widget.existing?.id,
                        )
                        .toList();
                    if (eligibleParents.isEmpty) return const SizedBox.shrink();
                    final safeParent =
                        eligibleParents.any((a) => a.id == _parentAccountId)
                        ? _parentAccountId
                        : null;
                    return Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: safeParent,
                        decoration: const InputDecoration(
                          labelText: 'Vincular como apartado de (opcional)',
                          helperText: 'Agrúpalo dentro de su cuenta principal (ej. Revolut MXN, Cuenta Nu)',
                        ),
                        dropdownColor: AppColors.surfaceElevated,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Cuenta independiente (en carrusel)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          ...eligibleParents.map(
                            (p) => DropdownMenuItem<String?>(
                              value: p.id,
                              child: Text(
                                'Apartado de: ${p.name}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) => setState(() => _parentAccountId = v),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Color y estilo de la tarjeta',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: CardStyles.presets.map((style) {
                  final selected = _colorHex == style.colorHex;
                  return GestureDetector(
                    onTap: () => setState(() => _colorHex = style.colorHex),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 30,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: style.gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: selected
                                  ? AppColors.textPrimary
                                  : AppColors.border,
                              width: selected ? 2.2 : 1,
                            ),
                          ),
                          child: selected
                              ? const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                  size: 16,
                                )
                              : null,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          style.name.split(' ').first,
                          style: TextStyle(
                            fontSize: 10,
                            color: selected
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () async {
                  if (!_formKey.currentState!.validate()) return;
                  final balance = _parseDouble(_balanceCtrl.text);
                  final dueDay =
                      (_type == AccountType.loan &&
                          _paymentFrequency == LoanPaymentFrequency.weekly)
                      ? _weeklyDueWeekday.clamp(1, 7)
                      : (int.tryParse(_dueDayCtrl.text.trim()) ?? 15).clamp(
                          1,
                          31,
                        );
                  final secondDueDay =
                      (_type == AccountType.loan &&
                          _paymentFrequency == LoanPaymentFrequency.biweekly)
                      ? (int.tryParse(_secondDueDayCtrl.text.trim()) ?? 30)
                            .clamp(1, 31)
                      : 0;
                  final rawCut = int.tryParse(_cutDayCtrl.text.trim()) ?? 0;
                  final cutDay = (rawCut >= 1 && rawCut <= 31) ? rawCut : 0;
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
                    statementCutDay: cutDay,
                    paymentFrequency: _type == AccountType.loan
                        ? _paymentFrequency
                        : LoanPaymentFrequency.monthly,
                    secondPaymentDueDay: secondDueDay,
                    rewardType:
                        (_type == AccountType.creditCard ||
                            _type == AccountType.debit)
                        ? _rewardType
                        : RewardType.none,
                    rewardRate: _parseDouble(_rewardRateCtrl.text),
                    accumulatedRewards: _parseDouble(_rewardAccumCtrl.text),
                    rewardTiers:
                        (_type == AccountType.creditCard ||
                                _type == AccountType.debit) &&
                            _rewardType == RewardType.cashback
                        ? _rewardTiers
                        : const [],
                    principalInvested:
                        widget.existing?.principalInvested ?? balance,
                    colorHex: _colorHex,
                    createdAt: widget.existing?.createdAt ?? DateTime.now(),
                    parentAccountId: _type.isDebt ? null : _parentAccountId,
                    cashbackCategoriesMonth:
                        widget.existing?.cashbackCategoriesMonth,
                  );
                  await provider.saveAccount(account);
                  if (context.mounted) Navigator.pop(context);
                },
                child: Text(
                  widget.existing == null ? 'Crear cuenta' : 'Guardar cambios',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
