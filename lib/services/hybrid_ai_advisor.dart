import 'package:intl/intl.dart';

import '../models/account.dart';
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
    bool allowOnDeviceLlm = true,
  }) async {
    final deterministicAnswer = _buildDeterministicAnswer(
      question: question,
      accounts: accounts,
      transactions: transactions,
    );

    if (allowOnDeviceLlm) {
      final capability = await NativeBridge.detectLocalAiCapability();
      if (capability.isOnDeviceLlmReady) {
        final refined = await NativeBridge.generateOnDeviceRefinement(
          userQuestion: question,
          groundedFinancialFacts: deterministicAnswer,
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

  static String _buildDeterministicAnswer({
    required String question,
    required List<Account> accounts,
    required List<FinanceTransaction> transactions,
  }) {
    final q = question.toLowerCase();
    final debts = accounts.where((a) => a.type.isDebt && a.balance > 0).toList();
    final investments =
        accounts.where((a) => a.type.isInvestmentOrSavings).toList();

    // 1. Extra money allocation / debt payoff question
    final extractedAmount = _extractAmount(question);
    if (_containsAny(q, [
      'extra',
      'abonar',
      'pagar',
      'deuda',
      'tarjeta',
      'tdc',
      'avalancha',
      'bola de nieve',
      'cat',
      'interés',
      'interes',
      'liquidar',
    ])) {
      if (debts.isEmpty) {
        return '¡Excelente noticia! No tienes deudas activas registradas en tus tarjetas o préstamos. '
            'Si tienes dinero extra${extractedAmount != null ? ' (${_mxn.format(extractedAmount)})' : ''}, '
            'puedes asignarlo a tu cuenta de ahorro o Cetes para generar rendimiento compuesto.';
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
      buffer.writeln(
        '\n*Cálculo aproximado basado en tus saldos y tasas locales; puede variar según comisiones o corte de tu banco.*',
      );
      return buffer.toString();
    }

    // 2. Investments & yields
    if (_containsAny(q, ['cetes', 'inversión', 'inversion', 'ahorro', 'rendimiento', 'proyección', 'proyeccion'])) {
      if (investments.isEmpty) {
        return 'Aún no tienes cuentas de Ahorro o Cetes registradas. Puedes agregar una desde la pestaña "Mis Cuentas" indicando su tasa anual.';
      }
      final buffer = StringBuffer('📈 Proyección estimada de tus inversiones y ahorros:\n\n');
      for (final inv in investments) {
        final proj = FinancialEngine.projectInvestmentGrowth(
          currentBalance: inv.balance,
          annualRatePercent: inv.annualInterestRate,
          months: 6,
        );
        final sixMonth = proj.last;
        buffer.writeln(
          '• ${inv.name} (${inv.annualInterestRate.toStringAsFixed(2)}% anual): '
          'Saldo actual ${_mxn.format(inv.balance)} → en 6 meses aprox. ${_mxn.format(sixMonth.balance)} '
          '(+${_mxn.format(sixMonth.earnedInterest)}).',
        );
      }
      buffer.writeln(
        '\n*Rendimientos aproximados sujetos a cambios en las tasas de cada institución.*',
      );
      return buffer.toString();
    }

    // 3. Spending summary / categories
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
        '${highestDebt != null ? '• Tu deuda más cara es ${highestDebt.name} (${highestDebt.annualInterestRate.toStringAsFixed(1)}% anual).\n' : ''}\n'
        'Escríbeme cuánto dinero extra quieres asignar (por ejemplo: "Tengo \$4,000 extra para deudas") y te armo el plan exacto.';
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
