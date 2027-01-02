import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../services/native_bridge.dart';
import '../services/statement_analyzer.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'formatters.dart';

class StatementImportSheet extends StatefulWidget {
  final String? targetAccountId;

  const StatementImportSheet({super.key, this.targetAccountId});

  static Future<void> show(BuildContext context, {String? targetAccountId}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => StatementImportSheet(targetAccountId: targetAccountId),
    );
  }

  @override
  State<StatementImportSheet> createState() => _StatementImportSheetState();
}

class _StatementImportSheetState extends State<StatementImportSheet> {
  final TextEditingController _pasteCtrl = TextEditingController();
  StatementAnalysisResult? _result;
  String? _selectedAccountId;
  Set<String> _enabledAccountKeys = {};
  Map<String, String?> _multiAccountTargets = {};
  bool _importMovements = false;
  bool _updateExistingMovements = false;
  bool _importInstallments = true;
  bool _updateCurrentBalance = true;
  bool _isParsing = false;
  String? _ocrProgressText;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedAccountId = widget.targetAccountId;
  }

  @override
  void dispose() {
    _pasteCtrl.dispose();
    super.dispose();
  }

  void _initMultiAccountSelections(StatementAnalysisResult res) {
    final provider = context.read<FinanceProvider>();
    final allAccounts = provider.accounts;
    final enabled = <String>{};
    final targets = <String, String?>{};
    final targetAcc = widget.targetAccountId != null
        ? provider.accountById(widget.targetAccountId!)
        : null;

    bool isCompatible(Account a, DetectedAccountSnapshot snap) =>
        a.type == snap.suggestedType ||
        (a.type.isInvestmentOrSavings &&
            snap.suggestedType.isInvestmentOrSavings);

    final claimedIds = <String>{};
    for (final snap in res.detectedAccounts) {
      enabled.add(snap.key);
      String? matchedId;
      final isCustomNamedPocket = snap.key.startsWith('revolut_savings_');
      final customToken = isCustomNamedPocket
          ? snap.key.replaceFirst('revolut_savings_', '').replaceAll('_', ' ')
          : '';

      bool nameMatches(Account a) {
        if (claimedIds.contains(a.id)) return false;
        if (isCustomNamedPocket && customToken.isNotEmpty) {
          return a.name.toLowerCase().contains(customToken);
        }
        if (snap.key == 'revolut_savings') {
          final low = a.name.toLowerCase();
          return low.contains('rendimientos') ||
              low.contains('instant') ||
              low.contains('ahorro');
        }
        return true;
      }

      if (targetAcc != null && res.detectedAccounts.length == 1) {
        if (isCompatible(targetAcc, snap) && nameMatches(targetAcc)) {
          matchedId = targetAcc.id;
        } else {
          // Check child sub-accounts (e.g. scanning Revolut Savings while inside Revolut MXN)
          for (final sub in provider.subAccountsFor(targetAcc.id)) {
            if (isCompatible(sub, snap) && nameMatches(sub)) {
              matchedId = sub.id;
              break;
            }
          }
        }
      }

      if (matchedId == null) {
        for (final a in allAccounts) {
          final sameInst = a.institution.toLowerCase().contains(
            snap.institution.toLowerCase(),
          );
          if (sameInst && isCompatible(a, snap) && nameMatches(a)) {
            matchedId = a.id;
            break;
          }
        }
      }
      if (matchedId != null) claimedIds.add(matchedId);
      targets[snap.key] = matchedId;
    }
    _enabledAccountKeys = enabled;
    _multiAccountTargets = targets;
  }

  Future<void> _pickFile() async {
    setState(() {
      _isParsing = true;
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'txt', 'csv'],
      );
      if (picked.isEmpty || picked.first.path == null) {
        if (!mounted) return;
        setState(() => _isParsing = false);
        return;
      }
      final res = await StatementAnalyzer.analyzeFile(picked.first.path!);
      if (!mounted) return;
      setState(() {
        _result = res;
        _initMultiAccountSelections(res);
        _updateCurrentBalance = true;
        _importMovements = res.detectedMovements.isNotEmpty;
        _isParsing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo leer el archivo (si el PDF tiene contraseña, desbloquéalo primero o pega el texto).';
        _isParsing = false;
      });
    }
  }

  Future<void> _pickScreenshotOcr() async {
    setState(() {
      _isParsing = true;
      _ocrProgressText = 'Seleccionando capturas...';
      _error = null;
    });
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      final validFiles = picked.where((f) => f.path != null).toList();
      if (validFiles.isEmpty) {
        if (!mounted) return;
        setState(() {
          _isParsing = false;
          _ocrProgressText = null;
        });
        return;
      }

      const maxPhotos = 5;
      final truncated = validFiles.length > maxPhotos;
      final toProcess = validFiles.take(maxPhotos).toList();

      final ocrBlocks = <String>[];
      final mergedMovements = <DetectedStatementMovement>[];
      final seenKeys = <String>{};

      final mergedAccounts = <String, DetectedAccountSnapshot>{};
      for (var i = 0; i < toProcess.length; i++) {
        if (mounted) {
          setState(() {
            _ocrProgressText =
                'Escaneando captura ${i + 1} de ${toProcess.length}...';
          });
        }
        final ocrText = await NativeBridge.recognizeTextFromImage(
          toProcess[i].path!,
        );
        if (ocrText == null || ocrText.trim().isEmpty) continue;
        ocrBlocks.add(ocrText);

        final partial = StatementAnalyzer.analyzeText(ocrText);
        for (final snap in partial.detectedAccounts) {
          final prev = mergedAccounts[snap.key];
          if (prev == null) {
            mergedAccounts[snap.key] = snap;
          } else {
            mergedAccounts[snap.key] = DetectedAccountSnapshot(
              key: snap.key,
              suggestedName: snap.suggestedName,
              institution: snap.institution,
              suggestedType: snap.suggestedType,
              balance: snap.balance > 0 ? snap.balance : prev.balance,
              annualInterestRate: snap.annualInterestRate > 0
                  ? snap.annualInterestRate
                  : prev.annualInterestRate,
              periodInterest: snap.periodInterest > 0
                  ? snap.periodInterest
                  : prev.periodInterest,
              lastFourDigits: snap.lastFourDigits ?? prev.lastFourDigits,
              defaultColorHex: snap.defaultColorHex,
              detectedRewardType:
                  snap.detectedRewardType ?? prev.detectedRewardType,
              detectedRewardsBalance:
                  snap.detectedRewardsBalance ?? prev.detectedRewardsBalance,
              detectedRewardRate:
                  snap.detectedRewardRate ?? prev.detectedRewardRate,
            );
          }
        }
        for (final m in partial.detectedMovements) {
          final key =
              '${m.date.year}-${m.date.month}-${m.date.day}|${m.amount.toStringAsFixed(2)}|${m.title.toLowerCase().trim()}';
          if (seenKeys.add(key)) {
            mergedMovements.add(m);
          }
        }
      }

      if (ocrBlocks.isEmpty) {
        if (!mounted) return;
        setState(() {
          _error = 'No se detectó texto legible en las capturas. Intenta con imágenes más nítidas.';
          _isParsing = false;
          _ocrProgressText = null;
        });
        return;
      }

      final base = StatementAnalyzer.analyzeText(ocrBlocks.join('\n'));
      final combinedMovements = mergedMovements.isNotEmpty
          ? mergedMovements
          : base.detectedMovements;
      final combinedAccounts = mergedAccounts.isNotEmpty
          ? mergedAccounts.values.toList()
          : base.detectedAccounts;

      final res = StatementAnalysisResult(
        bankName: base.bankName,
        lastFourDigits: base.lastFourDigits,
        isDebitAndSavings:
            base.isDebitAndSavings || combinedAccounts.isNotEmpty,
        currentBalance: base.currentBalance,
        creditLimit: base.creditLimit,
        minimumPayment: base.minimumPayment,
        minimumPlusInstallmentsPayment: base.minimumPlusInstallmentsPayment,
        minimumPaymentPredicted: base.minimumPaymentPredicted,
        noInterestPayment: base.noInterestPayment,
        noInterestPaymentPredicted: base.noInterestPaymentPredicted,
        recommendedPayment: base.recommendedPayment,
        recommendationReason: base.recommendationReason,
        annualInterestRate: base.annualInterestRate,
        paymentDueDay: base.paymentDueDay,
        statementDueDate: base.statementDueDate,
        statementPeriodEnd: base.statementPeriodEnd,
        detectedCashback: base.detectedCashback,
        debitFinalBalance: base.debitFinalBalance,
        savingsFinalBalance: base.savingsFinalBalance,
        savingsAnnualRate: base.savingsAnnualRate,
        savingsPeriodInterest: base.savingsPeriodInterest,
        statementPeriodLabel: base.statementPeriodLabel,
        detectedAccounts: combinedAccounts,
        detectedMovements: combinedMovements,
        detectedInstallments: base.detectedInstallments,
      );

      if (!mounted) return;
      setState(() {
        _result = res;
        _initMultiAccountSelections(res);
        _updateCurrentBalance = res.currentBalance > 0;
        _importMovements = res.detectedMovements.isNotEmpty;
        _isParsing = false;
        _ocrProgressText = null;
      });

      if (truncated && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Se procesaron las primeras 5 capturas (máximo permitido por lote).',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Error al escanear las capturas localmente.';
        _isParsing = false;
        _ocrProgressText = null;
      });
    }
  }

  void _analyzePastedText() {
    if (_pasteCtrl.text.trim().isEmpty) return;
    final res = StatementAnalyzer.analyzeText(_pasteCtrl.text);
    setState(() {
      _result = res;
      _initMultiAccountSelections(res);
      _updateCurrentBalance = true;
      _importMovements = res.detectedMovements.isNotEmpty;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final debtAccounts = provider.accounts.where((a) => a.type.isDebt).toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Importar estado de cuenta o captura',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Analiza PDF, CSV, TXT o hasta 5 capturas de pantalla de tu app bancaria 100% local en tu celular.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _isParsing ? null : _pickFile,
              icon: _isParsing && _ocrProgressText == null
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(
                _isParsing && _ocrProgressText == null
                    ? 'Analizando documento...'
                    : 'Subir estado de cuenta (PDF / CSV)',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _isParsing ? null : _pickScreenshotOcr,
              icon: _isParsing && _ocrProgressText != null
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.photo_library_outlined, size: 19),
              label: Text(
                _ocrProgressText ??
                    'Escanear capturas de pantalla (hasta 5 fotos)',
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'O pegar texto del estado de cuenta',
                style: TextStyle(fontSize: 13, color: AppColors.primary),
              ),
              children: [
                TextField(
                  controller: _pasteCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Ej: BBVA Saldo al corte \$12,400.00 Pago mínimo \$850.00 Pago para no generar intereses \$9,200.00 Fecha límite de pago 20 de enero CAT 68%',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _analyzePastedText,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: const Text('Analizar texto'),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: AppColors.red, fontSize: 12),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_result!.bankName}${_result!.lastFourDigits != null ? ' •••• ${_result!.lastFourDigits}' : ''}',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        if (_result!.isMultiAccount)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.green.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${_result!.detectedAccounts.length} subcuentas',
                              style: TextStyle(
                                color: AppColors.green,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          Text(
                            'Vence día ${_result!.paymentDueDay}',
                            style: TextStyle(
                              color: AppColors.amber,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    const Divider(height: 20),
                    if (_result!.isMultiAccount) ...[
                      if (_result!.statementPeriodLabel != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            _result!.statementPeriodLabel!,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      Text(
                        'Elige qué subcuentas de este PDF quieres actualizar:',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._result!.detectedAccounts.map((snap) {
                        final isChecked = _enabledAccountKeys.contains(
                          snap.key,
                        );
                        final nonDebtAccounts = provider.accounts
                            .where((a) => !a.type.isDebt)
                            .toList();
                        final currentTarget = _multiAccountTargets[snap.key];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isChecked
                                  ? AppColors.primary.withValues(alpha: 0.45)
                                  : AppColors.border,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Checkbox(
                                    value: isChecked,
                                    onChanged: (v) {
                                      setState(() {
                                        if (v == true) {
                                          _enabledAccountKeys.add(snap.key);
                                        } else {
                                          _enabledAccountKeys.remove(snap.key);
                                        }
                                      });
                                    },
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          snap.suggestedName,
                                          style: TextStyle(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        Text(
                                          '${snap.suggestedType.label}${snap.annualInterestRate > 0 ? ' • ${snap.annualInterestRate.toStringAsFixed(2)}% anual' : ''}${snap.detectedRewardRate != null ? ' • ${snap.detectedRewardRate!.toStringAsFixed(snap.detectedRewardRate! % 1 == 0 ? 0 : 1)} pts/\$100' : ''}',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    snap.balance <= 0 &&
                                            snap.detectedRewardsBalance != null
                                        ? '${snap.detectedRewardsBalance!.toStringAsFixed(0)} pts'
                                        : Formatters.mxn(snap.balance),
                                    style: TextStyle(
                                      color: AppColors.green,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              if (isChecked && nonDebtAccounts.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                DropdownButtonFormField<String?>(
                                  isExpanded: true,
                                  initialValue:
                                      nonDebtAccounts.any(
                                        (a) => a.id == currentTarget,
                                      )
                                      ? currentTarget
                                      : null,
                                  isDense: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Destino',
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                  ),
                                  dropdownColor: AppColors.surfaceElevated,
                                  items: [
                                    DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text(
                                        '+ Crear: ${snap.suggestedName}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                    ),
                                    ...nonDebtAccounts.map(
                                      (a) => DropdownMenuItem<String?>(
                                        value: a.id,
                                        child: Text(
                                          'Actualizar: ${a.name}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  onChanged: (v) => setState(
                                    () => _multiAccountTargets[snap.key] = v,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                    ] else ...[
                      _PredictionRow(
                        label: 'Saldo deudor total',
                        value: Formatters.mxn(_result!.currentBalance),
                      ),
                      if (_result!.creditLimit > 0) ...[
                        const SizedBox(height: 8),
                        _PredictionRow(
                          label: 'Límite de crédito',
                          value: Formatters.mxn(_result!.creditLimit),
                        ),
                      ],
                      const SizedBox(height: 8),
                      _PredictionRow(
                        label: 'Pago mínimo',
                        value: Formatters.mxn(_result!.minimumPayment),
                        badge: _result!.minimumPaymentPredicted
                            ? 'Predicho'
                            : 'Detectado',
                      ),
                      if (_result!.minimumPlusInstallmentsPayment != null) ...[
                        const SizedBox(height: 8),
                        _PredictionRow(
                          label: 'Pago mínimo + meses',
                          value: Formatters.mxn(
                            _result!.minimumPlusInstallmentsPayment!,
                          ),
                          badge: 'Detectado',
                        ),
                      ],
                      const SizedBox(height: 8),
                      _PredictionRow(
                        label: 'Pago no generar intereses',
                        value: Formatters.mxn(_result!.noInterestPayment),
                        badge: _result!.noInterestPaymentPredicted
                            ? 'Predicho'
                            : 'Detectado',
                      ),
                      if (_result!.detectedCashback != null) ...[
                        const SizedBox(height: 8),
                        _PredictionRow(
                          label: 'Cashback acumulado',
                          value: Formatters.mxn(_result!.detectedCashback!),
                          badge: 'Detectado',
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.green.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!_result!.isDebitAndSavings) ...[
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
                                  Formatters.mxn(_result!.recommendedPayment),
                                  style: TextStyle(
                                    color: AppColors.green,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            _result!.recommendationReason,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_result!.isHistorical) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.amber.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.history_toggle_off_rounded,
                              color: AppColors.amber,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Estado de cuenta de periodo anterior${_result!.statementDueDate != null
                                    ? ' (venció el ${Formatters.shortDate(_result!.statementDueDate!)})'
                                    : _result!.statementPeriodEnd != null
                                    ? ' (corte ${Formatters.shortDate(_result!.statementPeriodEnd!)})'
                                    : ''}. '
                                'Si ya liquidaste este periodo, apaga el interruptor de abajo para no cargarlo como deuda actual.',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _updateCurrentBalance,
                      onChanged: (v) =>
                          setState(() => _updateCurrentBalance = v),
                      title: const Text(
                        'Actualizar saldo y pago actual',
                        style: TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        _updateCurrentBalance
                            ? 'Se aplicará como adeudo/saldo vigente'
                            : 'Solo guarda configuración, historial y MSI sin alterar saldo actual',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    if (_result!.detectedInstallments.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _importInstallments,
                        onChanged: (v) =>
                            setState(() => _importInstallments = v ?? true),
                        title: Text(
                          'Importar ${_result!.detectedInstallments.length} compras a MSI/MCI a Créditos Activos',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                    if (_result!.detectedMovements.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _importMovements,
                        onChanged: (v) => setState(() {
                          _importMovements = v ?? false;
                          if (!_importMovements) {
                            _updateExistingMovements = false;
                          }
                        }),
                        title: Text(
                          'Importar también ${_result!.detectedMovements.length} movimientos detectados',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      if (_importMovements)
                        CheckboxListTile(
                          contentPadding: const EdgeInsets.only(left: 16),
                          value: _updateExistingMovements,
                          onChanged: (v) => setState(
                            () => _updateExistingMovements = v ?? false,
                          ),
                          title: const Text(
                            '¿Quieres actualizar tus transacciones existentes?',
                            style: TextStyle(fontSize: 12.5),
                          ),
                          subtitle: Text(
                            'Actualiza el orden/hora y corrige datos de movimientos ya guardados (conserva tus categorías editadas).',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (debtAccounts.isNotEmpty && !_result!.isMultiAccount)
                DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _selectedAccountId,
                  decoration: const InputDecoration(
                    labelText: 'Aplicar a cuenta',
                  ),
                  dropdownColor: AppColors.surfaceElevated,
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        _result!.bankName.toLowerCase().contains('préstamo') ||
                                _result!.bankName.toLowerCase().contains(
                                  'prestamo',
                                ) ||
                                _result!.bankName.toLowerCase().contains(
                                  'kueski',
                                )
                            ? '+ Crear nuevo préstamo / crédito'
                            : '+ Crear nueva tarjeta de crédito',
                      ),
                    ),
                    ...debtAccounts.map(
                      (a) => DropdownMenuItem<String?>(
                        value: a.id,
                        child: Text('Actualizar: ${a.name}'),
                      ),
                    ),
                  ],
                  onChanged: (v) => setState(() => _selectedAccountId = v),
                ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed:
                    (_result!.isMultiAccount && _enabledAccountKeys.isEmpty)
                    ? null
                    : () async {
                        final saved = await provider.applyStatementAnalysis(
                          result: _result!,
                          targetAccountId: _selectedAccountId,
                          enabledAccountKeys: _result!.isMultiAccount
                              ? _enabledAccountKeys
                              : null,
                          multiAccountTargets: _result!.isMultiAccount
                              ? _multiAccountTargets
                              : null,
                          importMovements: _importMovements,
                          updateExistingMovements: _updateExistingMovements,
                          importInstallments: _importInstallments,
                          updateCurrentBalance: _updateCurrentBalance,
                        );
                        if (context.mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _result!.isMultiAccount
                                    ? 'Se actualizaron ${_enabledAccountKeys.length} subcuentas de ${_result!.bankName}.'
                                    : 'Estado de cuenta aplicado a "${saved.name}" y recordatorios actualizados.',
                              ),
                            ),
                          );
                        }
                      },
                child: Text(
                  _result!.isMultiAccount
                      ? 'Actualizar ${_enabledAccountKeys.length} subcuentas seleccionadas'
                      : 'Guardar predicción y actualizar cuenta',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PredictionRow extends StatelessWidget {
  final String label;
  final String value;
  final String? badge;

  const _PredictionRow({required this.label, required this.value, this.badge});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
        ),
        if (badge != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              badge!,
              style: TextStyle(
                color: AppColors.primary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          value,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}
