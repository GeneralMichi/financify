import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/account.dart';

/// Represents a single sub-account/product detected inside a multi-account PDF statement
/// (e.g. Revolut MXN + Rendimientos Diarios, Cuenta Nu + Cajitas, Cetesdirecto BONDDIA + CETES,
/// Mercado Pago Cuenta Digital + Reservas, Klar/Stori Cuenta + Inversión).
class DetectedAccountSnapshot {
  final String key;
  final String suggestedName;
  final String institution;
  final AccountType suggestedType;
  final double balance;
  final double annualInterestRate;
  final double periodInterest;
  final String? lastFourDigits;
  final int defaultColorHex;
  final RewardType? detectedRewardType;
  final double? detectedRewardsBalance;
  final double? detectedRewardRate;

  const DetectedAccountSnapshot({
    required this.key,
    required this.suggestedName,
    required this.institution,
    required this.suggestedType,
    required this.balance,
    this.annualInterestRate = 0.0,
    this.periodInterest = 0.0,
    this.lastFourDigits,
    this.defaultColorHex = 0xFF0F766E,
    this.detectedRewardType,
    this.detectedRewardsBalance,
    this.detectedRewardRate,
  });
}

class DetectedStatementMovement {
  final String title;
  final double amount;
  final DateTime date;
  final bool isPaymentOrRefund;
  final String notes;

  const DetectedStatementMovement({
    required this.title,
    required this.amount,
    required this.date,
    this.isPaymentOrRefund = false,
    this.notes = '',
  });
}

class DetectedInstallmentPlan {
  final String name;
  final double originalAmount;
  final double remainingBalance;
  final double monthlyPayment;
  final int paidInstallments;
  final int totalInstallments;
  final double interestRate;

  const DetectedInstallmentPlan({
    required this.name,
    required this.originalAmount,
    required this.remainingBalance,
    required this.monthlyPayment,
    required this.paidInstallments,
    required this.totalInstallments,
    required this.interestRate,
  });
}

class StatementAnalysisResult {
  final String bankName;
  final String? lastFourDigits;
  final bool isDebitAndSavings;

  // Credit card / loan fields
  final double currentBalance;
  final double creditLimit;
  final double minimumPayment;
  final double? minimumPlusInstallmentsPayment;
  final bool minimumPaymentPredicted;
  final double noInterestPayment;
  final bool noInterestPaymentPredicted;
  final double recommendedPayment;
  final String recommendationReason;
  final double annualInterestRate;
  final bool annualInterestRateDetected;
  final int paymentDueDay;
  final bool paymentDueDayDetected;
  final DateTime? statementDueDate;
  final DateTime? statementPeriodEnd;
  final double? detectedCashback;

  // Revolut / debit + daily savings statement fields
  final double? debitFinalBalance;
  final double? savingsFinalBalance;
  final double? savingsAnnualRate;
  final double? savingsPeriodInterest;
  final String? statementPeriodLabel;

  final List<DetectedAccountSnapshot> detectedAccounts;
  final List<DetectedStatementMovement> detectedMovements;
  final List<DetectedInstallmentPlan> detectedInstallments;

  const StatementAnalysisResult({
    required this.bankName,
    this.lastFourDigits,
    this.isDebitAndSavings = false,
    required this.currentBalance,
    required this.creditLimit,
    required this.minimumPayment,
    this.minimumPlusInstallmentsPayment,
    required this.minimumPaymentPredicted,
    required this.noInterestPayment,
    required this.noInterestPaymentPredicted,
    required this.recommendedPayment,
    required this.recommendationReason,
    required this.annualInterestRate,
    this.annualInterestRateDetected = false,
    required this.paymentDueDay,
    this.paymentDueDayDetected = false,
    this.statementDueDate,
    this.statementPeriodEnd,
    this.detectedCashback,
    this.debitFinalBalance,
    this.savingsFinalBalance,
    this.savingsAnnualRate,
    this.savingsPeriodInterest,
    this.statementPeriodLabel,
    this.detectedAccounts = const [],
    required this.detectedMovements,
    this.detectedInstallments = const [],
  });

  bool get isMultiAccount => detectedAccounts.isNotEmpty;

  /// True if the statement's payment due date (or period end) is already in the past.
  bool get isHistorical {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (statementDueDate != null) {
      return statementDueDate!.isBefore(today);
    }
    if (statementPeriodEnd != null) {
      return statementPeriodEnd!.isBefore(
        today.subtract(const Duration(days: 20)),
      );
    }
    return false;
  }
}

/// 100% local bank statement analyzer (PDF, TXT, CSV) for Mexican banks & fintechs:
/// RappiCard/Banorte, DiDi Card, Revolut México (debit + Rendimientos Diarios),
/// Plata Card, Nu México, BBVA, Banamex, Santander, etc.
class StatementAnalyzer {
  static Future<StatementAnalysisResult> analyzeFile(String filePath) async {
    final file = File(filePath);
    final lower = filePath.toLowerCase();
    String text;

    if (lower.endsWith('.pdf')) {
      final bytes = await file.readAsBytes();
      final document = PdfDocument(inputBytes: bytes);
      try {
        final totalPages = document.pages.count;
        if (totalPages == 0) {
          return analyzeText('');
        }

        // Fast path for large multi-month PDFs (e.g. 100+ page Revolut history):
        // grab first page + last month's summary pages so parsing stays instant on mobile.
        if (totalPages > 15) {
          final extractor = PdfTextExtractor(document);
          final firstPage = extractor.extractText(
            startPageIndex: 0,
            endPageIndex: 0,
          );
          if (firstPage.toLowerCase().contains('revolut')) {
            final collected = <String>[];
            for (var p = totalPages - 1; p >= 0; p--) {
              final pageText = extractor.extractText(
                startPageIndex: p,
                endPageIndex: p,
              );
              collected.insert(0, pageText);
              if (pageText.contains('Resumen del saldo')) break;
            }
            text = collected.isNotEmpty ? collected.join('\n') : firstPage;
          } else {
            final endIdx = min(totalPages - 1, 9);
            text = extractor.extractText(
              startPageIndex: 0,
              endPageIndex: endIdx,
            );
          }
        } else {
          text = PdfTextExtractor(document).extractText();
        }
      } finally {
        document.dispose();
      }
    } else {
      final bytes = await file.readAsBytes();
      text = utf8.decode(bytes, allowMalformed: true);
    }

    return analyzeText(text);
  }

  static StatementAnalysisResult analyzeText(String rawText) {
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final bankName = _detectBank(normalized);

    // Special handling for Revolut México Debit + Rendimientos Diarios PDF statements
    if (bankName == 'Revolut' &&
        (normalized.contains('Resumen del saldo') ||
            normalized.contains('Rendimientos Diarios'))) {
      return _parseRevolutStatement(normalized);
    }

    // Revolut México mobile app screenshots (Personal MXN, Savings pockets, or RevPoints)
    if (bankName == 'Revolut' &&
        (normalized.toLowerCase().contains('instant access savings') ||
            normalized.toLowerCase().contains('interés pagado') ||
            normalized.toLowerCase().contains('interes pagado') ||
            normalized.toLowerCase().contains('sent from revolut') ||
            normalized.toLowerCase().contains('saldo actual') ||
            normalized.toLowerCase().contains('revpoints') ||
            normalized.toLowerCase().contains('puntos / \$100') ||
            normalized.toLowerCase().contains('obtenido este mes'))) {
      return _parseRevolutScreenshot(normalized);
    }

    // Personal loan / credit detail screenshots (DiDi Préstamos, Kueski, Mercado Crédito, etc.)
    final loanRes = _tryAnalyzeLoanScreenshot(normalized);
    if (loanRes != null) return loanRes;

    // Multi-account fintech / investment PDFs (Cuenta Nu + Cajitas, Cetesdirecto,
    // Mercado Pago Cuenta Digital + Reservas, Klar / Stori Cuenta+ / Hey Banco)
    final multiRes = _tryAnalyzeMultiAccountFintechStatement(
      normalized,
      bankName,
    );
    if (multiRes != null) return multiRes;

    final lastFour = _extractLastFour(normalized);

    final balance =
        _extractCurrencyFlexible(normalized, [
          r'saldo\s+deudor\s+total',
          r'deuda\s+total',
          r'saldo\s+total\s+del\s+periodo',
          r'saldo\s+al\s+corte',
          r'saldo\s+actual',
          r'adeudo\s+total',
          r'saldo\s+total',
          r'nuevo\s+saldo',
          r'total\s+a\s+pagar',
        ], allowZeroAfter: false) ??
        0.0;

    final creditLimit =
        _extractCurrencyFlexible(normalized, [
          r'l[ií]mite\s+de\s+cr[eé]dito(?!\s+exclusivo)',
          r'l[ií]mite\s+fijo',
          r'l[ií]nea\s+de\s+cr[eé]dito',
        ], allowZeroAfter: false) ??
        0.0;

    final detectedMinPlusInstallments = _extractCurrencyFlexible(normalized, [
      r'pago\s+m[ií]nimo\s*\+\s*compras\s+y\s+cargos\s+diferidos\s+a\s+meses',
      r'pago\s+m[ií]nimo\s*\+\s*meses',
    ]);

    final detectedMin = _extractCurrencyFlexible(normalized, [
      r'pago\s+m[ií]nimo(?!\s*\+)(?:\s+a\s+pagar)?',
      r'm[ií]nimo\s+a\s+pagar',
      r'pago\s+minimo(?!\s*\+)',
    ]);

    final detectedNoInterest = _extractCurrencyFlexible(normalized, [
      r'pago\s+para\s+no\s+[\s\n]*generar\s+intereses',
      r'para\s+no\s+[\s\n]*generar\s+intereses',
      r'pago\s+de\s+contado',
      r'pago\s+total\s+del\s+periodo',
    ]);

    final rawDetectedCat = _extractPercentAfterLabel(normalized, [
      r'cat\s+promedio',
      r'\bcat\b',
      r'tasa\s+de\s+inter[eé]s\s+anual\s+ordinaria',
      r'tasa\s+de\s+inter[eé]s\s+anual',
      r'tasa\s+anual\s+ordinaria',
    ]);
    final detectedCat = rawDetectedCat ?? 60.0;

    final dueDate = _extractFullDueDate(normalized);
    final rawDueDay = dueDate?.day ?? _extractDueDay(normalized);
    final dueDay = rawDueDay ?? 15;
    final cashback = _extractCashback(normalized);
    final movements = _extractMovements(normalized);
    final installments = _extractInstallmentPlans(normalized);

    final hasStatementSummaryLabels = RegExp(
      r'saldo\s+(?:deudor|al\s+corte|actual|total)|deuda\s+total|pago\s+m[ií]nimo|pago\s+para\s+no',
      caseSensitive: false,
    ).hasMatch(normalized);

    final effectiveBalance = balance > 0
        ? balance
        : (detectedNoInterest ??
              (hasStatementSummaryLabels
                  ? movements
                        .where((m) => !m.isPaymentOrRefund)
                        .fold<double>(0.0, (sum, m) => sum + m.amount)
                  : 0.0));

    final bool minPredicted = detectedMin == null;
    final double minimumPayment =
        detectedMin ??
        (effectiveBalance > 0
            ? min(effectiveBalance, max(200.0, effectiveBalance * 0.05))
            : 0.0);

    final bool noIntPredicted = detectedNoInterest == null;
    final double noInterestPayment = detectedNoInterest ?? effectiveBalance;

    final double recommendedPayment;
    final String reason;
    if (!noIntPredicted && noInterestPayment == 0.0) {
      recommendedPayment = 0.0;
      reason = '¡Tu pago del periodo actual ya está cubierto (\$0.00 para no generar intereses)! El saldo restante corresponde a MSI o compras posteriores al corte.';
    } else if (noInterestPayment > 0) {
      recommendedPayment = noInterestPayment;
      final monthlyRate = (detectedCat / 100.0) / 12.0;
      final avoidedInterest =
          max(0.0, noInterestPayment - minimumPayment) * monthlyRate;
      final msiNote =
          detectedMinPlusInstallments != null &&
              detectedMinPlusInstallments > minimumPayment
          ? ' Si no puedes cubrir el total, abona al menos \$${detectedMinPlusInstallments.toStringAsFixed(2)} (mínimo + meses) para no generar intereses sobre tus compras a MSI.'
          : '';
      reason =
          'Recomendamos cubrir el pago para no generar intereses (\$${noInterestPayment.toStringAsFixed(2)}) '
          'para evitar aprox. \$${avoidedInterest.toStringAsFixed(2)} en intereses este mes (CAT ~${detectedCat.toStringAsFixed(1)}%).$msiNote';
    } else if (effectiveBalance > 0) {
      recommendedPayment = min(
        effectiveBalance,
        max(minimumPayment * 2.0, effectiveBalance * 0.25),
      );
      reason = 'Abono sugerido superior al mínimo para reducir el capital más rápido y pagar menos intereses.';
    } else {
      recommendedPayment = 0.0;
      reason = 'No se detectó saldo adeudado en el documento.';
    }

    return StatementAnalysisResult(
      bankName: bankName,
      lastFourDigits: lastFour,
      currentBalance: effectiveBalance,
      creditLimit: creditLimit,
      minimumPayment: minimumPayment,
      minimumPlusInstallmentsPayment: detectedMinPlusInstallments,
      minimumPaymentPredicted: minPredicted,
      noInterestPayment: noInterestPayment,
      noInterestPaymentPredicted: noIntPredicted,
      recommendedPayment: recommendedPayment,
      recommendationReason: reason,
      annualInterestRate: detectedCat,
      annualInterestRateDetected: rawDetectedCat != null,
      paymentDueDay: dueDay,
      paymentDueDayDetected: rawDueDay != null,
      statementDueDate: dueDate,
      detectedCashback: cashback,
      detectedMovements: movements,
      detectedInstallments: installments,
    );
  }

  static StatementAnalysisResult? _tryAnalyzeLoanScreenshot(String text) {
    final lower = text.toLowerCase();
    final isLoanDetail =
        lower.contains('detalles del crédito') ||
        lower.contains('detalles del credito') ||
        lower.contains('monto del crédito') ||
        lower.contains('monto del credito') ||
        (lower.contains('monto pendiente total') &&
            lower.contains('monto total pagado')) ||
        (lower.contains('periodos totales') &&
            lower.contains('periodo de pago'));
    if (!isLoanDetail) return null;

    // Identify loan provider (note: "Cuenta receptora: Mercado Pago" is where the money was deposited,
    // while ID de solicitud "DD000000..." indicates DiDi Préstamos).
    String lender = 'Préstamo Personal';
    if (RegExp(r'\bdd0\d{5,}', caseSensitive: false).hasMatch(text) ||
        lower.contains('didi préstamo') ||
        lower.contains('didi prestamo') ||
        lower.contains('didi finanzas')) {
      lender = 'DiDi Préstamos';
    } else if (lower.contains('kueski')) {
      lender = 'Kueski';
    } else if (lower.contains('baubap')) {
      lender = 'Baubap';
    } else if (lower.contains('tala')) {
      lender = 'Tala';
    } else if (lower.contains('yo te presto')) {
      lender = 'YoTePresto';
    } else if (lower.contains('mercado crédito') ||
        lower.contains('mercado credito')) {
      lender = 'Mercado Crédito';
    }

    final loanPrincipal =
        _extractCurrencyFlexible(text, [
          r'monto\s+del\s+cr[eé]dito',
          r'capital\s+solicitado',
        ], allowZeroAfter: false) ??
        0.0;
    final totalContractAmount =
        _extractCurrencyFlexible(text, [
          r'monto\s+pendiente\s+de\s+pago',
          r'total\s+a\s+pagar',
        ], allowZeroAfter: false) ??
        loanPrincipal;
    final remainingTotal = _extractCurrencyFlexible(text, [
      r'monto\s+pendiente\s+total',
      r'saldo\s+pendiente',
    ], allowZeroAfter: true);
    final totalPaid = _extractCurrencyFlexible(text, [
      r'monto\s+total\s+pagado',
    ], allowZeroAfter: true);

    final effectiveRemaining =
        remainingTotal ??
        ((totalPaid != null && totalContractAmount > totalPaid)
            ? (totalContractAmount - totalPaid)
            : totalContractAmount);

    final periodsMatch = RegExp(
      r'periodos?\s+totales[\s|:=]*(\d{1,3})',
      caseSensitive: false,
    ).firstMatch(text);
    final totalPeriods = periodsMatch != null
        ? (int.tryParse(periodsMatch.group(1)!) ?? 12)
        : 12;

    final isBiweekly =
        lower.contains('biweekly') || lower.contains('quincenal');
    final isWeekly =
        lower.contains('weekly') && !isBiweekly || lower.contains('semanal');

    final perPeriodPayment = totalPeriods > 0 && totalContractAmount > 0
        ? totalContractAmount / totalPeriods
        : (effectiveRemaining > 0 ? effectiveRemaining / 4 : 0.0);

    int paidPeriods = 0;
    if (totalPaid != null && perPeriodPayment > 0) {
      paidPeriods = (totalPaid / perPeriodPayment).round().clamp(
        0,
        totalPeriods,
      );
    } else if (remainingTotal != null &&
        totalContractAmount > 0 &&
        perPeriodPayment > 0) {
      paidPeriods = ((totalContractAmount - remainingTotal) / perPeriodPayment)
          .round()
          .clamp(0, totalPeriods);
    }

    final rawCatVal =
        _extractPercentAfterLabel(text, [r'cat\s*\([^)]*\)', r'\bcat\b']) ??
        _extractPercentAfterLabel(text, [r'inter[eé]s\s+mensual']);
    final catVal = rawCatVal ?? 60.0;

    final freqLabel = isBiweekly
        ? 'quincenal'
        : (isWeekly ? 'semanal' : 'mensual');
    final monthlyEquiv = isBiweekly
        ? perPeriodPayment * 2
        : (isWeekly ? perPeriodPayment * 4.33 : perPeriodPayment);

    final plan = DetectedInstallmentPlan(
      name: '$lender ($freqLabel)',
      originalAmount: totalContractAmount > 0
          ? totalContractAmount
          : loanPrincipal,
      remainingBalance: effectiveRemaining,
      monthlyPayment: double.parse(perPeriodPayment.toStringAsFixed(2)),
      paidInstallments: paidPeriods,
      totalInstallments: totalPeriods,
      interestRate: catVal,
    );

    return StatementAnalysisResult(
      bankName: lender,
      currentBalance: effectiveRemaining,
      creditLimit: loanPrincipal > 0 ? loanPrincipal : totalContractAmount,
      minimumPayment: double.parse(perPeriodPayment.toStringAsFixed(2)),
      minimumPaymentPredicted: false,
      noInterestPayment: effectiveRemaining,
      noInterestPaymentPredicted: false,
      recommendedPayment: double.parse(monthlyEquiv.toStringAsFixed(2)),
      recommendationReason:
          'Préstamo $lender detectado: saldo pendiente \$${effectiveRemaining.toStringAsFixed(2)} ($paidPeriods de $totalPeriods pagos ${freqLabel}es, ~\$${perPeriodPayment.toStringAsFixed(2)}/$freqLabel, CAT ${catVal.toStringAsFixed(1)}%).',
      annualInterestRate: catVal,
      annualInterestRateDetected: rawCatVal != null,
      paymentDueDay: 15,
      paymentDueDayDetected: false,
      detectedMovements: const [],
      detectedInstallments: [plan],
    );
  }

  static StatementAnalysisResult _parseRevolutScreenshot(String rawText) {
    // Fix OCR split decimals like "$3,444 .64" or "$4 .82"
    final text = rawText.replaceAllMapped(
      RegExp(r'(\d)\s+\.(\d{2})\b'),
      (m) => '${m.group(1)}.${m.group(2)}',
    );
    final lower = text.toLowerCase();

    // 1. Revolut RevPoints screen (e.g. "Premium / 385 / 6 puntos / $100 gastados / Mejorar plan")
    final isRevPointsScreen =
        (lower.contains('revpoints') ||
            lower.contains('mejorar plan') ||
            lower.contains('canjear') ||
            lower.contains('gana revpoints') ||
            lower.contains('mejora tu plan')) &&
        (lower.contains('puntos / \$100') ||
            lower.contains('puntos/\$100') ||
            lower.contains('por cada \$100') ||
            lower.contains('devolución de puntos') ||
            lower.contains('salas vip'));
    if (isRevPointsScreen) {
      final planMatch = RegExp(
        r'\b(Standard|Est[aá]ndar|Plus|Premium|Metal|Ultra)\b',
        caseSensitive: false,
      ).firstMatch(text);
      final rawPlanName = planMatch?.group(1);
      final planName =
          rawPlanName != null && rawPlanName.toLowerCase().startsWith('est')
          ? 'Standard'
          : rawPlanName;

      // Prefer explicit Debit rate when screenshot shows both Debit and Credit (e.g. Plan Details)
      final debitRateMatch = RegExp(
        r'tarjetas?\s+de\s+d[eé]bito[\s\S]{0,60}?(\d{1,2}(?:\.\d{1,2})?)\s*puntos?\s*(?:/|por\s+cada)\s*\$?\s*100',
        caseSensitive: false,
      ).firstMatch(text);
      final genericRateMatch = RegExp(
        r'(\d{1,2}(?:\.\d{1,2})?)\s*puntos?\s*/\s*\$?\s*100',
        caseSensitive: false,
      ).firstMatch(text);

      final planObj = planName != null
          ? CashbackPresets.revolutPlans
                .where((p) => p.name.toLowerCase() == planName.toLowerCase())
                .firstOrNull
          : null;

      final ptsRate = debitRateMatch != null
          ? double.tryParse(debitRateMatch.group(1)!)
          : (planObj != null
                ? planObj.debitPointsPer100Mxn
                : (genericRateMatch != null
                      ? double.tryParse(genericRateMatch.group(1)!)
                      : null));

      double? pointsBalance;
      final beforeRatePts = RegExp(
        r'\b([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\s*[\n\r\s|]{0,18}\d{1,2}(?:\.\d{1,2})?\s*puntos?\s*/\s*\$?\s*100',
        caseSensitive: false,
      ).firstMatch(text);
      if (beforeRatePts != null) {
        pointsBalance = double.tryParse(
          beforeRatePts.group(1)!.replaceAll(',', ''),
        );
      }
      if (pointsBalance == null && planMatch != null) {
        final afterPlan = text.substring(planMatch.end);
        // Skip trial dates like "13 ene" and pick standalone point count (e.g. "385")
        final numMatch = RegExp(
          r'(?<!\d)(?!\d{1,2}\s+(?:ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic)\b)([0-9]{1,3}(?:,[0-9]{3})+|[0-9]{2,6})(?!\s*%)',
          caseSensitive: false,
        ).firstMatch(afterPlan);
        if (numMatch != null) {
          pointsBalance = double.tryParse(
            numMatch.group(1)!.replaceAll(',', ''),
          );
        }
      }

      final snapshot = DetectedAccountSnapshot(
        key: 'revolut_debit',
        suggestedName: 'Revolut MXN',
        institution: 'Revolut',
        suggestedType: AccountType.debit,
        balance: 0.0, // Keep existing balance intact; update RevPoints only
        defaultColorHex: 0xFF0F766E,
        detectedRewardType: RewardType.points,
        detectedRewardsBalance: pointsBalance ?? 0.0,
        detectedRewardRate: ptsRate ?? 1.0,
      );

      return StatementAnalysisResult(
        bankName: 'Revolut',
        isDebitAndSavings: true,
        currentBalance: 0.0,
        creditLimit: 0,
        minimumPayment: 0,
        minimumPaymentPredicted: false,
        noInterestPayment: 0,
        noInterestPaymentPredicted: false,
        recommendedPayment: 0,
        recommendationReason:
            'Captura de RevPoints detectada${planName != null ? ' (Plan $planName)' : ''}: ${(pointsBalance ?? 0).toStringAsFixed(0)} RevPoints${ptsRate != null ? ' • ${ptsRate.toStringAsFixed(ptsRate % 1 == 0 ? 0 : 1)} pts/\$100' : ''}.',
        annualInterestRate: 0.0,
        paymentDueDay: 1,
        detectedAccounts: [snapshot],
        detectedMovements: const [],
      );
    }

    // 2. Extract explicit annual interest rate if visible (e.g. "15.00% anual")
    final rateMatch = RegExp(
      r'(\d{1,2}(?:\.\d{1,2})?)\s*%\s*anual',
      caseSensitive: false,
    ).firstMatch(text);
    final detectedRate = rateMatch != null
        ? (double.tryParse(rateMatch.group(1)!) ?? 13.0)
        : 13.0;

    double balance =
        _extractCurrencyFlexible(text, [
          r'saldo\s+actual',
          r'saldo\s+disponible',
        ], allowZeroAfter: true) ??
        0.0;

    // Extract custom pocket/savings title sitting right above the hero balance (e.g. "Debts", "Instant Access Savings")
    String? detectedPocketName;
    final namedPocketMatch = RegExp(
      r'([A-Za-zÁÉÍÓÚÑáéíóúñ][A-Za-zÁÉÍÓÚÑáéíóúñ0-9 ]{1,28})\s*[\n\r|]+\s*\$\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})\s*[\n\r\s|]{0,20}(?:\d{1,2}(?:\.\d{1,2})?\s*%\s*anual|saldos)',
      caseSensitive: false,
    ).firstMatch(text);
    if (namedPocketMatch != null) {
      final candidateName = namedPocketMatch.group(1)!.trim();
      final candLow = candidateName.toLowerCase();
      if (candLow != 'buscar' &&
          candLow != 'saldos' &&
          !candLow.contains('revolut') &&
          !candLow.contains('personal')) {
        detectedPocketName = candidateName;
      }
      if (balance <= 0) {
        balance =
            double.tryParse(namedPocketMatch.group(2)!.replaceAll(',', '')) ??
            0.0;
      }
    }

    if (balance <= 0) {
      final afterHeader = RegExp(
        r'(?:instant\s+access\s+savings|personal\s*(?:mxn)?)\s*[\n\r\s|]{0,12}\$?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})',
        caseSensitive: false,
      ).firstMatch(text);
      if (afterHeader != null) {
        balance =
            double.tryParse(afterHeader.group(1)!.replaceAll(',', '')) ?? 0.0;
      }
    }
    if (balance <= 0) {
      final beforeRateOrSaldos = RegExp(
        r'(?<![+-])\$\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})\s*[\n\r\s|]{0,20}(?:\d{1,2}(?:\.\d{1,2})?\s*%\s*anual|saldos|a[ñn]adir\s+dinero)',
        caseSensitive: false,
      ).firstMatch(text);
      if (beforeRateOrSaldos != null) {
        balance =
            double.tryParse(beforeRateOrSaldos.group(1)!.replaceAll(',', '')) ??
            0.0;
      }
    }

    final movements = _extractMovements(text);

    // Determine whether this screenshot is from a Savings/Yield pocket or Personal MXN checking
    final hasInterestPaid =
        lower.contains('interés pagado') || lower.contains('interes pagado');
    final hasSavingsHeader =
        rateMatch != null ||
        lower.contains('obtenido este mes') ||
        lower.contains('progreso este mes');
    final hasSavingsInflow = movements.any((m) {
      final t = m.title.toLowerCase();
      final pIdx = t.indexOf('personal');
      final sIdx = t.indexOf('instant access');
      return pIdx >= 0 && sIdx > pIdx && m.isPaymentOrRefund;
    });
    final hasSavingsOutflow = movements.any((m) {
      final t = m.title.toLowerCase();
      final pIdx = t.indexOf('personal');
      final sIdx = t.indexOf('instant access');
      return sIdx >= 0 && pIdx > sIdx && !m.isPaymentOrRefund;
    });
    final isSavingsAccount =
        hasInterestPaid ||
        hasSavingsHeader ||
        hasSavingsInflow ||
        hasSavingsOutflow;

    final isCustomPocket =
        detectedPocketName != null &&
        !detectedPocketName.toLowerCase().contains('instant access');
    final pocketSlug = isCustomPocket
        ? detectedPocketName.toLowerCase().replaceAll(
            RegExp(r'[^a-z0-9]+'),
            '_',
          )
        : '';

    final snapshot = isSavingsAccount
        ? DetectedAccountSnapshot(
            key: isCustomPocket
                ? 'revolut_savings_$pocketSlug'
                : 'revolut_savings',
            suggestedName: isCustomPocket
                ? 'Revolut • $detectedPocketName'
                : 'Revolut Rendimientos Diarios',
            institution: 'Revolut',
            suggestedType: AccountType.revolutSavings,
            balance: balance,
            annualInterestRate: detectedRate,
            defaultColorHex: 0xFF059669,
          )
        : DetectedAccountSnapshot(
            key: 'revolut_debit',
            suggestedName: 'Revolut MXN',
            institution: 'Revolut',
            suggestedType: AccountType.debit,
            balance: balance,
            defaultColorHex: 0xFF0F172A,
          );

    return StatementAnalysisResult(
      bankName: 'Revolut',
      isDebitAndSavings: true,
      currentBalance: balance,
      creditLimit: 0,
      minimumPayment: 0,
      minimumPaymentPredicted: false,
      noInterestPayment: 0,
      noInterestPaymentPredicted: false,
      recommendedPayment: 0,
      recommendationReason: isSavingsAccount
          ? 'Captura de ${snapshot.suggestedName} detectada (Saldo \$${balance.toStringAsFixed(2)}, ${detectedRate.toStringAsFixed(2)}% anual, ${movements.length} movimientos).'
          : 'Captura de Revolut MXN (Débito) detectada (Saldo \$${balance.toStringAsFixed(2)}, ${movements.length} movimientos).',
      annualInterestRate: isSavingsAccount ? detectedRate : 0.0,
      paymentDueDay: 1,
      detectedAccounts: [snapshot],
      detectedMovements: movements,
    );
  }

  static StatementAnalysisResult _parseRevolutStatement(String text) {
    // Take the LAST occurrence of "Resumen del saldo" & "Resumen de ganancias"
    final periodMatches = RegExp(
      r'Desde\s+[^\n]+hasta\s+[^\n]+',
      caseSensitive: false,
    ).allMatches(text).toList();
    final periodLabel = periodMatches.isNotEmpty
        ? periodMatches.last.group(0)!.trim()
        : null;

    double debitBalance = 0.0;
    double savingsBalance = 0.0;
    double savingsRate = 13.0;
    double savingsInterest = 0.0;

    final debitRowRegex = RegExp(
      r'Cuenta\s+en\s+pesos\s+mexicanos\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})',
      caseSensitive: false,
    );
    final debitMatches = debitRowRegex.allMatches(text).toList();
    if (debitMatches.isNotEmpty) {
      debitBalance =
          double.tryParse(debitMatches.last.group(4)!.replaceAll(',', '')) ??
          0.0;
    }

    final savingsRowRegex = RegExp(
      r'Rendimientos\s+Diarios\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})\s+\$([0-9,]+\.\d{2})',
      caseSensitive: false,
    );
    final savingsMatches = savingsRowRegex.allMatches(text).toList();
    if (savingsMatches.isNotEmpty) {
      savingsBalance =
          double.tryParse(savingsMatches.last.group(4)!.replaceAll(',', '')) ??
          0.0;
    }

    final earningsRegex = RegExp(
      r'Rendimientos\s+Diarios\s+([0-9]{1,2}(?:\.\d{1,2})?)\s+\$([0-9,]+\.\d{2})',
      caseSensitive: false,
    );
    final earningMatches = earningsRegex.allMatches(text).toList();
    if (earningMatches.isNotEmpty) {
      savingsRate = double.tryParse(earningMatches.last.group(1)!) ?? 13.0;
      savingsInterest =
          double.tryParse(earningMatches.last.group(2)!.replaceAll(',', '')) ??
          0.0;
    }

    final last4 = RegExp(r'Tarjeta:\s*\d+\*+(\d{4})')
        .firstMatch(text)
        ?.group(1);
    DateTime? periodEnd;
    if (periodLabel != null) {
      final endMatch = RegExp(
        r'hasta\s+(\d{1,2})\s+de\s+([a-zA-Z]+)\s+de\s+(20\d{2})',
        caseSensitive: false,
      ).firstMatch(periodLabel);
      if (endMatch != null) {
        final d = int.tryParse(endMatch.group(1)!);
        final m = _parseSpanishMonth(endMatch.group(2)!);
        final y = int.tryParse(endMatch.group(3)!);
        if (d != null && m != null && y != null) {
          periodEnd = DateTime(y, m, d);
        }
      }
    }

    final revolutMovements = _extractRevolutMovements(text);

    // Detect all named savings pockets from "Interés neto pagado a <PocketName> del ..." rows
    // (Revolut's page-1 summary merges all pockets under "Rendimientos Diarios", while pages 7+
    // list each pocket's individual interest payouts, e.g. "Instant Access Savings" and "Debts").
    final pocketInterests = <String, double>{};
    final pocketCanonicalNames = <String, String>{};
    final pocketRe = RegExp(
      r'Inter[eé]s\s+neto\s+pagado\s+a\s+([^\n\r]+?)\s+del\s+\d{1,2}\s+[a-zA-Z]{3,9}\s*(?:\r?\n\s*)?20\d{2}[\s\S]{0,24}?\$([0-9,]+(?:\.[0-9]{2})?)',
      caseSensitive: false,
    );
    for (final m in pocketRe.allMatches(text)) {
      final rawName = m.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
      final amt = double.tryParse(m.group(2)!.replaceAll(',', '')) ?? 0.0;
      if (rawName.length < 2 || rawName.length > 48) continue;
      final normKey = rawName.toLowerCase();
      pocketCanonicalNames.putIfAbsent(normKey, () => rawName);
      pocketInterests[normKey] = (pocketInterests[normKey] ?? 0.0) + amt;
    }

    // Identify additional named pockets beyond the default "Instant Access Savings" / "Rendimientos Diarios"
    final extraPockets = <({String key, String name, double interest})>[];
    for (final entry in pocketCanonicalNames.entries) {
      final low = entry.key;
      if (low.contains('instant access') ||
          low.contains('rendimientos diarios')) {
        continue;
      }
      final slug = low
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_|_$'), '');
      if (slug.isEmpty) continue;
      extraPockets.add((
        key: 'revolut_savings_$slug',
        name: 'Revolut • ${entry.value}',
        interest: double.parse(
          (pocketInterests[low] ?? 0.0).toStringAsFixed(2),
        ),
      ));
    }

    final mainPocketInterest =
        pocketInterests['instant access savings'] ??
        pocketInterests['rendimientos diarios'] ??
        savingsInterest;

    final revolutAccounts = <DetectedAccountSnapshot>[
      DetectedAccountSnapshot(
        key: 'revolut_debit',
        suggestedName: 'Revolut MXN',
        institution: 'Revolut',
        suggestedType: AccountType.debit,
        balance: debitBalance,
        lastFourDigits: last4,
        defaultColorHex: 0xFF0F766E,
      ),
      if (savingsBalance > 0 || savingsRate > 0)
        DetectedAccountSnapshot(
          key: 'revolut_savings',
          suggestedName: 'Revolut Rendimientos Diarios',
          institution: 'Revolut',
          suggestedType: AccountType.revolutSavings,
          balance: savingsBalance,
          annualInterestRate: savingsRate,
          periodInterest: double.parse(mainPocketInterest.toStringAsFixed(2)),
          defaultColorHex: 0xFF0F766E,
        ),
      for (final p in extraPockets)
        DetectedAccountSnapshot(
          key: p.key,
          suggestedName: p.name,
          institution: 'Revolut',
          suggestedType: AccountType.revolutSavings,
          balance: 0.0, // Revolut PDF consolidates total balance under Rendimientos Diarios; preserves existing pocket balance
          annualInterestRate: savingsRate,
          periodInterest: p.interest,
          defaultColorHex: 0xFF0F766E,
        ),
    ];

    final extraNames = extraPockets.map((p) => p.name).join(', ');
    final summaryNote = extraPockets.isEmpty
        ? 'Estado de cuenta Revolut detectado: elige abajo qué subcuentas actualizar (Débito MXN y/o Rendimientos Diarios al ${savingsRate.toStringAsFixed(2)}% anual).'
        : 'Estado de cuenta Revolut detectado con ${1 + extraPockets.length} apartados de ahorro (Rendimientos Diarios y $extraNames al ${savingsRate.toStringAsFixed(2)}% anual). El saldo individual de apartados extra se conserva si ya existe.';

    return StatementAnalysisResult(
      bankName: 'Revolut',
      lastFourDigits: last4,
      isDebitAndSavings: true,
      currentBalance: debitBalance + savingsBalance,
      creditLimit: 0,
      minimumPayment: 0,
      minimumPaymentPredicted: false,
      noInterestPayment: 0,
      noInterestPaymentPredicted: false,
      recommendedPayment: 0,
      recommendationReason: summaryNote,
      annualInterestRate: savingsRate,
      paymentDueDay: 1,
      statementPeriodEnd: periodEnd,
      debitFinalBalance: debitBalance,
      savingsFinalBalance: savingsBalance,
      savingsAnnualRate: savingsRate,
      savingsPeriodInterest: savingsInterest,
      statementPeriodLabel: periodLabel,
      detectedAccounts: revolutAccounts,
      detectedMovements: revolutMovements,
    );
  }

  /// Detects multi-account non-credit statements from Mexican fintechs & investments:
  /// - Cuenta Nu (Débito + Cajitas Nu)
  /// - Cetesdirecto (BONDDIA + CETES / UDIBONOS)
  /// - Mercado Pago (Cuenta Digital + Reservas/Rendimientos)
  /// - Klar / Stori Cuenta+ / Hey Banco (Cuenta a la vista + Inversión/Ahorro)
  static StatementAnalysisResult? _tryAnalyzeMultiAccountFintechStatement(
    String text,
    String bankName,
  ) {
    final lower = text.toLowerCase();

    // Never hijack a Credit Card statement
    final isCreditCard =
        lower.contains('pago para no generar intereses') ||
        lower.contains('pago mínimo') ||
        lower.contains('pago minimo') ||
        lower.contains('límite de crédito') ||
        lower.contains('limite de credito');
    if (isCreditCard) return null;

    final accounts = <DetectedAccountSnapshot>[];
    String resolvedBank = bankName;
    double? detectedRate;

    // 1. Cetesdirecto (BONDDIA + CETES / UDIBONOS)
    if (lower.contains('cetesdirecto') ||
        (lower.contains('bonddia') && lower.contains('cetes'))) {
      resolvedBank = 'Cetesdirecto';
      final bonddia = _extractCurrencyFlexible(text, [
        r'bonddia',
      ], allowZeroAfter: false);
      final cetes = _extractCurrencyFlexible(text, [
        r'\bcetes\b(?!directo)',
        r'udibonos',
        r'bonos',
      ], allowZeroAfter: false);
      detectedRate =
          _extractPercentAfterLabel(text, [
            r'tasa(?:\s+anual)?',
            r'rendimiento',
            r'gat\s+nominal',
          ]) ??
          10.0;
      if ((bonddia ?? 0) > 0) {
        accounts.add(
          DetectedAccountSnapshot(
            key: 'cetes_bonddia',
            suggestedName: 'Cetesdirecto BONDDIA',
            institution: 'Cetesdirecto',
            suggestedType: AccountType.savings,
            balance: bonddia!,
            annualInterestRate: detectedRate,
            defaultColorHex: 0xFF059669,
          ),
        );
      }
      if ((cetes ?? 0) > 0) {
        accounts.add(
          DetectedAccountSnapshot(
            key: 'cetes_plazo',
            suggestedName: 'Cetesdirecto CETES',
            institution: 'Cetesdirecto',
            suggestedType: AccountType.cetes,
            balance: cetes!,
            annualInterestRate: detectedRate,
            defaultColorHex: 0xFF059669,
          ),
        );
      }
    }
    // 2. Cuenta Nu (Débito + Cajitas Nu)
    else if (bankName == 'Nu México' &&
        (lower.contains('cuenta nu') || lower.contains('cajita'))) {
      final debitBal = _extractCurrencyFlexible(text, [
        r'saldo\s+disponible',
        r'saldo\s+en\s+cuenta\s+nu',
        r'saldo\s+final\s+disponible',
      ], allowZeroAfter: true);
      final cajitasBal = _extractCurrencyFlexible(text, [
        r'saldo\s+en\s+cajitas?',
        r'total\s+en\s+cajitas?',
        r'cajitas?\s+nu',
        r'cajitas?',
      ], allowZeroAfter: false);
      detectedRate =
          _extractPercentAfterLabel(text, [
            r'tasa\s+anual',
            r'gat\s+nominal',
            r'rendimiento\s+anual',
          ]) ??
          12.0;
      if (debitBal != null) {
        accounts.add(
          DetectedAccountSnapshot(
            key: 'nu_debit',
            suggestedName: 'Cuenta Nu (Débito)',
            institution: 'Nu México',
            suggestedType: AccountType.debit,
            balance: debitBal,
            defaultColorHex: 0xFF6E35E8,
          ),
        );
      }
      if ((cajitasBal ?? 0) > 0) {
        accounts.add(
          DetectedAccountSnapshot(
            key: 'nu_cajitas',
            suggestedName: 'Cajitas Nu',
            institution: 'Nu México',
            suggestedType: AccountType.savings,
            balance: cajitasBal!,
            annualInterestRate: detectedRate,
            defaultColorHex: 0xFF6E35E8,
          ),
        );
      }
    }
    // 3. Mercado Pago / Klar / Stori Cuenta+ / Hey Banco (Débito + Inversión/Reservas)
    else if ((bankName == 'Mercado Pago' ||
            bankName == 'Klar' ||
            bankName == 'Stori' ||
            bankName == 'Hey Banco') &&
        (lower.contains('reserva') ||
            lower.contains('inversión') ||
            lower.contains('inversion') ||
            lower.contains('cuenta+') ||
            lower.contains('ahorro'))) {
      final debitBal = _extractCurrencyFlexible(text, [
        r'saldo\s+disponible',
        r'dinero\s+disponible',
        r'saldo\s+a\s+la\s+vista',
        r'saldo\s+final',
      ], allowZeroAfter: true);
      final invBal = _extractCurrencyFlexible(text, [
        r'reservas?',
        r'saldo\s+en\s+inversi[oó]n',
        r'inversi[oó]n\s+a\s+plazo',
        r'cuenta\+',
        r'saldo\s+de\s+ahorro',
      ], allowZeroAfter: false);
      detectedRate =
          _extractPercentAfterLabel(text, [
            r'tasa\s+anual',
            r'gat\s+nominal',
            r'rendimiento',
          ]) ??
          12.0;
      if (debitBal != null && (invBal ?? 0) > 0) {
        accounts.add(
          DetectedAccountSnapshot(
            key: '${bankName.toLowerCase()}_debit',
            suggestedName: '$bankName Cuenta',
            institution: bankName,
            suggestedType: AccountType.debit,
            balance: debitBal,
            defaultColorHex: 0xFF7B9BFF,
          ),
        );
        accounts.add(
          DetectedAccountSnapshot(
            key: '${bankName.toLowerCase()}_savings',
            suggestedName: '$bankName Ahorro / Inversión',
            institution: bankName,
            suggestedType: AccountType.savings,
            balance: invBal!,
            annualInterestRate: detectedRate,
            defaultColorHex: 0xFF059669,
          ),
        );
      }
    }

    if (accounts.isEmpty) return null;

    final totalBal = accounts.fold<double>(0.0, (s, a) => s + a.balance);
    final movements = _extractMovements(text);

    return StatementAnalysisResult(
      bankName: resolvedBank,
      isDebitAndSavings: true,
      currentBalance: totalBal,
      creditLimit: 0,
      minimumPayment: 0,
      minimumPaymentPredicted: false,
      noInterestPayment: 0,
      noInterestPaymentPredicted: false,
      recommendedPayment: 0,
      recommendationReason:
          'Se detectaron ${accounts.length} subcuentas en tu estado de cuenta de $resolvedBank. Elige abajo cuáles actualizar.',
      annualInterestRate: detectedRate ?? 0.0,
      paymentDueDay: 1,
      detectedAccounts: accounts,
      detectedMovements: movements,
    );
  }

  static List<DetectedStatementMovement> _extractRevolutMovements(String text) {
    final results = <DetectedStatementMovement>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final dateRegex = RegExp(r'^(\d{1,2})\s+([a-zA-Z]{3})\s+(20\d{2})$');
    final moneyRegex = RegExp(
      r'^\$([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})$',
    );
    double? prevRunningBalance;
    var inReversedSection = false;

    for (var i = 0; i < lines.length; i++) {
      final lineLower = lines[i].toLowerCase();
      if (lineLower.startsWith('revertidas entre')) {
        inReversedSection = true;
        continue;
      }
      if (lineLower.startsWith('transacciones de ') ||
          lineLower.startsWith('transacciones de cuenta')) {
        inReversedSection = false;
        prevRunningBalance = null;
        continue;
      }
      if (inReversedSection) continue;

      final dm = dateRegex.firstMatch(lines[i]);
      if (dm == null) continue;
      final day = int.tryParse(dm.group(1)!);
      final month = _parseSpanishMonth(dm.group(2)!);
      final year = int.tryParse(dm.group(3)!);
      if (day == null || month == null || year == null) continue;

      final descParts = <String>[];
      var j = i + 1;
      while (j < lines.length &&
          !moneyRegex.hasMatch(lines[j]) &&
          !dateRegex.hasMatch(lines[j]) &&
          descParts.length < 3) {
        descParts.add(lines[j]);
        j++;
      }

      if (j < lines.length && moneyRegex.hasMatch(lines[j])) {
        final amt = double.tryParse(
          moneyRegex.firstMatch(lines[j])!.group(1)!.replaceAll(',', ''),
        );
        double? runningBal;
        var nextIdx = j + 1;
        if (nextIdx < lines.length && moneyRegex.hasMatch(lines[nextIdx])) {
          runningBal = double.tryParse(
            moneyRegex
                .firstMatch(lines[nextIdx])!
                .group(1)!
                .replaceAll(',', ''),
          );
          nextIdx++;
        }

        // Capture detail sub-lines right after balance:
        // "De Empresa Ejemplo S.A. de C.V., 00000..., INBURSA"
        // "A María Gómez Ruiz, 00000..."
        // "Concepto: Nomin2aQuinNov26JuanPerezG"
        String? counterparty;
        String? concepto;
        final extraDetails = <String>[];
        while (nextIdx < lines.length &&
            !dateRegex.hasMatch(lines[nextIdx]) &&
            !lines[nextIdx].toLowerCase().startsWith('estado de cuenta') &&
            !lines[nextIdx].toLowerCase().startsWith('revertidas entre') &&
            !lines[nextIdx].toLowerCase().startsWith('transacciones de') &&
            extraDetails.length < 5) {
          final sub = lines[nextIdx];
          final subLow = sub.toLowerCase();
          if (subLow.startsWith('de ') || subLow.startsWith('a ')) {
            final cleanName = sub.split(',').first.trim();
            if (cleanName.length >= 4 && !subLow.startsWith('a google')) {
              counterparty ??= cleanName;
            }
            extraDetails.add(sub);
          } else if (subLow.startsWith('concepto:')) {
            concepto = sub.substring('concepto:'.length).trim();
            extraDetails.add(sub);
          } else if (subLow.startsWith('tarjeta:') ||
              subLow.startsWith('tipo de cambio') ||
              subLow.endsWith('usd')) {
            extraDetails.add(sub);
          } else {
            break;
          }
          nextIdx++;
        }

        final rawDesc = descParts.join(' ').trim();
        if (amt != null && amt > 0 && rawDesc.isNotEmpty) {
          final lower = rawDesc.toLowerCase();
          bool isIncoming;
          if (prevRunningBalance != null && runningBal != null) {
            isIncoming = runningBal >= prevRunningBalance;
          } else {
            isIncoming =
                lower.contains('interés neto pagado') ||
                lower.contains('interes neto pagado') ||
                lower.contains('a rendimientos diarios') ||
                lower.contains('recibida') ||
                lower.contains('recibido') ||
                lower.contains('transferencia de') ||
                lower.contains('depósito');
          }
          if (runningBal != null) {
            prevRunningBalance = runningBal;
          }

          // Use actual sender/recipient as title for generic SPEI rows
          final displayTitle =
              (lower.startsWith('transferencia spei') && counterparty != null)
              ? counterparty
              : rawDesc;

          final noteParts = <String>[];
          if (concepto != null &&
              concepto.isNotEmpty &&
              concepto.toLowerCase() != 'enviada desde revolut') {
            noteParts.add('Concepto: $concepto');
          }
          if (counterparty != null && displayTitle != counterparty) {
            noteParts.add(counterparty);
          }
          if (lower.startsWith('transferencia spei')) {
            noteParts.add(rawDesc);
          }

          results.add(
            DetectedStatementMovement(
              title: displayTitle,
              amount: amt,
              date: DateTime(year, month, day),
              isPaymentOrRefund: isIncoming,
              notes: noteParts.join(' • '),
            ),
          );
          i = nextIdx - 1;
          if (results.length >= 1000) break;
        }
      }
    }
    return results;
  }

  static String _detectBank(String text) {
    final lower = text.toLowerCase();
    const orderedBanks = [
      MapEntry('rappicard', 'RappiCard'),
      MapEntry('revolut', 'Revolut'),
      MapEntry('revpoints', 'Revolut'),
      MapEntry('instant access savings', 'Revolut'),
      MapEntry('obtenido este mes', 'Revolut'),
      MapEntry('didi card', 'DiDi Card'),
      MapEntry('didi finanzas', 'DiDi Card'),
      MapEntry('regigold', 'DiDi Card'),
      MapEntry('plata card', 'Plata Card'),
      MapEntry('banco plata', 'Plata Card'),
      MapEntry('nu méxico', 'Nu México'),
      MapEntry('nu mexico', 'Nu México'),
      MapEntry('nubank', 'Nu México'),
      MapEntry('mercado pago', 'Mercado Pago'),
      MapEntry('hey banco', 'Hey Banco'),
      MapEntry('american express', 'Amex'),
      MapEntry('amex', 'Amex'),
      MapEntry('ualá', 'Ualá'),
      MapEntry('uala', 'Ualá'),
      MapEntry('openbank', 'Openbank'),
      MapEntry('stori', 'Stori'),
      MapEntry('klar', 'Klar'),
      MapEntry('bbva', 'BBVA'),
      MapEntry('citibanamex', 'Banamex'),
      MapEntry('banamex', 'Banamex'),
      MapEntry('santander', 'Santander'),
      MapEntry('banorte', 'Banorte'),
      MapEntry('hsbc', 'HSBC'),
      MapEntry('scotiabank', 'Scotiabank'),
      MapEntry('inbursa', 'Inbursa'),
    ];
    for (final entry in orderedBanks) {
      if (lower.contains(entry.key)) return entry.value;
    }
    return 'Tarjeta de Crédito';
  }

  static List<DetectedInstallmentPlan> _extractInstallmentPlans(String text) {
    final plans = <DetectedInstallmentPlan>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final installmentRegex = RegExp(
      r'^(\d{1,2})\s+de\s+(\d{1,2})$',
      caseSensitive: false,
    );
    final moneyRegex = RegExp(
      r'^(?:MXN\$|MX\$|\$)\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})$',
    );
    final pctRegex = RegExp(r'^([0-9]{1,3}(?:\.[0-9]{1,2})?)%$');

    for (var i = 0; i < lines.length; i++) {
      final instMatch = installmentRegex.firstMatch(lines[i]);
      if (instMatch == null) continue;

      final paid = int.parse(instMatch.group(1)!);
      final total = int.parse(instMatch.group(2)!);
      if (total <= 1 || paid > total) continue;

      double rate = 0.0;
      if (i + 1 < lines.length) {
        final pm = pctRegex.firstMatch(lines[i + 1]);
        if (pm != null) rate = double.tryParse(pm.group(1)!) ?? 0.0;
      }

      final amounts = <double>[];
      String? desc;
      for (var j = i - 1; j >= max(0, i - 8); j--) {
        final mm = moneyRegex.firstMatch(lines[j]);
        if (mm != null) {
          final val = double.tryParse(mm.group(1)!.replaceAll(',', ''));
          if (val != null) amounts.insert(0, val);
        } else if (!RegExp(r'^\d{4}-\d{2}').hasMatch(lines[j]) &&
            !RegExp(r'^\d{1,2}$').hasMatch(lines[j]) &&
            !lines[j].toLowerCase().startsWith('rfc:') &&
            lines[j].length >= 4) {
          desc = lines[j].split(';').first.trim();
          break;
        }
      }

      if (amounts.length >= 3 && desc != null) {
        plans.add(
          DetectedInstallmentPlan(
            name: desc,
            originalAmount: amounts.first,
            remainingBalance: amounts[1],
            monthlyPayment: amounts.last,
            paidInstallments: paid,
            totalInstallments: total,
            interestRate: rate,
          ),
        );
      }
    }
    return plans;
  }

  static String? _extractLastFour(String text) {
    final regex = RegExp(
      r'(?:n[uú]mero\s+de\s+tarjeta(?:\s+f[ií]sica|\s+digital)?|tarjeta|terminaci[oó]n)[\s:=]{0,20}(?:\*{4}[\s-]*){0,3}(\d{4})\b',
      caseSensitive: false,
    );
    return regex.firstMatch(text)?.group(1);
  }

  /// Extracts a currency amount (MXN$, MX$, MXN, or $) EITHER after a label
  /// (RappiCard/BBVA/Nu style) OR on the line immediately before the label (DiDi Card style).
  static double? _extractCurrencyFlexible(
    String text,
    List<String> labelPatterns, {
    bool allowZeroAfter = true,
  }) {
    const currencyPrefix = r'(?:MXN\$|MX\$|MXN|\$)';
    const numPattern =
        r'([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)';

    double? zeroFallback;
    // 1. Try amount AFTER label (allowing optional footnote number or OCR '|' separator)
    for (final label in labelPatterns) {
      final afterRegex = RegExp(
        '$label(?:[\\s:=|]*\\d{1,2})?[\\s:=|\\n]{0,25}$currencyPrefix\\s*$numPattern',
        caseSensitive: false,
      );
      final match = afterRegex.firstMatch(text);
      if (match != null) {
        final parsed = double.tryParse(match.group(1)!.replaceAll(',', ''));
        if (parsed != null && parsed > 0) return parsed;
        if (parsed == 0) {
          if (allowZeroAfter) return 0.0;
          zeroFallback = 0.0;
        }
      }
    }

    // 2. Try amount IMMEDIATELY BEFORE label (e.g. DiDi Card: "MXN$ 10,800.00\nLímite fijo:")
    for (final label in labelPatterns) {
      final beforeRegex = RegExp(
        '$currencyPrefix\\s*$numPattern\\s*\\n\\s*$label',
        caseSensitive: false,
      );
      final match = beforeRegex.firstMatch(text);
      if (match != null) {
        final parsed = double.tryParse(match.group(1)!.replaceAll(',', ''));
        if (parsed != null && parsed >= 0) return parsed;
      }
    }
    return zeroFallback;
  }

  static double? _extractPercentAfterLabel(
    String text,
    List<String> labelPatterns,
  ) {
    for (final label in labelPatterns) {
      final regex = RegExp(
        '$label(?:[\\s:=|\\n]*\\d{1,2}(?!\\d|%))?[\\s:=|\\n]{0,30}([0-9]{1,4}(?:\\.[0-9]{1,2})?)\\s*%',
        caseSensitive: false,
      );
      final match = regex.firstMatch(text);
      if (match != null) {
        final parsed = double.tryParse(match.group(1)!);
        if (parsed != null && parsed >= 1.0 && parsed < 1500) return parsed;
      }
    }
    // Plata Card table format: "Ordinarios\n$0.00\n28\n99.9%"
    final ordMatch = RegExp(
      r'Ordinarios[\s\n]+\$[0-9,.]+[\s\n]+\d{1,2}[\s\n]+([0-9]{1,3}(?:\.[0-9]{1,2})?)%',
      caseSensitive: false,
    ).firstMatch(text);
    if (ordMatch != null) {
      final parsed = double.tryParse(ordMatch.group(1)!);
      if (parsed != null && parsed >= 1.0 && parsed < 1500) return parsed;
    }
    return null;
  }

  static int? _parseSpanishMonth(String raw) {
    final m = raw.toLowerCase().replaceAll('.', '').trim();
    const map = {
      'ene': 1,
      'enero': 1,
      'jan': 1,
      'january': 1,
      '01': 1,
      '1': 1,
      'feb': 2,
      'febrero': 2,
      'february': 2,
      '02': 2,
      '2': 2,
      'mar': 3,
      'marzo': 3,
      'march': 3,
      '03': 3,
      '3': 3,
      'abr': 4,
      'abril': 4,
      'apr': 4,
      'april': 4,
      '04': 4,
      '4': 4,
      'may': 5,
      'mayo': 5,
      '05': 5,
      '5': 5,
      'jun': 6,
      'junio': 6,
      'june': 6,
      '06': 6,
      '6': 6,
      'jul': 7,
      'julio': 7,
      'july': 7,
      '07': 7,
      '7': 7,
      'ago': 8,
      'agosto': 8,
      'aug': 8,
      'august': 8,
      '08': 8,
      '8': 8,
      'sep': 9,
      'sept': 9,
      'septiembre': 9,
      'september': 9,
      '09': 9,
      '9': 9,
      'oct': 10,
      'octubre': 10,
      'october': 10,
      '10': 10,
      'nov': 11,
      'noviembre': 11,
      'november': 11,
      '11': 11,
      'dic': 12,
      'diciembre': 12,
      'dec': 12,
      'december': 12,
      '12': 12,
    };
    return map[m];
  }

  static DateTime? _validDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1) return null;
    final maxDay = DateTime(year, month + 1, 0).day;
    if (day > maxDay) return null;
    return DateTime(year, month, day);
  }

  static DateTime? _extractFullDueDate(String text) {
    // Handles:
    // "Fecha límite de pago\n1\nmiércoles, 30-dic-2026"
    // "Fecha límite de pago:\n18 DIC. 2026"
    // "Fecha límite de pago: 21/01/2027"
    final regex = RegExp(
      r'(?:fecha\s+l[ií]mite\s+de\s+pago|pague\s+antes\s+del|vence\s+el)(?:[\s:=]*\d{1,2}\s*\n)?[\s:=a-záéíóúñ,]{0,35}(\d{1,2})\s*(?:-|/|de\s+|\s+)([a-zA-Z]{3,10}\.?|\d{1,2})\s*(?:-|/|de\s+|\s+)(20\d{2})',
      caseSensitive: false,
    );
    final match = regex.firstMatch(text);
    if (match == null) return null;
    final day = int.tryParse(match.group(1)!);
    final month = _parseSpanishMonth(match.group(2)!);
    final year = int.tryParse(match.group(3)!);
    if (day != null && month != null && year != null) {
      return _validDate(year, month, day);
    }
    return null;
  }

  static int? _extractDueDay(String text) {
    // Matches:
    // "Fecha límite de pago\n1\nmiércoles, 30-dic-2026"
    // "Fecha límite de pago:\n18 DIC. 2026"
    // "Fecha límite de pago: 21 de enero"
    final regex = RegExp(
      r'(?:fecha\s+l[ií]mite\s+de\s+pago|pague\s+antes\s+del|vence\s+el)(?:[\s:=]*\d{1,2}\s*\n)?[\s:=a-záéíóúñ,]{0,35}(\d{1,2})\s*(?:-|/|de\s+|\s+)(ene|feb|mar|abr|may|jun|jul|ago|sep|oct|nov|dic|\d{1,2})',
      caseSensitive: false,
    );
    final match = regex.firstMatch(text);
    if (match != null) {
      final day = int.tryParse(match.group(1)!);
      final month = _parseSpanishMonth(match.group(2)!);
      if (day != null && month != null && day >= 1) {
        final maxDay = DateTime(2024, month + 1, 0).day;
        if (day <= maxDay) return day;
      }
    }
    return null;
  }

  static double? _extractCashback(String text) {
    final beforeLabel = RegExp(
      r'(?:MXN\$|MX\$|\$)\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})\s*\n\s*Saldo\s+final\s+de\s+[\s\n]*Cashback',
      caseSensitive: false,
    ).firstMatch(text);
    if (beforeLabel != null) {
      return double.tryParse(beforeLabel.group(1)!.replaceAll(',', ''));
    }
    return _extractCurrencyFlexible(text, [
      r'saldo\s+final\s+de\s+cashback',
      r'cashback\s+disponible',
      r'disponible\s+ahora',
      r'cashback\s+acumulado',
    ]);
  }

  static DateTime? _parseLooseDate(String line, DateTime fallback) {
    final lower = line.toLowerCase().trim();
    if (lower == 'hoy' || lower.startsWith('hoy |') || lower == 'today') {
      return DateTime(fallback.year, fallback.month, fallback.day);
    }
    if (lower == 'ayer' || lower.startsWith('ayer |') || lower == 'yesterday') {
      final y = fallback.subtract(const Duration(days: 1));
      return DateTime(y.year, y.month, y.day);
    }

    // "20 DIC. 2026", "12 Dec 2026 18:51", "22 dic 16:37", "13 nov 05:23"
    final dmy = RegExp(
      r'\b(\d{1,2})\s+([a-zA-Z]{3,10}\.?)(?:\s+(20\d{2}))?(?:\s+\d{1,2}:\d{2})?\b',
    ).firstMatch(line);
    if (dmy != null) {
      final day = int.tryParse(dmy.group(1)!);
      final month = _parseSpanishMonth(dmy.group(2)!);
      final hasExplicitYear = dmy.group(3) != null;
      final year = hasExplicitYear
          ? int.tryParse(dmy.group(3)!)
          : fallback.year;
      if (day != null &&
          month != null &&
          year != null &&
          day >= 1 &&
          day <= 31) {
        final maxDay = DateTime(year, month + 1, 0).day;
        if (day <= maxDay) {
          var cand = DateTime(year, month, day);
          if (!hasExplicitYear &&
              cand.isAfter(fallback.add(const Duration(days: 2)))) {
            final prevMax = DateTime(year - 1, month + 1, 0).day;
            cand = DateTime(year - 1, month, day.clamp(1, prevMax));
          }
          return cand;
        }
      }
    }

    // "December 14", "December 8", "November 17"
    final mdy = RegExp(r'\b([a-zA-Z]{3,10})\s+(\d{1,2})(?:,?\s+(20\d{2}))?\b')
        .firstMatch(line);
    if (mdy != null) {
      final month = _parseSpanishMonth(mdy.group(1)!);
      final day = int.tryParse(mdy.group(2)!);
      final hasExplicitYear = mdy.group(3) != null;
      final year = hasExplicitYear
          ? int.tryParse(mdy.group(3)!)
          : fallback.year;
      if (day != null &&
          month != null &&
          year != null &&
          day >= 1 &&
          day <= 31) {
        final maxDay = DateTime(year, month + 1, 0).day;
        if (day <= maxDay) {
          var cand = DateTime(year, month, day);
          if (!hasExplicitYear &&
              cand.isAfter(fallback.add(const Duration(days: 2)))) {
            final prevMax = DateTime(year - 1, month + 1, 0).day;
            cand = DateTime(year - 1, month, day.clamp(1, prevMax));
          }
          return cand;
        }
      }
    }
    return null;
  }

  /// Public wrapper around loose date parsing for tests and callers.
  static DateTime? parseLooseDate(String line, DateTime fallback) =>
      _parseLooseDate(line, fallback);

  static DateTime? _parseNumericDate(String raw, DateTime fallback) {
    final s = raw.trim();
    // yyyy-MM-dd or yyyy/MM/dd
    final iso = RegExp(r'^(\d{4})[/-](\d{1,2})[/-](\d{1,2})$').firstMatch(s);
    if (iso != null) {
      final y = int.tryParse(iso.group(1)!);
      final m = int.tryParse(iso.group(2)!);
      final d = int.tryParse(iso.group(3)!);
      if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1) {
        final maxDay = DateTime(y, m + 1, 0).day;
        if (d <= maxDay) return DateTime(y, m, d);
      }
      return null;
    }
    // dd/MM/yyyy, dd-MM-yyyy, dd/MM/yy, or dd/MM
    final dmy = RegExp(r'^(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?$')
        .firstMatch(s);
    if (dmy != null) {
      final d = int.tryParse(dmy.group(1)!);
      final m = int.tryParse(dmy.group(2)!);
      final hasYear = dmy.group(3) != null;
      var y = hasYear ? int.tryParse(dmy.group(3)!) : fallback.year;
      if (y != null && y < 100) y += 2000;
      if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1) {
        final maxDay = DateTime(y, m + 1, 0).day;
        if (d <= maxDay) {
          var cand = DateTime(y, m, d);
          if (!hasYear && cand.isAfter(fallback.add(const Duration(days: 2)))) {
            final prevMax = DateTime(y - 1, m + 1, 0).day;
            cand = DateTime(y - 1, m, d.clamp(1, prevMax));
          }
          return cand;
        }
      }
    }
    return null;
  }

  static List<String> _splitCsvRow(String line) {
    final cols = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        cols.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    cols.add(buf.toString());
    return cols;
  }

  static bool _isNoiseMerchantLine(String title) {
    final l = title.toLowerCase().trim();
    if (l.length < 2) return true;
    const blockedSubstrings = [
      'monto total de la compra',
      'crédito statement',
      'credito statement',
      'disponible para diferir',
      'resumen del mes',
      'transacciones',
      'transactions',
      'saldo actual',
      'saldo deudor',
      'saldo total',
      'pago mínimo',
      'pago minimo',
      'pago para no',
      'próximos',
      'proximos',
      'ir a los pagos programados',
      'movimiento(s)',
      'spent',
      'received',
      'titular',
      'hoy',
      'ayer',
      'filtrar',
      'buscar',
      '3 meses',
      '1 mes',
      '7 días',
      'deuda total',
    ];
    for (final b in blockedSubstrings) {
      if (l == b || l.startsWith(b) || l.contains('monto total de la compra')) {
        return true;
      }
    }
    if (l == 'pago' || l == 'mercado') return true;
    // Pure clock / battery / date / installment metadata
    if (RegExp(r'^\d{1,2}:\d{2}').hasMatch(l)) return true;
    if (RegExp(r'^\d{1,2}\s+de\s+\d{1,2}\s+meses$').hasMatch(l)) return true;
    if (RegExp(r'^[+-]?\s*\$?[0-9.,]+$').hasMatch(l)) return true;
    return false;
  }

  static List<DetectedStatementMovement> _extractMovements(String text) {
    final results = <DetectedStatementMovement>[];
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final isoDateRegex = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
    final signedMoneyRegex = RegExp(
      r'^([+-])?\s*(?:MXN\$|MX\$|\$)\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})$',
    );

    // 1. Multi-line PDF format (e.g. RappiCard/Banorte PDF)
    for (var i = 0; i + 3 < lines.length; i++) {
      final d1 = isoDateRegex.firstMatch(lines[i]);
      final d2 = isoDateRegex.firstMatch(lines[i + 1]);
      if (d1 != null && d2 != null) {
        final desc = lines[i + 2];
        final amtMatch = signedMoneyRegex.firstMatch(lines[i + 3]);
        if (amtMatch != null) {
          final sign = amtMatch.group(1);
          final amount = double.tryParse(
            amtMatch.group(2)!.replaceAll(',', ''),
          );
          if (amount != null && amount > 0) {
            final cleanTitle = desc.split(';').first.trim();
            final date = _validDate(
              int.parse(d1.group(1)!),
              int.parse(d1.group(2)!),
              int.parse(d1.group(3)!),
            );
            if (date == null) continue;
            results.add(
              DetectedStatementMovement(
                title: cleanTitle.isNotEmpty ? cleanTitle : desc,
                amount: amount,
                date: date,
                isPaymentOrRefund: sign == '-',
              ),
            );
            i += 3;
            if (results.length >= 40) break;
          }
        }
      }
    }

    if (results.isNotEmpty) return results;

    // 1b. Plata Card PDF format:
    // "14-dic-2026\n14-dic-2026\nPago por transferencia SPEI\n−\n1,915.67"
    final dmyTextRegex = RegExp(r'^(\d{1,2})-([a-zA-Z]{3})-(20\d{2})$');
    final plainAmountRegex = RegExp(
      r'^([+−-])?\s*\$?\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})$',
    );
    for (var i = 0; i + 4 < lines.length; i++) {
      final d1 = dmyTextRegex.firstMatch(lines[i]);
      final d2 = dmyTextRegex.firstMatch(lines[i + 1]);
      if (d1 != null && d2 != null) {
        final day = int.tryParse(d1.group(1)!);
        final month = _parseSpanishMonth(d1.group(2)!);
        final year = int.tryParse(d1.group(3)!);
        if (day == null || month == null || year == null) continue;
        final date = _validDate(year, month, day);
        if (date == null) continue;
        final desc = lines[i + 2];
        final signLine = lines[i + 3];
        final amtLine = lines[i + 4];
        if (signLine == '+' || signLine == '-' || signLine == '−') {
          final am = plainAmountRegex.firstMatch(amtLine);
          final amount = am != null
              ? double.tryParse(am.group(2)!.replaceAll(',', ''))
              : null;
          if (amount != null && amount > 0 && !_isNoiseMerchantLine(desc)) {
            results.add(
              DetectedStatementMovement(
                title: desc,
                amount: amount,
                date: date,
                isPaymentOrRefund: signLine == '-' || signLine == '−',
              ),
            );
            i += 4;
            if (results.length >= 60) break;
          }
        }
      }
    }

    if (results.isNotEmpty) return results;

    // 1c. DiDi Card PDF format:
    // "20-11-2026\n1234\nSmartFit\n679.00"
    final dmyNumRegex = RegExp(r'^(\d{2})-(\d{2})-(20\d{2})$');
    final last4Regex = RegExp(r'^\d{4}$');
    var inPaymentsSection = false;
    for (var i = 0; i + 3 < lines.length; i++) {
      final lowerLine = lines[i].toLowerCase();
      if (lowerLine.contains('pagos y reembolsos') ||
          lowerLine.contains('abonos (-)')) {
        inPaymentsSection = true;
      } else if (lowerLine.contains('compras y retiros')) {
        inPaymentsSection = false;
      }
      final dm = dmyNumRegex.firstMatch(lines[i]);
      if (dm != null && last4Regex.hasMatch(lines[i + 1])) {
        final day = int.tryParse(dm.group(1)!);
        final month = int.tryParse(dm.group(2)!);
        final year = int.tryParse(dm.group(3)!);
        final desc = lines[i + 2];
        final am = plainAmountRegex.firstMatch(lines[i + 3]);
        if (day != null &&
            month != null &&
            year != null &&
            am != null &&
            !_isNoiseMerchantLine(desc)) {
          final date = _validDate(year, month, day);
          if (date == null) continue;
          final sign = am.group(1);
          final amount = double.tryParse(am.group(2)!.replaceAll(',', ''));
          if (amount != null && amount > 0) {
            final lowerDesc = desc.toLowerCase();
            final isPay =
                inPaymentsSection ||
                sign == '-' ||
                sign == '−' ||
                lowerDesc.contains('pago') ||
                lowerDesc.contains('reembolso') ||
                lowerDesc.contains('spei');
            results.add(
              DetectedStatementMovement(
                title: desc,
                amount: amount,
                date: date,
                isPaymentOrRefund: isPay,
              ),
            );
            i += 3;
            if (results.length >= 60) break;
          }
        }
      }
    }

    if (results.isNotEmpty) return results;

    // 2. Single-line space-separated PDF/TXT format: "12/12/2026 OXXO $68.00" or "2026-12-12 OXXO -$68.00"
    final singleLineRegex = RegExp(
      r'^(\d{4}[/-]\d{1,2}[/-]\d{1,2}|\d{1,2}[/-]\d{1,2}(?:[/-]\d{2,4})?)\s+(.{3,45}?)\s+([+−-])?\s*(?:MXN\$|MXN|\$)\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})$',
    );
    final now = DateTime.now();
    for (final line in lines) {
      final match = singleLineRegex.firstMatch(line);
      if (match == null) continue;
      final parsedDate = _parseNumericDate(match.group(1)!, now);
      if (parsedDate == null) continue;
      final title = match.group(2)!.trim();
      final sign = match.group(3);
      final amount = double.tryParse(match.group(4)!.replaceAll(',', ''));
      if (amount == null || amount <= 0) continue;
      if (_isNoiseMerchantLine(title)) continue;
      results.add(
        DetectedStatementMovement(
          title: title,
          amount: amount,
          date: parsedDate,
          isPaymentOrRefund: sign == '-' || sign == '−',
        ),
      );
      if (results.length >= 60) break;
    }

    if (results.isNotEmpty) return results;

    // 2b. Comma-separated CSV rows: "2026-11-15,OXXO Reforma,68.00" or "15/11/2026,\"Starbucks\",\"-$125.50\""
    for (final line in lines) {
      if (!line.contains(',')) continue;
      final cols = _splitCsvRow(line);
      if (cols.length < 3) continue;
      final parsedDate = _parseNumericDate(cols[0].trim(), now);
      if (parsedDate == null) continue;
      final title = cols[1].trim();
      if (title.length < 2 || _isNoiseMerchantLine(title)) continue;
      final rawAmt = cols[2].trim();
      final amtMatch = RegExp(
        r'^([+−-])?\s*(?:MXN\$|MX\$|\$)?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)$',
      ).firstMatch(rawAmt);
      if (amtMatch == null) continue;
      final sign = amtMatch.group(1);
      final amount = double.tryParse(amtMatch.group(2)!.replaceAll(',', ''));
      if (amount == null || amount <= 0) continue;
      results.add(
        DetectedStatementMovement(
          title: title,
          amount: amount,
          date: parsedDate,
          isPaymentOrRefund: sign == '-' || sign == '−',
        ),
      );
      if (results.length >= 60) break;
    }

    if (results.isNotEmpty) return results;

    // 3. Mobile bank app screenshot OCR format (RappiCard, Revolut, DiDi Card, BBVA, Nu)
    // Rows are typically aligned as "MERCHANT | $551.05" or "MERCHANT | -$50" or "MERCHANT | +$679.00"
    final isRevolutLike =
        text.toLowerCase().contains('revolut') ||
        text.toLowerCase().contains('instant access savings') ||
        text.toLowerCase().contains('interés pagado') ||
        text.toLowerCase().contains('interes pagado');
    final trailingMoneyRegex = RegExp(
      r'^(.*?)(?:\s*\|\s*|\s{2,})([+−-])?\s*(?:MXN\$|MX\$|\$)\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)$',
    );
    // On RappiCard screenshots, purchases are unsigned ($525.00) while cashback sublines
    // have a leading '+' (+ $5.25). On DiDi Card, every purchase has '+$'.
    final hasUnsignedPurchaseRows = lines.any((l) {
      final m = trailingMoneyRegex.firstMatch(l);
      return m != null &&
          m.group(2) == null &&
          !_isNoiseMerchantLine(m.group(1)!);
    });
    DateTime currentDate = DateTime(now.year, now.month, now.day);

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      // Check if this line is a section date header ("December 14", "20 DIC. 2026", "Hoy", "Ayer")
      final headerDate = _parseLooseDate(line, now);
      if (headerDate != null && !line.contains('\$')) {
        currentDate = headerDate;
        continue;
      }

      final rowMatch = trailingMoneyRegex.firstMatch(line);
      if (rowMatch == null) continue;

      final rawTitle = rowMatch.group(1)!.replaceAll('|', ' ').trim();
      final sign = rowMatch.group(2);
      final amount = double.tryParse(rowMatch.group(3)!.replaceAll(',', ''));
      if (amount == null || amount <= 0) continue;

      // Skip cashback sublines like "+ $5.25" / "+ $1.78" on RappiCard-style screenshots
      if (!isRevolutLike && hasUnsignedPurchaseRows && sign == '+') {
        continue;
      }

      // Skip date section header totals like "Hoy | $1.38", "Ayer | -$1,365.43", "30 dic 2026 | $4,792.60"
      if (_parseLooseDate(rawTitle, now) != null) {
        currentDate = _parseLooseDate(rawTitle, now)!;
        continue;
      }
      if (_isNoiseMerchantLine(rawTitle)) continue;

      // Skip icon initials prefix if OCR merged avatar circle ("JP | Juan Pérez García" or "ML | LOPEZ")
      final cleanedTitle = rawTitle
          .replaceFirst(RegExp(r'^[A-Z]{1,2}\s+'), '')
          .trim();
      final finalTitle = cleanedTitle.length >= 3 ? cleanedTitle : rawTitle;
      if (_isNoiseMerchantLine(finalTitle)) continue;

      // Peek next 1-2 lines for transaction-specific date/time ("22 dic 16:37", "12 Dec 2026 18:51", or bare "01:12")
      DateTime txDate = currentDate;
      final timeRegex = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b');
      final nextLine = i + 1 < lines.length ? lines[i + 1] : '';
      final nextLine2 = (i + 2 < lines.length && !nextLine.contains('\$'))
          ? lines[i + 2]
          : '';
      if (nextLine.isNotEmpty) {
        final nextDate = _parseLooseDate(nextLine, now);
        if (nextDate != null) {
          txDate = nextDate;
        }
      }
      final timeMatch =
          timeRegex.firstMatch(nextLine) ??
          timeRegex.firstMatch(line) ??
          (!nextLine2.contains('\$') ? timeRegex.firstMatch(nextLine2) : null);
      // Preserve top-to-bottom order for ties (e.g., two moves at 19:55 or PDF rows without times)
      final orderSec = (59 - (results.length % 59)).clamp(0, 59);
      if (timeMatch != null) {
        final hh = int.parse(timeMatch.group(1)!);
        final mm = int.parse(timeMatch.group(2)!);
        txDate = DateTime(
          txDate.year,
          txDate.month,
          txDate.day,
          hh,
          mm,
          orderSec,
        );
      } else {
        txDate = DateTime(
          txDate.year,
          txDate.month,
          txDate.day,
          12,
          0,
          orderSec,
        );
      }

      // Determine whether this is a payment/deposit vs expense
      final lowerTitle = finalTitle.toLowerCase();
      final bool isPaymentOrIncome;
      if (isRevolutLike) {
        if (sign == '+') {
          isPaymentOrIncome = true;
        } else if (sign == '-' || sign == '−') {
          isPaymentOrIncome = false;
        } else {
          isPaymentOrIncome =
              lowerTitle.contains('from my revolut') ||
              lowerTitle.contains('interés pagado') ||
              lowerTitle.contains('interes pagado');
        }
      } else {
        isPaymentOrIncome =
            sign == '-' ||
            sign == '−' ||
            lowerTitle.contains('pago por spei') ||
            lowerTitle.contains('abono') ||
            lowerTitle.contains('reembolso');
      }

      results.add(
        DetectedStatementMovement(
          title: finalTitle,
          amount: amount,
          date: txDate,
          isPaymentOrRefund: isPaymentOrIncome,
        ),
      );
      if (results.length >= 50) break;
    }

    return results;
  }
}

/// Automatically classifies Mexican merchants into clean spending categories.
class MerchantCategorizer {
  static String categorize(
    String title, {
    bool isPaymentOrRefund = false,
    String notes = '',
  }) {
    final l = '${title.toLowerCase()} ${notes.toLowerCase()}';
    if (l.contains('interés neto pagado') ||
        l.contains('interes neto pagado') ||
        l.contains('interés pagado') ||
        l.contains('interes pagado') ||
        l.contains('rendimiento estimado')) {
      return 'Rendimientos';
    }
    if (l.contains('nomin') ||
        l.contains('nómin') ||
        l.contains('salario') ||
        l.contains('sueldo') ||
        l.contains('quincena') ||
        l.contains('payroll')) {
      return 'Nómina';
    }
    if (l.contains('kueski') ||
        l.contains('aplazo') ||
        l.contains('mercado credito') ||
        l.contains('mercado crédito') ||
        l.contains('baubap') ||
        l.contains('tala ') ||
        l.contains('yo te presto') ||
        l.contains('yote presto') ||
        l.contains('didi prestamo') ||
        l.contains('didi préstamo') ||
        l.contains('préstamo') ||
        l.contains('prestamo') ||
        l.contains('kubo')) {
      return 'Pago de Crédito';
    }
    if (isPaymentOrRefund) {
      if (l.contains('rendimientos diarios') ||
          l.contains('instant access savings') ||
          l.contains('transferencia') ||
          title.toLowerCase().startsWith('de ')) {
        return 'Transferencia';
      }
      return 'Pago de Tarjeta';
    }
    if (l.contains('smartfit') ||
        l.contains('plata+') ||
        l.contains('suscripci') ||
        l.contains('telmex') ||
        l.contains('totalplay') ||
        l.contains('izzi') ||
        l.contains('att ') ||
        l.contains('at&t') ||
        l.contains('telcel') ||
        l.contains('spotify') ||
        l.contains('netflix') ||
        l.contains('youtube') ||
        l.contains('boo dating') ||
        l.contains('disney') ||
        l.contains('rappi pro') ||
        l.contains('icloud') ||
        l.contains('chatgpt') ||
        l.contains('openai')) {
      return 'Suscripciones';
    }
    if (l.contains('metrobus') ||
        l.contains('metrobús') ||
        l.contains('metro ') ||
        l.contains('didi mobility') ||
        l.contains('uber') ||
        l.contains('pullman') ||
        l.contains('pemex') ||
        l.contains('shell') ||
        l.contains('gasolin') ||
        l.contains('recargtmi') ||
        l.contains('estacionamiento')) {
      return 'Transporte';
    }
    if (l.contains('farmacia') ||
        l.contains('f ahorro') ||
        l.contains('hospital') ||
        l.contains('doctor') ||
        l.contains('dental') ||
        l.contains('laboratorio') ||
        l.contains('salud')) {
      return 'Salud';
    }
    if (l.contains('taqueria') ||
        l.contains('taquería') ||
        l.contains('oxxo') ||
        l.contains('7 eleven') ||
        l.contains('fastfood') ||
        l.contains('didifood') ||
        l.contains('ubereats') ||
        l.contains('rappi') ||
        l.contains('starbucks') ||
        l.contains('mcdonald') ||
        l.contains('waffly') ||
        l.contains('rest ') ||
        l.contains('restaurante') ||
        l.contains('arrachera') ||
        l.contains('comida') ||
        l.contains('mcd ') ||
        l.contains('pizza') ||
        l.contains('cafe') ||
        l.contains('café') ||
        l.contains('propina')) {
      return 'Alimentos';
    }
    if (l.contains('riot games') ||
        l.contains('ticketmaster') ||
        l.contains('cinepolis') ||
        l.contains('cinemex') ||
        l.contains('steam') ||
        l.contains('xbox') ||
        l.contains('playstation') ||
        l.contains('nintendo') ||
        l.contains('cuponopolis')) {
      return 'Entretenimiento';
    }
    if (l.contains('rendimientos diarios') ||
        l.contains('instant access savings') ||
        l.contains('sent from revolut') ||
        l.contains('transferencia')) {
      return 'Transferencia';
    }
    return 'Compras';
  }
}
