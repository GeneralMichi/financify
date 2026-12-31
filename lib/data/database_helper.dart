import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/account.dart';
import '../models/chat_message.dart';
import '../models/transaction.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static Database? _database;

  DatabaseHelper._internal();

  /// Allows injecting an in-memory database in unit tests.
  void setTestDatabase(Database db) {
    _database = db;
  }

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDb();
    return _database!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'financify_local.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: onCreateDb,
    );
  }

  static Future<void> onCreateDb(Database db, int version) async {
    await db.execute('''
      CREATE TABLE accounts (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        institution TEXT NOT NULL,
        type TEXT NOT NULL,
        balance REAL NOT NULL,
        last_four_digits TEXT NOT NULL,
        credit_limit REAL NOT NULL,
        no_interest_payment REAL NOT NULL,
        minimum_payment REAL NOT NULL,
        annual_interest_rate REAL NOT NULL,
        payment_due_day INTEGER NOT NULL,
        reward_type TEXT NOT NULL,
        reward_rate REAL NOT NULL,
        accumulated_rewards REAL NOT NULL,
        principal_invested REAL NOT NULL,
        color_hex INTEGER NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        account_id TEXT NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        type TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        source TEXT NOT NULL,
        notes TEXT NOT NULL,
        raw_notification TEXT,
        FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE chat_messages (
        id TEXT PRIMARY KEY,
        is_user INTEGER NOT NULL,
        text TEXT NOT NULL,
        engine_tag TEXT NOT NULL,
        timestamp TEXT NOT NULL
      )
    ''');

    await _seedInitialData(db);
  }

  static Future<void> _seedInitialData(Database db) async {
    final now = DateTime.now();
    final accounts = [
      Account(
        id: 'acc_debit_bbva',
        name: 'Débito Nómina',
        institution: 'BBVA',
        type: AccountType.debit,
        balance: 18450.00,
        lastFourDigits: '4821',
        colorHex: 0xFF7B9BFF,
        createdAt: now.subtract(const Duration(days: 90)),
      ),
      Account(
        id: 'acc_tdc_nu',
        name: 'Tarjeta Nu Morada',
        institution: 'Nu México',
        type: AccountType.creditCard,
        balance: 9840.50,
        lastFourDigits: '9042',
        creditLimit: 32000.00,
        noInterestPayment: 6420.50,
        minimumPayment: 980.00,
        annualInterestRate: 78.5,
        paymentDueDay: 18,
        rewardType: RewardType.cashback,
        rewardRate: 2.0,
        accumulatedRewards: 342.80,
        colorHex: 0xFF6E35E8,
        createdAt: now.subtract(const Duration(days: 120)),
      ),
      Account(
        id: 'acc_tdc_banamex',
        name: 'Oro Rewards',
        institution: 'Banamex',
        type: AccountType.creditCard,
        balance: 14250.00,
        lastFourDigits: '3317',
        creditLimit: 45000.00,
        noInterestPayment: 8150.00,
        minimumPayment: 1425.00,
        annualInterestRate: 62.4,
        paymentDueDay: 24,
        rewardType: RewardType.points,
        rewardRate: 1.5,
        accumulatedRewards: 4850,
        colorHex: 0xFF4F46E5,
        createdAt: now.subtract(const Duration(days: 160)),
      ),
      Account(
        id: 'acc_cetes',
        name: 'Cetes Directo 28d',
        institution: 'Cetesdirecto',
        type: AccountType.cetes,
        balance: 64121.00,
        lastFourDigits: '7701',
        annualInterestRate: 10.25,
        principalInvested: 58880.50,
        colorHex: 0xFF10B981,
        createdAt: now.subtract(const Duration(days: 180)),
      ),
      Account(
        id: 'acc_savings_nu',
        name: 'Cajita Ahorro',
        institution: 'Nu México',
        type: AccountType.savings,
        balance: 25600.00,
        lastFourDigits: '1120',
        annualInterestRate: 12.0,
        principalInvested: 24200.00,
        colorHex: 0xFF0EA5E9,
        createdAt: now.subtract(const Duration(days: 100)),
      ),
    ];

    for (final acc in accounts) {
      await db.insert('accounts', acc.toMap());
    }

    final txs = [
      FinanceTransaction(
        id: 'tx_1',
        accountId: 'acc_debit_bbva',
        title: 'Depósito Nómina Quincenal',
        amount: 21500.00,
        type: TransactionType.income,
        category: 'Nómina',
        date: now.subtract(const Duration(days: 2)),
        source: TransactionSource.notification,
        notes: 'Detectado automáticamente',
      ),
      FinanceTransaction(
        id: 'tx_2',
        accountId: 'acc_tdc_nu',
        title: 'Starbucks Reforma',
        amount: 145.00,
        type: TransactionType.expense,
        category: 'Alimentos',
        date: now.subtract(const Duration(days: 1, hours: 3)),
        source: TransactionSource.notification,
        notes: 'Compra con tarjeta terminación 9042',
      ),
      FinanceTransaction(
        id: 'tx_3',
        accountId: 'acc_tdc_nu',
        title: 'Amazon Prime',
        amount: 99.00,
        type: TransactionType.expense,
        category: 'Suscripciones',
        date: now.subtract(const Duration(days: 3)),
        source: TransactionSource.notification,
      ),
      FinanceTransaction(
        id: 'tx_4',
        accountId: 'acc_tdc_nu',
        title: 'Supermercado HEB',
        amount: 1890.50,
        type: TransactionType.expense,
        category: 'Alimentos',
        date: now.subtract(const Duration(days: 4)),
        source: TransactionSource.notification,
      ),
      FinanceTransaction(
        id: 'tx_5',
        accountId: 'acc_tdc_banamex',
        title: 'Uber Viajes',
        amount: 320.00,
        type: TransactionType.expense,
        category: 'Transporte',
        date: now.subtract(const Duration(days: 5)),
        source: TransactionSource.manual,
      ),
      FinanceTransaction(
        id: 'tx_6',
        accountId: 'acc_debit_bbva',
        title: 'Renta Departamento',
        amount: 7500.00,
        type: TransactionType.expense,
        category: 'Hogar',
        date: now.subtract(const Duration(days: 6)),
        source: TransactionSource.manual,
      ),
      FinanceTransaction(
        id: 'tx_7',
        accountId: 'acc_cetes',
        title: 'Rendimiento Mensual Estimado',
        amount: 547.70,
        type: TransactionType.interestYield,
        category: 'Ahorro / Inversión',
        date: now.subtract(const Duration(days: 7)),
        source: TransactionSource.manual,
      ),
      FinanceTransaction(
        id: 'tx_8',
        accountId: 'acc_cetes',
        title: 'Aportación Cetes',
        amount: 3000.00,
        type: TransactionType.income,
        category: 'Ahorro / Inversión',
        date: now.subtract(const Duration(days: 10)),
        source: TransactionSource.manual,
      ),
      FinanceTransaction(
        id: 'tx_9',
        accountId: 'acc_tdc_banamex',
        title: 'Spotify Duo',
        amount: 169.00,
        type: TransactionType.expense,
        category: 'Suscripciones',
        date: now.subtract(const Duration(days: 11)),
        source: TransactionSource.notification,
      ),
      FinanceTransaction(
        id: 'tx_10',
        accountId: 'acc_tdc_nu',
        title: 'Cinepolis VIP',
        amount: 640.00,
        type: TransactionType.expense,
        category: 'Entretenimiento',
        date: now.subtract(const Duration(days: 14)),
        source: TransactionSource.manual,
      ),
    ];

    for (final tx in txs) {
      await db.insert('transactions', tx.toMap());
    }

    await db.insert(
      'chat_messages',
      ChatMessage(
        id: 'msg_welcome',
        isUser: false,
        text:
            'Hola, soy tu Asesor Financiero 100% local. Todos tus datos permanecen en tu dispositivo.\n\n'
            'Puedes preguntarme cosas como:\n'
            '• "Tengo \$5,000 extra, ¿a qué tarjeta conviene abonarlos?"\n'
            '• "Compara avalancha vs bola de nieve para mis deudas"\n'
            '• "¿Cuánto he gastado este mes y en qué categoría?"\n'
            '• "¿Cuánto me darán mis inversiones en 6 meses?"',
        engineTag: 'Motor Financiero Local',
        timestamp: now,
      ).toMap(),
    );
  }

  // Accounts CRUD
  Future<List<Account>> getAccounts() async {
    final db = await database;
    final rows = await db.query('accounts', orderBy: 'created_at ASC');
    return rows.map(Account.fromMap).toList();
  }

  Future<void> upsertAccount(Account account) async {
    final db = await database;
    await db.insert(
      'accounts',
      account.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteAccount(String id) async {
    final db = await database;
    await db.delete('transactions', where: 'account_id = ?', whereArgs: [id]);
    await db.delete('accounts', where: 'id = ?', whereArgs: [id]);
  }

  // Transactions CRUD
  Future<List<FinanceTransaction>> getTransactions() async {
    final db = await database;
    final rows = await db.query('transactions', orderBy: 'date DESC');
    return rows.map(FinanceTransaction.fromMap).toList();
  }

  Future<void> upsertTransaction(FinanceTransaction tx) async {
    final db = await database;
    await db.insert(
      'transactions',
      tx.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteTransaction(String id) async {
    final db = await database;
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  // Chat Messages
  Future<List<ChatMessage>> getChatMessages() async {
    final db = await database;
    final rows = await db.query('chat_messages', orderBy: 'timestamp ASC');
    return rows.map(ChatMessage.fromMap).toList();
  }

  Future<void> insertChatMessage(ChatMessage msg) async {
    final db = await database;
    await db.insert(
      'chat_messages',
      msg.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearChatMessages() async {
    final db = await database;
    await db.delete('chat_messages');
  }

  // Local Backup & Restore (JSON)
  Future<String> exportBackupJson() async {
    final accounts = await getAccounts();
    final transactions = await getTransactions();
    final payload = {
      'app': 'Financify',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'accounts': accounts.map((a) => a.toMap()).toList(),
      'transactions': transactions.map((t) => t.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importBackupJson(String jsonString) async {
    final decoded = jsonDecode(jsonString) as Map<String, dynamic>;
    final rawAccounts = (decoded['accounts'] as List<dynamic>?) ?? [];
    final rawTransactions = (decoded['transactions'] as List<dynamic>?) ?? [];

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('accounts');
      for (final a in rawAccounts) {
        final acc = Account.fromMap(Map<String, dynamic>.from(a as Map));
        await txn.insert('accounts', acc.toMap());
      }
      for (final t in rawTransactions) {
        final tx = FinanceTransaction.fromMap(Map<String, dynamic>.from(t as Map));
        await txn.insert('transactions', tx.toMap());
      }
    });
  }

  // Local CSV Export for monthly/full history
  Future<String> exportTransactionsCsv({DateTime? month}) async {
    final accounts = await getAccounts();
    final accNames = {for (final a in accounts) a.id: a.name};
    var txs = await getTransactions();
    if (month != null) {
      txs = txs
          .where((t) => t.date.year == month.year && t.date.month == month.month)
          .toList();
    }
    final buffer = StringBuffer()
      ..writeln('Fecha,Cuenta,Concepto,Tipo,Categoria,Monto,Origen,Notas');
    for (final tx in txs) {
      final acc = _csvEscape(accNames[tx.accountId] ?? tx.accountId);
      final title = _csvEscape(tx.title);
      final cat = _csvEscape(tx.category);
      final notes = _csvEscape(tx.notes);
      buffer.writeln(
        '${tx.date.toIso8601String()},$acc,$title,${tx.type.label},$cat,${tx.amount.toStringAsFixed(2)},${tx.source.label},$notes',
      );
    }
    return buffer.toString();
  }

  static String _csvEscape(String input) {
    if (input.contains(',') || input.contains('"') || input.contains('\n')) {
      return '"${input.replaceAll('"', '""')}"';
    }
    return input;
  }
}
