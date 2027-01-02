import 'dart:io';

import 'package:financify/data/database_helper.dart';
import 'package:financify/data/mexican_bank_catalog.dart';
import 'package:financify/models/account.dart';
import 'package:financify/models/recurring_item.dart';
import 'package:financify/models/transaction.dart';
import 'package:financify/services/cashback_screenshot_parser.dart';
import 'package:financify/services/financial_engine.dart';
import 'package:financify/services/hybrid_ai_advisor.dart';
import 'package:financify/services/notification_parser.dart';
import 'package:financify/services/statement_analyzer.dart';
import 'package:financify/services/zenfi_parser.dart';
import 'package:financify/state/finance_provider.dart';
import 'package:financify/widgets/formatters.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_MX', null);
    sqfliteFfiInit();
  });

  group('BankNotificationParser', () {
    test('parses Nu México credit card purchase with last 4 digits', () {
      final parsed = BankNotificationParser.parse(
        packageName: 'com.nu.production',
        title: 'Nu México',
        text: 'Compra aprobada por \$285.50 en Starbucks con tarjeta terminación 1234',
      );

      expect(parsed, isNotNull);
      expect(parsed!.bankName, 'Nu México');
      expect(parsed.amount, 285.50);
      expect(parsed.type, TransactionType.expense);
      expect(parsed.lastFourDigits, '1234');
      expect(parsed.category, 'Alimentos');
    });

    test('parses BBVA deposit as income', () {
      final parsed = BankNotificationParser.parse(
        packageName: 'com.bancomer.mbanking',
        title: 'BBVA',
        text: 'Recibiste un depósito por \$15,200.00 en tu cuenta 5678',
      );

      expect(parsed, isNotNull);
      expect(parsed!.bankName, 'BBVA');
      expect(parsed.amount, 15200.00);
      expect(parsed.type, TransactionType.income);
      expect(parsed.lastFourDigits, '5678');
    });
  });

  group('StatementAnalyzer', () {
    test('extracts credit card figures and predicts recommended payment', () {
      const sampleStatement = '''
        BBVA México - Estado de Cuenta Tarjeta **** 5678
        Saldo al corte: \$12,400.00
        Pago mínimo: \$950.00
        Pago para no generar intereses: \$8,600.00
        Fecha límite de pago: 21 de enero
        CAT promedio: 68.4%
      ''';

      final result = StatementAnalyzer.analyzeText(sampleStatement);

      expect(result.bankName, 'BBVA');
      expect(result.lastFourDigits, '5678');
      expect(result.currentBalance, 12400.00);
      expect(result.minimumPayment, 950.00);
      expect(result.minimumPaymentPredicted, isFalse);
      expect(result.noInterestPayment, 8600.00);
      expect(result.noInterestPaymentPredicted, isFalse);
      expect(result.recommendedPayment, 8600.00);
      expect(result.paymentDueDay, 21);
      expect(result.annualInterestRate, 68.4);
    });

    test(
      'predicts minimum and no-interest payments when omitted in statement',
      () {
        const minimalStatement = '''
        Nu México Estado de Cuenta
        Saldo actual: \$10,000.00
      ''';

        final result = StatementAnalyzer.analyzeText(minimalStatement);

        expect(result.bankName, 'Nu México');
        expect(result.currentBalance, 10000.00);
        expect(result.minimumPaymentPredicted, isTrue);
        expect(result.minimumPayment, 500.00);
        expect(result.noInterestPaymentPredicted, isTrue);
        expect(result.noInterestPayment, 10000.00);
        expect(result.recommendedPayment, 10000.00);
      },
    );

    test('parses multi-line RappiCard/Banorte PDF with superscript footnotes accurately', () {
      const rappiText = '''
        Tarjeta de crédito
        RappiCard
        Número de tarjeta
        **** **** **** 1234
        Fecha límite de pago
        1
        miércoles, 30-dic-2026
        Pago para no generar intereses
        2
        \$11,005.26
        Pago mínimo + compras y cargos
        diferidos a meses
        3
        \$1,744.55
        Pago mínimo
        4
        \$487.12
        CAT
        10
        101.22% Sin IVA
        Saldo deudor total
        11
        \$21,142.91
        Límite de crédito
        \$36,000.00
        \$459.26
        Saldo final de
        Cashback
        2026-11-11
        2026-11-12
        GANDHI M ACHAR; RFC: LGA0111296B6
        +\$513.00
        2026-11-17
        2026-11-17
        PAGO POR SPEI
        -\$4,240.20
      ''';

      final result = StatementAnalyzer.analyzeText(rappiText);

      expect(result.bankName, 'RappiCard');
      expect(result.lastFourDigits, '1234');
      expect(result.paymentDueDay, 30);
      expect(result.noInterestPayment, 11005.26);
      expect(result.minimumPlusInstallmentsPayment, 1744.55);
      expect(result.minimumPayment, 487.12);
      expect(result.annualInterestRate, 101.22);
      expect(result.currentBalance, 21142.91);
      expect(result.creditLimit, 36000.00);
      expect(result.detectedCashback, 459.26);
      expect(result.recommendedPayment, 11005.26);
      expect(result.detectedMovements.length, 2);
      expect(result.detectedMovements.first.title, 'GANDHI M ACHAR');
      expect(result.detectedMovements.first.amount, 513.00);
      expect(result.detectedMovements.last.isPaymentOrRefund, isTrue);
    });
  });

  group('FinancialEngine', () {
    final now = DateTime(2026, 12, 31);
    final accounts = [
      Account(
        id: 'tdc_high',
        name: 'Nu Morada',
        institution: 'Nu',
        type: AccountType.creditCard,
        balance: 8000,
        annualInterestRate: 78.0,
        minimumPayment: 800,
        createdAt: now,
      ),
      Account(
        id: 'tdc_low',
        name: 'Oro',
        institution: 'Banamex',
        type: AccountType.creditCard,
        balance: 5000,
        annualInterestRate: 45.0,
        minimumPayment: 500,
        createdAt: now,
      ),
    ];

    test('avalanche allocates extra money to highest CAT card first', () {
      final plan = FinancialEngine.allocateExtraMoney(
        accounts: accounts,
        extraAmount: 5000,
        avalanche: true,
      );

      expect(plan.length, 1);
      expect(plan.first.account.id, 'tdc_high');
      expect(plan.first.allocatedAmount, 5000);
      expect(plan.first.remainingBalance, 3000);
    });

    test('avalanche pays less or equal interest than snowball', () {
      final avalanche = FinancialEngine.simulateDebtPayoff(
        accounts: accounts,
        monthlyExtraBudget: 2500,
        avalanche: true,
      );
      final snowball = FinancialEngine.simulateDebtPayoff(
        accounts: accounts,
        monthlyExtraBudget: 2500,
        avalanche: false,
      );

      expect(avalanche.monthsToPayoff, greaterThan(0));
      expect(
        avalanche.totalInterestPaid,
        lessThanOrEqualTo(snowball.totalInterestPaid + 0.01),
      );
    });

    test('projects compound investment growth over 6 months', () {
      final pts = FinancialEngine.projectInvestmentGrowth(
        currentBalance: 10000,
        annualRatePercent: 12.0,
        months: 6,
      );

      expect(pts.length, 7);
      expect(pts.first.balance, 10000);
      expect(pts.last.balance, closeTo(10615.20, 0.1));
    });
  });

  group('Clean SQLite DB, HybridAiAdvisor & Backup', () {
    test(
      'starts with zero preloaded accounts and supports AI + JSON backup',
      () async {
        final db = await databaseFactoryFfi.openDatabase(
          inMemoryDatabasePath,
          options: OpenDatabaseOptions(
            version: 7,
            onConfigure: (db) async {
              await db.execute('PRAGMA foreign_keys = ON');
            },
            onCreate: DatabaseHelper.onCreateDb,
          ),
        );
        DatabaseHelper.instance.setTestDatabase(db);
        addTearDown(() async {
          DatabaseHelper.instance.resetTestDatabase();
          await db.close();
        });

        // Fresh install has no preloaded accounts or transactions
        expect(await DatabaseHelper.instance.getAccounts(), isEmpty);
        expect(await DatabaseHelper.instance.getTransactions(), isEmpty);

        // Add a user credit card
        await DatabaseHelper.instance.upsertAccount(
          Account(
            id: 'user_tdc_1',
            name: 'Tarjeta Nu Morada',
            institution: 'Nu México',
            type: AccountType.creditCard,
            balance: 9840.50,
            noInterestPayment: 6420.50,
            minimumPayment: 980.00,
            annualInterestRate: 78.5,
            createdAt: DateTime(2026, 12, 31),
          ),
        );

        final accounts = await DatabaseHelper.instance.getAccounts();
        final txs = await DatabaseHelper.instance.getTransactions();

        final reply = await HybridAiAdvisor.answer(
          question: 'Tengo \$5,000 extra para mis tarjetas',
          accounts: accounts,
          transactions: txs,
          allowOnDeviceLlm: false,
        );

        expect(reply.text, contains('Avalancha'));
        expect(reply.text, contains('Tarjeta Nu Morada'));

        // Verify JSON backup round-trip
        final backupJson = await DatabaseHelper.instance.exportBackupJson();
        await DatabaseHelper.instance.clearAllData();
        expect(await DatabaseHelper.instance.getAccounts(), isEmpty);

        await DatabaseHelper.instance.importBackupJson(backupJson);
        final restoredAccounts = await DatabaseHelper.instance.getAccounts();
        expect(restoredAccounts.length, 1);
      },
    );

    test('multi-tier cashback resolves highest matching tier for RappiCard & DiDi Card', () {
      final rappi = Account(
        id: 'r1',
        name: 'RappiCard',
        institution: 'RappiCard',
        type: AccountType.creditCard,
        balance: 1000,
        rewardType: RewardType.cashback,
        rewardRate: 1.0,
        rewardTiers: CashbackPresets.rappiCard,
        createdAt: DateTime(2026, 12, 31),
      );

      expect(
        rappi.effectiveRewardRateFor(title: 'OXXO', category: 'Alimentos'),
        1.0,
      );
      expect(
        rappi.effectiveRewardRateFor(
          title: 'SUPER RAPPI',
          category: 'Alimentos',
        ),
        3.0,
      );
      expect(
        rappi.effectiveRewardRateFor(
          title: 'Rappi Pro Black',
          category: 'Suscripciones',
        ),
        5.0,
      );

      final didi = Account(
        id: 'd1',
        name: 'DiDi Card',
        institution: 'DiDi Card',
        type: AccountType.creditCard,
        balance: 500,
        rewardType: RewardType.cashback,
        rewardTiers: CashbackPresets.didiCard,
        createdAt: DateTime(2026, 12, 31),
      );

      expect(
        didi.effectiveRewardRateFor(title: 'Recibo Telmex', category: 'Hogar'),
        6.0,
      );
      expect(
        didi.effectiveRewardRateFor(
          title: 'Pemex Reforma',
          category: 'Transporte',
        ),
        2.0,
      );
    });

    test(
      'Revolut daily-yield savings and notification parsing work accurately',
      () {
        final revolutPocket = Account(
          id: 'rev1',
          name: 'Apartado Revolut',
          institution: 'Revolut',
          type: AccountType.revolutSavings,
          balance: 36500,
          annualInterestRate: 13.0,
          createdAt: DateTime(2026, 12, 31),
        );

        expect(revolutPocket.type.accruesDaily, isTrue);
        expect(revolutPocket.estimatedDailyYield, closeTo(13.0, 0.01));

        final notif = BankNotificationParser.parse(
          packageName: 'com.revolut.revolut',
          title: 'Revolut',
          text: 'Rendimiento diario recibido: \$13.00 en tu Apartado',
        );
        expect(notif, isNotNull);
        expect(notif!.bankName, 'Revolut');
        expect(notif.type, TransactionType.interestYield);
        expect(notif.amount, 13.0);
      },
    );

    test('parses live RappiCard app screenshot OCR text accurately', () {
      const screenshotOcr = '''
        RappiCard
        Deuda total
        \$17,372.41
        Pago para no generar intereses
        \$0.00
        Pago mínimo
        \$0.00
      ''';

      final result = StatementAnalyzer.analyzeText(screenshotOcr);

      expect(result.bankName, 'RappiCard');
      expect(result.currentBalance, 17372.41);
      expect(result.noInterestPayment, 0.0);
      expect(result.minimumPayment, 0.0);
    });

    test('HybridAiAdvisor incorporates fixed income / salary and routes spending questions accurately', () async {
      final accounts = [
        Account(
          id: 'tdc_1',
          name: 'RappiCard',
          institution: 'RappiCard',
          type: AccountType.creditCard,
          balance: 17372.41,
          annualInterestRate: 101.22,
          minimumPayment: 500,
          createdAt: DateTime(2026, 12, 31),
        ),
      ];
      final now = DateTime.now();
      final txs = [
        FinanceTransaction(
          id: 'tx1',
          accountId: 'tdc_1',
          title: 'Supermercado',
          category: 'Alimentos',
          amount: 1200,
          type: TransactionType.expense,
          date: now,
        ),
      ];

      final spendingReply = await HybridAiAdvisor.answer(
        question: '¿Cuánto he gastado este mes por categoría?',
        accounts: accounts,
        transactions: txs,
        allowOnDeviceLlm: false,
      );
      expect(spendingReply.text, contains('Alimentos'));
      expect(spendingReply.text, isNot(contains('Avalancha')));

      final salaryReply = await HybridAiAdvisor.answer(
        question: '¿Cómo está mi salario y flujo libre del mes?',
        accounts: accounts,
        transactions: txs,
        recurringItems: [
          RecurringItem(
            id: 'inc_1',
            name: 'Nómina Mensual',
            kind: RecurringKind.fixedIncome,
            monthlyAmount: 25000,
            billingDay: 15,
            category: 'Salario / Ingreso fijo',
            createdAt: now,
          ),
        ],
        allowOnDeviceLlm: false,
      );
      expect(salaryReply.text, contains('25,000'));
    });

    test('extracts movements from row-aligned RappiCard, Revolut, and DiDi screenshots', () {
      const rappiShot = '''
        Resumen del mes
        TAQUERIA EL CARBONCITO | \$551.05
        22 dic 16:37
        Google Boo Dating App | \$69.35
        13 dic 10:49
        Farmacias Del Ahorro | \$178.50
        12 Dec 2026 18:51 | + \$1.78
        Titular
        Mercado Pago - Telmex | \$525.00
        10 dic 14:32
        pago | + \$5.25
        Enviaflores | \$254.50
        2 de 6 meses
        Monto total de la compra | \$1,527.00
      ''';
      final rappiRes = StatementAnalyzer.analyzeText(rappiShot);
      expect(rappiRes.currentBalance, 0.0);
      expect(rappiRes.detectedMovements.length, 5);
      expect(rappiRes.detectedMovements.any((m) => m.amount == 5.25), isFalse);
      expect(rappiRes.detectedMovements.first.title, 'TAQUERIA EL CARBONCITO');
      expect(rappiRes.detectedMovements.first.amount, 551.05);

      const revolutShot = '''
        Transactions
        December 14
        From my Revolut account | +\$1,915.67
        December 8
        Metro CDMX | -\$50
        December 4
        Riot Games | -\$340
      ''';
      final revRes = StatementAnalyzer.analyzeText(revolutShot);
      expect(revRes.detectedMovements.length, 3);
      expect(revRes.detectedMovements[0].isPaymentOrRefund, isTrue);
      expect(revRes.detectedMovements[1].title, 'Metro CDMX');
      expect(revRes.detectedMovements[1].amount, 50.0);
      expect(revRes.detectedMovements[1].isPaymentOrRefund, isFalse);

      expect(
        SubscriptionDetector.matchSubscriptionName('SmartFit'),
        'SmartFit',
      );
      expect(
        SubscriptionDetector.matchSubscriptionName('Mercado Pago - Telmex'),
        'Telmex',
      );
      expect(
        SubscriptionDetector.matchSubscriptionName('Google Boo Dating App'),
        'Boo Dating App',
      );
      expect(
        SubscriptionDetector.looksLikeSalary(
          'Depósito SPEI',
          'Pago de nómina quincenal',
        ),
        isTrue,
      );
    });

    test('extracts movements from Plata Card, DiDi Card, and Revolut PDFs with auto-categorization', () async {
      const plataText = '''
        Banco Plata, S.A.
        Plata Card
        Pago para no generar intereses
        2
        \$1,749.90
        Pago mínimo
        4
        \$200.00
        Ordinarios
        \$0.00
        28
        99.9%
        14-dic-2026
        14-dic-2026
        Pago por transferencia SPEI
        −
        1,915.67
        MXN
        1.00
        −
        \$1,915.67
        28-dic-2026
        28-dic-2026
        Suscripción Plata+ con IVA
        +
        52.20
        MXN
        1.00
        +
        \$52.20
        04-dic-2026
        05-dic-2026
        KSK*ECOMM RIOT GAMES
        +
        340.00
        MXN
        1.00
        +
        \$340.00
      ''';
      final plata = StatementAnalyzer.analyzeText(plataText);
      expect(plata.bankName, 'Plata Card');
      expect(plata.annualInterestRate, 99.9);
      expect(plata.detectedMovements.length, 3);
      expect(plata.detectedMovements[0].isPaymentOrRefund, isTrue);
      expect(plata.detectedMovements[1].title, 'Suscripción Plata+ con IVA');
      expect(plata.detectedMovements[2].amount, 340.0);

      const didiText = '''
        DiDi Card
        Regigold, S.A. de C.V.
        Compras y retiros de efectivo (+)
        20-11-2026
        1234
        SmartFit
        679.00
        20-11-2026
        1234
        DIDI MOBILITY MEXICO
        154.49
        18-11-2026
        1234
        ATT APP PS
        1,246.15
      ''';
      final didi = StatementAnalyzer.analyzeText(didiText);
      expect(didi.bankName, 'DiDi Card');
      expect(didi.detectedMovements.length, 3);
      expect(didi.detectedMovements.first.title, 'SmartFit');
      expect(didi.detectedMovements.first.amount, 679.0);
      expect(MerchantCategorizer.categorize('SmartFit'), 'Suscripciones');
      expect(
        MerchantCategorizer.categorize('DIDI MOBILITY MEXICO'),
        'Transporte',
      );
      expect(MerchantCategorizer.categorize('Farmacias Del Ahorro'), 'Salud');
      expect(
        MerchantCategorizer.categorize('TAQUERIA EL CARBONCITO'),
        'Alimentos',
      );
      expect(
        MerchantCategorizer.categorize('KSK*ECOMM RIOT GAMES'),
        'Entretenimiento',
      );

      final contractReply = await HybridAiAdvisor.answer(
        question: '¿Me conviene esta tarjeta?',
        accounts: const [],
        transactions: const [],
        attachmentLabel: 'Contrato_TDC.pdf',
        attachmentText: 'Carátula de Tarjeta de Crédito. CAT promedio 89.5% sin IVA. Tasa anual 62.0%. Sin anualidad.',
        allowOnDeviceLlm: false,
      );
      expect(contractReply.text, contains('89.5%'));
      expect(contractReply.text, contains('Sin anualidad'));
    });

    test('detects Multi-Cuenta sub-accounts for Cuenta Nu + Cajitas and Cetesdirecto', () {
      const nuDebitText = '''
        Nu México
        Estado de cuenta Cuenta Nu
        Saldo disponible: \$3,250.00
        Saldo en Cajitas: \$18,400.00
        Tasa anual: 12.0%
      ''';
      final nuRes = StatementAnalyzer.analyzeText(nuDebitText);
      expect(nuRes.isMultiAccount, isTrue);
      expect(nuRes.detectedAccounts.length, 2);
      expect(nuRes.detectedAccounts[0].suggestedType, AccountType.debit);
      expect(nuRes.detectedAccounts[0].balance, 3250.0);
      expect(nuRes.detectedAccounts[1].suggestedType, AccountType.savings);
      expect(nuRes.detectedAccounts[1].balance, 18400.0);
      expect(nuRes.detectedAccounts[1].annualInterestRate, 12.0);

      const cetesText = '''
        Cetesdirecto - Estado de cuenta mensual
        BONDDIA: \$5,120.50
        CETES: \$25,000.00
        Tasa anual: 10.25%
      ''';
      final cetesRes = StatementAnalyzer.analyzeText(cetesText);
      expect(cetesRes.isMultiAccount, isTrue);
      expect(cetesRes.detectedAccounts.length, 2);
      expect(
        cetesRes.detectedAccounts[0].suggestedName,
        'Cetesdirecto BONDDIA',
      );
      expect(cetesRes.detectedAccounts[1].suggestedType, AccountType.cetes);
      expect(cetesRes.detectedAccounts[1].balance, 25000.0);
    });

    test('parses real Revolut MX notifications accurately and ignores promos/reminders', () {
      final sent = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Transferencia realizada ✅',
        text: 'Has enviado \$773.99 a KUESKI. Llegará en segundos',
      );
      expect(sent, isNotNull);
      expect(sent!.title, 'A KUESKI');
      expect(sent.amount, 773.99);
      expect(sent.type, TransactionType.expense);
      expect(sent.category, 'Pago de Crédito');

      final received = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Recibiste \$4,000',
        text: 'María Gómez Ruiz te envió un pago. Presiona aquí para obtener más información',
      );
      expect(received, isNotNull);
      expect(received!.title, 'De María Gómez Ruiz');
      expect(received.amount, 4000.0);
      expect(received.type, TransactionType.income);
      expect(received.category, 'Transferencia');

      final promo = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Datos de viaje desde \$81',
        text: 'Conéctate al instante en el extranjero con una eSIM móvil de Revolut compatible con 5G.',
      );
      expect(promo, isNull);

      final reminder = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Recordatorio de pago',
        text: 'Tu pago de M\$3,500 a Carlos Torres Díaz está programado para mañana',
      );
      expect(reminder, isNull);
    });

    test('parses Revolut Instant Access Savings and Personal MXN screenshots with exact signs', () {
      const savingsShot = '''
        \$3,444.64
        Saldo actual
        Hoy | \$1.38
        Interés pagado | +\$1.38
        Ayer | -\$1,365.43
        Instant Access Savings → Personal | -\$993.32
        Personal → Instant Access Savings | +\$400
        Interés pagado | +\$1.88
      ''';
      final savRes = StatementAnalyzer.analyzeText(savingsShot);
      expect(savRes.bankName, 'Revolut');
      expect(savRes.detectedAccounts.length, 1);
      expect(
        savRes.detectedAccounts.first.suggestedType,
        AccountType.revolutSavings,
      );
      expect(savRes.detectedAccounts.first.balance, 3444.64);
      expect(savRes.detectedMovements.length, 4);
      expect(savRes.detectedMovements[0].title, 'Interés pagado');
      expect(savRes.detectedMovements[0].isPaymentOrRefund, isTrue);
      expect(savRes.detectedMovements[1].amount, 993.32);
      expect(savRes.detectedMovements[1].isPaymentOrRefund, isFalse);
      expect(savRes.detectedMovements[2].amount, 400.0);
      expect(savRes.detectedMovements[2].isPaymentOrRefund, isTrue);

      const debitShot = '''
        \$3,770.00
        Saldo actual
        Hoy | \$170
        MG MARÍA GÓMEZ RUIZ | +\$170
        Ayer | \$3,600
        K KUESKI | -\$773.99
        Instant Access Savings → Personal | +\$773.99
        Personal → Instant Access Savings | -\$400
      ''';
      final debRes = StatementAnalyzer.analyzeText(debitShot);
      expect(debRes.bankName, 'Revolut');
      expect(debRes.detectedAccounts.length, 1);
      expect(debRes.detectedAccounts.first.suggestedType, AccountType.debit);
      expect(debRes.detectedAccounts.first.balance, 3770.0);
      expect(debRes.detectedMovements.length, 4);
      expect(MerchantCategorizer.categorize('KUESKI'), 'Pago de Crédito');
    });

    test('RecurringItem computes effectiveMonthlyAmount for Diario, Semanal, Quincenal, Mensual', () {
      final biweeklySalary = RecurringItem(
        id: 'sal_1',
        name: 'Empresa Ejemplo S.A. de C.V.',
        kind: RecurringKind.fixedIncome,
        monthlyAmount: 4791.22,
        frequency: PaymentFrequency.biweekly,
        billingDay: 15,
        createdAt: DateTime(2026, 12, 31),
      );
      expect(biweeklySalary.effectiveMonthlyAmount, closeTo(9582.44, 0.01));
      final roundTrip = RecurringItem.fromMap(biweeklySalary.toMap());
      expect(roundTrip.frequency, PaymentFrequency.biweekly);

      final weekly = biweeklySalary.copyWith(
        monthlyAmount: 2000,
        frequency: PaymentFrequency.weekly,
      );
      expect(weekly.effectiveMonthlyAmount, closeTo(8660.0, 0.1));

      final daily = biweeklySalary.copyWith(
        monthlyAmount: 300,
        frequency: PaymentFrequency.daily,
      );
      expect(daily.effectiveMonthlyAmount, closeTo(9000.0, 0.01));
    });

    test('StatementAnalyzer parses DiDi Préstamos credit detail screenshots accurately', () {
      const loanScreenshots = '''
        Detalles del crédito
        Monto del crédito | \$8,000.00
        Monto pendiente de pago | \$11,767.41
        Periodo de pago | BIWEEKLY
        Periodos totales | 12 periodo(s)
        Interés mensual | 8.80%
        CAT(IVA no incluido) | 470.97%
        ID de solicitud | DD00000000000000000000000001
        Cuenta receptora | Mercado Pago W(5678)
        Historial de pago
        Monto pendiente total | \$3,973.26
        Monto total pagado | \$7,794.15
      ''';
      final res = StatementAnalyzer.analyzeText(loanScreenshots);
      expect(res.bankName, 'DiDi Préstamos');
      expect(res.currentBalance, closeTo(3973.26, 0.01));
      expect(res.annualInterestRate, closeTo(470.97, 0.01));
      expect(res.detectedInstallments.length, 1);
      final plan = res.detectedInstallments.first;
      expect(plan.totalInstallments, 12);
      expect(plan.paidInstallments, 8);
      expect(plan.remainingBalance, closeTo(3973.26, 0.01));
      expect(plan.monthlyPayment, closeTo(980.62, 0.1));
    });

    test('ZenfiParser extracts score, utilization, on-time %, inquiries, and next update date', () {
      const zenfiSample = '''
        Zenfi
        Tu Score
        712 pts
        Puntualidad 99%
        Uso de crédito 24.5%
        Consultas: 2
        Próxima actualización: 15 de feb 2027
      ''';
      final res = ZenfiParser.parseOcrText(
        zenfiSample,
        now: DateTime(2027, 1, 1),
      );
      expect(res.score, 712);
      expect(res.onTimePct, 99.0);
      expect(res.utilizationPct, 24.5);
      expect(res.inquiries, 2);
      expect(res.nextUpdateDate, DateTime(2027, 2, 15));

      final inDaysRes = ZenfiParser.parseOcrText(
        'Calificación 680 • Se actualiza en 10 días',
        now: DateTime(2027, 1, 1),
      );
      expect(inDaysRes.score, 680);
      expect(inDaysRes.nextUpdateDate, DateTime(2027, 1, 11));
    });

    test('RecurringItem biweekly modes (every14Days and fixedMonthDays) compute nextPaymentDate accurately', () {
      final fixedDaysLoan = RecurringItem(
        id: 'loan-fixed',
        name: 'Préstamo Quincenal',
        kind: RecurringKind.activeCredit,
        monthlyAmount: 980.0,
        frequency: PaymentFrequency.biweekly,
        billingDay: 15,
        biweeklyMode: BiweeklyScheduleMode.fixedMonthDays,
        secondBillingDay: 30,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(
        fixedDaysLoan.nextPaymentDate(DateTime(2027, 1, 10)),
        DateTime(2027, 1, 15),
      );
      expect(
        fixedDaysLoan.nextPaymentDate(DateTime(2027, 1, 16)),
        DateTime(2027, 1, 30),
      );
      expect(fixedDaysLoan.scheduleLabel, contains('15'));
      expect(fixedDaysLoan.scheduleLabel, contains('30'));

      final every14Loan = RecurringItem(
        id: 'loan-14',
        name: 'Kueski Quincenal',
        kind: RecurringKind.activeCredit,
        monthlyAmount: 774.0,
        frequency: PaymentFrequency.biweekly,
        billingDay: 1,
        biweeklyMode: BiweeklyScheduleMode.every14Days,
        anchorDate: DateTime(2027, 1, 1),
        createdAt: DateTime(2027, 1, 1),
      );
      expect(
        every14Loan.nextPaymentDate(DateTime(2027, 1, 2)),
        DateTime(2027, 1, 15),
      );
      expect(
        every14Loan.nextPaymentDate(DateTime(2027, 1, 16)),
        DateTime(2027, 1, 29),
      );
    });

    test('Account financingDaysFrom and Formatters privacy/bytes helpers work as expected', () {
      final card = Account(
        id: 'tdc-1',
        name: 'Plata Card',
        institution: 'Plata',
        type: AccountType.creditCard,
        balance: 1500,
        creditLimit: 10000,
        paymentDueDay: 28,
        statementCutDay: 8,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(card.effectiveCutDay, 8);
      // Right after cut day (day 9) gives ~49 days of financing; right before (day 7) gives ~21 days
      expect(card.financingDaysFrom(DateTime(2027, 1, 9)), greaterThan(40));
      expect(card.financingDaysFrom(DateTime(2027, 1, 7)), lessThan(25));

      expect(Formatters.mxnMaybeHidden(1234.5, true), '••••••');
      expect(Formatters.mxnMaybeHidden(1234.5, false), contains('1,234.50'));
      expect(Formatters.formatBytes(512), '512 B');
      expect(Formatters.formatBytes(2048), '2.0 KB');
      expect(Formatters.formatBytes(2 * 1024 * 1024), '2.00 MB');
    });

    test('parses Revolut Instant Access Savings home screen without Saldo actual label and detects 15% rate', () {
      const homeShot = '''
        Instant Access Savings
        \$3,444.64
        15.00% anual
        Saldos
        Añadir dinero
        Mover
        Interés pagado | +\$1.38
        Instant Access Savings → Personal | -\$993.32
        Instant Access Savings → Personal | -\$773.99
        Obtenido este mes
        \$1.38
      ''';
      final res = StatementAnalyzer.analyzeText(homeShot);
      expect(res.bankName, 'Revolut');
      expect(res.currentBalance, closeTo(3444.64, 0.01));
      expect(res.annualInterestRate, closeTo(15.0, 0.01));
      expect(res.detectedAccounts.length, 1);
      expect(
        res.detectedAccounts.first.suggestedType,
        AccountType.revolutSavings,
      );
      expect(res.detectedAccounts.first.balance, closeTo(3444.64, 0.01));
      expect(
        res.detectedAccounts.first.annualInterestRate,
        closeTo(15.0, 0.01),
      );
    });

    test('Account credit favor balance, CashbackPresets.forBankName, and monthly cashback check work accurately', () {
      final favorCard = Account(
        id: 'tdc-favor',
        name: 'Plata Card',
        institution: 'Plata',
        type: AccountType.creditCard,
        balance: -350.0,
        creditLimit: 5000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(favorCard.hasCreditFavorBalance, isTrue);
      expect(favorCard.creditFavorAmount, 350.0);
      expect(favorCard.debtOwedAmount, 0.0);
      expect(favorCard.availableCredit, 5350.0);
      expect(favorCard.supportsMonthlyCashbackCategories, isTrue);
      expect(
        favorCard.needsMonthlyCashbackUpdate(DateTime(2027, 1, 15)),
        isTrue,
      );
      expect(
        favorCard
            .copyWith(cashbackCategoriesMonth: '2027-01')
            .needsMonthlyCashbackUpdate(DateTime(2027, 1, 15)),
        isFalse,
      );

      expect(CashbackPresets.forBankName('RappiCard')?.baseRate, 1.0);
      expect(CashbackPresets.forBankName('Plata Card')?.tiers, isNotEmpty);
      expect(CashbackPresets.forBankName('DiDi Card')?.tiers, isNotEmpty);
      expect(CashbackPresets.forBankName('DiDi Préstamos'), isNull);
      expect(
        CashbackPresets.forBankName('Revolut')?.rewardType,
        RewardType.points,
      );
      expect(CashbackPresets.forBankName('Santander LikeU')?.tiers.length, 3);
      expect(CashbackPresets.forBankName('HSBC 2Now')?.baseRate, 2.0);
      expect(CashbackPresets.revolutPlans.length, 5);
    });

    test('CashbackScreenshotParser extracts Plata Card (English grouped) and DiDi/Santander (inline) categories', () {
      const plataShot = '''
        Selected categories for January
        5% On all cards
        Clothing ?
        Entertainment ?
        Music ?
        Transportation ?
      ''';
      final plataTiers = CashbackScreenshotParser.parseOcrText(plataShot);
      expect(plataTiers.length, 4);
      expect(
        plataTiers.map((t) => t.label),
        containsAll(['Ropa', 'Entretenimiento', 'Música', 'Transporte']),
      );
      expect(plataTiers.every((t) => t.rate == 5.0), isTrue);

      const mixedShot = '''
        6% Farmacias
        5% Restaurantes
        Gasolineras | 4%
      ''';
      final mixedTiers = CashbackScreenshotParser.parseOcrText(mixedShot);
      expect(mixedTiers.length, 3);
      expect(mixedTiers[0].label, 'Farmacias');
      expect(mixedTiers[0].rate, 6.0);
      expect(mixedTiers[2].label, 'Gasolina');
      expect(mixedTiers[2].rate, 4.0);
    });

    test('isInternalOwnTransfer distinguishes Revolut savings moves from third-party transfers like A Tienda Ejemplo', () {
      final savingsMove = FinanceTransaction(
        id: 'tx-1',
        accountId: 'acc-1',
        title: 'Instant Access Savings → Personal',
        amount: 993.32,
        type: TransactionType.expense,
        category: 'Transferencia',
        date: DateTime(2027, 1, 1),
      );
      final personTransfer = FinanceTransaction(
        id: 'tx-2',
        accountId: 'acc-1',
        title: 'A Tienda Ejemplo',
        amount: 70.0,
        type: TransactionType.expense,
        category: 'Transferencia',
        date: DateTime(2027, 1, 1),
      );
      expect(FinanceProvider.isInternalOwnTransfer(savingsMove), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(personTransfer), isFalse);

      final didiCard = Account(
        id: 'didi-1',
        name: 'DiDi Card Crédito',
        institution: 'DiDi Card',
        type: AccountType.creditCard,
        balance: 2000,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(didiCard.supportsMonthlyCashbackCategories, isFalse);
      expect(CashbackPresets.forBankName('Klar Platino')?.baseRate, 2.0);
      expect(CashbackPresets.forBankName('BBVA Oro')?.baseRate, 11.0);
      expect(
        CashbackPresets.forBankName('Banamex Joy')?.rewardType,
        RewardType.points,
      );
      expect(
        CashbackPresets.forBankName('Banorte OneUp')?.rewardType,
        RewardType.points,
      );
      expect(
        CashbackPresets.forBankName('Mercado Pago')?.rewardType,
        RewardType.cashback,
      );
    });

    test('parses Revolut named savings pocket (Debts) and RevPoints (Premium 385 pts, 6/\$100) screenshots', () {
      const debtsPocketShot = '''
        Buscar
        Debts
        \$4.82
        15.00% anual
        Saldos
        Añadir dinero
        Mover
        Interés pagado | +\$0.01
        Obtenido este mes
        \$0
      ''';
      final debtsRes = StatementAnalyzer.analyzeText(debtsPocketShot);
      expect(debtsRes.bankName, 'Revolut');
      expect(debtsRes.detectedAccounts.length, 1);
      final debtsSnap = debtsRes.detectedAccounts.first;
      expect(debtsSnap.key, 'revolut_savings_debts');
      expect(debtsSnap.suggestedName, 'Revolut • Debts');
      expect(debtsSnap.balance, closeTo(4.82, 0.01));
      expect(debtsSnap.annualInterestRate, closeTo(15.0, 0.01));

      const revPointsShot = '''
        Buscar
        Esta sección puede contener enlaces a sitios web de terceros que no son de propiedad de Revolut
        Premium
        385
        6 puntos / \$100 gastados
        Mejorar plan
        Ganar
        Canjear
        RevPoints
      ''';
      final revRes = StatementAnalyzer.analyzeText(revPointsShot);
      expect(revRes.bankName, 'Revolut');
      expect(revRes.detectedAccounts.length, 1);
      final revSnap = revRes.detectedAccounts.first;
      expect(revSnap.key, 'revolut_debit');
      expect(revSnap.detectedRewardType, RewardType.points);
      expect(revSnap.detectedRewardsBalance, 385.0);
      expect(revSnap.detectedRewardRate, 1.0); // Premium Debit = 1 pt / $100

      // Revolut Plan Details screenshot with explicit Debit (1 pt) and Credit (6 pts)
      const revPlanDetailsShot = '''
        Mejora tu plan
        Premium
        La prueba gratuita finaliza el 13 ene
        385
        Gana RevPoints
        Tarjetas de débito
        Hasta 1 punto por cada \$100 que gastes
        Tarjetas de crédito
        Hasta 6 puntos por cada \$100 que gastes
      ''';
      final planRes = StatementAnalyzer.analyzeText(revPlanDetailsShot);
      expect(planRes.bankName, 'Revolut');
      expect(planRes.detectedAccounts.first.detectedRewardsBalance, 385.0);
      expect(planRes.detectedAccounts.first.detectedRewardRate, 1.0);
    });

    test('isInternalOwnTransfer detects Rendimientos Diarios, OCR >, and own banks while preserving 3rd-party transfers', () {
      FinanceTransaction mk(
        String title, {
        TransactionType type = TransactionType.expense,
      }) => FinanceTransaction(
        id: 't1',
        accountId: 'a1',
        title: title,
        amount: 100.0,
        type: type,
        category: 'Transferencia',
        date: DateTime(2026, 12, 14),
        source: TransactionSource.manual,
      );

      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('De Rendimientos Diarios', type: TransactionType.interestYield),
        ),
        isTrue,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Rendimientos Diarios', type: TransactionType.interestYield),
        ),
        isTrue,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('Desde MXN Debts', type: TransactionType.income),
        ),
        isTrue,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('Instant Access Savings > Personal', type: TransactionType.income),
        ),
        isTrue,
      );
      expect(FinanceProvider.isInternalOwnTransfer(mk('A DidiCuenta')), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('A DidiCard')), isTrue);
      // Third-party transfers MUST remain non-internal!
      expect(
        FinanceProvider.isInternalOwnTransfer(mk('A Tienda Ejemplo')),
        isFalse,
      );
      expect(
        FinanceProvider.normalizeText('Metrobús'),
        FinanceProvider.normalizeText('Metrobus'),
      );
    });

    test('MexicanBankCatalog covers major Mexican banks with accurate Debit vs Credit rewards and Revolut MX plans', () {
      expect(MexicanBankCatalog.banks.length, greaterThanOrEqualTo(40));

      final revolut = MexicanBankCatalog.findByName('Revolut');
      expect(revolut, isNotNull);
      expect(revolut!.debitReward.rewardType, RewardType.points);
      expect(revolut.debitReward.baseRate, 1.0);
      expect(revolut.creditReward.baseRate, 3.5);

      final premium = MexicanBankCatalog.revolutPlans.firstWhere(
        (p) => p.name == 'Premium',
      );
      expect(premium.debitPointsPer100Mxn, 1.0);
      expect(premium.creditPointsPer100Mxn, 6.0);
      final ultra = MexicanBankCatalog.revolutPlans.firstWhere(
        (p) => p.name == 'Ultra',
      );
      expect(ultra.debitPointsPer100Mxn, 4.0);
      expect(ultra.creditPointsPer100Mxn, 9.0);

      final bbva = MexicanBankCatalog.findByName('BBVA');
      expect(bbva!.debitReward.rewardType, RewardType.none);
      expect(bbva.creditReward.rewardType, RewardType.points);

      final santander = MexicanBankCatalog.findByName('Santander');
      expect(santander!.debitReward.rewardType, RewardType.cashback);
      expect(santander.creditReward.rewardType, RewardType.cashback);

      final spin = MexicanBankCatalog.findByName('Spin by OXXO');
      expect(spin!.debitReward.rewardType, RewardType.points);

      final plata = MexicanBankCatalog.findByName('Plata Card');
      expect(plata!.supportsMonthlyRotatingCashback, isTrue);
    });

    test('CashbackScreenshotParser.parseRewardsScreenshot extracts accumulated cashback and points for RappiCard/TDCs', () {
      const rappiCashbackShot = '''
        RappiCard
        Cashback disponible
        \$248.75
        1% en todas tus compras
        3% en Rappi
      ''';
      final r1 = CashbackScreenshotParser.parseRewardsScreenshot(
        rappiCashbackShot,
      );
      expect(r1.detectedRewardType, RewardType.cashback);
      expect(r1.accumulatedRewards, closeTo(248.75, 0.01));
      expect(r1.tiers.length, greaterThanOrEqualTo(2));

      const pointsShot = '''
        Puntos BBVA
        Puntos disponibles: 1,450 pts
        6 puntos / \$100 gastados
      ''';
      final r2 = CashbackScreenshotParser.parseRewardsScreenshot(pointsShot);
      expect(r2.detectedRewardType, RewardType.points);
      expect(r2.accumulatedRewards, closeTo(1450.0, 0.01));
    });

    test('StatementAnalyzer detects multiple Revolut savings pockets (Rendimientos Diarios + Debts) from PDF statement', () {
      const revolutDecPdf = '''
        Estado de cuenta en MXN
        Desde 1 de diciembre de 2026 hasta 31 de diciembre de 2026
        Revolut Bank, S.A., Institución de Banca Múltiple
        Resumen del saldo
        Cuenta en pesos mexicanos \$4,006.00 \$67,195.24 \$67,014.14 \$3,824.90
        Rendimientos Diarios \$4,505.44 \$32,538.63 \$31,481.27 \$3,448.08
        Resumen de ganancias
        Rendimientos Diarios 15.00 \$82.68 \$5.02 16.17 11.86
        Transacciones de Rendimientos Diarios del 1 de diciembre de 2026 al 31 de diciembre de 2026
        1 dic 2026 Interés neto pagado a Instant Access Savings del 1 dic
        2026
        \$1.76 \$4,507.20
        3 dic 2026 Interés neto pagado a Debts del 3 dic 2026 \$0.01 \$3,166.13
        9 dic 2026 Interés neto pagado a Debts del 9 dic 2026 \$0.01 \$2,308.31
      ''';
      final res = StatementAnalyzer.analyzeText(revolutDecPdf);
      expect(res.bankName, 'Revolut');
      expect(res.detectedAccounts.length, 3);
      expect(res.detectedAccounts[0].key, 'revolut_debit');
      expect(res.detectedAccounts[0].balance, closeTo(3824.90, 0.01));
      expect(res.detectedAccounts[1].key, 'revolut_savings');
      expect(res.detectedAccounts[1].balance, closeTo(3448.08, 0.01));
      expect(res.detectedAccounts[2].key, 'revolut_savings_debts');
      expect(res.detectedAccounts[2].suggestedName, 'Revolut • Debts');
      expect(res.detectedAccounts[2].annualInterestRate, closeTo(15.0, 0.01));
      expect(res.detectedAccounts[2].periodInterest, closeTo(0.02, 0.001));
    });

    test('effectiveRewardRateFor only matches configured categories and general tiers (no false 5% fallback)', () {
      final now = DateTime(2026, 12, 1);
      final plata = Account(
        id: 'plata',
        name: 'Plata Card',
        institution: 'Plata',
        type: AccountType.creditCard,
        balance: 0,
        createdAt: now,
        rewardType: RewardType.cashback,
        rewardRate: 0.0,
        rewardTiers: const [
          CashbackTier(label: 'Ropa', rate: 5.0, keywords: ['ropa']),
          CashbackTier(label: 'Música', rate: 5.0, keywords: ['musica']),
        ],
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Ropa'),
        closeTo(5.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Música'),
        closeTo(5.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Gasolina'),
        closeTo(0.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Supermercado'),
        closeTo(0.0, 0.01),
      );

      final rappi = Account(
        id: 'rappi',
        name: 'RappiCard',
        institution: 'RappiCard',
        type: AccountType.creditCard,
        balance: 0,
        createdAt: now,
        rewardType: RewardType.cashback,
        rewardRate: 1.0,
        rewardTiers: const [
          CashbackTier(
            label: 'Todas las compras',
            rate: 1.0,
            keywords: ['general'],
          ),
          CashbackTier(label: 'Rappi', rate: 3.0, keywords: ['rappi']),
        ],
      );
      expect(
        rappi.effectiveRewardRateFor(title: '', category: 'Gasolina'),
        closeTo(1.0, 0.01),
      );
      expect(
        rappi.effectiveRewardRateFor(
          title: 'Rappi Pedido',
          category: 'Alimentos',
        ),
        closeTo(3.0, 0.01),
      );
    });

    test('FinanceProvider.computeAccountBalanceSnapshots computes before/after for debit, rendimientos, and credit cards', () {
      final now = DateTime(2026, 12, 1);
      // 1. Debit account: current balance 4900 after -100 expense and +2000 income
      final debit = Account(
        id: 'deb',
        name: 'Revolut MXN',
        institution: 'Revolut',
        type: AccountType.debit,
        balance: 4900.0,
        createdAt: now,
      );
      final debitTxs = [
        FinanceTransaction(
          id: 't1',
          accountId: 'deb',
          title: 'OXXO',
          amount: 100.0,
          type: TransactionType.expense,
          category: 'Alimentos',
          date: DateTime(2026, 12, 20, 12, 0),
        ),
        FinanceTransaction(
          id: 't2',
          accountId: 'deb',
          title: 'Nómina',
          amount: 2000.0,
          type: TransactionType.income,
          category: 'Nómina',
          date: DateTime(2026, 12, 15, 9, 0),
        ),
      ];
      final debSnaps = FinanceProvider.computeAccountBalanceSnapshots(
        account: debit,
        accountTransactions: debitTxs,
      );
      expect(debSnaps['t1']!.balanceBefore, closeTo(5000.0, 0.01));
      expect(debSnaps['t1']!.balanceAfter, closeTo(4900.0, 0.01));
      expect(debSnaps['t2']!.balanceBefore, closeTo(3000.0, 0.01));
      expect(debSnaps['t2']!.balanceAfter, closeTo(5000.0, 0.01));

      // 2. Rendimientos account: current balance 6500 after withdrawing 3500 to Personal and earning 12.50 interest
      final savings = Account(
        id: 'sav',
        name: 'Revolut Rendimientos Diarios',
        institution: 'Revolut',
        type: AccountType.revolutSavings,
        balance: 6500.0,
        createdAt: now,
      );
      final savTxs = [
        FinanceTransaction(
          id: 's1',
          accountId: 'sav',
          title: 'Instant Access Savings > Personal',
          amount: 3500.0,
          type: TransactionType.transfer,
          category: 'Transferencia',
          date: DateTime(2026, 12, 21, 10, 0),
        ),
        FinanceTransaction(
          id: 's2',
          accountId: 'sav',
          title: 'Interés neto pagado',
          amount: 12.50,
          type: TransactionType.interestYield,
          category: 'Rendimientos',
          date: DateTime(2026, 12, 20, 8, 0),
        ),
      ];
      final savSnaps = FinanceProvider.computeAccountBalanceSnapshots(
        account: savings,
        accountTransactions: savTxs,
      );
      expect(savSnaps['s1']!.balanceBefore, closeTo(10000.0, 0.01));
      expect(savSnaps['s1']!.balanceAfter, closeTo(6500.0, 0.01));
      expect(savSnaps['s2']!.balanceBefore, closeTo(9987.50, 0.01));
      expect(savSnaps['s2']!.balanceAfter, closeTo(10000.0, 0.01));

      // 3. Credit card: limit 20000, current debt 2500 after 500 expense
      final tdc = Account(
        id: 'tdc',
        name: 'Plata Card',
        institution: 'Plata',
        type: AccountType.creditCard,
        balance: 2500.0,
        creditLimit: 20000.0,
        createdAt: now,
      );
      final tdcTxs = [
        FinanceTransaction(
          id: 'c1',
          accountId: 'tdc',
          title: 'Amazon',
          amount: 500.0,
          type: TransactionType.expense,
          category: 'Compras',
          date: DateTime(2026, 12, 22, 14, 0),
        ),
      ];
      final tdcSnaps = FinanceProvider.computeAccountBalanceSnapshots(
        account: tdc,
        accountTransactions: tdcTxs,
      );
      expect(tdcSnaps['c1']!.balanceBefore, closeTo(2000.0, 0.01));
      expect(tdcSnaps['c1']!.balanceAfter, closeTo(2500.0, 0.01));
      expect(tdcSnaps['c1']!.displayBefore, closeTo(18000.0, 0.01));
      expect(tdcSnaps['c1']!.displayAfter, closeTo(17500.0, 0.01));
      expect(tdcSnaps['c1']!.shortLabel, 'Disp.');
    });

    test('BankNotificationParser blocks Rappi/MercadoPago/Indeed promos and extracts Revolut title merchant (Amazon -> Compras)', () {
      // Rappi promo ("Hoy ahorras 64% ... antes $193, hoy $69")
      final rappiPromo1 = BankNotificationParser.parse(
        packageName: 'com.grability.rappi',
        title: 'Hoy ahorras 64% 💛',
        text: '2 McMuffin Salchicha + Café Grande: antes \$193, hoy \$69 de McDonald\'s. Empieza bien el día.',
      );
      expect(rappiPromo1, isNull);

      // Rappi promo ("Nada de recalentado / Vips tiene a $89 los Molletes, 48% menos.")
      final rappiPromo2 = BankNotificationParser.parse(
        packageName: 'com.grability.rappi',
        title: 'Nada de recalentado',
        text: 'Vips tiene a \$89 los Molletes, 48% menos.',
      );
      expect(rappiPromo2, isNull);

      // Mercado Pago terminal promo
      final mpPromo = BankNotificationParser.parse(
        packageName: 'com.mercadopago.wallet',
        title: 'Point Tap: Tu celular es tu nueva terminal 💳',
        text: 'Cobra y recibe tus ventas al segundo en tu cuenta Mercado Pago. Disponible 24/7.',
      );
      expect(mpPromo, isNull);

      // Real Revolut notification: title="Amazon", text="⚒️ Gastaste $50\nGastos de hoy: $3,620"
      final revAmazon = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Amazon',
        text: '⚒️ Gastaste \$50\nGastos de hoy: \$3,620',
      );
      expect(revAmazon, isNotNull);
      expect(revAmazon!.title, 'Amazon');
      expect(revAmazon.amount, closeTo(50.0, 0.01));
      expect(revAmazon.category, 'Compras');
      expect(revAmazon.type, TransactionType.expense);
    });

    test('PlataCard with legacy rewardRate=5.0 returns 0% on unmatched categories and MexicanBankCatalog exposes subscription plans', () {
      final plataLegacy = Account(
        id: 'plata_legacy',
        name: 'PlataCard',
        institution: 'Plata Card',
        type: AccountType.creditCard,
        balance: 1749.90,
        createdAt: DateTime(2026, 12, 1),
        rewardType: RewardType.cashback,
        rewardRate: 5.0,
        rewardTiers: const [
          CashbackTier(label: 'Ropa', rate: 5.0, keywords: ['ropa']),
          CashbackTier(label: 'Música', rate: 5.0, keywords: ['musica']),
          CashbackTier(
            label: 'Transporte',
            rate: 5.0,
            keywords: ['transporte'],
          ),
          CashbackTier(
            label: 'Entretenimiento',
            rate: 5.0,
            keywords: ['entretenimiento'],
          ),
        ],
      );
      expect(
        plataLegacy.effectiveRewardRateFor(title: '', category: 'Ropa'),
        closeTo(5.0, 0.01),
      );
      expect(
        plataLegacy.effectiveRewardRateFor(
          title: '',
          category: 'Supermercados',
        ),
        closeTo(0.0, 0.01),
      );
      expect(
        plataLegacy.effectiveRewardRateFor(title: '', category: 'Gasolina'),
        closeTo(0.0, 0.01),
      );

      final plataPlans = MexicanBankCatalog.plansForBank('Plata Card');
      expect(plataPlans.length, 2);
      expect(plataPlans[0].allPurchasesTierRate, closeTo(0.5, 0.01));
      expect(plataPlans[1].allPurchasesTierRate, closeTo(1.0, 0.01));
      expect(MexicanBankCatalog.plansForBank('Klar').length, 3);
      expect(MexicanBankCatalog.plansForBank('Mercado Pago').length, 2);
      expect(MexicanBankCatalog.plansForBank('RappiCard').length, 2);
      expect(MexicanBankCatalog.plansForBank('Hey Banco').length, 2);
    });

    test('effectiveRewardRateFor does NOT match ado keyword against Supermercados category, and matches ADO as merchant', () {
      final plata = Account(
        id: 'plata_ado',
        name: 'PlataCard',
        institution: 'Plata Card',
        type: AccountType.creditCard,
        balance: 0,
        createdAt: DateTime(2026, 12, 1),
        rewardType: RewardType.cashback,
        rewardRate: 5.0,
        rewardTiers: const [
          CashbackTier(
            label: 'Transporte',
            rate: 5.0,
            keywords: ['transporte', 'uber', 'didi', 'ado'],
          ),
        ],
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Supermercados'),
        closeTo(0.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'DiDi'),
        closeTo(0.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(title: '', category: 'Transporte'),
        closeTo(5.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(
          title: 'Autobuses ADO',
          category: 'Viajes',
        ),
        closeTo(5.0, 0.01),
      );
      expect(
        plata.effectiveRewardRateFor(
          title: 'Supermercado Soriana',
          category: 'Supermercados',
        ),
        closeTo(0.0, 0.01),
      );
    });

    test('StatementAnalyzer preserves internal HH:mm chronological order on Revolut screenshots', () {
      const revolutShot = '''
        \$150.00
        Saldo actual
        Hoy | -\$3,450
        Amazon | -\$50
        09:38
        Carlos Torres Díaz | -\$3,500
        01:17
        Tienda Ejemplo | -\$70
        01:12
        MARÍA GÓMEZ RUIZ | +\$170
        00:38
      ''';
      final res = StatementAnalyzer.analyzeText(revolutShot);
      expect(res.detectedMovements.length, 4);
      expect(res.detectedMovements[0].title, 'Amazon');
      expect(res.detectedMovements[1].title, 'Carlos Torres Díaz');
      expect(res.detectedMovements[2].title, 'Tienda Ejemplo');
      expect(res.detectedMovements[3].title, 'MARÍA GÓMEZ RUIZ');
      expect(
        res.detectedMovements[0].date.isAfter(res.detectedMovements[1].date),
        isTrue,
      );
      expect(
        res.detectedMovements[1].date.isAfter(res.detectedMovements[2].date),
        isTrue,
      );
      expect(
        res.detectedMovements[2].date.isAfter(res.detectedMovements[3].date),
        isTrue,
      );
    });

    test('FinanceProvider.computeBankEcosystemGroups unifies multi-product banks and separates assets vs debt', () {
      final now = DateTime(2027, 1, 1);
      final accounts = [
        Account(
          id: 'didi-card',
          name: 'DiDiCard',
          institution: 'DiDi Card',
          type: AccountType.creditCard,
          balance: 1850.0,
          creditLimit: 5000.0,
          createdAt: now,
        ),
        Account(
          id: 'didi-loan',
          name: 'DiDi Préstamos',
          institution: 'DiDi Préstamos',
          type: AccountType.loan,
          balance: 12000.0,
          creditLimit: 18000.0,
          minimumPayment: 1500.0,
          createdAt: now,
        ),
        Account(
          id: 'didi-cuenta',
          name: 'DiDi Cuenta',
          institution: 'DiDi Cuenta',
          type: AccountType.savings,
          balance: 3400.0,
          annualInterestRate: 15.0,
          createdAt: now,
        ),
        Account(
          id: 'plata-card',
          name: 'PlataCard',
          institution: 'Plata',
          type: AccountType.creditCard,
          balance: 900.0,
          creditLimit: 10000.0,
          createdAt: now,
        ),
      ];

      final groups = FinanceProvider.computeBankEcosystemGroups(
        topAccounts: accounts,
        balanceFor: (a) => a.balance,
      );
      expect(groups.length, 2);

      final didi = groups.firstWhere((g) => g.bankKey == 'didi');
      expect(didi.isMultiProduct, isTrue);
      expect(didi.accounts.length, 3);
      expect(didi.totalAssets, closeTo(3400.0, 0.01));
      expect(didi.totalDebt, closeTo(13850.0, 0.01));

      final plata = groups.firstWhere((g) => g.bankKey == 'plata');
      expect(plata.isMultiProduct, isFalse);
      expect(plata.accounts.length, 1);
      expect(plata.totalAssets, closeTo(0.0, 0.01));
      expect(plata.totalDebt, closeTo(900.0, 0.01));
    });

    test('bankHolderName matching and person name extraction work accurately without false positives', () {
      FinanceTransaction mk(String title) => FinanceTransaction(
        id: 'tx',
        accountId: 'acc-1',
        title: title,
        amount: 500.0,
        type: TransactionType.expense,
        category: 'Transferencia',
        date: DateTime(2027, 1, 1),
      );

      const holder = 'Juan Pérez García';
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Juan Pérez García'),
          bankHolderName: holder,
        ),
        isTrue,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('Transferencia a JUAN PEREZ'),
          bankHolderName: holder,
        ),
        isTrue,
      );
      // Must NOT match relatives or third parties
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Carlos Pérez García'),
          bankHolderName: holder,
        ),
        isFalse,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Comercio'),
          bankHolderName: holder,
        ),
        isFalse,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Carlos Torres Díaz'),
          bankHolderName: holder,
        ),
        isFalse,
      );

      // Person name extraction for once-only prompt
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle(
          'A Juan Pérez García',
        ),
        'Juan Pérez García',
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle(
          'Transferencia a JUAN PEREZ GARCIA',
        ),
        'JUAN PEREZ GARCIA',
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('A DidiCuenta'),
        isNull,
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('A Comercio'),
        isNull,
      );
    });

    test('Account LoanPaymentFrequency supports weekly, biweekly, and monthly schedules + serialization', () {
      final now = DateTime(2027, 1, 1); // Friday (weekday 5)

      final biweeklyLoan = Account(
        id: 'loan-didi',
        name: 'DiDi Préstamos',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 3973.26,
        creditLimit: 8000.0,
        minimumPayment: 980.62,
        paymentDueDay: 15,
        secondPaymentDueDay: 30,
        paymentFrequency: LoanPaymentFrequency.biweekly,
        createdAt: now,
      );
      expect(biweeklyLoan.paymentScheduleLabel, 'Días 15 y 30 de cada mes');
      expect(biweeklyLoan.paymentScheduleShortLabel, 'Quincenal (15 y 30)');
      expect(biweeklyLoan.recommendedPayment, closeTo(980.62, 0.01));
      expect(
        biweeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 10)),
        DateTime(2027, 1, 15),
      );
      expect(
        biweeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 16)),
        DateTime(2027, 1, 30),
      );
      expect(
        biweeklyLoan.nextPaymentDueDate(DateTime(2027, 2, 16)),
        DateTime(2027, 2, 28),
      );

      final weeklyLoan = Account(
        id: 'loan-kueski',
        name: 'Kueski',
        institution: 'Kueski',
        type: AccountType.loan,
        balance: 2000.0,
        minimumPayment: 500.0,
        paymentDueDay: 5, // Viernes
        paymentFrequency: LoanPaymentFrequency.weekly,
        createdAt: now,
      );
      expect(weeklyLoan.paymentScheduleLabel, 'Todos los Viernes');
      expect(weeklyLoan.paymentScheduleShortLabel, 'Semanal (Vie)');
      // Jan 1 2027 is Friday -> same day; Jan 2 2027 is Saturday -> Jan 8 2027 (Friday)
      expect(
        weeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 1)),
        DateTime(2027, 1, 1),
      );
      expect(
        weeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 2)),
        DateTime(2027, 1, 8),
      );

      // Serialization round-trip
      final roundTrip = Account.fromMap(biweeklyLoan.toMap());
      expect(roundTrip.paymentFrequency, LoanPaymentFrequency.biweekly);
      expect(roundTrip.secondPaymentDueDay, 30);
    });
  });

  group('M1 Audit Fixes — Core Financial Logic, Sync, Parsers & Reliability', () {
    Future<FinanceProvider> createTestProvider() async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 7,
          onConfigure: (db) async {
            await db.execute('PRAGMA foreign_keys = ON');
          },
          onCreate: DatabaseHelper.onCreateDb,
        ),
      );
      DatabaseHelper.instance.setTestDatabase(db);
      addTearDown(() async {
        DatabaseHelper.instance.resetTestDatabase();
        await db.close();
      });
      final provider = FinanceProvider(db: DatabaseHelper.instance);
      await provider.initialize();
      return provider;
    }

    test('upcoming7DaysDueAmount avoids double-counting synced loans/MSI and uses loan installment', () async {
      final provider = await createTestProvider();
      final now = DateTime.now();
      final dueInTwoDays = now.add(const Duration(days: 2));

      // 1. Synced biweekly loan (balance 10,000, installment 850, stale noInterestPayment 10,000)
      final syncedLoan = Account(
        id: 'loan_synced',
        name: 'DiDi Préstamos',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 10000.0,
        noInterestPayment: 10000.0,
        minimumPayment: 850.0,
        paymentDueDay: dueInTwoDays.day,
        secondPaymentDueDay: dueInTwoDays.day == 30 ? 15 : 30,
        paymentFrequency: LoanPaymentFrequency.biweekly,
        createdAt: now,
      );
      await provider.saveAccount(syncedLoan);
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_loan_synced',
          name: 'DiDi Préstamos (quincenal)',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 850.0,
          frequency: PaymentFrequency.biweekly,
          billingDay: dueInTwoDays.day,
          secondBillingDay: dueInTwoDays.day == 30 ? 15 : 30,
          accountId: syncedLoan.id,
          totalInstallments: 12,
          paidInstallments: 2,
          remainingBalance: 10000.0,
          isActive: true,
          createdAt: now,
        ),
      );

      // 2. Unsynced monthly loan (balance 6,000, installment 600, stale noInterestPayment 6,000)
      final unsyncedLoan = Account(
        id: 'loan_unsynced',
        name: 'Préstamo Personal',
        institution: 'Kueski',
        type: AccountType.loan,
        balance: 6000.0,
        noInterestPayment: 6000.0,
        minimumPayment: 600.0,
        paymentDueDay: dueInTwoDays.day,
        paymentFrequency: LoanPaymentFrequency.monthly,
        createdAt: now,
      );
      await provider.saveAccount(unsyncedLoan);

      // 3. Credit card with noInterestPayment (2,500) + linked MSI (500)
      final card = Account(
        id: 'tdc_nu',
        name: 'Nu Crédito',
        institution: 'Nu México',
        type: AccountType.creditCard,
        balance: 5000.0,
        noInterestPayment: 2500.0,
        minimumPayment: 300.0,
        paymentDueDay: dueInTwoDays.day,
        createdAt: now,
      );
      await provider.saveAccount(card);
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_msi_nu',
          name: 'Laptop MSI',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 500.0,
          frequency: PaymentFrequency.monthly,
          billingDay: dueInTwoDays.day,
          accountId: card.id,
          totalInstallments: 6,
          paidInstallments: 1,
          remainingBalance: 2500.0,
          isActive: true,
          createdAt: now,
        ),
      );

      // Expected: 850 (synced loan once) + 600 (unsynced loan installment, NOT 6000) + 2500 (TDC noInterestPayment, MSI NOT double-counted) = 3950
      expect(provider.upcoming7DaysDueAmount, closeTo(3950.0, 0.01));
    });

    test('Cify biweekly loan registration preserves paymentFrequency and noInterestPayment=0 after sync', () async {
      final provider = await createTestProvider();
      const loanOcr = '''
        Detalles del crédito
        Monto del crédito | \$8,000.00
        Monto pendiente de pago | \$11,767.41
        Periodo de pago | BIWEEKLY
        Periodos totales | 12 periodo(s)
        CAT(IVA no incluido) | 120.00%
        ID de solicitud | DD00000000000000000000000001
        Monto pendiente total | \$3,973.26
        Monto total pagado | \$7,794.15
      ''';

      final tempDir = Directory.systemTemp.createTempSync(
        'financify_loan_test_',
      );
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final loanFile = File('${tempDir.path}/prestamo.txt')
        ..writeAsStringSync(loanOcr);

      await provider.sendAdvisorQuestion(
        'Registra este préstamo en mis cuentas',
        documentPath: loanFile.path,
        attachmentName: 'prestamo.txt',
      );

      final loanAcc = provider.accounts.firstWhere(
        (a) => a.type == AccountType.loan,
      );
      expect(loanAcc.paymentFrequency, LoanPaymentFrequency.biweekly);
      expect(loanAcc.secondPaymentDueDay, 30);
      expect(loanAcc.noInterestPayment, 0.0);

      final rec = provider.activeCredits.firstWhere(
        (r) => r.accountId == loanAcc.id,
      );
      expect(rec.frequency, PaymentFrequency.biweekly);
      expect(rec.secondBillingDay, 30);
    });

    test('applyStatementAnalysis preserves existing card/loan metadata and undetected rate/dueDay', () async {
      final provider = await createTestProvider();
      final existingLoan = Account(
        id: 'loan_meta_1',
        name: 'DiDi Préstamos',
        institution: 'DiDi Préstamos',
        type: AccountType.loan,
        balance: 5000.0,
        lastFourDigits: '1234',
        creditLimit: 8000.0,
        annualInterestRate: 45.5,
        paymentDueDay: 10,
        statementCutDay: 22,
        paymentFrequency: LoanPaymentFrequency.biweekly,
        secondPaymentDueDay: 25,
        parentAccountId: 'parent_didi',
        cashbackCategoriesMonth: '2027-01',
        createdAt: DateTime(2026, 12, 1),
      );
      await provider.saveAccount(existingLoan);

      // Minimal statement without explicit CAT or due day
      const minimalText = '''
        DiDi Préstamos
        Saldo actual: \$4,200.00
      ''';
      final result = StatementAnalyzer.analyzeText(minimalText);
      expect(result.annualInterestRateDetected, isFalse);
      expect(result.paymentDueDayDetected, isFalse);

      final updated = await provider.applyStatementAnalysis(
        result: result,
        targetAccountId: existingLoan.id,
        importMovements: false,
      );

      expect(updated.balance, closeTo(4200.0, 0.01));
      expect(updated.statementCutDay, 22);
      expect(updated.paymentFrequency, LoanPaymentFrequency.biweekly);
      expect(updated.secondPaymentDueDay, 25);
      expect(updated.parentAccountId, 'parent_didi');
      expect(updated.cashbackCategoriesMonth, '2027-01');
      expect(updated.annualInterestRate, closeTo(45.5, 0.01));
      expect(updated.paymentDueDay, 10);
    });

    test('deleteAccount removes linked recurring items and clears child parentAccountId', () async {
      final provider = await createTestProvider();
      final parent = Account(
        id: 'acc_parent',
        name: 'Cuenta Principal',
        institution: 'Nu México',
        type: AccountType.debit,
        balance: 5000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final child = Account(
        id: 'acc_child',
        name: 'Cajita Ahorro',
        institution: 'Nu México',
        type: AccountType.savings,
        balance: 2000.0,
        parentAccountId: parent.id,
        createdAt: DateTime(2027, 1, 1),
      );
      await provider.saveAccount(parent);
      await provider.saveAccount(child);
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_linked',
          name: 'Netflix',
          kind: RecurringKind.subscription,
          monthlyAmount: 219.0,
          billingDay: 10,
          accountId: parent.id,
          createdAt: DateTime(2027, 1, 1),
        ),
      );

      await provider.deleteAccount(parent.id);

      expect(provider.accounts.any((a) => a.id == parent.id), isFalse);
      expect(provider.recurringItems.any((r) => r.id == 'rec_linked'), isFalse);
      final refreshedChild = provider.accounts.firstWhere(
        (a) => a.id == child.id,
      );
      expect(refreshedChild.parentAccountId, isNull);
    });

    test('markInstallmentPaid logs creditPayment tx and paying off loan deactivates recurring item', () async {
      final provider = await createTestProvider();
      final loan = Account(
        id: 'loan_payoff',
        name: 'Préstamo Rápido',
        institution: 'Kueski',
        type: AccountType.loan,
        balance: 1000.0,
        minimumPayment: 500.0,
        annualInterestRate:
            600.0, // High CAT where interest estimate could exceed payment
        paymentFrequency: LoanPaymentFrequency.monthly,
        createdAt: DateTime(2027, 1, 1),
      );
      await provider.saveAccount(loan);
      final credit = RecurringItem(
        id: 'rec_loan_payoff',
        name: 'Préstamo Rápido',
        kind: RecurringKind.activeCredit,
        monthlyAmount: 500.0,
        frequency: PaymentFrequency.monthly,
        billingDay: 15,
        accountId: loan.id,
        totalInstallments: 2,
        paidInstallments: 0,
        remainingBalance: 1000.0,
        isActive: true,
        createdAt: DateTime(2027, 1, 1),
      );
      await provider.saveRecurringItem(credit);

      await provider.markInstallmentPaid(credit);

      // Should have logged a creditPayment tx and reduced loan balance even with high CAT
      expect(
        provider.transactions.any(
          (t) =>
              t.accountId == loan.id &&
              t.type == TransactionType.creditPayment &&
              t.amount == 500.0,
        ),
        isTrue,
      );
      final loanAfter1 = provider.accountById(loan.id)!;
      expect(loanAfter1.balance, lessThan(1000.0));

      // Pay off remaining balance via registerCreditCardPayment -> sync must deactivate recurring item
      await provider.registerCreditCardPayment(
        card: loanAfter1,
        amount: loanAfter1.balance,
      );
      final recAfterPayoff = provider.recurringItems.firstWhere(
        (r) => r.id == credit.id,
      );
      expect(recAfterPayoff.isActive, isFalse);
      expect(recAfterPayoff.remainingBalance, closeTo(0.0, 0.01));
    });

    test('clearAllData resets in-memory profile, prefs, chat sessions, and DB tables', () async {
      final provider = await createTestProvider();
      await provider.updateUserName('Juan Pérez García');
      await provider.setBankHolderName('Juan Pérez García');
      await provider.saveAccount(
        Account(
          id: 'acc_clear_1',
          name: 'BBVA Débito',
          institution: 'BBVA',
          type: AccountType.debit,
          balance: 1500.0,
          createdAt: DateTime(2027, 1, 1),
        ),
      );

      await provider.clearAllData();

      expect(provider.accounts, isEmpty);
      expect(provider.transactions, isEmpty);
      expect(provider.recurringItems, isEmpty);
      expect(provider.userName, 'Usuario Local');
      expect(provider.bankHolderName, isEmpty);
      expect(provider.savedChatSessions, isEmpty);
    });

    test('BankNotificationParser.matchAccount returns null on unmatched bank, disambiguates DiDi, and prioritizes creditPayment', () {
      final accounts = [
        Account(
          id: 'bbva_1',
          name: 'BBVA Débito',
          institution: 'BBVA',
          type: AccountType.debit,
          balance: 5000.0,
          lastFourDigits: '1234',
          createdAt: DateTime(2027, 1, 1),
        ),
        Account(
          id: 'didi_card',
          name: 'DiDi Card',
          institution: 'DiDi',
          type: AccountType.creditCard,
          balance: 1200.0,
          lastFourDigits: '5678',
          createdAt: DateTime(2027, 1, 1),
        ),
        Account(
          id: 'didi_cuenta',
          name: 'DiDi Cuenta',
          institution: 'DiDi',
          type: AccountType.savings,
          balance: 3400.0,
          lastFourDigits: '9999',
          createdAt: DateTime(2027, 1, 1),
        ),
      ];

      // Unmatched bank MUST return null, NOT accounts.first
      final santander = BankNotificationParser.parse(
        packageName: 'mx.bancosantander.supermovil',
        title: 'Santander',
        text: 'Compra aprobada por \$350.00 en OXXO',
      );
      expect(santander, isNotNull);
      expect(BankNotificationParser.matchAccount(santander!, accounts), isNull);

      // Multi-product DiDi disambiguation: deposit -> DiDi Cuenta, card purchase -> DiDi Card
      final didiDeposit = BankNotificationParser.parse(
        packageName: 'com.didi.mx.fintech',
        title: 'DiDi',
        text: 'Recibiste un depósito por \$1,000.00 en tu DiDi Cuenta',
      );
      expect(didiDeposit, isNotNull);
      expect(didiDeposit!.category, 'Otros');
      expect(
        BankNotificationParser.matchAccount(didiDeposit, accounts)?.id,
        'didi_cuenta',
      );

      final didiPurchase = BankNotificationParser.parse(
        packageName: 'com.didi.mx.fintech',
        title: 'DiDi Card',
        text:
            'Compra aprobada por \$220.00 en Amazon con tu tarjeta de crédito',
      );
      expect(didiPurchase, isNotNull);
      expect(
        BankNotificationParser.matchAccount(didiPurchase!, accounts)?.id,
        'didi_card',
      );

      // creditPayment checked before income ("Abono a tu tarjeta")
      final cardPayment = BankNotificationParser.parse(
        packageName: 'com.bancomer.mbanking',
        title: 'BBVA',
        text: 'Abono a tu tarjeta por \$2,000.00 recibido',
      );
      expect(cardPayment, isNotNull);
      expect(cardPayment!.type, TransactionType.creditPayment);
      expect(cardPayment.category, 'Pago de Tarjeta');
    });

    test('FinancialEngine.simulateDebtPayoff converts weekly/biweekly minimums and rolls over freed minimums', () {
      final biweeklyLoan = Account(
        id: 'loan_bw',
        name: 'Préstamo Quincenal',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 4000.0,
        minimumPayment: 500.0, // $1,000/month equivalent
        annualInterestRate: 24.0,
        paymentFrequency: LoanPaymentFrequency.biweekly,
        createdAt: DateTime(2027, 1, 1),
      );
      final monthlyLoanSameMin = biweeklyLoan.copyWith(
        id: 'loan_mo',
        paymentFrequency: LoanPaymentFrequency.monthly, // $500/month
      );

      final simBiweekly = FinancialEngine.simulateDebtPayoff(
        accounts: [biweeklyLoan],
        monthlyExtraBudget: 0,
        avalanche: true,
      );
      final simMonthly = FinancialEngine.simulateDebtPayoff(
        accounts: [monthlyLoanSameMin],
        monthlyExtraBudget: 0,
        avalanche: true,
      );
      expect(simBiweekly.monthsToPayoff, lessThan(simMonthly.monthsToPayoff));

      // Minimum rollover test: small debt paid off in month 1 rolls its $1,000 min into large debt
      final smallDebt = Account(
        id: 'd_small',
        name: 'TDC Chica',
        institution: 'Nu',
        type: AccountType.creditCard,
        balance: 1000.0,
        minimumPayment: 1000.0,
        annualInterestRate: 0.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final largeDebt = Account(
        id: 'd_large',
        name: 'TDC Grande',
        institution: 'BBVA',
        type: AccountType.creditCard,
        balance: 4000.0,
        minimumPayment: 1000.0,
        annualInterestRate: 0.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final simRollover = FinancialEngine.simulateDebtPayoff(
        accounts: [smallDebt, largeDebt],
        monthlyExtraBudget: 0,
        avalanche: false,
      );
      // Month 1: small=0 (1000), large=3000 (1000). Month 2: large=1000 (2000 rolled over). Month 3: large=0 (1000).
      expect(simRollover.monthsToPayoff, 3);
    });

    test('StatementAnalyzer parses single-line & CSV dates and fixes Dec-in-Jan loose date rollover', () {
      const csvText = '''
        Fecha,Concepto,Monto
        2026-11-15,OXXO Reforma,\$68.50
        16/11/2026,"Starbucks, CDMX","-\$125.00"
      ''';
      final csvRes = StatementAnalyzer.analyzeText(csvText);
      expect(csvRes.detectedMovements.length, 2);
      expect(csvRes.detectedMovements[0].date, DateTime(2026, 11, 15));
      expect(csvRes.detectedMovements[0].title, 'OXXO Reforma');
      expect(csvRes.detectedMovements[0].amount, 68.50);
      expect(csvRes.detectedMovements[1].date, DateTime(2026, 11, 16));
      expect(csvRes.detectedMovements[1].title, 'Starbucks, CDMX');
      expect(csvRes.detectedMovements[1].isPaymentOrRefund, isTrue);

      const singleLineText = '''
        14/10/2026 Supermercado Central \$450.25
      ''';
      final singleRes = StatementAnalyzer.analyzeText(singleLineText);
      expect(singleRes.detectedMovements.length, 1);
      expect(singleRes.detectedMovements.first.date, DateTime(2026, 10, 14));

      // Dec-in-Jan year rollover & invalid day rejection
      final janFallback = DateTime(2027, 1, 5);
      expect(
        StatementAnalyzer.parseLooseDate('22 dic 16:37', janFallback),
        DateTime(2026, 12, 22),
      );
      expect(
        StatementAnalyzer.parseLooseDate('31 feb 2027', janFallback),
        isNull,
      );
    });

    test('transfer balance reversal, reward recalculation on update, and linkOwnTransferToDestination favor balance', () async {
      final provider = await createTestProvider();
      final debit = Account(
        id: 'acc_deb',
        name: 'BBVA Débito',
        institution: 'BBVA',
        type: AccountType.debit,
        balance: 5000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final card = Account(
        id: 'acc_tdc',
        name: 'Plata Card',
        institution: 'Plata Card',
        type: AccountType.creditCard,
        balance: 300.0,
        rewardType: RewardType.cashback,
        rewardRate: 1.0,
        rewardTiers: const [
          CashbackTier(
            label: 'Restaurantes',
            rate: 5.0,
            keywords: ['restaurante', 'comida'],
          ),
        ],
        createdAt: DateTime(2027, 1, 1),
      );
      await provider.saveAccount(debit);
      await provider.saveAccount(card);

      // Transfer outflow reversal on deleteTransaction
      final transferTx = FinanceTransaction(
        id: 'tx_tr_1',
        accountId: debit.id,
        title: 'Transferencia a Nu',
        amount: 1000.0,
        type: TransactionType.transfer,
        category: 'Transferencia',
        date: DateTime(2027, 1, 2),
      );
      await provider.addTransaction(transferTx);
      expect(provider.accountById(debit.id)!.balance, closeTo(4000.0, 0.01));
      await provider.deleteTransaction(transferTx);
      expect(provider.accountById(debit.id)!.balance, closeTo(5000.0, 0.01));

      // Reward recalculation when category changes in updateTransaction
      final expTx = FinanceTransaction(
        id: 'tx_exp_1',
        accountId: card.id,
        title: 'Consumo Local',
        amount: 1000.0,
        type: TransactionType.expense,
        category: 'Otros',
        date: DateTime(2027, 1, 2),
      );
      await provider.addTransaction(expTx);
      expect(
        provider.accountById(card.id)!.accumulatedRewards,
        closeTo(10.0, 0.01),
      );
      await provider.updateTransaction(
        expTx,
        expTx.copyWith(category: 'Restaurantes'),
      );
      expect(
        provider.accountById(card.id)!.accumulatedRewards,
        closeTo(50.0, 0.01),
      );

      // linkOwnTransferToDestination preserves negative credit-in-favor balance
      final srcTx = FinanceTransaction(
        id: 'tx_src_favor',
        accountId: debit.id,
        title: 'Transferencia a Plata',
        amount: 2000.0,
        type: TransactionType.expense,
        category: 'Transferencia',
        date: DateTime(2027, 1, 3),
      );
      await provider.addTransaction(srcTx);
      await provider.linkOwnTransferToDestination(
        sourceTx: srcTx,
        destinationAccount: provider.accountById(card.id)!,
      );
      // Card balance was 1300 (300 + 1000); paying 2000 leaves -700 (saldo a favor)
      expect(provider.accountById(card.id)!.balance, closeTo(-700.0, 0.01));
      expect(provider.accountById(card.id)!.hasCreditFavorBalance, isTrue);
    });

    test('Account.estimatedGainSoFar, financingDaysFrom, and RecurringItem.nextPaymentDate edge cases', () {
      final newSavings = Account(
        id: 'sav_new',
        name: 'Cajita Nu',
        institution: 'Nu México',
        type: AccountType.savings,
        balance: 10000.0,
        principalInvested: 0.0,
        annualInterestRate: 12.0,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(newSavings.estimatedGainSoFar, 0.0);

      final card = Account(
        id: 'tdc_fin',
        name: 'TDC Demo',
        institution: 'BBVA',
        type: AccountType.creditCard,
        balance: 1000.0,
        statementCutDay: 10,
        paymentDueDay: 25, // 15 days after cut, NOT hardcoded 20
        createdAt: DateTime(2027, 1, 1),
      );
      // Purchase on Jan 5 -> nextCut Jan 10 -> due Jan 25 -> 20 days total (5 + 15)
      expect(card.financingDaysFrom(DateTime(2027, 1, 5)), 20);

      final futureAnchorWeekly = RecurringItem(
        id: 'rec_future',
        name: 'Renta Semanal',
        kind: RecurringKind.subscription,
        monthlyAmount: 500.0,
        frequency: PaymentFrequency.weekly,
        billingDay: 1,
        anchorDate: DateTime(2027, 2, 10),
        createdAt: DateTime(2027, 1, 1),
      );
      expect(
        futureAnchorWeekly.nextPaymentDate(DateTime(2027, 2, 1)),
        DateTime(2027, 2, 10),
      );

      final biweekly30 = RecurringItem(
        id: 'rec_bw30',
        name: 'Quincena',
        kind: RecurringKind.fixedIncome,
        monthlyAmount: 5000.0,
        frequency: PaymentFrequency.biweekly,
        biweeklyMode: BiweeklyScheduleMode.fixedMonthDays,
        billingDay: 15,
        secondBillingDay: 31,
        createdAt: DateTime(2027, 1, 1),
      );
      expect(
        biweekly30.nextPaymentDate(DateTime(2027, 1, 16)),
        DateTime(2027, 1, 31),
      );
    });

    test('MexicanBankCatalog shortens DiDi name and avoids short-alias false positives', () {
      final didi = MexicanBankCatalog.findByName('DiDi');
      expect(didi, isNotNull);
      expect(didi!.name, 'DiDi');
      expect(MexicanBankCatalog.findByName('Cuenta Anual'), isNull);
      expect(MexicanBankCatalog.findByName('Efectivo'), isNull);
      expect(MexicanBankCatalog.findByName('Nu México')?.id, 'nu');
    });

    test('DatabaseHelper.importBackupJson rejects invalid payloads without wiping data', () async {
      final provider = await createTestProvider();
      await provider.saveAccount(
        Account(
          id: 'keep_me',
          name: 'BBVA Débito',
          institution: 'BBVA',
          type: AccountType.debit,
          balance: 2500.0,
          createdAt: DateTime(2027, 1, 1),
        ),
      );

      await expectLater(
        () => DatabaseHelper.instance.importBackupJson('{}'),
        throwsFormatException,
      );
      await expectLater(
        () => DatabaseHelper.instance.importBackupJson(
          '{"app":"Other","accounts":[]}',
        ),
        throwsFormatException,
      );

      final stillThere = await DatabaseHelper.instance.getAccounts();
      expect(stillThere.length, 1);
      expect(stillThere.first.id, 'keep_me');
    });

    test('HybridAiAdvisor parses 2-digit/decimal amounts, uses credit-favor totals, and prints frequency suffix', () async {
      final cardFavor = Account(
        id: 'tdc_favor',
        name: 'Nu Crédito',
        institution: 'Nu México',
        type: AccountType.creditCard,
        balance: -500.0, // Saldo a favor
        createdAt: DateTime(2027, 1, 1),
      );
      final debit = Account(
        id: 'deb_1',
        name: 'BBVA Débito',
        institution: 'BBVA',
        type: AccountType.debit,
        balance: 2000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final biweeklyCredit = RecurringItem(
        id: 'bw_1',
        name: 'DiDi Préstamos',
        kind: RecurringKind.activeCredit,
        monthlyAmount: 850.0,
        frequency: PaymentFrequency.biweekly,
        billingDay: 15,
        totalInstallments: 12,
        paidInstallments: 4,
        isActive: true,
        createdAt: DateTime(2027, 1, 1),
      );

      final fixedReply = await HybridAiAdvisor.answer(
        question: '¿Cuáles son mis compromisos recurrentes?',
        accounts: [cardFavor, debit],
        transactions: const [],
        recurringItems: [biweeklyCredit],
        allowOnDeviceLlm: false,
      );
      expect(fixedReply.text, contains('/quincena'));

      final extra50Reply = await HybridAiAdvisor.answer(
        question: 'Tengo \$50 extra para deudas',
        accounts: [cardFavor, debit],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(extra50Reply.text, contains('\$50.00'));
    });

    test('ZenfiParser validates months, preserves explicit past year, clamps %, and handles comma decimals', () {
      const sample = '''
        Tu Score: 720 pts
        Uso de crédito: 125,5%
        Puntualidad: 98,5%
        Próxima actualización: 15 de ene 2025
      ''';
      final res = ZenfiParser.parseOcrText(sample, now: DateTime(2027, 1, 10));
      expect(res.score, 720);
      expect(res.utilizationPct, 100.0);
      expect(res.onTimePct, closeTo(98.5, 0.01));
      expect(res.nextUpdateDate, DateTime(2025, 1, 15));

      const invalidMonth = '''
        Tu Score: 700 pts
        Próxima actualización: 15/13/2027
      ''';
      final resInvalid = ZenfiParser.parseOcrText(
        invalidMonth,
        now: DateTime(2027, 1, 10),
      );
      expect(resInvalid.nextUpdateDate, isNull);
    });

    test('M1-R2: 4+ digit uncomma\'d currency amounts parse without 3-digit truncation across HybridAiAdvisor, BankNotificationParser, and StatementAnalyzer', () async {
      final debtCard = Account(
        id: 'tdc_r2',
        name: 'BBVA Azul',
        institution: 'BBVA',
        type: AccountType.creditCard,
        balance: 20000.0,
        annualInterestRate: 45.0,
        minimumPayment: 800.0,
        createdAt: DateTime(2027, 1, 1),
      );

      final r1500 = await HybridAiAdvisor.answer(
        question: 'Tengo \$1500 extra para deuda',
        accounts: [debtCard],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(r1500.text, contains('\$1,500.00'));

      final r150050 = await HybridAiAdvisor.answer(
        question: 'Tengo \$1500.50 extra para deuda',
        accounts: [debtCard],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(r150050.text, contains('\$1,500.50'));

      final r10000 = await HybridAiAdvisor.answer(
        question: 'Tengo \$10000 extra para deuda',
        accounts: [debtCard],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(r10000.text, contains('\$10,000.00'));

      final n1500 = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Amazon',
        text: 'Pagaste \$1500 en Amazon',
      );
      expect(n1500?.amount, closeTo(1500.0, 0.01));

      final n150050 = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Amazon',
        text: 'Pagaste \$1500.50 en Amazon',
      );
      expect(n150050?.amount, closeTo(1500.50, 0.01));

      final n10000 = BankNotificationParser.parse(
        packageName: 'com.revolut.revolut',
        title: 'Liverpool',
        text: 'Pagaste \$10000 en Liverpool',
      );
      expect(n10000?.amount, closeTo(10000.0, 0.01));

      final stmt = StatementAnalyzer.analyzeText(
        'Saldo total: \$1500.50\nPago mínimo: \$1200\nLímite de crédito: \$10000',
      );
      expect(stmt.currentBalance, closeTo(1500.50, 0.01));
      expect(stmt.minimumPayment, closeTo(1200.0, 0.01));
      expect(stmt.creditLimit, closeTo(10000.0, 0.01));
    });

    test('M1-R2: StatementAnalyzer rejects invalid calendar dates without rollover in due dates and movements', () {
      final invalidDue = StatementAnalyzer.analyzeText(
        'Fecha límite de pago: 31 feb 2026\nSaldo total: \$1,000.00',
      );
      expect(invalidDue.statementDueDate, isNull);
      expect(invalidDue.paymentDueDayDetected, isFalse);

      final invalidIsoMovement = StatementAnalyzer.analyzeText(
        '2026-02-31\n2026-02-31\nTienda Ejemplo\n\$250.00',
      );
      expect(invalidIsoMovement.detectedMovements, isEmpty);

      final invalidSingleLine = StatementAnalyzer.analyzeText(
        '2026-02-31 Tienda Ejemplo \$250.00',
      );
      expect(invalidSingleLine.detectedMovements, isEmpty);
    });

    test('M1-R2: transferBetweenAccounts and linkOwnTransferToDestination paying off a synced loan deactivate its RecurringItem and zero upcoming7DaysDueAmount', () async {
      final provider = await createTestProvider();
      final today = DateTime.now();
      final dueToday = DateTime(today.year, today.month, today.day);

      final debit = Account(
        id: 'deb_payoff',
        name: 'BBVA Débito',
        institution: 'BBVA',
        type: AccountType.debit,
        balance: 5000.0,
        createdAt: dueToday,
      );
      final loan1 = Account(
        id: 'loan_transfer_payoff',
        name: 'Préstamo Transfer',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 1000.0,
        minimumPayment: 500.0,
        paymentFrequency: LoanPaymentFrequency.weekly,
        paymentDueDay: dueToday.weekday,
        createdAt: dueToday,
      );
      await provider.saveAccount(debit);
      await provider.saveAccount(loan1);
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_loan_transfer_payoff',
          name: 'Préstamo Transfer',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 500.0,
          frequency: PaymentFrequency.weekly,
          billingDay: dueToday.weekday,
          accountId: loan1.id,
          totalInstallments: 4,
          paidInstallments: 2,
          remainingBalance: 1000.0,
          isActive: true,
          createdAt: dueToday,
        ),
      );

      expect(
        provider.recurringItems.any(
          (r) => r.accountId == loan1.id && r.isActive,
        ),
        isTrue,
      );
      expect(provider.upcoming7DaysDueAmount, closeTo(500.0, 0.01));

      await provider.transferBetweenAccounts(
        from: provider.accountById(debit.id)!,
        to: provider.accountById(loan1.id)!,
        amount: 1000.0,
      );

      final rec1 = provider.recurringItems.firstWhere(
        (r) => r.accountId == loan1.id,
      );
      expect(rec1.isActive, isFalse);
      expect(provider.upcoming7DaysDueAmount, closeTo(0.0, 0.01));

      // Now test linkOwnTransferToDestination paying off a second synced loan
      final loan2 = Account(
        id: 'loan_link_payoff',
        name: 'Préstamo Link',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 1200.0,
        minimumPayment: 600.0,
        paymentFrequency: LoanPaymentFrequency.weekly,
        paymentDueDay: dueToday.weekday,
        createdAt: dueToday,
      );
      await provider.saveAccount(loan2);
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_loan_link_payoff',
          name: 'Préstamo Link',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 600.0,
          frequency: PaymentFrequency.weekly,
          billingDay: dueToday.weekday,
          accountId: loan2.id,
          totalInstallments: 4,
          paidInstallments: 2,
          remainingBalance: 1200.0,
          isActive: true,
          createdAt: dueToday,
        ),
      );
      expect(provider.upcoming7DaysDueAmount, closeTo(600.0, 0.01));

      final srcTx = FinanceTransaction(
        id: 'tx_src_link_payoff',
        accountId: debit.id,
        title: 'Pago Préstamo Link',
        amount: 1200.0,
        type: TransactionType.expense,
        category: 'Transferencia',
        date: dueToday,
      );
      await provider.addTransaction(srcTx);
      await provider.linkOwnTransferToDestination(
        sourceTx: srcTx,
        destinationAccount: provider.accountById(loan2.id)!,
      );

      final rec2 = provider.recurringItems.firstWhere(
        (r) => r.accountId == loan2.id,
      );
      expect(rec2.isActive, isFalse);
      expect(provider.upcoming7DaysDueAmount, closeTo(0.0, 0.01));
    });

    test('M1-R2: unsynced and synced weekly loan due today produce identical upcoming7DaysDueAmount', () async {
      final provider = await createTestProvider();
      final today = DateTime.now();
      final dueToday = DateTime(today.year, today.month, today.day);

      final weeklyLoan = Account(
        id: 'loan_weekly_sym',
        name: 'Préstamo Semanal',
        institution: 'DiDi',
        type: AccountType.loan,
        balance: 2000.0,
        minimumPayment: 500.0,
        paymentFrequency: LoanPaymentFrequency.weekly,
        paymentDueDay: dueToday.weekday,
        createdAt: dueToday,
      );
      // 1. Unsynced weekly loan due today
      await provider.saveAccount(weeklyLoan);
      final unsyncedAmount = provider.upcoming7DaysDueAmount;
      expect(unsyncedAmount, closeTo(500.0, 0.01));

      // 2. Same weekly loan once synced with a RecurringItem
      await provider.saveRecurringItem(
        RecurringItem(
          id: 'rec_loan_weekly_sym',
          name: 'Préstamo Semanal',
          kind: RecurringKind.activeCredit,
          monthlyAmount: 500.0,
          frequency: PaymentFrequency.weekly,
          billingDay: dueToday.weekday,
          accountId: weeklyLoan.id,
          totalInstallments: 4,
          paidInstallments: 0,
          remainingBalance: 2000.0,
          isActive: true,
          createdAt: dueToday,
        ),
      );
      final syncedAmount = provider.upcoming7DaysDueAmount;
      expect(syncedAmount, closeTo(500.0, 0.01));
      expect(unsyncedAmount, closeTo(syncedAmount, 0.01));
    });

    test('M1-R2: HybridAiAdvisor prefers \$-prefixed amount over preceding bare numbers/CAT% and BankNotificationParser guards short bankName', () async {
      final debtCard = Account(
        id: 'tdc_pref',
        name: 'Nu Crédito',
        institution: 'Nu México',
        type: AccountType.creditCard,
        balance: 15000.0,
        annualInterestRate: 45.0,
        minimumPayment: 700.0,
        createdAt: DateTime(2027, 1, 1),
      );

      final rMonths = await HybridAiAdvisor.answer(
        question: 'Tengo 12 meses y quiero abonar \$2,000 extra para deuda',
        accounts: [debtCard],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(rMonths.text, contains('\$2,000.00'));

      final rCat = await HybridAiAdvisor.answer(
        question: 'Mi tarjeta tiene 45% CAT y tengo \$3,000 extra para deuda',
        accounts: [debtCard],
        transactions: const [],
        allowOnDeviceLlm: false,
      );
      expect(rCat.text, contains('\$3,000.00'));

      final annualAcc = Account(
        id: 'acc_anual',
        name: 'Cuenta Anual',
        institution: 'Otro Banco',
        type: AccountType.debit,
        balance: 5000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final nuAcc = Account(
        id: 'acc_nu',
        name: 'Cuenta Nu',
        institution: 'Nu México',
        type: AccountType.debit,
        balance: 3000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      final parsedShortNu = ParsedBankNotification(
        bankName: 'Nu',
        title: 'Compra',
        amount: 120.0,
        type: TransactionType.expense,
        category: 'Compras',
        rawText: 'Pagaste \$120 en tienda',
      );
      expect(
        BankNotificationParser.matchAccount(parsedShortNu, [annualAcc]),
        isNull,
      );
      expect(
        BankNotificationParser.matchAccount(parsedShortNu, [
          annualAcc,
          nuAcc,
        ])?.id,
        'acc_nu',
      );
    });

    test('M1-R3: Cify chat quick-transaction parses uncomma\'d 4+ digit expense and income amounts without truncation', () async {
      final provider = await createTestProvider();
      final bbva = Account(
        id: 'bbva_chat_r3',
        name: 'BBVA Débito',
        institution: 'BBVA',
        type: AccountType.debit,
        balance: 20000.0,
        createdAt: DateTime(2027, 1, 1),
      );
      await provider.saveAccount(bbva);

      await provider.sendAdvisorQuestion('Pagué \$1500 de renta con BBVA');
      final expenseTxs = provider.transactions
          .where(
            (t) => t.accountId == bbva.id && t.type == TransactionType.expense,
          )
          .toList();
      expect(expenseTxs.length, 1);
      expect(expenseTxs.first.amount, closeTo(1500.0, 0.01));
      expect(provider.accountById(bbva.id)!.balance, closeTo(18500.0, 0.01));

      await provider.sendAdvisorQuestion('Me depositaron \$12000 en BBVA');
      final incomeTxs = provider.transactions
          .where(
            (t) => t.accountId == bbva.id && t.type == TransactionType.income,
          )
          .toList();
      expect(incomeTxs.length, 1);
      expect(incomeTxs.first.amount, closeTo(12000.0, 0.01));
      expect(provider.accountById(bbva.id)!.balance, closeTo(30500.0, 0.01));

      await provider.sendAdvisorQuestion('Pagué \$1,250.50 de luz con BBVA');
      expect(provider.accountById(bbva.id)!.balance, closeTo(29249.50, 0.01));
    });

    test('M1-R3: StatementAnalyzer Revolut RevPoints OCR parses uncomma\'d 4+ digit points balance without truncation', () {
      // Fallback branch (afterPlan) with uncomma'd 4-digit RevPoints balance
      const revPointsFallbackOcr = '''
        RevPoints
        Plan Premium
        13 ene
        1500
        Canjear
        Salas VIP
        Gana puntos por cada \$100 gastados
      ''';
      final fallbackRes = StatementAnalyzer.analyzeText(revPointsFallbackOcr);
      expect(fallbackRes.bankName, 'Revolut');
      expect(fallbackRes.detectedAccounts, hasLength(1));
      expect(
        fallbackRes.detectedAccounts.first.detectedRewardsBalance,
        closeTo(1500.0, 0.01),
      );

      // Direct beforeRatePts branch with uncomma'd 4-digit RevPoints balance
      const revPointsBeforeRateOcr = '''
        RevPoints
        Premium
        2450
        6 puntos / \$100 gastados
        Mejorar plan
      ''';
      final directRes = StatementAnalyzer.analyzeText(revPointsBeforeRateOcr);
      expect(directRes.bankName, 'Revolut');
      expect(directRes.detectedAccounts, hasLength(1));
      expect(
        directRes.detectedAccounts.first.detectedRewardsBalance,
        closeTo(2450.0, 0.01),
      );
    });
  });
}
