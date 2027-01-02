import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/account.dart';
import '../models/chat_message.dart';
import '../models/recurring_item.dart';
import '../models/transaction.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static Database? _database;

  static const Set<String> legacySampleAccountIds = {
    'acc_debit_bbva',
    'acc_tdc_nu',
    'acc_tdc_banamex',
    'acc_cetes',
    'acc_savings_nu',
  };

  DatabaseHelper._internal();

  /// Allows injecting an in-memory database in unit tests.
  void setTestDatabase(Database db) {
    _database = db;
  }

  /// Clears the cached database reference for clean test teardown.
  void resetTestDatabase() {
    _database = null;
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
      version: 7,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: onCreateDb,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          try {
            await db.execute(
              "ALTER TABLE accounts ADD COLUMN reward_tiers_json TEXT NOT NULL DEFAULT '[]'",
            );
          } catch (_) {}
          await _createRecurringItemsTable(db);
        }
        if (oldVersion < 4) {
          try {
            await db.execute(
              "ALTER TABLE recurring_items ADD COLUMN frequency TEXT NOT NULL DEFAULT 'monthly'",
            );
          } catch (_) {}
          await _insertWelcomeMessage(db);
        }
        if (oldVersion < 5) {
          try {
            await db.execute(
              'ALTER TABLE accounts ADD COLUMN statement_cut_day INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
          try {
            await db.execute(
              "ALTER TABLE recurring_items ADD COLUMN biweekly_mode TEXT NOT NULL DEFAULT 'fixedMonthDays'",
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE recurring_items ADD COLUMN second_billing_day INTEGER NOT NULL DEFAULT 30',
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE recurring_items ADD COLUMN anchor_date TEXT',
            );
          } catch (_) {}
        }
        if (oldVersion < 6) {
          try {
            await db.execute(
              'ALTER TABLE accounts ADD COLUMN parent_account_id TEXT',
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE accounts ADD COLUMN cashback_categories_month TEXT',
            );
          } catch (_) {}
        }
        if (oldVersion < 7) {
          try {
            await db.execute(
              "ALTER TABLE accounts ADD COLUMN payment_frequency TEXT NOT NULL DEFAULT 'monthly'",
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE accounts ADD COLUMN second_payment_due_day INTEGER NOT NULL DEFAULT 0',
            );
          } catch (_) {}
        }
      },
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
        statement_cut_day INTEGER NOT NULL DEFAULT 0,
        payment_frequency TEXT NOT NULL DEFAULT 'monthly',
        second_payment_due_day INTEGER NOT NULL DEFAULT 0,
        reward_type TEXT NOT NULL,
        reward_rate REAL NOT NULL,
        accumulated_rewards REAL NOT NULL,
        reward_tiers_json TEXT NOT NULL DEFAULT '[]',
        principal_invested REAL NOT NULL,
        color_hex INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        parent_account_id TEXT,
        cashback_categories_month TEXT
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

    await _createRecurringItemsTable(db);
    await _insertWelcomeMessage(db);
  }

  static Future<void> _createRecurringItemsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recurring_items (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        monthly_amount REAL NOT NULL,
        frequency TEXT NOT NULL DEFAULT 'monthly',
        biweekly_mode TEXT NOT NULL DEFAULT 'fixedMonthDays',
        billing_day INTEGER NOT NULL,
        second_billing_day INTEGER NOT NULL DEFAULT 30,
        anchor_date TEXT,
        account_id TEXT,
        category TEXT NOT NULL,
        total_installments INTEGER NOT NULL,
        paid_installments INTEGER NOT NULL,
        total_original_amount REAL NOT NULL,
        remaining_balance REAL NOT NULL,
        interest_rate REAL NOT NULL,
        is_active INTEGER NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _insertWelcomeMessage(Database db) async {
    await db.insert(
      'chat_messages',
      ChatMessage(
        id: 'msg_welcome',
        isUser: false,
        text:
            '¡Hola! Soy **Cify**, tu asesor financiero 100% local en Financify. Todos tus datos permanecen privados en tu dispositivo.\n\n'
            'Agrega tus cuentas, sube un estado de cuenta (PDF/CSV) o capturas de pantalla y pregúntame cosas como:\n'
            '• "Tengo \$5,000 extra, ¿a qué tarjeta conviene abonarlos?"\n'
            '• "Compara avalancha vs bola de nieve para mis deudas"\n'
            '• "¿Cuánto he gastado este mes y en qué categoría?"\n'
            '• "¿Cuánto me darán mis inversiones en 6 meses?"\n'
            '• También puedes adjuntar un contrato de TDC o préstamo (PDF/foto) para analizar si te conviene.',
        engineTag: 'Cify · Motor Financiero Local',
        timestamp: DateTime.now(),
      ).toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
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
    final map = account.toMap();
    final updated = await db.update(
      'accounts',
      map,
      where: 'id = ?',
      whereArgs: [account.id],
    );
    if (updated == 0) {
      await db.insert('accounts', map);
    }
  }

  Future<void> deleteAccount(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'transactions',
        where: 'account_id = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'recurring_items',
        where: 'account_id = ?',
        whereArgs: [id],
      );
      await txn.update(
        'accounts',
        {'parent_account_id': null},
        where: 'parent_account_id = ?',
        whereArgs: [id],
      );
      await txn.delete('accounts', where: 'id = ?', whereArgs: [id]);
    });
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

  // Recurring Items (Subscriptions & Active Credits / MSI)
  Future<List<RecurringItem>> getRecurringItems() async {
    final db = await database;
    final rows = await db.query('recurring_items', orderBy: 'billing_day ASC');
    return rows.map(RecurringItem.fromMap).toList();
  }

  Future<void> upsertRecurringItem(RecurringItem item) async {
    final db = await database;
    await db.insert(
      'recurring_items',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteRecurringItem(String id) async {
    final db = await database;
    await db.delete('recurring_items', where: 'id = ?', whereArgs: [id]);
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
    await _insertWelcomeMessage(db);
  }

  /// Clears all local accounts, transactions, recurring items, and chat history.
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('accounts');
      await txn.delete('recurring_items');
      await txn.delete('chat_messages');
    });
    await _insertWelcomeMessage(db);
  }

  /// Removes only legacy v1.0.0 preloaded sample accounts & transactions.
  Future<void> clearLegacySampleData() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final id in legacySampleAccountIds) {
        await txn.delete(
          'transactions',
          where: 'account_id = ?',
          whereArgs: [id],
        );
        await txn.delete('accounts', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  // Local Backup & Restore (JSON)
  Future<String> exportBackupJson() async {
    final accounts = await getAccounts();
    final transactions = await getTransactions();
    final recurring = await getRecurringItems();
    final payload = {
      'app': 'Financify',
      'version': 3,
      'exportedAt': DateTime.now().toIso8601String(),
      'accounts': accounts.map((a) => a.toMap()).toList(),
      'transactions': transactions.map((t) => t.toMap()).toList(),
      'recurring_items': recurring.map((r) => r.toMap()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importBackupJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'Financify' ||
        decoded['accounts'] is! List) {
      throw const FormatException(
        'Respaldo de Financify inválido: formato no reconocido.',
      );
    }
    if (decoded['transactions'] != null && decoded['transactions'] is! List) {
      throw const FormatException(
        'Respaldo de Financify inválido: lista de movimientos corrupta.',
      );
    }
    if (decoded['recurring_items'] != null &&
        decoded['recurring_items'] is! List) {
      throw const FormatException(
        'Respaldo de Financify inválido: lista de recurrentes corrupta.',
      );
    }

    final rawAccounts = decoded['accounts'] as List<dynamic>;
    final rawTransactions = (decoded['transactions'] as List<dynamic>?) ?? [];
    final rawRecurring = (decoded['recurring_items'] as List<dynamic>?) ?? [];

    final parsedAccounts = rawAccounts
        .map((a) => Account.fromMap(Map<String, dynamic>.from(a as Map)))
        .toList();
    final parsedTransactions = rawTransactions
        .map(
          (t) =>
              FinanceTransaction.fromMap(Map<String, dynamic>.from(t as Map)),
        )
        .toList();
    final parsedRecurring = rawRecurring
        .map((r) => RecurringItem.fromMap(Map<String, dynamic>.from(r as Map)))
        .toList();

    final validAccountIds = parsedAccounts.map((a) => a.id).toSet();

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('accounts');
      await txn.delete('recurring_items');
      for (final acc in parsedAccounts) {
        await txn.insert(
          'accounts',
          acc.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final tx in parsedTransactions) {
        if (!validAccountIds.contains(tx.accountId)) continue;
        await txn.insert(
          'transactions',
          tx.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      for (final item in parsedRecurring) {
        await txn.insert(
          'recurring_items',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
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
          .where(
            (t) => t.date.year == month.year && t.date.month == month.month,
          )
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
