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
        text: 'Compra aprobada por \$285.50 en Starbucks con tarjeta terminación 9042',
      );

      expect(parsed, isNotNull);
      expect(parsed!.bankName, 'Nu México');
      expect(parsed.amount, 285.50);
      expect(parsed.type, TransactionType.expense);
      expect(parsed.lastFourDigits, '9042');
      expect(parsed.category, 'Alimentos');
    });

    test('parses BBVA deposit as income', () {
      final parsed = BankNotificationParser.parse(
        packageName: 'com.bancomer.mbanking',
        title: 'BBVA',
        text: 'Recibiste un depósito por \$15,200.00 en tu cuenta 4821',
      );

      expect(parsed, isNotNull);
      expect(parsed!.bankName, 'BBVA');
      expect(parsed.amount, 15200.00);
      expect(parsed.type, TransactionType.income);
      expect(parsed.lastFourDigits, '4821');
    });
  });

  group('StatementAnalyzer', () {
    test('extracts credit card figures and predicts recommended payment', () {
      const sampleStatement = '''
        BBVA México - Estado de Cuenta Tarjeta **** 4821
        Saldo al corte: \$12,400.00
        Pago mínimo: \$950.00
        Pago para no generar intereses: \$8,600.00
        Fecha límite de pago: 21 de enero
        CAT promedio: 68.4%
      ''';

      final result = StatementAnalyzer.analyzeText(sampleStatement);

      expect(result.bankName, 'BBVA');
      expect(result.lastFourDigits, '4821');
      expect(result.currentBalance, 12400.00);
      expect(result.minimumPayment, 950.00);
      expect(result.minimumPaymentPredicted, isFalse);
      expect(result.noInterestPayment, 8600.00);
      expect(result.noInterestPaymentPredicted, isFalse);
      expect(result.recommendedPayment, 8600.00);
      expect(result.paymentDueDay, 21);
      expect(result.annualInterestRate, 68.4);
    });

    test('predicts minimum and no-interest payments when omitted in statement', () {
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
    });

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
    test('starts with zero preloaded accounts and supports AI + JSON backup', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 2,
          onCreate: DatabaseHelper.onCreateDb,
        ),
      );
      DatabaseHelper.instance.setTestDatabase(db);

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

      await db.close();
    });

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
        rappi.effectiveRewardRateFor(title: 'SUPER RAPPI', category: 'Alimentos'),
        3.0,
      );
      expect(
        rappi.effectiveRewardRateFor(title: 'Rappi Pro Black', category: 'Suscripciones'),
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
        didi.effectiveRewardRateFor(title: 'Pemex Reforma', category: 'Transporte'),
        2.0,
      );
    });

    test('Revolut daily-yield savings and notification parsing work accurately', () {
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
    });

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

      expect(SubscriptionDetector.matchSubscriptionName('SmartFit'), 'SmartFit');
      expect(SubscriptionDetector.matchSubscriptionName('Mercado Pago - Telmex'), 'Telmex');
      expect(SubscriptionDetector.matchSubscriptionName('Google Boo Dating App'), 'Boo Dating App');
      expect(SubscriptionDetector.looksLikeSalary('Depósito SPEI', 'Pago de nómina quincenal'), isTrue);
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
        7412
        SmartFit
        679.00
        20-11-2026
        7412
        DIDI MOBILITY MEXICO
        154.49
        18-11-2026
        7412
        ATT APP PS
        1,246.15
      ''';
      final didi = StatementAnalyzer.analyzeText(didiText);
      expect(didi.bankName, 'DiDi Card');
      expect(didi.detectedMovements.length, 3);
      expect(didi.detectedMovements.first.title, 'SmartFit');
      expect(didi.detectedMovements.first.amount, 679.0);
      expect(MerchantCategorizer.categorize('SmartFit'), 'Suscripciones');
      expect(MerchantCategorizer.categorize('DIDI MOBILITY MEXICO'), 'Transporte');
      expect(MerchantCategorizer.categorize('Farmacias Del Ahorro'), 'Salud');
      expect(MerchantCategorizer.categorize('TAQUERIA EL CARBONCITO'), 'Alimentos');
      expect(MerchantCategorizer.categorize('KSK*ECOMM RIOT GAMES'), 'Entretenimiento');

      final contractReply = await HybridAiAdvisor.answer(
        question: '¿Me conviene esta tarjeta?',
        accounts: const [],
        transactions: const [],
        attachmentLabel: 'Contrato_TDC.pdf',
        attachmentText:
            'Carátula de Tarjeta de Crédito. CAT promedio 89.5% sin IVA. Tasa anual 62.0%. Sin anualidad.',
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
      expect(cetesRes.detectedAccounts[0].suggestedName, 'Cetesdirecto BONDDIA');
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
        text: 'López Mendoza María Fernanda te envió un pago. Presiona aquí para obtener más información',
      );
      expect(received, isNotNull);
      expect(received!.title, 'De López Mendoza María Fernanda');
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
        text: 'Tu pago de M\$3,500 a Javier Barrios Santiesteban está programado para mañana',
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
      expect(savRes.detectedAccounts.first.suggestedType, AccountType.revolutSavings);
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
        LJ LESLIE JAKELIN SALAS ELIZARRARAS | +\$170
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
        name: 'SISTEMAS LINUX MINIMOS',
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
        ID de solicitud | DD0028001202609100312006a0fa9
        Cuenta receptora | Mercado Pago W(8693)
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
      expect(res.detectedAccounts.first.suggestedType, AccountType.revolutSavings);
      expect(res.detectedAccounts.first.balance, closeTo(3444.64, 0.01));
      expect(res.detectedAccounts.first.annualInterestRate, closeTo(15.0, 0.01));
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
      expect(favorCard.needsMonthlyCashbackUpdate(DateTime(2027, 1, 15)), isTrue);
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
      expect(CashbackPresets.forBankName('Revolut')?.rewardType, RewardType.points);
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
      expect(plataTiers.map((t) => t.label), containsAll(['Ropa', 'Entretenimiento', 'Música', 'Transporte']));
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

    test('isInternalOwnTransfer distinguishes Revolut savings moves from third-party transfers like A Balams', () {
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
        title: 'A Balams',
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
      expect(CashbackPresets.forBankName('Banamex Joy')?.rewardType, RewardType.points);
      expect(CashbackPresets.forBankName('Banorte OneUp')?.rewardType, RewardType.points);
      expect(CashbackPresets.forBankName('Mercado Pago')?.rewardType, RewardType.cashback);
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
      FinanceTransaction mk(String title, {TransactionType type = TransactionType.expense}) =>
          FinanceTransaction(
            id: 't1',
            accountId: 'a1',
            title: title,
            amount: 100.0,
            type: type,
            category: 'Transferencia',
            date: DateTime(2026, 12, 14),
            source: TransactionSource.manual,
          );

      expect(FinanceProvider.isInternalOwnTransfer(mk('De Rendimientos Diarios', type: TransactionType.interestYield)), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('A Rendimientos Diarios', type: TransactionType.interestYield)), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('Desde MXN Debts', type: TransactionType.income)), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('Instant Access Savings > Personal', type: TransactionType.income)), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('A DidiCuenta')), isTrue);
      expect(FinanceProvider.isInternalOwnTransfer(mk('A DidiCard')), isTrue);
      // Third-party transfers MUST remain non-internal!
      expect(FinanceProvider.isInternalOwnTransfer(mk('A Balams')), isFalse);
      expect(FinanceProvider.normalizeText('Metrobús'), FinanceProvider.normalizeText('Metrobus'));
    });

    test('MexicanBankCatalog covers major Mexican banks with accurate Debit vs Credit rewards and Revolut MX plans', () {
      expect(MexicanBankCatalog.banks.length, greaterThanOrEqualTo(40));

      final revolut = MexicanBankCatalog.findByName('Revolut');
      expect(revolut, isNotNull);
      expect(revolut!.debitReward.rewardType, RewardType.points);
      expect(revolut.debitReward.baseRate, 1.0);
      expect(revolut.creditReward.baseRate, 3.5);

      final premium = MexicanBankCatalog.revolutPlans
          .firstWhere((p) => p.name == 'Premium');
      expect(premium.debitPointsPer100Mxn, 1.0);
      expect(premium.creditPointsPer100Mxn, 6.0);
      final ultra = MexicanBankCatalog.revolutPlans
          .firstWhere((p) => p.name == 'Ultra');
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
      final r1 = CashbackScreenshotParser.parseRewardsScreenshot(rappiCashbackShot);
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
      expect(plata.effectiveRewardRateFor(title: '', category: 'Ropa'), closeTo(5.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: '', category: 'Música'), closeTo(5.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: '', category: 'Gasolina'), closeTo(0.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: '', category: 'Supermercado'), closeTo(0.0, 0.01));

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
          CashbackTier(label: 'Todas las compras', rate: 1.0, keywords: ['general']),
          CashbackTier(label: 'Rappi', rate: 3.0, keywords: ['rappi']),
        ],
      );
      expect(rappi.effectiveRewardRateFor(title: '', category: 'Gasolina'), closeTo(1.0, 0.01));
      expect(rappi.effectiveRewardRateFor(title: 'Rappi Pedido', category: 'Alimentos'), closeTo(3.0, 0.01));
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
          CashbackTier(label: 'Transporte', rate: 5.0, keywords: ['transporte']),
          CashbackTier(label: 'Entretenimiento', rate: 5.0, keywords: ['entretenimiento']),
        ],
      );
      expect(plataLegacy.effectiveRewardRateFor(title: '', category: 'Ropa'), closeTo(5.0, 0.01));
      expect(plataLegacy.effectiveRewardRateFor(title: '', category: 'Supermercados'), closeTo(0.0, 0.01));
      expect(plataLegacy.effectiveRewardRateFor(title: '', category: 'Gasolina'), closeTo(0.0, 0.01));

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
      expect(plata.effectiveRewardRateFor(title: '', category: 'Supermercados'), closeTo(0.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: '', category: 'DiDi'), closeTo(0.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: '', category: 'Transporte'), closeTo(5.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: 'Autobuses ADO', category: 'Viajes'), closeTo(5.0, 0.01));
      expect(plata.effectiveRewardRateFor(title: 'Supermercado Soriana', category: 'Supermercados'), closeTo(0.0, 0.01));
    });

    test('StatementAnalyzer preserves internal HH:mm chronological order on Revolut screenshots', () {
      const revolutShot = '''
        \$150.00
        Saldo actual
        Hoy | -\$3,450
        Amazon | -\$50
        09:38
        Javier Barrios Santiesteban | -\$3,500
        01:17
        Balams | -\$70
        01:12
        LESLIE JAKELIN SALAS ELIZARRARAS | +\$170
        00:38
      ''';
      final res = StatementAnalyzer.analyzeText(revolutShot);
      expect(res.detectedMovements.length, 4);
      expect(res.detectedMovements[0].title, 'Amazon');
      expect(res.detectedMovements[1].title, 'Javier Barrios Santiesteban');
      expect(res.detectedMovements[2].title, 'Balams');
      expect(res.detectedMovements[3].title, 'LESLIE JAKELIN SALAS ELIZARRARAS');
      expect(res.detectedMovements[0].date.isAfter(res.detectedMovements[1].date), isTrue);
      expect(res.detectedMovements[1].date.isAfter(res.detectedMovements[2].date), isTrue);
      expect(res.detectedMovements[2].date.isAfter(res.detectedMovements[3].date), isTrue);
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
          mk('A Balams'),
          bankHolderName: holder,
        ),
        isFalse,
      );
      expect(
        FinanceProvider.isInternalOwnTransfer(
          mk('A Javier Barrios Santiesteban'),
          bankHolderName: holder,
        ),
        isFalse,
      );

      // Person name extraction for once-only prompt
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('A Juan Pérez García'),
        'Juan Pérez García',
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('Transferencia a JUAN PEREZ GARCIA'),
        'JUAN PEREZ GARCIA',
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('A DidiCuenta'),
        isNull,
      );
      expect(
        FinanceProvider.extractPersonNameFromTransferTitle('A Balams'),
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
      expect(biweeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 10)), DateTime(2027, 1, 15));
      expect(biweeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 16)), DateTime(2027, 1, 30));
      expect(biweeklyLoan.nextPaymentDueDate(DateTime(2027, 2, 16)), DateTime(2027, 2, 28));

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
      expect(weeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 1)), DateTime(2027, 1, 1));
      expect(weeklyLoan.nextPaymentDueDate(DateTime(2027, 1, 2)), DateTime(2027, 1, 8));

      // Serialization round-trip
      final roundTrip = Account.fromMap(biweeklyLoan.toMap());
      expect(roundTrip.paymentFrequency, LoanPaymentFrequency.biweekly);
      expect(roundTrip.secondPaymentDueDay, 30);
    });
  });
}
