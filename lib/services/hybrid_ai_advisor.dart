import 'package:intl/intl.dart';

import '../models/account.dart';
import '../models/recurring_item.dart';
import '../models/transaction.dart';
import 'financial_engine.dart';
import 'native_bridge.dart';

class AdvisorReply {
  final String text;
  final String engineTag;

  const AdvisorReply({
    required this.text,
    required this.engineTag,
  });
}

/// Hybrid 2-layer local AI financial advisor:
/// - Layer 1: Deterministic FinancialEngine (exact math, zero hallucinations)
/// - Layer 2: Optional On-Device LLM refinement (Gemini Nano / Foundation Models / local LLM)
class HybridAiAdvisor {
  static final NumberFormat _mxn = NumberFormat.currency(
    locale: 'es_MX',
    symbol: '\$',
    decimalDigits: 2,
  );

  static final RegExp _moneyRegex = RegExp(
    r'\$?\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{3,}(?:\.[0-9]{1,2})?)',
  );

  static Future<AdvisorReply> answer({
    required String question,
    required List<Account> accounts,
    required List<FinanceTransaction> transactions,
    List<RecurringItem> recurringItems = const [],
    String? imagePath,
    String? attachmentLabel,
    String? attachmentText,
    String? conversationContext,
    bool allowOnDeviceLlm = true,
  }) async {
    final deterministicAnswer = (attachmentText != null || imagePath != null)
        ? _buildAttachmentDeterministicAnalysis(
            question: question,
            accounts: accounts,
            recurringItems: recurringItems,
            attachmentLabel: attachmentLabel ?? 'Archivo adjunto',
            attachmentText: attachmentText ?? '',
          )
        : _buildDeterministicAnswer(
            question: question,
            accounts: accounts,
            transactions: transactions,
            recurringItems: recurringItems,
          );

    final monthlyDigest = _buildMonthlyFactsDigest(accounts, transactions);
    final parts = <String>[
      if (conversationContext != null && conversationContext.trim().isNotEmpty)
        conversationContext.trim(),
      monthlyDigest,
      deterministicAnswer,
    ];
    final groundedFacts = parts.join('\n\n');

    if (allowOnDeviceLlm) {
      final capability = await NativeBridge.detectLocalAiCapability();
      if (capability.isOnDeviceLlmReady) {
        final refined = await NativeBridge.generateOnDeviceRefinement(
          userQuestion: question,
          groundedFinancialFacts: groundedFacts,
          imagePath: imagePath,
          attachmentText: attachmentText,
        );
        if (refined != null) {
          return AdvisorReply(
            text: refined,
            engineTag: '${capability.engineName} + Motor Exacto',
          );
        }
      }
    }

    return AdvisorReply(
      text: deterministicAnswer,
      engineTag: 'Motor Financiero Local (100% offline)',
    );
  }

  static String _buildAttachmentDeterministicAnalysis({
    required String question,
    required List<Account> accounts,
    required List<RecurringItem> recurringItems,
    required String attachmentLabel,
    required String attachmentText,
  }) {
    final totalDebt = accounts
        .where((a) => a.type.isDebt)
        .fold<double>(0.0, (s, a) => s + a.balance);
    final totalAssets = accounts
        .where((a) => !a.type.isDebt)
        .fold<double>(0.0, (s, a) => s + a.balance);
    final monthlyIncome = recurringItems
        .where((r) => r.kind == RecurringKind.fixedIncome && r.isActive)
        .fold<double>(0.0, (s, r) => s + r.effectiveMonthlyAmount);

    final catMatch = RegExp(
      r'cat[\s\S]{0,25}?([0-9]{1,3}(?:\.[0-9]{1,2})?)\s*%',
      caseSensitive: false,
    ).firstMatch(attachmentText);
    final rateMatch = RegExp(
      r'tasa(?:\s+de\s+inter[eé]s)?(?:\s+anual)?[\s\S]{0,25}?([0-9]{1,3}(?:\.[0-9]{1,2})?)\s*%',
      caseSensitive: false,
    ).firstMatch(attachmentText);
    final annualFeeMatch = RegExp(
      r'anualidad[\s\S]{0,30}?\$\s*([0-9,]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ).firstMatch(attachmentText);

    final buf = StringBuffer()
      ..writeln('Análisis local de "$attachmentLabel":')
      ..writeln()
      ..writeln('• Tus finanzas actuales: Activos ${_mxn.format(totalAssets)} | Deuda actual ${_mxn.format(totalDebt)}${monthlyIncome > 0 ? ' | Ingreso fijo ${_mxn.format(monthlyIncome)}/mes' : ''}.');

    if (catMatch != null) {
      final catVal = double.tryParse(catMatch.group(1)!) ?? 0;
      buf.writeln(
        '• CAT detectado en el documento: ${catVal.toStringAsFixed(1)}%${catVal > 70 ? ' (alto; solo conviene si siempre eres totalero)' : ' (moderado para México)'}.',
      );
    }
    if (rateMatch != null) {
      buf.writeln('• Tasa anual detectada: ${rateMatch.group(1)}%.');
    }
    if (annualFeeMatch != null) {
      buf.writeln('• Anualidad detectada: \$${annualFeeMatch.group(1)}.');
    } else if (attachmentText.toLowerCase().contains('sin anualidad')) {
      buf.writeln('• Beneficio detectado: Sin anualidad.');
    }

    if (catMatch == null && rateMatch == null && annualFeeMatch == null) {
      buf.writeln(
        '• Se extrajo el contenido del archivo/imagen para análisis. Si deseas evaluar un crédito o compra específica, indica el monto y plazo.',
      );
    }
    buf
      ..writeln()
      ..writeln(
        'Recomendación base: procura que tus pagos mensuales de créditos no superen el 30%–35% de tu ingreso mensual y revisa si hay anualidad o comisiones ocultas antes de firmar.',
      );
    return buf.toString().trim();
  }

  static String _buildDeterministicAnswer({
    required String question,
    required List<Account> accounts,
    required List<FinanceTransaction> transactions,
    required List<RecurringItem> recurringItems,
  }) {
    final q = question.toLowerCase();
    final debts = accounts.where((a) => a.type.isDebt && a.balance > 0).toList();
    final investments =
        accounts.where((a) => a.type.isInvestmentOrSavings).toList();
    final activeSubs = recurringItems
        .where((r) => r.kind == RecurringKind.subscription && r.isActive)
        .toList();
    final activeMsi = recurringItems
        .where((r) => r.kind == RecurringKind.activeCredit && r.isActive)
        .toList();
    final activeIncomes = recurringItems
        .where((r) => r.kind == RecurringKind.fixedIncome && r.isActive)
        .toList();
    final monthlySubs =
        activeSubs.fold<double>(0.0, (s, r) => s + r.effectiveMonthlyAmount);
    final monthlyMsi =
        activeMsi.fold<double>(0.0, (s, r) => s + r.effectiveMonthlyAmount);
    final monthlyFixedIncome =
        activeIncomes.fold<double>(0.0, (s, r) => s + r.effectiveMonthlyAmount);
    final freeCashflow =
        (monthlyFixedIncome - monthlySubs - monthlyMsi).clamp(0.0, double.infinity);

    // 1. Subscriptions, active MSI/credits & fixed income query
    if (_containsAny(q, [
      'suscripci',
      'msi',
      'meses sin intereses',
      'mensualidad',
      'fijo',
      'recurrente',
      'salario',
      'nómina',
      'nomina',
      'sueldo',
      'ingreso',
    ])) {
      final buffer = StringBuffer('📅 Tu flujo fijo mensual:\n\n');
      if (monthlyFixedIncome > 0) {
        buffer.writeln(
          '• Ingresos fijos / Salario (${activeIncomes.length}): ${_mxn.format(monthlyFixedIncome)}/mes',
        );
      }
      buffer.writeln(
        '• Suscripciones activas (${activeSubs.length}): ${_mxn.format(monthlySubs)}/mes (${_mxn.format(monthlySubs * 12)}/año)',
      );
      for (final s in activeSubs.take(5)) {
        buffer.writeln('   – ${s.name}: ${_mxn.format(s.monthlyAmount)} (día ${s.billingDay})');
      }
      buffer.writeln(
        '• Créditos / MSI activos (${activeMsi.length}): ${_mxn.format(monthlyMsi)}/mes',
      );
      for (final c in activeMsi.take(5)) {
        buffer.writeln(
          '   – ${c.name}: ${_mxn.format(c.monthlyAmount)}/mes (${c.paidInstallments}/${c.totalInstallments})',
        );
      }
      buffer.writeln();
      buffer.writeln(
        '💡 Compromisos fijos al mes: ${_mxn.format(monthlySubs + monthlyMsi)}.',
      );
      if (monthlyFixedIncome > 0) {
        buffer.writeln(
          '✅ Disponible estimado tras compromisos fijos: ${_mxn.format(freeCashflow)}/mes.',
        );
      }
      return buffer.toString();
    }

    // 2. Spending summary / categories (checked before debt so "categoría" never matches "CAT")
    if (_containsAny(q, [
      'gasto',
      'gastado',
      'categoría',
      'categoria',
      'en qué gasto',
      'en que gasto',
      'resumen del mes',
    ])) {
      final now = DateTime.now();
      final monthExpenses = transactions.where(
        (t) =>
            t.type == TransactionType.expense &&
            t.date.year == now.year &&
            t.date.month == now.month,
      );
      final totalExpense =
          monthExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
      final byCategory = <String, double>{};
      for (final t in monthExpenses) {
        byCategory[t.category] = (byCategory[t.category] ?? 0) + t.amount;
      }
      final sorted = byCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final buffer = StringBuffer(
        '🧾 Resumen de tus gastos de este mes: ${_mxn.format(totalExpense)}\n\n',
      );
      if (sorted.isEmpty) {
        buffer.writeln('• Aún no tienes egresos registrados en este mes.');
      } else {
        for (final entry in sorted.take(5)) {
          final pct = totalExpense > 0 ? (entry.value / totalExpense) * 100 : 0.0;
          buffer.writeln(
            '• ${entry.key}: ${_mxn.format(entry.value)} (${pct.toStringAsFixed(1)}%)',
          );
        }
      }
      final totalDebt = debts.fold<double>(0.0, (s, d) => s + d.balance);
      final totalAssets = accounts
          .where((a) => !a.type.isDebt)
          .fold<double>(0.0, (s, a) => s + a.balance);
      buffer.writeln();
      buffer.writeln(
        '💰 Activos totales: ${_mxn.format(totalAssets)} | Deuda total: ${_mxn.format(totalDebt)}',
      );
      if (monthlySubs + monthlyMsi > 0) {
        buffer.writeln(
          '📅 Compromisos fijos (Suscripciones + MSI): ${_mxn.format(monthlySubs + monthlyMsi)}/mes',
        );
      }
      return buffer.toString();
    }

    // 3. Extra money allocation / debt payoff question
    final extractedAmount = _extractAmount(question);
    final mentionsCat = RegExp(r'\bcat\b', caseSensitive: false).hasMatch(q);
    if (mentionsCat ||
        _containsAny(q, [
          'extra',
          'abonar',
          'pagar',
          'deuda',
          'tarjeta',
          'tdc',
          'avalancha',
          'bola de nieve',
          'interés',
          'interes',
          'liquidar',
        ])) {
      if (debts.isEmpty) {
        return '¡Excelente noticia! No tienes deudas activas registradas en tus tarjetas o préstamos. '
            'Si tienes dinero extra${extractedAmount != null ? ' (${_mxn.format(extractedAmount)})' : ''}, '
            'puedes asignarlo a tu Apartado Revolut, cuenta de ahorro o Cetes para generar rendimiento compuesto.';
      }

      final amount = extractedAmount ?? 3000.0;
      final avalanchePlan = FinancialEngine.allocateExtraMoney(
        accounts: accounts,
        extraAmount: amount,
        avalanche: true,
      );
      final avalancheSim = FinancialEngine.simulateDebtPayoff(
        accounts: accounts,
        monthlyExtraBudget: amount,
        avalanche: true,
      );
      final snowballSim = FinancialEngine.simulateDebtPayoff(
        accounts: accounts,
        monthlyExtraBudget: amount,
        avalanche: false,
      );

      final buffer = StringBuffer();
      buffer.writeln(
        '📊 Plan óptimo para asignar ${_mxn.format(amount)} extra (Método Avalancha — mayor tasa primero):',
      );
      buffer.writeln();
      for (var i = 0; i < avalanchePlan.length; i++) {
        final item = avalanchePlan[i];
        buffer.writeln(
          '${i + 1}. ${item.account.name} (${item.account.annualInterestRate.toStringAsFixed(1)}% anual): '
          'abona ${_mxn.format(item.allocatedAmount)} → saldo restante ${_mxn.format(item.remainingBalance)} '
          '(ahorras ~${_mxn.format(item.estimatedMonthlyInterestSaved)}/mes en intereses).',
        );
      }

      final interestDiff =
          (snowballSim.totalInterestPaid - avalancheSim.totalInterestPaid)
              .clamp(0.0, double.infinity);

      buffer.writeln();
      buffer.writeln('⚖️ Comparativa si mantienes ${_mxn.format(amount)}/mes extra:');
      buffer.writeln(
        '• Avalancha: liquidas en ${avalancheSim.monthsToPayoff} meses '
        '(interés aprox. ${_mxn.format(avalancheSim.totalInterestPaid)}).',
      );
      buffer.writeln(
        '• Bola de Nieve: liquidas en ${snowballSim.monthsToPayoff} meses '
        '(interés aprox. ${_mxn.format(snowballSim.totalInterestPaid)}).',
      );
      if (interestDiff > 1) {
        buffer.writeln(
          '💡 Con Avalancha ahorrarías aproximadamente ${_mxn.format(interestDiff)} en intereses.',
        );
      }
      if (monthlySubs + monthlyMsi > 0) {
        buffer.writeln(
          '📌 Recuerda considerar tus compromisos fijos: ${_mxn.format(monthlySubs + monthlyMsi)}/mes en suscripciones y MSI.',
        );
      }
      buffer.writeln(
        '\n*Cálculo aproximado basado en tus saldos y tasas locales; puede variar según comisiones o corte de tu banco.*',
      );
      return buffer.toString();
    }

    // 3. Investments & yields
    if (_containsAny(q, [
      'cetes',
      'revolut',
      'inversión',
      'inversion',
      'ahorro',
      'rendimiento',
      'proyección',
      'proyeccion',
    ])) {
      if (investments.isEmpty) {
        return 'Aún no tienes cuentas de Ahorro, Apartado Revolut o Cetes registradas. Puedes agregar una desde la pestaña "Mis Cuentas" indicando su tasa anual.';
      }
      final buffer =
          StringBuffer('📈 Proyección estimada de tus inversiones y ahorros:\n\n');
      for (final inv in investments) {
        final proj = FinancialEngine.projectInvestmentGrowth(
          currentBalance: inv.balance,
          annualRatePercent: inv.annualInterestRate,
          months: 6,
        );
        final sixMonth = proj.last;
        final dailyText = inv.type.accruesDaily
            ? ' (~${_mxn.format(inv.estimatedDailyYield)}/día)'
            : '';
        buffer.writeln(
          '• ${inv.name} (${inv.annualInterestRate.toStringAsFixed(2)}% anual$dailyText): '
          'Saldo actual ${_mxn.format(inv.balance)} → en 6 meses aprox. ${_mxn.format(sixMonth.balance)} '
          '(+${_mxn.format(sixMonth.earnedInterest)}).',
        );
      }
      buffer.writeln(
        '\n*Rendimientos aproximados sujetos a cambios en las tasas de cada institución.*',
      );
      return buffer.toString();
    }

    // 4. Spending summary / categories
    if (_containsAny(q, ['gasto', 'gastado', 'categoría', 'categoria', 'mes', 'resumen', 'balance'])) {
      final now = DateTime.now();
      final monthExpenses = transactions.where(
        (t) =>
            t.type == TransactionType.expense &&
            t.date.year == now.year &&
            t.date.month == now.month,
      );
      final totalExpense =
          monthExpenses.fold<double>(0.0, (sum, t) => sum + t.amount);
      final byCategory = <String, double>{};
      for (final t in monthExpenses) {
        byCategory[t.category] = (byCategory[t.category] ?? 0) + t.amount;
      }
      final sorted = byCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      final buffer = StringBuffer(
        '🧾 Resumen de tus gastos de este mes: ${_mxn.format(totalExpense)}\n\n',
      );
      for (final entry in sorted.take(4)) {
        final pct = totalExpense > 0 ? (entry.value / totalExpense) * 100 : 0.0;
        buffer.writeln(
          '• ${entry.key}: ${_mxn.format(entry.value)} (${pct.toStringAsFixed(1)}%)',
        );
      }
      final totalDebt = debts.fold<double>(0.0, (s, d) => s + d.balance);
      final totalAssets = accounts
          .where((a) => !a.type.isDebt)
          .fold<double>(0.0, (s, a) => s + a.balance);
      buffer.writeln();
      buffer.writeln(
        '💰 Activos totales: ${_mxn.format(totalAssets)} | Deuda total: ${_mxn.format(totalDebt)}',
      );
      if (monthlySubs + monthlyMsi > 0) {
        buffer.writeln(
          '📅 Compromisos fijos (Suscripciones + MSI): ${_mxn.format(monthlySubs + monthlyMsi)}/mes',
        );
      }
      return buffer.toString();
    }

    // Default helpful local snapshot
    final totalDebt = debts.fold<double>(0.0, (s, d) => s + d.balance);
    final totalAssets = accounts
        .where((a) => !a.type.isDebt)
        .fold<double>(0.0, (s, a) => s + a.balance);
    final highestDebt = debts.isEmpty
        ? null
        : (List<Account>.from(debts)
              ..sort((a, b) => b.annualInterestRate.compareTo(a.annualInterestRate)))
            .first;

    return 'Aquí tienes tu foto financiera local:\n'
        '• Activos (Débito + Ahorro + Cetes): ${_mxn.format(totalAssets)}\n'
        '• Deuda en créditos/TDC: ${_mxn.format(totalDebt)}\n'
        '${monthlySubs + monthlyMsi > 0 ? '• Compromisos fijos (Suscripciones + MSI): ${_mxn.format(monthlySubs + monthlyMsi)}/mes\n' : ''}'
        '${highestDebt != null ? '• Tu deuda más cara es ${highestDebt.name} (${highestDebt.annualInterestRate.toStringAsFixed(1)}% anual).\n' : ''}\n'
        'Escríbeme cuánto dinero extra quieres asignar (por ejemplo: "Tengo \$4,000 extra para deudas") o pregunta por tus suscripciones y MSI.';
  }

  static String _buildMonthlyFactsDigest(
    List<Account> accounts,
    List<FinanceTransaction> transactions,
  ) {
    final now = DateTime.now();
    final curMonth = DateTime(now.year, now.month, 1);
    final prevMonth = DateTime(now.year, now.month - 1, 1);
    final accNames = {for (final a in accounts) a.id: a.name};

    String summarizeMonth(String label, DateTime m) {
      final monthTxs = transactions
          .where((t) => t.date.year == m.year && t.date.month == m.month)
          .toList();
      final incomes = monthTxs
          .where(
            (t) =>
                t.type == TransactionType.income ||
                t.type == TransactionType.interestYield,
          )
          .toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
      final expenses = monthTxs
          .where((t) => t.type == TransactionType.expense)
          .toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
      final incTotal = incomes.fold<double>(0.0, (s, t) => s + t.amount);
      final expTotal = expenses.fold<double>(0.0, (s, t) => s + t.amount);

      final b = StringBuffer(
        '$label: Ingresos ${_mxn.format(incTotal)} (${incomes.length} mov.) | Egresos ${_mxn.format(expTotal)} (${expenses.length} mov.)\n',
      );
      if (incomes.isNotEmpty) {
        b.write('  Mayores ingresos: ');
        b.writeln(
          incomes.take(5).map((t) {
            final acc = accNames[t.accountId] ?? '';
            return '${t.title} ${_mxn.format(t.amount)}${acc.isNotEmpty ? ' ($acc)' : ''}';
          }).join('; '),
        );
      }
      if (expenses.isNotEmpty) {
        b.write('  Mayores egresos: ');
        b.writeln(
          expenses.take(5).map((t) {
            final acc = accNames[t.accountId] ?? '';
            return '${t.title} ${_mxn.format(t.amount)}${acc.isNotEmpty ? ' ($acc)' : ''}';
          }).join('; '),
        );
      }
      return b.toString().trimRight();
    }

    return 'RESUMEN DE MOVIMIENTOS:\n'
        '${summarizeMonth('Este mes', curMonth)}\n'
        '${summarizeMonth('Mes pasado', prevMonth)}';
  }

  static double? _extractAmount(String input) {
    final match = _moneyRegex.firstMatch(input);
    if (match == null) return null;
    final clean = match.group(1)!.replaceAll(',', '');
    return double.tryParse(clean);
  }

  static bool _containsAny(String source, List<String> terms) {
    for (final term in terms) {
      if (source.contains(term)) return true;
    }
    return false;
  }
}
