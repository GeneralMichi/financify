import 'package:financify/data/database_helper.dart';
import 'package:financify/models/account.dart';
import 'package:financify/models/transaction.dart';
import 'package:financify/services/financial_engine.dart';
import 'package:financify/services/hybrid_ai_advisor.dart';
import 'package:financify/services/notification_parser.dart';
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
      // 1% monthly compound for 6 months: 10000 * (1.01^6) ≈ 10615.20
      expect(pts.last.balance, closeTo(10615.20, 0.1));
    });
  });

  group('HybridAiAdvisor & Local SQLite Backup', () {
    test('answers extra money debt question offline with deterministic plan', () async {
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: DatabaseHelper.onCreateDb,
        ),
      );
      DatabaseHelper.instance.setTestDatabase(db);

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
      await DatabaseHelper.instance.importBackupJson(backupJson);
      final restoredAccounts = await DatabaseHelper.instance.getAccounts();
      expect(restoredAccounts.length, accounts.length);

      await db.close();
    });
  });
}
