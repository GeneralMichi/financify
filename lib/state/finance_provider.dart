import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../data/mexican_bank_catalog.dart';
import '../models/account.dart';
import '../models/chat_message.dart';
import '../models/recurring_item.dart';
import '../models/transaction.dart';
import '../services/hybrid_ai_advisor.dart';
import '../services/local_prefs_service.dart';
import '../services/native_bridge.dart';
import '../services/notification_parser.dart';
import '../services/statement_analyzer.dart';
import '../widgets/category_icons.dart';

class ScheduledAlertItem {
  final String title;
  final String subtitle;
  final String
  category; // 'Corte' | 'Pago' | 'Suscripción' | 'Buró / Zenfi' | 'Cashback'
  final DateTime triggerDate;
  final bool enabled;
  final String? accountId;
  final String? recurringId;

  const ScheduledAlertItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.triggerDate,
    required this.enabled,
    this.accountId,
    this.recurringId,
  });
}

class HistoryCleanupResult {
  final int duplicatesRemoved;
  final int internalTransfersFixed;
  final int payrollTagged;

  const HistoryCleanupResult({
    this.duplicatesRemoved = 0,
    this.internalTransfersFixed = 0,
    this.payrollTagged = 0,
  });

  int get totalChanges =>
      duplicatesRemoved + internalTransfersFixed + payrollTagged;
}

/// Before/after account balance snapshot for a single transaction.
class TransactionBalanceSnapshot {
  final double balanceBefore;
  final double balanceAfter;
  final double delta;
  final bool isDebtAccount;
  final double creditLimit;

  const TransactionBalanceSnapshot({
    required this.balanceBefore,
    required this.balanceAfter,
    required this.delta,
    required this.isDebtAccount,
    this.creditLimit = 0.0,
  });

  /// For credit cards with a limit, available credit before the transaction;
  /// otherwise the account's balance (or debt) before.
  double get displayBefore => isDebtAccount && creditLimit > 0
      ? creditLimit - balanceBefore
      : balanceBefore;

  /// For credit cards with a limit, available credit after the transaction;
  /// otherwise the account's balance (or debt) after.
  double get displayAfter => isDebtAccount && creditLimit > 0
      ? creditLimit - balanceAfter
      : balanceAfter;

  String get shortLabel {
    if (isDebtAccount) {
      return creditLimit > 0 ? 'Disp.' : 'Deuda';
    }
    return 'Saldo';
  }
}

/// Groups multiple accounts/products belonging to the same bank/fintech ecosystem
/// (e.g. DiDi -> DiDiCard + DiDi Préstamos + DiDi Cuenta), keeping assets and
/// debt clearly separated.
class BankEcosystemGroup {
  final String bankKey;
  final String bankName;
  final List<Account> accounts;
  final double totalAssets;
  final double totalDebt;

  const BankEcosystemGroup({
    required this.bankKey,
    required this.bankName,
    required this.accounts,
    required this.totalAssets,
    required this.totalDebt,
  });

  bool get isMultiProduct => accounts.length > 1;
}

class FinanceProvider extends ChangeNotifier {
  final DatabaseHelper _db;
  final Uuid _uuid = const Uuid();

  List<Account> _accounts = [];
  List<String> _accountOrderIds = [];
  String _userName = 'Usuario Local';
  String? _userAvatarPath;
  List<FinanceTransaction> _transactions = [];
  Map<String, TransactionBalanceSnapshot>? _balanceSnapshotsCache;
  List<RecurringItem> _recurringItems = [];
  List<ChatMessage> _chatMessages = [];
  List<SavedChatSession> _savedChatSessions = [];
  String _activeSessionSummary = '';
  String? _activeSessionLastAttachment;
  LocalPrefsData _prefs = const LocalPrefsData();
  bool _isLoading = true;
  bool _isAdvisorThinking = false;
  bool _preferOnDeviceLlm = true;
  AppPermissionsStatus _permissionsStatus = const AppPermissionsStatus(
    postNotificationsGranted: false,
    notificationListenerAvailable: false,
    notificationListenerGranted: false,
    androidSdkInt: 0,
  );
  LocalAiCapability _aiCapability = const LocalAiCapability(
    engineName: 'Motor Financiero Local',
    isOnDeviceLlmReady: false,
    platformDetails: '100% offline en tu dispositivo',
  );

  StreamSubscription<void>? _notifSub;
  bool _isDrainingNotifications = false;

  FinanceProvider({DatabaseHelper? db}) : _db = db ?? DatabaseHelper.instance;

  @override
  void notifyListeners() {
    _balanceSnapshotsCache = null;
    super.notifyListeners();
  }

  /// Signed balance delta applied to [account.balance] when [tx] occurred
  /// going forward in time. For debt accounts, positive = debt increased.
  /// For debit/savings/investment accounts, positive = money increased.
  static double signedBalanceDeltaFor(Account account, FinanceTransaction tx) {
    final normTitle = normalizeText(tx.title);
    final normNotes = normalizeText(tx.notes);
    final normCat = normalizeText(tx.category);

    if (account.type.isDebt) {
      switch (tx.type) {
        case TransactionType.expense:
          return tx.amount;
        case TransactionType.creditPayment:
        case TransactionType.income:
        case TransactionType.interestYield:
          return -tx.amount;
        case TransactionType.transfer:
          if (normTitle.contains('pago') ||
              normTitle.contains('abono') ||
              normTitle.contains('reembolso') ||
              normTitle.startsWith('transferencia desde') ||
              normCat == 'pago de tarjeta' ||
              normCat == 'pago de credito') {
            return -tx.amount;
          }
          return 0.0;
      }
    }

    switch (tx.type) {
      case TransactionType.income:
      case TransactionType.interestYield:
        return tx.amount;
      case TransactionType.expense:
      case TransactionType.creditPayment:
        return -tx.amount;
      case TransactionType.transfer:
        // 1. Arrow direction (e.g. "Instant Access Savings > Personal", "Personal → Debts")
        final arrowMatch = RegExp(r'^(.+?)\s*(?:>|->|→)\s*(.+)$')
            .firstMatch(normTitle);
        if (arrowMatch != null) {
          final left = arrowMatch.group(1)!.trim();
          final right = arrowMatch.group(2)!.trim();
          final leftIsPersonal =
              left.contains('personal') ||
              left.contains('debito') ||
              left.contains('checking');
          final rightIsPersonal =
              right.contains('personal') ||
              right.contains('debito') ||
              right.contains('checking');
          if (account.type.isInvestmentOrSavings) {
            if (rightIsPersonal && !leftIsPersonal) return -tx.amount;
            if (leftIsPersonal && !rightIsPersonal) return tx.amount;
          } else {
            if (leftIsPersonal && !rightIsPersonal) return -tx.amount;
            if (rightIsPersonal && !leftIsPersonal) return tx.amount;
          }
        }

        // 2. Explicit inflow phrasing
        if (normTitle.startsWith('transferencia desde ') ||
            normTitle.startsWith('desde ') ||
            normTitle.startsWith('de ') ||
            normTitle.contains('deposito') ||
            normTitle.contains('aportacion') ||
            normTitle.contains('abono') ||
            normTitle.contains('recibid') ||
            normNotes.contains('deposito') ||
            normNotes.contains('entrada')) {
          return tx.amount;
        }

        // 3. Explicit outflow phrasing
        if (normTitle.startsWith('transferencia a ') ||
            normTitle.startsWith('a ') ||
            normTitle.startsWith('hacia ') ||
            normTitle.startsWith('para ') ||
            normTitle.startsWith('pago tarjeta') ||
            normTitle.contains('retiro') ||
            normTitle.contains('salida') ||
            normCat == 'pago de tarjeta' ||
            normCat == 'pago de credito' ||
            normNotes.contains('cargo por pago') ||
            normNotes.contains('retiro')) {
          return -tx.amount;
        }
        return 0.0;
    }
  }

  /// Computes before/after balance snapshots for every transaction of [account]
  /// by walking backward from [account.balance] through [accountTransactions]
  /// sorted newest-first.
  static Map<String, TransactionBalanceSnapshot>
  computeAccountBalanceSnapshots({
    required Account account,
    required List<FinanceTransaction> accountTransactions,
  }) {
    final sorted = List<FinanceTransaction>.from(accountTransactions)
      ..sort((a, b) => b.date.compareTo(a.date));

    final result = <String, TransactionBalanceSnapshot>{};
    double running = account.balance;
    for (final tx in sorted) {
      final delta = signedBalanceDeltaFor(account, tx);
      final after = running;
      var before = running - delta;
      if (!account.type.isDebt && before < 0) {
        before = 0.0;
      }
      result[tx.id] = TransactionBalanceSnapshot(
        balanceBefore: before,
        balanceAfter: after,
        delta: delta,
        isDebtAccount: account.type.isDebt,
        creditLimit: account.creditLimit,
      );
      running = before;
    }
    return result;
  }

  /// Returns the computed before/after balance snapshot for [tx], or null if
  /// its account is not found.
  TransactionBalanceSnapshot? balanceSnapshotFor(FinanceTransaction tx) {
    _balanceSnapshotsCache ??= _buildAllBalanceSnapshots();
    return _balanceSnapshotsCache![tx.id];
  }

  Map<String, TransactionBalanceSnapshot> _buildAllBalanceSnapshots() {
    final byAccount = <String, List<FinanceTransaction>>{};
    for (final tx in _transactions) {
      byAccount.putIfAbsent(tx.accountId, () => []).add(tx);
    }
    final all = <String, TransactionBalanceSnapshot>{};
    for (final acc in _accounts) {
      final txs = byAccount[acc.id];
      if (txs == null || txs.isEmpty) continue;
      all.addAll(
        computeAccountBalanceSnapshots(account: acc, accountTransactions: txs),
      );
    }
    return all;
  }

  List<Account> get accounts => List.unmodifiable(_accounts);
  List<FinanceTransaction> get transactions => List.unmodifiable(_transactions);
  List<RecurringItem> get recurringItems => List.unmodifiable(_recurringItems);
  List<RecurringItem> get pendingRecurringItems =>
      _recurringItems.where((r) => r.isPendingConfirmation).toList();
  List<RecurringItem> get subscriptions => _recurringItems
      .where(
        (r) => r.kind == RecurringKind.subscription && !r.isPendingConfirmation,
      )
      .toList();
  List<RecurringItem> get activeCredits => _recurringItems
      .where(
        (r) => r.kind == RecurringKind.activeCredit && !r.isPendingConfirmation,
      )
      .toList();
  List<RecurringItem> get fixedIncomes => _recurringItems
      .where(
        (r) => r.kind == RecurringKind.fixedIncome && !r.isPendingConfirmation,
      )
      .toList();
  List<ChatMessage> get chatMessages => List.unmodifiable(_chatMessages);
  List<SavedChatSession> get savedChatSessions =>
      List.unmodifiable(_savedChatSessions);
  bool get hideBalances => _prefs.hideBalances;
  ThemeMode get themeMode => switch (_prefs.themeMode) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };
  NotificationPrefs get notificationPrefs => _prefs.notificationPrefs;
  Map<String, double> get categoryBudgets =>
      Map.unmodifiable(_prefs.categoryBudgets);
  List<SavingsGoal> get savingsGoals => List.unmodifiable(_prefs.savingsGoals);
  List<CreditScoreEntry> get creditScores =>
      List.unmodifiable(_prefs.creditScores);
  CreditScoreEntry? get latestCreditScore =>
      _prefs.creditScores.isNotEmpty ? _prefs.creditScores.last : null;
  bool get isLoading => _isLoading;
  bool get isAdvisorThinking => _isAdvisorThinking;
  bool get preferOnDeviceLlm => _preferOnDeviceLlm;
  AppPermissionsStatus get permissionsStatus => _permissionsStatus;
  bool get notificationPermissionGranted =>
      _permissionsStatus.notificationListenerGranted;
  LocalAiCapability get aiCapability => _aiCapability;

  bool get hasLegacySampleData => _accounts.any(
    (a) => DatabaseHelper.legacySampleAccountIds.contains(a.id),
  );

  /// Top-level accounts shown in Home carousel and Accounts list (excludes sub-accounts/pockets linked to a parent).
  List<Account> get topLevelAccounts {
    final ids = _accounts.map((a) => a.id).toSet();
    return _accounts
        .where(
          (a) =>
              a.parentAccountId == null ||
              a.parentAccountId!.isEmpty ||
              !ids.contains(a.parentAccountId),
        )
        .toList();
  }

  /// Groups top-level accounts by canonical bank/fintech ecosystem (e.g. DiDi,
  /// Revolut, Nu, Plata, Mercado Pago) while keeping assets and debt separate.
  List<BankEcosystemGroup> get bankEcosystemGroups =>
      computeBankEcosystemGroups(
        topAccounts: topLevelAccounts,
        balanceFor: consolidatedBalanceFor,
      );

  static List<BankEcosystemGroup> computeBankEcosystemGroups({
    required List<Account> topAccounts,
    required double Function(Account) balanceFor,
  }) {
    final grouped = <String, List<Account>>{};
    final names = <String, String>{};
    final order = <String>[];

    for (final acc in topAccounts) {
      final catalog =
          MexicanBankCatalog.findByName(acc.institution) ??
          MexicanBankCatalog.findByName(acc.name);
      final key =
          catalog?.id ??
          (acc.institution.trim().isNotEmpty
              ? normalizeText(acc.institution)
              : acc.id);
      final displayName =
          catalog?.name ??
          (acc.institution.trim().isNotEmpty
              ? acc.institution.trim()
              : acc.name);
      if (!grouped.containsKey(key)) {
        order.add(key);
        grouped[key] = [];
        names[key] = displayName;
      }
      grouped[key]!.add(acc);
    }

    return order.map((key) {
      final list = grouped[key]!;
      double assets = 0.0;
      double debt = 0.0;
      for (final acc in list) {
        if (acc.type.isDebt) {
          if (acc.hasCreditFavorBalance) {
            assets += acc.creditFavorAmount;
          } else if (acc.balance > 0) {
            debt += acc.balance;
          }
        } else {
          assets += balanceFor(acc);
        }
      }
      return BankEcosystemGroup(
        bankKey: key,
        bankName: names[key]!,
        accounts: list,
        totalAssets: assets,
        totalDebt: debt,
      );
    }).toList();
  }

  /// Sub-accounts / pockets / cajitas linked under [parentId].
  List<Account> subAccountsFor(String parentId) =>
      _accounts.where((a) => a.parentAccountId == parentId).toList();

  /// Balance of [account] plus all of its linked sub-accounts / pockets.
  double consolidatedBalanceFor(Account account) {
    final children = subAccountsFor(account.id);
    if (children.isEmpty) return account.balance;
    return account.balance +
        children.fold<double>(0.0, (sum, c) => sum + c.balance);
  }

  double get totalAssets =>
      _accounts
          .where((a) => !a.type.isDebt)
          .fold(0.0, (sum, a) => sum + a.balance) +
      _accounts
          .where((a) => a.hasCreditFavorBalance)
          .fold(0.0, (sum, a) => sum + a.creditFavorAmount);

  double get totalDebt => _accounts
      .where((a) => a.type.isDebt)
      .fold(0.0, (sum, a) => sum + a.debtOwedAmount);

  double get netConsolidatedBalance => totalAssets - totalDebt;

  double get totalSavingsAndInvestments => _accounts
      .where((a) => a.type.isInvestmentOrSavings)
      .fold(0.0, (sum, a) => sum + a.balance);

  double get totalMonthlySubscriptions => subscriptions
      .where((s) => s.isActive)
      .fold(0.0, (sum, s) => sum + s.effectiveMonthlyAmount);

  double get totalMonthlyInstallments => activeCredits
      .where((c) => c.isActive)
      .fold(0.0, (sum, c) => sum + c.effectiveMonthlyAmount);

  double get totalMonthlyFixedIncome => fixedIncomes
      .where((i) => i.isActive)
      .fold(0.0, (sum, i) => sum + i.effectiveMonthlyAmount);

  double get currentMonthIncome => _sumMonth(TransactionType.income);
  double get currentMonthExpense => _sumMonth(TransactionType.expense);

  /// Strips accents/diacritics, lowercases, and normalizes whitespace for reliable matching.
  static String normalizeText(String input) {
    const accents = {
      'á': 'a',
      'à': 'a',
      'ä': 'a',
      'â': 'a',
      'é': 'e',
      'è': 'e',
      'ë': 'e',
      'ê': 'e',
      'í': 'i',
      'ì': 'i',
      'ï': 'i',
      'î': 'i',
      'ó': 'o',
      'ò': 'o',
      'ö': 'o',
      'ô': 'o',
      'ú': 'u',
      'ù': 'u',
      'ü': 'u',
      'û': 'u',
      'ñ': 'n',
    };
    final lower = input.toLowerCase();
    final buf = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(accents[ch] ?? ch);
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Legal holder name used by banks in SPEI/transfers (separate from profile nickname).
  String get bankHolderName => _prefs.bankHolderName;

  /// Saves the user's legal bank holder name and reclassifies matching own-name transfers.
  Future<void> setBankHolderName(String name) async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    _prefs = _prefs.copyWith(bankHolderName: clean);
    await LocalPrefsService.save(_prefs);
    if (clean.isNotEmpty) {
      await cleanAndRecalibrateHistory(notify: false);
    }
    notifyListeners();
  }

  /// Strips transfer prefixes like "A ", "De ", "Transferencia a ", "SPEI a ".
  static String _stripTransferPrefix(String normalizedTitle) {
    return normalizedTitle
        .replaceFirst(
          RegExp(
            r'^(?:transferencia\s+(?:spei\s+)?(?:a|de|para)|traspaso\s+(?:a|de|para)|spei\s+(?:a|de|para)|envio\s+(?:a|de|para)|pago\s+(?:a|de)|a|de|para)\s+',
          ),
          '',
        )
        .trim();
  }

  /// Extracts a plausible person full name from a transfer title (e.g. "A Juan Pérez García").
  /// Returns null if the title looks like a merchant, bank pocket, or single-word label.
  static String? extractPersonNameFromTransferTitle(String rawTitle) {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) return null;
    final prefixMatch = RegExp(
      r'^(?:transferencia\s+(?:spei\s+)?(?:a|de|para)|traspaso\s+(?:a|de|para)|spei\s+(?:a|de|para)|env[ií]o\s+(?:a|de|para)|a|de|para)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (prefixMatch == null) return null;
    final candidate = prefixMatch
        .group(1)!
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'[\.\,\-\(\)]+$'), '')
        .trim();
    final norm = normalizeText(candidate);
    if (norm.isEmpty) return null;

    // Exclude bank/product/merchant labels.
    const nonPersonKeywords = [
      'didicuenta',
      'didicard',
      'didi ',
      'rappicard',
      'rappi',
      'plata',
      'revolut',
      'cuenta nu',
      'cajita',
      'apartado',
      'rendimiento',
      'savings',
      'mxn ',
      'oxxo',
      'amazon',
      'mercado',
      'uber',
      'netflix',
      'spotify',
      'telcel',
      'telmex',
      'cfe',
      'totalplay',
      'izzi',
      'walmart',
      'costco',
      'starbucks',
      'bbva',
      'santander',
      'banamex',
      'banorte',
      'hsbc',
      'scotiabank',
      'inbursa',
      'azteca',
      'tarjeta',
      'prestamo',
      'credito',
    ];
    for (final kw in nonPersonKeywords) {
      if (norm.contains(kw)) return null;
    }

    // Must look like a person's full name: at least 2 alphabetic words (no digits).
    if (RegExp(r'\d').hasMatch(candidate)) return null;
    final words = candidate.split(' ').where((w) => w.length >= 2).toList();
    if (words.length < 2 || words.length > 6) return null;
    return candidate;
  }

  /// Checks whether [title] refers to the user's own legal [bankHolderName].
  /// Handles accents, uppercase, transfer prefixes, and bank truncation (e.g. missing 2nd surname)
  /// without false-matching relatives who have a different first name.
  static bool matchesBankHolderName(String title, String bankHolderName) {
    final normHolder = normalizeText(bankHolderName);
    final normTitle = normalizeText(title);
    if (normHolder.isEmpty || normTitle.isEmpty) return false;

    if (normTitle.contains(normHolder)) return true;

    const connectors = {'de', 'la', 'del', 'los', 'las', 'y'};
    const bankNoise = {
      'spei',
      'mxn',
      'transferencia',
      'traspaso',
      'envio',
      'pago',
      'cuenta',
      'clabe',
      'personal',
      'propia',
      'bbva',
      'nu',
      'didi',
      'rappi',
      'plata',
      'revolut',
      'santander',
      'banamex',
      'hsbc',
      'banorte',
      'klar',
      'hey',
      'mercadopago',
      'mercado',
    };

    final holderTokens = normHolder
        .split(RegExp(r'[^a-z]+'))
        .where((t) => t.length >= 3 && !connectors.contains(t))
        .toSet();
    if (holderTokens.length < 2) return false;

    final stripped = _stripTransferPrefix(normTitle);
    final titleTokens = stripped
        .split(RegExp(r'[^a-z]+'))
        .where(
          (t) =>
              t.length >= 3 &&
              !connectors.contains(t) &&
              !bankNoise.contains(t),
        )
        .toList();
    if (titleTokens.length < 2) return false;

    // Every remaining name token in the title must belong to the holder's name
    // (prevents matching a sibling/parent like "Carlos Pérez García").
    final allInHolder = titleTokens.every(holderTokens.contains);
    if (!allInHolder) return false;

    final matchedCount = titleTokens.toSet().length;
    return matchedCount >= 2;
  }

  /// Instance-level check for internal own-account/pocket transfers.
  bool isOwnInternalTransfer(FinanceTransaction tx) =>
      isInternalOwnTransfer(tx, bankHolderName: _prefs.bankHolderName);

  /// Returns true if another account already has a transaction with the same amount (±$0.01)
  /// within ±1 day, meaning the transfer counterpart is already recorded.
  bool hasLinkedCounterpartTransfer(FinanceTransaction tx) {
    return _transactions.any(
      (other) =>
          other.id != tx.id &&
          other.accountId != tx.accountId &&
          (other.amount - tx.amount).abs() <= 0.01 &&
          other.date.difference(tx.date).abs().inDays <= 1,
    );
  }

  /// Links an existing own-name transfer transaction to a specific [destinationAccount]
  /// without double-counting if a counterpart already exists.
  /// Returns true if a counterpart transaction was created on [destinationAccount].
  Future<bool> linkOwnTransferToDestination({
    required FinanceTransaction sourceTx,
    required Account destinationAccount,
    bool reflectInDestination = true,
  }) async {
    if (sourceTx.accountId == destinationAccount.id) return false;
    final srcAcc = accountById(sourceTx.accountId);
    final alreadyLinked = hasLinkedCounterpartTransfer(sourceTx);

    final updatedNotes = sourceTx.notes.trim().isEmpty
        ? 'Cuenta destino: ${destinationAccount.name}'
        : (sourceTx.notes.contains(destinationAccount.name)
              ? sourceTx.notes
              : '${sourceTx.notes.trim()} • Cuenta destino: ${destinationAccount.name}');

    final updatedSource = sourceTx.copyWith(
      type: TransactionType.transfer,
      category: destinationAccount.type.isDebt
          ? 'Pago de Tarjeta'
          : 'Transferencia',
      notes: updatedNotes,
    );
    await _db.upsertTransaction(updatedSource);

    var createdCounterpart = false;
    if (reflectInDestination && !alreadyLinked) {
      final counterpart = FinanceTransaction(
        id: _uuid.v4(),
        accountId: destinationAccount.id,
        title: srcAcc != null
            ? 'Transferencia desde ${srcAcc.name}'
            : 'Transferencia recibida',
        amount: sourceTx.amount,
        type: destinationAccount.type.isDebt
            ? TransactionType.creditPayment
            : TransactionType.transfer,
        category: destinationAccount.type.isDebt
            ? 'Pago de Tarjeta'
            : 'Transferencia',
        date: sourceTx.date,
        source: TransactionSource.manual,
        notes: 'Cuenta destino vinculada manualmente',
      );
      await _db.upsertTransaction(counterpart);

      final newDestBalance = destinationAccount.type.isDebt
          ? (destinationAccount.balance - sourceTx.amount)
          : destinationAccount.balance + sourceTx.amount;
      await _db.upsertAccount(
        destinationAccount.copyWith(balance: newDestBalance),
      );
      createdCounterpart = true;
    }

    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (destinationAccount.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
    return createdCounterpart;
  }

  /// Returns true ONLY for unequivocal internal transfers between the user's own accounts/pockets
  /// (e.g. Revolut Savings <-> Personal, Rendimientos Diarios, Desde MXN Debts,
  /// Cajitas Nu, Pago de Tarjeta, own-bank accounts, or transfers matching [bankHolderName]),
  /// NOT third-party transfers.
  static bool isInternalOwnTransfer(
    FinanceTransaction tx, {
    String bankHolderName = '',
  }) {
    if (tx.type == TransactionType.transfer) return true;
    if (bankHolderName.trim().isNotEmpty &&
        matchesBankHolderName(tx.title, bankHolderName)) {
      return true;
    }
    final titleRaw = tx.title.toLowerCase();
    final title = normalizeText(tx.title);
    final cat = normalizeText(tx.category);
    final notes = normalizeText(tx.notes);

    if (cat == 'pago de tarjeta') return true;
    if (notes.contains('transferencia propia') ||
        notes.contains('cuenta destino') ||
        notes.contains('cargo por pago de tdc')) {
      return true;
    }

    // Revolut / Nu / savings pocket arrows & labels (including OCR '>' artifact)
    if (titleRaw.contains('→') ||
        titleRaw.contains('->') ||
        titleRaw.contains('»') ||
        titleRaw.contains(' > ') ||
        title.contains('instant access savings') ||
        title.contains('rendimientos diarios') ||
        title.startsWith('desde mxn ') ||
        title.startsWith('a mxn ') ||
        title.contains('cajita nu') ||
        title.contains('apartado') ||
        title.contains('pocket')) {
      return true;
    }

    // Own-bank self-transfers (e.g. "A DidiCuenta", "A DidiCard", "A RappiCard", "A Plata Card")
    if (RegExp(
      r'^(?:a|de|para|transferencia\s+a|spei\s+a)\s+(?:didicuenta|didi\s*cuenta|didicard|didi\s*card|rappicard|rappi\s*card|plata\s*card|cuenta\s+nu|revolut\b)',
    ).hasMatch(title)) {
      return true;
    }

    return false;
  }

  bool _isDismissedRecurring(String name) {
    final norm = name.toLowerCase().trim();
    return _prefs.dismissedRecurringNames.contains(norm);
  }

  Future<void> dismissPendingRecurringItem(RecurringItem item) async {
    final norm = item.name.toLowerCase().trim();
    if (norm.isNotEmpty && !_prefs.dismissedRecurringNames.contains(norm)) {
      final next = List<String>.from(_prefs.dismissedRecurringNames)..add(norm);
      _prefs = _prefs.copyWith(dismissedRecurringNames: next);
      await LocalPrefsService.save(_prefs);
    }
    await deleteRecurringItem(item.id);
  }

  /// Whether a credit card should show monthly rotating cashback category reminders.
  /// Defaults to true ONLY for cards that require monthly selection (Plata Card),
  /// and can be toggled manually per card.
  bool shouldRemindMonthlyCashback(Account card) {
    if (card.type != AccountType.creditCard) return false;
    final override = _prefs.monthlyCashbackOverrides[card.id];
    if (override != null) return override;
    return card.supportsMonthlyCashbackCategories;
  }

  Future<void> setMonthlyCashbackReminderForAccount(
    String accountId,
    bool enabled,
  ) async {
    final next = Map<String, bool>.from(_prefs.monthlyCashbackOverrides);
    next[accountId] = enabled;
    _prefs = _prefs.copyWith(monthlyCashbackOverrides: next);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }
  }

  double sumForMonth(TransactionType type, DateTime month) {
    return _transactions
        .where(
          (t) =>
              t.type == type &&
              t.date.year == month.year &&
              t.date.month == month.month &&
              !isOwnInternalTransfer(t),
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  double _sumMonth(TransactionType type) => sumForMonth(type, DateTime.now());

  List<Account> _applyAccountOrder(List<Account> raw) {
    if (_accountOrderIds.isEmpty) return raw;
    final rank = <String, int>{};
    for (var i = 0; i < _accountOrderIds.length; i++) {
      rank[_accountOrderIds[i]] = i;
    }
    final sorted = List<Account>.from(raw);
    sorted.sort((a, b) {
      final ra = rank[a.id] ?? 9999;
      final rb = rank[b.id] ?? 9999;
      return ra.compareTo(rb);
    });
    return sorted;
  }

  Future<void> _loadAccountOrder() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/account_order.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is List) {
          _accountOrderIds = decoded.map((e) => e.toString()).toList();
        }
      }
    } catch (_) {}
  }

  Future<void> _saveAccountOrder() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/account_order.json');
      await file.writeAsString(jsonEncode(_accountOrderIds));
    } catch (_) {}
  }

  Future<void> reorderAccounts(int oldIndex, int newIndex) async {
    if (oldIndex < 0 || oldIndex >= _accounts.length) return;
    if (newIndex < 0 || newIndex >= _accounts.length) return;

    final updated = List<Account>.from(_accounts);
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    _accounts = updated;
    _accountOrderIds = updated.map((a) => a.id).toList();
    notifyListeners();
    await _saveAccountOrder();
  }

  Future<void> reorderTopLevelAccounts(int oldIndex, int newIndex) async {
    final parents = List<Account>.from(topLevelAccounts);
    if (oldIndex < 0 || oldIndex >= parents.length) return;
    if (newIndex < 0 || newIndex >= parents.length) return;

    final moved = parents.removeAt(oldIndex);
    parents.insert(newIndex, moved);

    final rebuilt = <Account>[];
    final seen = <String>{};
    for (final parent in parents) {
      if (seen.add(parent.id)) {
        rebuilt.add(parent);
      }
      for (final sub in subAccountsFor(parent.id)) {
        if (seen.add(sub.id)) {
          rebuilt.add(sub);
        }
      }
    }
    for (final acc in _accounts) {
      if (seen.add(acc.id)) {
        rebuilt.add(acc);
      }
    }

    _accounts = rebuilt;
    _accountOrderIds = rebuilt.map((a) => a.id).toList();
    notifyListeners();
    await _saveAccountOrder();
  }

  String get userName => _userName;
  String? get userAvatarPath => _userAvatarPath;

  Future<void> _loadUserProfile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/user_profile.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          final name = (decoded['name'] as String?)?.trim();
          if (name != null && name.isNotEmpty) _userName = name;
          final avatar = decoded['avatarPath'] as String?;
          if (avatar != null && await File(avatar).exists()) {
            _userAvatarPath = avatar;
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _saveUserProfile() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/user_profile.json');
      await file.writeAsString(
        jsonEncode({'name': _userName, 'avatarPath': _userAvatarPath}),
      );
    } catch (_) {}
  }

  Future<void> updateUserName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    _userName = clean;
    notifyListeners();
    await _saveUserProfile();
  }

  Future<void> updateUserAvatar(String? sourceFilePath) async {
    if (sourceFilePath == null) {
      _userAvatarPath = null;
      notifyListeners();
      await _saveUserProfile();
      return;
    }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final ext = sourceFilePath.contains('.')
          ? sourceFilePath.split('.').last.toLowerCase()
          : 'jpg';
      final dest = File(
        '${dir.path}/user_avatar_${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await File(sourceFilePath).copy(dest.path);
      _userAvatarPath = dest.path;
      notifyListeners();
      await _saveUserProfile();
    } catch (_) {}
  }

  /// Pull-to-refresh: reloads everything from local storage, re-syncs loans with
  /// their Pagos entries and recomputes derived amounts.
  Future<void> refreshData() async {
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    await _syncLoanRecurringItems();
    await cleanAndRecalibrateHistory(notify: false);
    notifyListeners();
  }

  PaymentFrequency _recurringFrequencyFor(LoanPaymentFrequency f) {
    switch (f) {
      case LoanPaymentFrequency.weekly:
        return PaymentFrequency.weekly;
      case LoanPaymentFrequency.biweekly:
        return PaymentFrequency.biweekly;
      case LoanPaymentFrequency.monthly:
        return PaymentFrequency.monthly;
    }
  }

  /// Keeps exactly ONE Pagos → MSI/Créd. entry per loan account and keeps its
  /// amount, frequency, days and balance in sync with the loan itself, so editing a
  /// loan (or importing it twice) never produces duplicated/stale amounts.
  Future<void> _syncLoanRecurringItems() async {
    var changed = false;
    for (final loan in _accounts.where((a) => a.type == AccountType.loan)) {
      final loanName = normalizeText(loan.name);
      final candidates = _recurringItems.where((r) {
        if (r.kind != RecurringKind.activeCredit) return false;
        if (r.accountId == loan.id) return true;
        if (r.accountId != null && r.accountId!.isNotEmpty) return false;
        return loanName.isNotEmpty && normalizeText(r.name).contains(loanName);
      }).toList();

      final freq = _recurringFrequencyFor(loan.paymentFrequency);
      final day = loan.paymentDueDay <= 0 ? 1 : loan.paymentDueDay;
      final second = loan.effectiveSecondPaymentDay;

      if (candidates.isEmpty) continue;
      candidates.sort((a, b) {
        final la = a.accountId == loan.id ? 0 : 1;
        final lb = b.accountId == loan.id ? 0 : 1;
        if (la != lb) return la - lb;
        return b.totalInstallments.compareTo(a.totalInstallments);
      });
      final keeper = candidates.first;
      for (final dup in candidates.skip(1)) {
        await _db.deleteRecurringItem(dup.id);
        changed = true;
      }
      final isPaidOff =
          loan.balance <= 0.01 ||
          (keeper.totalInstallments > 0 &&
              keeper.paidInstallments >= keeper.totalInstallments);
      final updated = keeper.copyWith(
        accountId: loan.id,
        monthlyAmount: loan.minimumPayment > 0
            ? loan.minimumPayment
            : keeper.monthlyAmount,
        frequency: freq,
        billingDay: day,
        secondBillingDay: second,
        remainingBalance: loan.balance.clamp(0.0, double.infinity).toDouble(),
        totalOriginalAmount: loan.creditLimit > 0
            ? loan.creditLimit
            : keeper.totalOriginalAmount,
        interestRate: loan.annualInterestRate > 0
            ? loan.annualInterestRate
            : keeper.interestRate,
        isActive: isPaidOff ? false : keeper.isActive,
      );
      if (updated.monthlyAmount != keeper.monthlyAmount ||
          updated.frequency != keeper.frequency ||
          updated.billingDay != keeper.billingDay ||
          updated.secondBillingDay != keeper.secondBillingDay ||
          updated.remainingBalance != keeper.remainingBalance ||
          updated.totalOriginalAmount != keeper.totalOriginalAmount ||
          updated.interestRate != keeper.interestRate ||
          updated.accountId != keeper.accountId ||
          updated.isActive != keeper.isActive) {
        await _db.upsertRecurringItem(updated);
        changed = true;
      }
    }
    if (changed) {
      _recurringItems = await _db.getRecurringItems();
    }
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    await CategoryCatalog.loadCustomCategories();
    _prefs = await LocalPrefsService.load();
    await _loadUserProfile();
    await _loadAccountOrder();
    await _loadSavedChatSessions();
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    _chatMessages = await _db.getChatMessages();
    _permissionsStatus = await NativeBridge.getPermissionsStatus();
    _aiCapability = await NativeBridge.detectLocalAiCapability();

    _notifSub?.cancel();
    _notifSub = NativeBridge.notificationPingStream().listen((_) {
      drainPendingBankNotifications();
    });

    // Drain any bank notifications captured while the app was closed/backgrounded
    await drainPendingBankNotifications();

    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }

    await _syncLoanRecurringItems();
    await cleanAndRecalibrateHistory(notify: false);
    await accrueDailyYieldsIfNeeded();
    await _scanExistingTransactionsForSubscriptions();

    _isLoading = false;
    notifyListeners();
  }

  /// Extracts normalized employer stems from confirmed fixed-income items and
  /// existing Nómina transactions so future/past deposits from the same company
  /// (e.g. aguinaldo, bonos, quincenas) are automatically tagged as "Nómina".
  List<String> _knownEmployerKeywords() {
    const generic = {
      'nomina',
      'salario',
      'sueldo',
      'pago de nomina',
      'quincena',
      'ingreso fijo',
      'transferencia',
    };
    final stems = <String>{};

    void addCandidate(String raw) {
      var clean = normalizeText(raw)
          .replaceFirst(RegExp(r'^(?:de|pago\s+de\s+nomina|nomina)\s+'), '')
          .replaceAll(RegExp(r'\bs\.?\s*a\.?\s*de\s*c\.?\s*v\.?\b'), '')
          .replaceAll(RegExp(r'\bs\.?\s*de\s*r\.?\s*l\.?\b'), '')
          .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (clean.length >= 6 && !generic.contains(clean)) {
        stems.add(clean);
      }
    }

    for (final r in _recurringItems) {
      if (r.kind == RecurringKind.fixedIncome && !r.isPendingConfirmation) {
        addCandidate(r.name);
      }
    }
    for (final tx in _transactions) {
      if (tx.type == TransactionType.income &&
          normalizeText(tx.category) == 'nomina') {
        addCandidate(tx.title);
      }
    }
    return stems.toList();
  }

  /// Checks whether [title] matches a learned employer name for automatic Nómina tagging.
  bool matchesKnownEmployer(String title) {
    final norm = normalizeText(title);
    for (final stem in _knownEmployerKeywords()) {
      if (norm.contains(stem)) return true;
    }
    return false;
  }

  /// Runs a full local maintenance pass over existing transactions without altering
  /// account balances:
  /// 1. Removes accent-only & notification-vs-PDF transfer duplicates.
  /// 2. Reclassifies misclassified internal transfers (e.g. "De/A Rendimientos Diarios",
  ///    "Desde MXN Debts", OCR "Instant Access Savings > Personal", own-name transfers)
  ///    to [TransactionType.transfer] so they never inflate monthly incomes/expenses.
  /// 3. Tags deposits from learned payroll employers as "Nómina".
  Future<HistoryCleanupResult> cleanAndRecalibrateHistory({
    bool notify = true,
  }) async {
    final duplicatesRemoved = await _deduplicateExistingTransactions();
    int internalFixed = 0;
    int payrollTagged = 0;

    final employers = _knownEmployerKeywords();

    for (final tx in List<FinanceTransaction>.from(_transactions)) {
      // 1. Reclassify internal own-transfers (especially Revolut PDF "De/A Rendimientos Diarios"
      //    imported as interestYield, or OCR ">" transfers, or own-name transfers)
      if (tx.type != TransactionType.transfer &&
          tx.category != 'Pago de Tarjeta' &&
          isOwnInternalTransfer(tx)) {
        await _db.upsertTransaction(
          tx.copyWith(
            type: TransactionType.transfer,
            category: 'Transferencia',
          ),
        );
        internalFixed++;
        continue;
      }

      // 2. Auto-tag deposits from known payroll employers as "Nómina"
      if (tx.type == TransactionType.income &&
          normalizeText(tx.category) != 'nomina' &&
          !isOwnInternalTransfer(tx) &&
          employers.isNotEmpty) {
        final normTitle = normalizeText(tx.title);
        if (employers.any((stem) => normTitle.contains(stem))) {
          await _db.upsertTransaction(tx.copyWith(category: 'Nómina'));
          payrollTagged++;
        }
      }
    }

    if (internalFixed > 0 || payrollTagged > 0) {
      _transactions = await _db.getTransactions();
    }

    final result = HistoryCleanupResult(
      duplicatesRemoved: duplicatesRemoved,
      internalTransfersFixed: internalFixed,
      payrollTagged: payrollTagged,
    );
    if (notify && result.totalChanges > 0) {
      notifyListeners();
    }
    return result;
  }

  /// Cleans up accidental notification-vs-PDF/screenshot duplicates (e.g. "A KUESKI" vs "KUESKI",
  /// "Metrobus" vs "Metrobús", or "A DidiCuenta" vs "A Juan Pérez García" on the same
  /// account, same day, exact same amount) while preserving legitimate distinct rows.
  Future<int> _deduplicateExistingTransactions() async {
    final kept = <FinanceTransaction>[];
    final toDelete = <String>[];

    String normTitle(String s) =>
        normalizeText(s)
            .replaceFirst(RegExp(r'^(?:a|de|para)\s+'), '')
            .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    bool isTransferLike(FinanceTransaction t) {
      final nt = normalizeText(t.title);
      return t.type == TransactionType.transfer ||
          normalizeText(t.category) == 'transferencia' ||
          nt.startsWith('a ') ||
          nt.startsWith('de ') ||
          nt.contains('transferencia');
    }

    for (final tx in _transactions) {
      final sameAccountKept = kept
          .where((k) => k.accountId == tx.accountId)
          .toList();
      final isDup = sameAccountKept.any((k) {
        if ((k.amount - tx.amount).abs() > 0.01) return false;
        if (k.date.year != tx.date.year ||
            k.date.month != tx.date.month ||
            k.date.day != tx.date.day) {
          return false;
        }
        final a = normTitle(k.title);
        final b = normTitle(tx.title);
        // Exact match after stripping accents & "A/De" prefix (catches Metrobus vs Metrobús)
        if (a == b) return true;

        // Shared 2+ significant words (e.g. "maria gomez ruiz" vs "maria gomez ruis")
        final aWords = a.split(' ').where((w) => w.length >= 4).toSet();
        final bWords = b.split(' ').where((w) => w.length >= 4).toSet();
        if (aWords.isNotEmpty &&
            aWords.intersection(bWords).length >= 2 &&
            k.title.toLowerCase() != tx.title.toLowerCase()) {
          return true;
        }

        // Same-day, exact-amount transfer duplicate from notification vs PDF
        // (e.g. "A DidiCuenta $993.33" + "A Juan Pérez García $993.33")
        if (isTransferLike(k) &&
            isTransferLike(tx) &&
            (isOwnInternalTransfer(k) || isOwnInternalTransfer(tx)) &&
            k.title.toLowerCase() != tx.title.toLowerCase()) {
          return true;
        }

        return false;
      });
      if (isDup) {
        toDelete.add(tx.id);
      } else {
        kept.add(tx);
      }
    }
    if (toDelete.isNotEmpty) {
      for (final id in toDelete) {
        await _db.deleteTransaction(id);
      }
      _transactions = await _db.getTransactions();
    }
    return toDelete.length;
  }

  /// Backfills subscription detections from already-imported transactions (e.g. Revolut)
  /// without duplicating any existing active or pending subscription.
  Future<void> _scanExistingTransactionsForSubscriptions() async {
    bool addedAny = false;
    for (final tx in _transactions) {
      if (tx.type != TransactionType.expense) continue;
      final subName = SubscriptionDetector.matchSubscriptionName(tx.title);
      if (subName == null) continue;
      if (_isDismissedRecurring(subName)) continue;
      final alreadyExists = _recurringItems.any(
        (r) =>
            r.kind == RecurringKind.subscription &&
            r.name.toLowerCase() == subName.toLowerCase() &&
            (r.accountId == tx.accountId ||
                (r.monthlyAmount - tx.amount).abs() < 5),
      );
      if (alreadyExists) continue;

      final sub = RecurringItem(
        id: _uuid.v4(),
        name: subName,
        kind: RecurringKind.subscription,
        monthlyAmount: tx.amount,
        billingDay: tx.date.day.clamp(1, 31),
        accountId: tx.accountId,
        category: 'Pendiente de confirmar (Detectado en movimientos)',
        isActive: false,
        createdAt: DateTime.now(),
      );
      await _db.upsertRecurringItem(sub);
      _recurringItems.add(sub);
      addedAny = true;
    }
    if (addedAny) {
      _recurringItems = await _db.getRecurringItems();
    }
  }

  /// Automatically records today's estimated daily yield for active savings/investment
  /// accounts (e.g. Revolut Rendimientos Diarios, Cajitas Nu, Cetes) if no real or
  /// estimated yield has been recorded today yet. Real bank interest imported later
  /// automatically replaces the estimate for that day.
  Future<int> accrueDailyYieldsIfNeeded() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int created = 0;

    for (final acc in _accounts) {
      if (!acc.type.isInvestmentOrSavings) continue;
      if (acc.balance <= 0 || acc.annualInterestRate <= 0) continue;

      final hasYieldToday = _transactions.any(
        (t) =>
            t.accountId == acc.id &&
            t.type == TransactionType.interestYield &&
            t.date.year == today.year &&
            t.date.month == today.month &&
            t.date.day == today.day,
      );
      if (hasYieldToday) continue;

      final dailyYield = double.parse(
        (acc.balance * (acc.annualInterestRate / 100.0) / 365.0)
            .toStringAsFixed(2),
      );
      if (dailyYield < 0.01) continue;

      final tx = FinanceTransaction(
        id: _uuid.v4(),
        accountId: acc.id,
        title:
            'Rendimiento diario estimado (${acc.annualInterestRate.toStringAsFixed(1)}%)',
        amount: dailyYield,
        type: TransactionType.interestYield,
        category: 'Rendimientos',
        date: today,
        source: TransactionSource.manual,
        notes: 'Cálculo local aproximado (se reemplaza al importar tu estado de cuenta)',
      );
      await _db.upsertTransaction(tx);
      await _db.upsertAccount(acc.copyWith(balance: acc.balance + dailyYield));
      created++;
    }

    if (created > 0) {
      _accounts = _applyAccountOrder(await _db.getAccounts());
      _transactions = await _db.getTransactions();
    }
    return created;
  }

  /// Counts how many local transactions share the same merchant/title (case-insensitive).
  int countMatchingMerchantTransactions(String title) {
    final target = title.trim().toLowerCase();
    if (target.isEmpty) return 0;
    return _transactions
        .where((t) => t.title.trim().toLowerCase() == target)
        .length;
  }

  /// Updates the category on every local transaction matching [title].
  Future<int> updateCategoryForMerchant(
    String title,
    String newCategory,
  ) async {
    final target = title.trim().toLowerCase();
    if (target.isEmpty) return 0;
    int updated = 0;
    for (final tx in _transactions) {
      if (tx.title.trim().toLowerCase() == target &&
          tx.category != newCategory) {
        await _db.upsertTransaction(tx.copyWith(category: newCategory));
        updated++;
      }
    }
    if (updated > 0) {
      _transactions = await _db.getTransactions();
      notifyListeners();
    }
    return updated;
  }

  Future<int> drainPendingBankNotifications() async {
    if (_isDrainingNotifications || !NativeBridge.isAndroid) return 0;
    _isDrainingNotifications = true;
    int ingested = 0;
    try {
      final pending = await NativeBridge.drainPendingNotifications();
      for (final event in pending) {
        final tx = await ingestBankNotification(
          packageName: event.packageName,
          title: event.title,
          text: event.text,
          receivedAt: event.receivedAt,
        );
        if (tx != null) ingested++;
      }
    } finally {
      _isDrainingNotifications = false;
    }
    return ingested;
  }

  /// Manually scans both queued notifications and currently active status-bar
  /// bank notifications (useful if a purchase arrived while the listener was paused).
  Future<int> scanActiveBankNotifications() async {
    if (!NativeBridge.isAndroid) return 0;
    final found = await NativeBridge.scanActiveNotifications();
    int ingested = 0;
    for (final event in found) {
      final tx = await ingestBankNotification(
        packageName: event.packageName,
        title: event.title,
        text: event.text,
        receivedAt: event.receivedAt,
      );
      if (tx != null) ingested++;
    }
    return ingested;
  }

  Future<void> onAppResumed() async {
    if (_isLoading) return;
    await drainPendingBankNotifications();
    await refreshNativeStatus();
  }

  Future<void> refreshNativeStatus() async {
    _permissionsStatus = await NativeBridge.getPermissionsStatus();
    if (_permissionsStatus.notificationListenerGranted &&
        !_permissionsStatus.notificationListenerConnected) {
      await NativeBridge.rebindNotificationListener();
      _permissionsStatus = await NativeBridge.getPermissionsStatus();
    }
    _aiCapability = await NativeBridge.detectLocalAiCapability();
    notifyListeners();
  }

  Future<bool> requestLocalNotificationPermission() async {
    final granted = await NativeBridge.requestPostNotificationsPermission();
    await refreshNativeStatus();
    if (granted) {
      await syncPaymentReminders();
    }
    return granted;
  }

  /// Schedules all enabled local notifications (Cut Day, Payment Due,
  /// Subscriptions/Loans, and Zenfi/Buró monthly update) according to [notificationPrefs].
  Future<int> syncPaymentReminders() async {
    if (!NativeBridge.isAndroid) return 0;
    final now = DateTime.now();
    var scheduledCount = 0;

    final alerts = upcomingScheduledAlerts;
    for (var i = 0; i < alerts.length; i++) {
      final alert = alerts[i];
      if (!alert.enabled || !alert.triggerDate.isAfter(now)) continue;
      final id = 10000 + ((alert.title.hashCode.abs() + i) % 80000);
      await NativeBridge.schedulePaymentReminder(
        id: id,
        title: alert.title,
        body: alert.subtitle,
        triggerAt: alert.triggerDate,
      );
      scheduledCount++;
    }

    return scheduledCount;
  }

  Future<bool> sendTestReminderNotification() async {
    final debts = _accounts
        .where((a) => a.type.isDebt && a.balance > 0)
        .toList();
    if (debts.isNotEmpty) {
      final card = debts.first;
      return NativeBridge.showInstantNotification(
        id: 9001,
        title: 'Recordatorio Financify • ${card.name}',
        body:
            'Fecha límite: día ${card.paymentDueDay}. Mínimo: \$${card.minimumPayment.toStringAsFixed(2)} • Recomendado: \$${card.recommendedPayment.toStringAsFixed(2)}.',
      );
    }
    return NativeBridge.showInstantNotification(
      id: 9001,
      title: 'Financify • Notificaciones activas',
      body: 'Te avisaremos 3 días y 1 día antes de la fecha límite de pago de tus tarjetas y suscripciones.',
    );
  }

  void setPreferOnDeviceLlm(bool value) {
    _preferOnDeviceLlm = value;
    notifyListeners();
  }

  Account? accountById(String id) {
    for (final a in _accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  List<FinanceTransaction> transactionsForAccount(String accountId) {
    return _transactions.where((t) => t.accountId == accountId).toList();
  }

  Future<void> saveAccount(Account account) async {
    await _db.upsertAccount(account);
    _accounts = _applyAccountOrder(await _db.getAccounts());
    await _syncLoanRecurringItems();
    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }
    notifyListeners();
  }

  Future<void> deleteAccount(String id) async {
    await _db.deleteAccount(id);
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    notifyListeners();
  }

  // Recurring Items CRUD (Subscriptions & Active Credits / MSI)
  Future<void> saveRecurringItem(RecurringItem item) async {
    await _db.upsertRecurringItem(item);
    _recurringItems = await _db.getRecurringItems();
    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }
    notifyListeners();
  }

  Future<void> deleteRecurringItem(String id) async {
    await _db.deleteRecurringItem(id);
    _recurringItems = await _db.getRecurringItems();
    notifyListeners();
  }

  Future<void> markInstallmentPaid(RecurringItem credit) async {
    final nextPaid = (credit.paidInstallments + 1).clamp(
      0,
      credit.totalInstallments > 0 ? credit.totalInstallments : 999,
    );
    var nextBalance = (credit.remainingBalance - credit.monthlyAmount).clamp(
      0.0,
      double.infinity,
    );

    // Loans: the installment also reduces the loan account balance and logs a creditPayment tx.
    Account? loan;
    for (final a in _accounts) {
      if (a.id == credit.accountId && a.type == AccountType.loan) loan = a;
    }
    if (loan != null) {
      final interestEst = loan.estimatedInterestPerPeriod;
      final principal = credit.monthlyAmount > interestEst
          ? (credit.monthlyAmount - interestEst)
          : credit.monthlyAmount;
      final newLoanBalance = (loan.balance - principal)
          .clamp(0.0, double.infinity)
          .toDouble();
      final paymentTx = FinanceTransaction(
        id: _uuid.v4(),
        accountId: loan.id,
        title: 'Pago cuota ${credit.name}',
        amount: credit.monthlyAmount,
        type: TransactionType.creditPayment,
        category: 'Pago de Crédito',
        date: DateTime.now(),
        source: TransactionSource.manual,
        notes: credit.totalInstallments > 0
            ? 'Cuota $nextPaid/${credit.totalInstallments} registrada desde Pagos'
            : 'Cuota registrada desde Pagos',
      );
      await _db.upsertTransaction(paymentTx);
      await _db.upsertAccount(loan.copyWith(balance: newLoanBalance));
      _accounts = _applyAccountOrder(await _db.getAccounts());
      _transactions = await _db.getTransactions();
      nextBalance = newLoanBalance;
    }

    final stillActive =
        nextBalance > 0.01 &&
        (credit.totalInstallments == 0 || nextPaid < credit.totalInstallments);

    await saveRecurringItem(
      credit.copyWith(
        paidInstallments: nextPaid,
        remainingBalance: nextBalance,
        isActive: stillActive,
      ),
    );
  }

  /// Logs a fixed income/salary deposit into its linked account (or first non-debt account).
  Future<bool> registerFixedIncomeReceived(RecurringItem income) async {
    final targetId =
        income.accountId ??
        _accounts.where((a) => !a.type.isDebt).map((a) => a.id).firstOrNull;
    if (targetId == null) return false;

    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: targetId,
      title: income.name,
      amount: income.monthlyAmount,
      type: TransactionType.income,
      category: 'Nómina',
      date: DateTime.now(),
      source: TransactionSource.manual,
      notes: 'Ingreso fijo registrado',
    );
    await addTransaction(tx);
    return true;
  }

  /// Applies a parsed bank statement to an existing account or creates new ones.
  /// Supports both single-account credit cards and multi-account PDFs (Revolut,
  /// Cuenta Nu + Cajitas, Cetesdirecto, Mercado Pago, Klar, Stori+).
  Future<Account> applyStatementAnalysis({
    required StatementAnalysisResult result,
    String? targetAccountId,
    Set<String>? enabledAccountKeys,
    Map<String, String?>? multiAccountTargets,
    bool importMovements = false,
    bool updateExistingMovements = false,
    bool importInstallments = true,
    bool updateCurrentBalance = true,
  }) async {
    if (result.isMultiAccount) {
      final savedByKey = <String, Account>{};
      Account? firstSaved;
      Account? debitSaved;
      Account? savingsSaved;

      for (final snap in result.detectedAccounts) {
        if (enabledAccountKeys != null &&
            !enabledAccountKeys.contains(snap.key)) {
          continue;
        }

        Account? existing;
        final explicitTargetId = multiAccountTargets?[snap.key];
        if (explicitTargetId != null) {
          existing = accountById(explicitTargetId);
        } else if (multiAccountTargets == null) {
          // Auto-match existing account by institution + type when called programmatically
          for (final a in _accounts) {
            if (a.institution.toLowerCase().contains(
                  snap.institution.toLowerCase(),
                ) &&
                a.type == snap.suggestedType) {
              existing = a;
              break;
            }
          }
        }

        // Protect against OCR failing to read balance ($0.00) wiping out an existing balance.
        final newBal =
            (updateCurrentBalance &&
                (snap.balance > 0 || existing == null || existing.balance <= 0))
            ? snap.balance
            : (existing?.balance ?? snap.balance);

        // Automatically nest savings/yield pockets under their parent bank account
        // (e.g. Revolut • Debts -> Revolut MXN, Cajita Nu -> Cuenta Nu) so they never clutter Home.
        String? resolvedParentId = existing?.parentAccountId;
        if (resolvedParentId == null &&
            snap.suggestedType.isInvestmentOrSavings) {
          if (debitSaved != null) {
            resolvedParentId = debitSaved.id;
          } else if (targetAccountId != null) {
            final tAcc = accountById(targetAccountId);
            if (tAcc != null && !tAcc.type.isDebt) {
              resolvedParentId = tAcc.parentAccountId ?? tAcc.id;
            }
          }
          if (resolvedParentId == null) {
            for (final a in topLevelAccounts) {
              if (!a.type.isDebt &&
                  a.id != existing?.id &&
                  a.institution.toLowerCase().contains(
                    snap.institution.toLowerCase(),
                  )) {
                resolvedParentId = a.id;
                break;
              }
            }
          }
        }

        final acc = Account(
          id: existing?.id ?? _uuid.v4(),
          name: existing?.name ?? snap.suggestedName,
          institution: existing?.institution.isNotEmpty == true
              ? existing!.institution
              : snap.institution,
          type: existing?.type ?? snap.suggestedType,
          balance: newBal,
          lastFourDigits:
              snap.lastFourDigits ?? existing?.lastFourDigits ?? '0000',
          annualInterestRate: snap.annualInterestRate > 0
              ? snap.annualInterestRate
              : (existing?.annualInterestRate ?? 0.0),
          rewardType:
              snap.detectedRewardType ??
              existing?.rewardType ??
              RewardType.none,
          rewardRate: snap.detectedRewardRate ?? existing?.rewardRate ?? 0.0,
          accumulatedRewards:
              snap.detectedRewardsBalance ??
              existing?.accumulatedRewards ??
              0.0,
          rewardTiers: existing?.rewardTiers ?? const [],
          principalInvested:
              existing?.principalInvested ??
              (snap.suggestedType.isInvestmentOrSavings
                  ? (newBal - snap.periodInterest).clamp(0.0, double.infinity)
                  : 0.0),
          colorHex: existing?.colorHex ?? snap.defaultColorHex,
          createdAt: existing?.createdAt ?? DateTime.now(),
          parentAccountId: resolvedParentId,
          cashbackCategoriesMonth: existing?.cashbackCategoriesMonth,
        );
        await _db.upsertAccount(acc);
        savedByKey[snap.key] = acc;
        firstSaved ??= acc;
        if (acc.type == AccountType.debit) debitSaved ??= acc;
        if (acc.type.isInvestmentOrSavings) savingsSaved ??= acc;
      }

      if (importMovements &&
          result.detectedMovements.isNotEmpty &&
          firstSaved != null) {
        final targetIds = savedByKey.values.map((a) => a.id).toSet();
        final existingForTargets = _transactions
            .where((t) => targetIds.contains(t.accountId))
            .toList();

        for (final m in result.detectedMovements) {
          final existingMatch = _findFuzzyDuplicate(
            existingForTargets,
            m.date,
            m.amount,
            m.title,
          );
          if (existingMatch != null) {
            if (updateExistingMovements) {
              final fixedCat = existingMatch.category == 'Pago de Tarjeta'
                  ? 'Transferencia'
                  : existingMatch.category;
              final updated = existingMatch.copyWith(
                date: m.date,
                category: fixedCat,
              );
              await _db.upsertTransaction(updated);
            }
            continue;
          }

          final lower = m.title.toLowerCase();
          final isYield =
              lower.contains('interés neto pagado') ||
              lower.contains('interes neto pagado') ||
              lower.contains('interés pagado') ||
              lower.contains('interes pagado') ||
              lower.contains('rendimiento diario estimado');
          final targetId =
              (isYield ||
                      lower.contains('rendimientos diarios') ||
                      lower.contains('cajita')) &&
                  savingsSaved != null
              ? savingsSaved.id
              : (debitSaved?.id ?? firstSaved.id);

          final bool isSavingsTarget =
              savingsSaved != null && targetId == savingsSaved.id;
          final TransactionType txType;
          if (isYield) {
            txType = TransactionType.interestYield;
          } else if (isSavingsTarget &&
              lower.startsWith('de rendimientos diarios')) {
            // Moving money FROM Rendimientos Diarios to checking is an outflow (egreso)
            txType = TransactionType.expense;
          } else if (isSavingsTarget &&
              lower.startsWith('a rendimientos diarios')) {
            // Moving money TO Rendimientos Diarios is an inflow (ingreso)
            txType = TransactionType.income;
          } else {
            txType = m.isPaymentOrRefund
                ? TransactionType.income
                : TransactionType.expense;
          }

          // If importing real bank interest for a date, remove any estimated yield for that same day
          if (isYield) {
            final estMatches = _transactions.where(
              (t) =>
                  t.accountId == targetId &&
                  t.type == TransactionType.interestYield &&
                  t.date.year == m.date.year &&
                  t.date.month == m.date.month &&
                  t.date.day == m.date.day &&
                  t.title.toLowerCase().contains('estimado'),
            );
            for (final est in estMatches) {
              await _db.deleteTransaction(est.id);
            }
          }

          final rawCat = MerchantCategorizer.categorize(
            m.title,
            isPaymentOrRefund: txType == TransactionType.income,
            notes: m.notes,
          );
          final cat = rawCat == 'Pago de Tarjeta' ? 'Transferencia' : rawCat;

          final newTx = FinanceTransaction(
            id: _uuid.v4(),
            accountId: targetId,
            title: m.title,
            amount: m.amount,
            type: txType,
            category: cat,
            date: m.date,
            source: TransactionSource.manual,
            notes: m.notes.isNotEmpty
                ? m.notes
                : 'Importado desde estado de cuenta ${result.bankName}',
          );
          await _db.upsertTransaction(newTx);
          existingForTargets.add(newTx);

          // Auto-detect known subscription merchants from Revolut / multi-account statements & screenshots
          if (txType == TransactionType.expense) {
            final subName = SubscriptionDetector.matchSubscriptionName(m.title);
            if (subName != null) {
              final alreadyExists = _recurringItems.any(
                (r) =>
                    r.kind == RecurringKind.subscription &&
                    r.name.toLowerCase() == subName.toLowerCase() &&
                    (r.accountId == targetId ||
                        (r.monthlyAmount - m.amount).abs() < 5),
              );
              if (!alreadyExists) {
                final sub = RecurringItem(
                  id: _uuid.v4(),
                  name: subName,
                  kind: RecurringKind.subscription,
                  monthlyAmount: m.amount,
                  billingDay: m.date.day.clamp(1, 31),
                  accountId: targetId,
                  category: 'Suscripciones',
                  isActive: true,
                  createdAt: DateTime.now(),
                );
                await _db.upsertRecurringItem(sub);
                _recurringItems.add(sub);
              }
            }
          }

          // Auto-queue pending salary confirmation when payroll (Nómina) is detected
          if (cat == 'Nómina' && txType == TransactionType.income) {
            final existsSal = _recurringItems.any(
              (r) =>
                  r.kind == RecurringKind.fixedIncome &&
                  (r.monthlyAmount - m.amount).abs() < 100,
            );
            final cleanSalName = m.title.replaceFirst(
              RegExp(r'^De\s+', caseSensitive: false),
              '',
            );
            if (!existsSal && !_isDismissedRecurring(cleanSalName)) {
              final salCtx = '${m.title} ${m.notes}'.toLowerCase();
              final inferredFreq = salCtx.contains('quin')
                  ? PaymentFrequency.biweekly
                  : (salCtx.contains('seman')
                        ? PaymentFrequency.weekly
                        : PaymentFrequency.monthly);
              await _db.upsertRecurringItem(
                RecurringItem(
                  id: _uuid.v4(),
                  name: cleanSalName,
                  kind: RecurringKind.fixedIncome,
                  monthlyAmount: m.amount,
                  frequency: inferredFreq,
                  billingDay: m.date.day.clamp(1, 31),
                  accountId: targetId,
                  category: 'Pendiente de confirmar (Estado de cuenta)',
                  isActive: false,
                  createdAt: DateTime.now(),
                ),
              );
              _recurringItems = await _db.getRecurringItems();
            }
          }
        }
      }

      _accounts = _applyAccountOrder(await _db.getAccounts());
      _transactions = await _db.getTransactions();
      await cleanAndRecalibrateHistory(notify: false);
      notifyListeners();
      return firstSaved ??
          (_accounts.isNotEmpty
              ? _accounts.first
              : Account(
                  id: _uuid.v4(),
                  name: result.bankName,
                  institution: result.bankName,
                  type: AccountType.debit,
                  balance: 0,
                  createdAt: DateTime.now(),
                ));
    }

    final existing = targetAccountId != null
        ? accountById(targetAccountId)
        : null;

    // Auto-attach preset cashback tiers & brand color for known MX cards
    List<CashbackTier> defaultTiers = existing?.rewardTiers ?? const [];
    int defaultColor = existing?.colorHex ?? 0xFF6E35E8;
    final b = result.bankName.toLowerCase();
    if (existing == null) {
      if (b.contains('rappi')) {
        defaultColor = 0xFF1F2937;
      } else if (b.contains('didi')) {
        defaultColor = 0xFFEA580C;
      } else if (b.contains('plata')) {
        defaultColor = 0xFF64748B;
      }
    }
    if (defaultTiers.isEmpty) {
      if (b.contains('rappi')) {
        defaultTiers = CashbackPresets.rappiCard;
      } else if (b.contains('plata')) {
        defaultTiers = CashbackPresets.plataCard;
      } else if (b.contains('didi')) {
        defaultTiers = CashbackPresets.didiCard;
      }
    }

    final bankLow = result.bankName.toLowerCase();
    final isPersonalLoan =
        bankLow.contains('préstamo') ||
        bankLow.contains('prestamo') ||
        bankLow.contains('kueski') ||
        bankLow.contains('baubap') ||
        bankLow.contains('tala') ||
        bankLow.contains('yotepresto') ||
        bankLow.contains('mercado crédito');

    final account = Account(
      id: existing?.id ?? _uuid.v4(),
      name:
          existing?.name ??
          (isPersonalLoan ? result.bankName : '${result.bankName} Crédito'),
      institution: existing?.institution.isNotEmpty == true
          ? existing!.institution
          : result.bankName,
      type:
          existing?.type ??
          (isPersonalLoan ? AccountType.loan : AccountType.creditCard),
      balance: updateCurrentBalance
          ? result.currentBalance
          : (existing?.balance ?? 0.0),
      lastFourDigits:
          result.lastFourDigits ?? existing?.lastFourDigits ?? '0000',
      creditLimit: result.creditLimit > 0
          ? result.creditLimit
          : (existing?.creditLimit ?? 0),
      noInterestPayment: updateCurrentBalance
          ? result.noInterestPayment
          : (existing?.noInterestPayment ?? 0.0),
      minimumPayment: updateCurrentBalance
          ? result.minimumPayment
          : (existing?.minimumPayment ?? 0.0),
      annualInterestRate:
          (existing != null && !result.annualInterestRateDetected)
          ? existing.annualInterestRate
          : result.annualInterestRate,
      paymentDueDay: (existing != null && !result.paymentDueDayDetected)
          ? existing.paymentDueDay
          : result.paymentDueDay,
      statementCutDay: existing?.statementCutDay ?? 0,
      paymentFrequency:
          existing?.paymentFrequency ?? LoanPaymentFrequency.monthly,
      secondPaymentDueDay: existing?.secondPaymentDueDay ?? 0,
      rewardType: result.detectedCashback != null || defaultTiers.isNotEmpty
          ? RewardType.cashback
          : (existing?.rewardType ?? RewardType.none),
      rewardRate:
          existing?.rewardRate ?? (result.detectedCashback != null ? 1.0 : 0),
      accumulatedRewards:
          result.detectedCashback ?? (existing?.accumulatedRewards ?? 0),
      rewardTiers: defaultTiers,
      principalInvested: existing?.principalInvested ?? 0,
      colorHex: defaultColor,
      createdAt: existing?.createdAt ?? DateTime.now(),
      parentAccountId: existing?.parentAccountId,
      cashbackCategoriesMonth: existing?.cashbackCategoriesMonth,
    );

    await _db.upsertAccount(account);

    // Deduplicate imported movements (exact + fuzzy against notification-captured rows)
    if (importMovements && result.detectedMovements.isNotEmpty) {
      final accountTxs = _transactions
          .where((t) => t.accountId == account.id)
          .toList();
      final isDebitLike = !account.type.isDebt;

      for (final m in result.detectedMovements) {
        final existingMatch = _findFuzzyDuplicate(
          accountTxs,
          m.date,
          m.amount,
          m.title,
        );
        if (existingMatch != null) {
          if (updateExistingMovements) {
            final fixedCat =
                isDebitLike && existingMatch.category == 'Pago de Tarjeta'
                ? 'Transferencia'
                : existingMatch.category;
            await _db.upsertTransaction(
              existingMatch.copyWith(date: m.date, category: fixedCat),
            );
          }
          continue;
        }

        final txType = m.isPaymentOrRefund
            ? (isDebitLike
                  ? TransactionType.income
                  : TransactionType.creditPayment)
            : TransactionType.expense;

        final cat = MerchantCategorizer.categorize(
          m.title,
          isPaymentOrRefund: m.isPaymentOrRefund,
          notes: m.notes,
        );

        final tx = FinanceTransaction(
          id: _uuid.v4(),
          accountId: account.id,
          title: m.title,
          amount: m.amount,
          type: txType,
          category: isDebitLike && cat == 'Pago de Tarjeta'
              ? 'Transferencia'
              : cat,
          date: m.date,
          source: TransactionSource.manual,
          notes: m.notes.isNotEmpty
              ? m.notes
              : 'Importado desde estado de cuenta',
        );
        await _db.upsertTransaction(tx);
        accountTxs.add(tx);

        // Auto-detect known subscription merchants from imported statements/screenshots
        if (!m.isPaymentOrRefund) {
          final subName = SubscriptionDetector.matchSubscriptionName(m.title);
          if (subName != null) {
            final alreadyExists = _recurringItems.any(
              (r) =>
                  r.kind == RecurringKind.subscription &&
                  r.name.toLowerCase() == subName.toLowerCase(),
            );
            if (!alreadyExists) {
              final sub = RecurringItem(
                id: _uuid.v4(),
                name: subName,
                kind: RecurringKind.subscription,
                monthlyAmount: m.amount,
                billingDay: m.date.day.clamp(1, 31),
                accountId: account.id,
                category: 'Suscripciones',
                isActive: true,
                createdAt: DateTime.now(),
              );
              await _db.upsertRecurringItem(sub);
              _recurringItems = await _db.getRecurringItems();
            }
          }
        }
      }
    }

    // Deduplicate imported MSI/MCI plans by (accountId, name, totalInstallments)
    if (importInstallments && result.detectedInstallments.isNotEmpty) {
      final existingPlans = _recurringItems
          .where((r) => r.accountId == account.id)
          .map((r) => '${r.name.toLowerCase().trim()}|${r.totalInstallments}')
          .toSet();

      for (final plan in result.detectedInstallments) {
        final key =
            '${plan.name.toLowerCase().trim()}|${plan.totalInstallments}';
        if (existingPlans.contains(key)) continue;
        existingPlans.add(key);

        final item = RecurringItem(
          id: _uuid.v4(),
          name: plan.name,
          kind: RecurringKind.activeCredit,
          monthlyAmount: plan.monthlyPayment,
          billingDay: result.paymentDueDay,
          accountId: account.id,
          category: plan.interestRate == 0 ? 'MSI' : 'Meses con intereses',
          totalInstallments: plan.totalInstallments,
          paidInstallments: plan.paidInstallments,
          totalOriginalAmount: plan.originalAmount,
          remainingBalance: plan.remainingBalance,
          interestRate: plan.interestRate,
          isActive: true,
          createdAt: DateTime.now(),
        );
        await _db.upsertRecurringItem(item);
      }
    }

    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    await _syncLoanRecurringItems();
    if (_permissionsStatus.postNotificationsGranted && updateCurrentBalance) {
      await syncPaymentReminders();
    }
    notifyListeners();
    return account;
  }

  /// Internal transfer between two user accounts without counting as income or expense.
  Future<void> transferBetweenAccounts({
    required Account from,
    required Account to,
    required double amount,
    String notes = '',
  }) async {
    if (from.id == to.id || amount <= 0) return;

    final now = DateTime.now();
    final outTx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: from.id,
      title: 'Transferencia a ${to.name}',
      amount: amount,
      type: TransactionType.transfer,
      category: 'Transferencia',
      date: now,
      source: TransactionSource.manual,
      notes: notes,
    );
    final inTx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: to.id,
      title: 'Transferencia desde ${from.name}',
      amount: amount,
      type: TransactionType.transfer,
      category: 'Transferencia',
      date: now,
      source: TransactionSource.manual,
      notes: notes,
    );

    await _db.upsertTransaction(outTx);
    await _db.upsertTransaction(inTx);

    await _db.upsertAccount(
      from.copyWith(
        balance: (from.balance - amount).clamp(0.0, double.infinity),
      ),
    );
    final newToBalance = to.type.isDebt
        ? to.balance - amount
        : to.balance + amount;
    await _db.upsertAccount(to.copyWith(balance: newToBalance));

    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (to.type == AccountType.loan || from.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
  }

  Future<void> clearAllData() async {
    await _db.clearAllData();
    _prefs = const LocalPrefsData();
    _savedChatSessions = [];
    _activeSessionSummary = '';
    _activeSessionLastAttachment = null;
    _accountOrderIds = [];
    _userName = 'Usuario Local';
    _userAvatarPath = null;
    try {
      await LocalPrefsService.save(_prefs);
    } catch (_) {}
    try {
      final dir = await getApplicationDocumentsDirectory();
      for (final fileName in const [
        'financify_prefs.json',
        'cify_chat_history.json',
        'user_profile.json',
        'account_order.json',
      ]) {
        final f = File('${dir.path}/$fileName');
        if (await f.exists()) {
          await f.delete();
        }
      }
      final mediaDir = Directory('${dir.path}/cify_media');
      if (await mediaDir.exists()) {
        await mediaDir.delete(recursive: true);
      }
    } catch (_) {}
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    _chatMessages = await _db.getChatMessages();
    notifyListeners();
  }

  Future<void> clearLegacySampleData() async {
    await _db.clearLegacySampleData();
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  Future<void> addTransaction(FinanceTransaction tx) async {
    await _db.upsertTransaction(tx);
    await _applyBalanceDelta(tx.accountId, tx, isRevert: false);
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (accountById(tx.accountId)?.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
  }

  Future<void> updateTransaction(
    FinanceTransaction oldTx,
    FinanceTransaction updatedTx,
  ) async {
    final affectsBalanceOrRewards =
        oldTx.accountId != updatedTx.accountId ||
        (oldTx.amount - updatedTx.amount).abs() > 0.001 ||
        oldTx.type != updatedTx.type ||
        oldTx.title != updatedTx.title ||
        oldTx.category != updatedTx.category;

    if (affectsBalanceOrRewards) {
      await _applyBalanceDelta(oldTx.accountId, oldTx, isRevert: true);
      // Reload fresh balances before applying the updated delta so we never double-subtract
      _accounts = _applyAccountOrder(await _db.getAccounts());
    }
    await _db.upsertTransaction(updatedTx);
    if (affectsBalanceOrRewards) {
      await _applyBalanceDelta(updatedTx.accountId, updatedTx, isRevert: false);
    }
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (accountById(oldTx.accountId)?.type == AccountType.loan ||
        accountById(updatedTx.accountId)?.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
  }

  Future<void> deleteTransaction(FinanceTransaction tx) async {
    await _db.deleteTransaction(tx.id);
    await _applyBalanceDelta(tx.accountId, tx, isRevert: true);
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (accountById(tx.accountId)?.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
  }

  Future<void> registerCreditCardPayment({
    required Account card,
    required double amount,
    String? sourceAccountId,
  }) async {
    final sourceAcc = sourceAccountId != null
        ? accountById(sourceAccountId)
        : null;
    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: card.id,
      title: sourceAcc != null
          ? 'Pago a ${card.name} (desde ${sourceAcc.name})'
          : 'Pago a ${card.name}',
      amount: amount,
      type: TransactionType.creditPayment,
      category: 'Pago de Tarjeta',
      date: DateTime.now(),
      source: TransactionSource.manual,
      notes: 'Pago registrado desde Detalle de Tarjeta',
    );
    await _db.upsertTransaction(tx);

    final updatedCard = card.copyWith(
      balance: card.balance - amount,
      noInterestPayment: (card.noInterestPayment - amount).clamp(
        0.0,
        double.infinity,
      ),
    );
    await _db.upsertAccount(updatedCard);

    if (sourceAcc != null && !sourceAcc.type.isDebt) {
      final debitTx = FinanceTransaction(
        id: _uuid.v4(),
        accountId: sourceAcc.id,
        title: 'Pago tarjeta ${card.name}',
        amount: amount,
        type: TransactionType.transfer,
        category: 'Pago de Tarjeta',
        date: DateTime.now(),
        source: TransactionSource.manual,
        notes: 'Cargo por pago de TDC',
      );
      await _db.upsertTransaction(debitTx);
      await _db.upsertAccount(
        sourceAcc.copyWith(
          balance: (sourceAcc.balance - amount).clamp(0.0, double.infinity),
        ),
      );
    }

    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    if (card.type == AccountType.loan) {
      await _syncLoanRecurringItems();
    }
    notifyListeners();
  }

  Future<void> confirmPendingRecurringItem(RecurringItem item) async {
    final confirmed = item.copyWith(
      isActive: true,
      category: switch (item.kind) {
        RecurringKind.subscription => 'Suscripciones',
        RecurringKind.activeCredit => 'MSI / Crédito',
        RecurringKind.fixedIncome => 'Salario / Ingreso fijo',
      },
    );
    await _db.upsertRecurringItem(confirmed);
    _recurringItems = await _db.getRecurringItems();
    notifyListeners();
  }

  /// Classifies a captured bank notification as already registered, pending,
  /// ignored promo/non-transaction, or missing matching account.
  String inspectBankNotificationStatus({
    required String packageName,
    required String title,
    required String text,
    required DateTime receivedAt,
  }) {
    final parsed = BankNotificationParser.parse(
      packageName: packageName,
      title: title,
      text: text,
    );
    if (parsed == null) return 'promo';

    final target = BankNotificationParser.matchAccount(parsed, _accounts);
    if (target == null) return 'no_account';

    final normParsedTitle = normalizeText(parsed.title);
    final alreadyExists = _transactions.any((existing) {
      if (existing.accountId != target.id) return false;
      if ((existing.amount - parsed.amount).abs() > 0.01) return false;
      final sameDay =
          existing.date.year == receivedAt.year &&
          existing.date.month == receivedAt.month &&
          existing.date.day == receivedAt.day;
      if (!sameDay) return false;
      final closeInTime =
          existing.date.difference(receivedAt).inMinutes.abs() <= 5;
      final sameTitle = normalizeText(existing.title) == normParsedTitle;
      return closeInTime || sameTitle;
    });
    return alreadyExists ? 'registered' : 'pending';
  }

  Future<FinanceTransaction?> ingestBankNotification({
    required String packageName,
    required String title,
    required String text,
    DateTime? receivedAt,
  }) async {
    final parsed = BankNotificationParser.parse(
      packageName: packageName,
      title: title,
      text: text,
    );
    if (parsed == null) return null;

    final target = BankNotificationParser.matchAccount(parsed, _accounts);
    if (target == null) return null;

    final detectedSub = parsed.type == TransactionType.expense
        ? SubscriptionDetector.matchSubscriptionName(parsed.title)
        : null;

    final eventTime = receivedAt ?? DateTime.now();

    // Avoid duplicating a notification-captured transaction when rescanning the status bar
    final normParsedTitle = normalizeText(parsed.title);
    final alreadyExists = _transactions.any((existing) {
      if (existing.accountId != target.id) return false;
      if ((existing.amount - parsed.amount).abs() > 0.01) return false;
      final sameDay =
          existing.date.year == eventTime.year &&
          existing.date.month == eventTime.month &&
          existing.date.day == eventTime.day;
      if (!sameDay) return false;
      final closeInTime =
          existing.date.difference(eventTime).inMinutes.abs() <= 5;
      final sameTitle = normalizeText(existing.title) == normParsedTitle;
      return closeInTime || sameTitle;
    });
    if (alreadyExists) return null;

    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: target.id,
      title: parsed.title,
      amount: parsed.amount,
      type: parsed.type,
      category: detectedSub != null ? 'Suscripciones' : parsed.category,
      date: eventTime,
      source: TransactionSource.notification,
      notes: 'Detectado de ${parsed.bankName}',
      rawNotification: parsed.rawText,
    );

    await addTransaction(tx);

    // Queue pending confirmation for notification-detected subscription
    if (detectedSub != null && !_isDismissedRecurring(detectedSub)) {
      final exists = _recurringItems.any(
        (r) =>
            r.kind == RecurringKind.subscription &&
            r.name.toLowerCase() == detectedSub.toLowerCase(),
      );
      if (!exists) {
        await _db.upsertRecurringItem(
          RecurringItem(
            id: _uuid.v4(),
            name: detectedSub,
            kind: RecurringKind.subscription,
            monthlyAmount: parsed.amount,
            billingDay: eventTime.day.clamp(1, 31),
            accountId: target.id,
            category: 'Pendiente de confirmar (Notificación)',
            isActive: false,
            createdAt: DateTime.now(),
          ),
        );
        _recurringItems = await _db.getRecurringItems();
        notifyListeners();
      }
    } else if (parsed.type == TransactionType.income &&
        SubscriptionDetector.looksLikeSalary(parsed.title, parsed.rawText)) {
      // Queue pending confirmation for notification-detected salary / payroll
      final salName = parsed.title.isNotEmpty
          ? parsed.title
          : 'Nómina / Salario';
      final exists = _recurringItems.any(
        (r) =>
            r.kind == RecurringKind.fixedIncome &&
            (r.monthlyAmount - parsed.amount).abs() < 50,
      );
      if (!exists && !_isDismissedRecurring(salName)) {
        await _db.upsertRecurringItem(
          RecurringItem(
            id: _uuid.v4(),
            name: salName,
            kind: RecurringKind.fixedIncome,
            monthlyAmount: parsed.amount,
            billingDay: DateTime.now().day.clamp(1, 31),
            accountId: target.id,
            category: 'Pendiente de confirmar (Notificación)',
            isActive: false,
            createdAt: DateTime.now(),
          ),
        );
        _recurringItems = await _db.getRecurringItems();
        notifyListeners();
      }
    }

    return tx;
  }

  Future<void> sendAdvisorQuestion(
    String text, {
    String? imagePath,
    List<String> imagePaths = const [],
    String? documentPath,
    String? attachmentName,
  }) async {
    final allImages = <String>[
      ...imagePaths,
      if (imagePath != null && !imagePaths.contains(imagePath)) imagePath,
    ].take(5).toList();
    final trimmed = text.trim();
    if (trimmed.isEmpty && allImages.isEmpty && documentPath == null) return;

    final effectiveQuestion = trimmed.isNotEmpty
        ? trimmed
        : (documentPath != null
              ? 'Analiza este documento/contrato y dime si me conviene según mis finanzas actuales.'
              : (allImages.length > 1
                    ? 'Analiza estas ${allImages.length} imágenes y dime qué opinas según mis finanzas actuales.'
                    : 'Analiza esta imagen y dime qué opinas según mis finanzas actuales.'));

    // Persist local copies of attached images so thumbnails remain visible in chat history
    final persistedImages = <String>[];
    if (allImages.isNotEmpty) {
      try {
        final dir = await getApplicationDocumentsDirectory();
        final mediaDir = Directory('${dir.path}/cify_media');
        if (!await mediaDir.exists()) {
          await mediaDir.create(recursive: true);
        }
        for (var i = 0; i < allImages.length; i++) {
          final src = File(allImages[i]);
          if (await src.exists()) {
            final ext = allImages[i].contains('.')
                ? allImages[i].split('.').last.toLowerCase()
                : 'jpg';
            final dest = File(
              '${mediaDir.path}/img_${DateTime.now().millisecondsSinceEpoch}_$i.$ext',
            );
            await src.copy(dest.path);
            persistedImages.add(dest.path);
          }
        }
      } catch (_) {
        persistedImages.addAll(allImages);
      }
    }

    final prefixLines = <String>[
      for (final p in persistedImages) '[IMG:$p]',
      if (documentPath != null && attachmentName != null)
        '[DOC:$attachmentName]',
    ];
    final displayMsg = prefixLines.isNotEmpty
        ? '${prefixLines.join('\n')}\n$effectiveQuestion'
        : effectiveQuestion;

    final userMsg = ChatMessage(
      id: _uuid.v4(),
      isUser: true,
      text: displayMsg,
      timestamp: DateTime.now(),
    );
    await _db.insertChatMessage(userMsg);
    _chatMessages = await _db.getChatMessages();
    _isAdvisorThinking = true;
    notifyListeners();

    String? extractedAttachmentText;
    if (persistedImages.isNotEmpty) {
      final ocrBlocks = <String>[];
      for (final p in persistedImages) {
        final ocr = await NativeBridge.recognizeTextFromImage(p);
        if (ocr != null && ocr.trim().isNotEmpty) {
          ocrBlocks.add(ocr.trim());
        }
      }
      if (ocrBlocks.isNotEmpty) {
        extractedAttachmentText = ocrBlocks.join('\n\n');
      }
    } else if (documentPath != null) {
      extractedAttachmentText = await _extractLocalDocumentText(documentPath);
    }

    if (extractedAttachmentText != null &&
        extractedAttachmentText.trim().isNotEmpty) {
      _activeSessionLastAttachment = extractedAttachmentText;
    }

    // Check if the user is asking Cify to register a loan/credit or expense/income
    // (uses either the newly attached image/doc OR the remembered last attachment in this session)
    final actionConfirmation = await _tryExecuteChatTransactionAction(
      question: effectiveQuestion,
      attachmentText: extractedAttachmentText ?? _activeSessionLastAttachment,
    );
    if (actionConfirmation != null) {
      final botMsg = ChatMessage(
        id: _uuid.v4(),
        isUser: false,
        text: actionConfirmation,
        engineTag: 'Cify',
        timestamp: DateTime.now(),
      );
      await _db.insertChatMessage(botMsg);
      _chatMessages = await _db.getChatMessages();
      _appendSessionSummary(effectiveQuestion, actionConfirmation);
      _isAdvisorThinking = false;
      notifyListeners();
      return;
    }

    // Build compact Session Context Pack (accumulated summary + last 6 turns + Zenfi score)
    final recentTurns = _chatMessages
        .where((m) => m.id != 'msg_welcome')
        .toList();
    final lastSix = recentTurns.length > 6
        ? recentTurns.sublist(recentTurns.length - 6)
        : recentTurns;
    final ctxBuf = StringBuffer();
    if (_activeSessionSummary.isNotEmpty) {
      ctxBuf.writeln('MEMORIA DE ESTA CONVERSACIÓN:');
      ctxBuf.writeln(_activeSessionSummary);
    }
    if (latestCreditScore != null) {
      final sc = latestCreditScore!;
      ctxBuf.writeln(
        'BURÓ / ZENFI ACTUAL: ${sc.score} pts (${sc.ratingLabel})${sc.utilizationPct != null ? ', uso ${sc.utilizationPct!.toStringAsFixed(0)}%' : ''}.',
      );
    }
    if (lastSix.length > 1) {
      ctxBuf.writeln('ÚLTIMOS MENSAJES DE ESTE CHAT:');
      for (final m in lastSix.take(lastSix.length - 1)) {
        final clean = m.text
            .split('\n')
            .where(
              (l) =>
                  !l.trim().startsWith('[IMG:') &&
                  !l.trim().startsWith('[DOC:'),
            )
            .join(' ')
            .trim();
        final snippet = clean.length > 180
            ? '${clean.substring(0, 180)}…'
            : clean;
        ctxBuf.writeln('${m.isUser ? "Usuario" : "Cify"}: $snippet');
      }
    }

    final reply = await HybridAiAdvisor.answer(
      question: effectiveQuestion,
      accounts: _accounts,
      transactions: _transactions
          .where((t) => !isOwnInternalTransfer(t))
          .toList(),
      recurringItems: _recurringItems,
      imagePath: persistedImages.isNotEmpty ? persistedImages.first : null,
      attachmentLabel:
          attachmentName ??
          (persistedImages.isNotEmpty
              ? '${persistedImages.length} imagen(es)'
              : null),
      attachmentText: extractedAttachmentText ?? _activeSessionLastAttachment,
      conversationContext: ctxBuf.toString().trim(),
      allowOnDeviceLlm: _preferOnDeviceLlm,
    );

    final botMsg = ChatMessage(
      id: _uuid.v4(),
      isUser: false,
      text: reply.text,
      engineTag: reply.engineTag,
      timestamp: DateTime.now(),
    );
    await _db.insertChatMessage(botMsg);
    _chatMessages = await _db.getChatMessages();
    _appendSessionSummary(effectiveQuestion, reply.text);
    _isAdvisorThinking = false;
    notifyListeners();
  }

  void _appendSessionSummary(String userText, String botText) {
    final u = userText.replaceAll('\n', ' ').trim();
    final b = botText.replaceAll('\n', ' ').trim();
    final line =
        '• U: ${u.length > 75 ? '${u.substring(0, 75)}…' : u} → Cify: ${b.length > 90 ? '${b.substring(0, 90)}…' : b}';
    final lines = _activeSessionSummary.isEmpty
        ? <String>[]
        : _activeSessionSummary.split('\n');
    lines.add(line);
    if (lines.length > 8) {
      lines.removeRange(0, lines.length - 8);
    }
    _activeSessionSummary = lines.join('\n');
  }

  static String _stripAccents(String input) {
    return input
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
  }

  /// Parses natural-language purchase/income commands (or receipt/loan OCR photos)
  /// sent to Cify, registers the transaction or credit directly in SQLite, and returns
  /// a confirmation message. Returns null if the message is a normal question.
  Future<String?> _tryExecuteChatTransactionAction({
    required String question,
    String? attachmentText,
  }) async {
    final lower = question.toLowerCase();
    final normLower = _stripAccents(question);

    // 0. If user attached (now or earlier in this session) a personal loan / credit detail screenshot
    // (DiDi Préstamos, Kueski, etc.) and asks to add/include/register it, create it automatically!
    if (attachmentText != null && attachmentText.trim().isNotEmpty) {
      final parsedLoan = StatementAnalyzer.analyzeText(attachmentText);
      final isLoanAttachment =
          parsedLoan.detectedInstallments.isNotEmpty &&
          (parsedLoan.bankName.toLowerCase().contains('préstamo') ||
              parsedLoan.bankName.toLowerCase().contains('prestamo') ||
              parsedLoan.bankName.toLowerCase().contains('kueski') ||
              parsedLoan.bankName.toLowerCase().contains('baubap') ||
              parsedLoan.bankName.toLowerCase().contains('mercado crédito') ||
              normLower.contains('credito') ||
              normLower.contains('prestamo'));
      final wantsToAddCredit = RegExp(
        r'\b(pon\w*|agreg\w*|registr\w*|guard\w*|anad\w*|crea\w*|met\w*|sub\w*|inclu\w*|ingres\w*|anot\w*|dar\s+de\s+alta)\b',
      ).hasMatch(normLower);

      if (isLoanAttachment && wantsToAddCredit) {
        final plan = parsedLoan.detectedInstallments.first;
        final isBiweekly = plan.name.toLowerCase().contains('quincenal');
        final isWeekly = plan.name.toLowerCase().contains('semanal');
        final freq = isBiweekly
            ? PaymentFrequency.biweekly
            : (isWeekly ? PaymentFrequency.weekly : PaymentFrequency.monthly);

        // Save or update loan account
        Account? existingLoan;
        for (final a in _accounts) {
          if (a.type == AccountType.loan &&
              a.name.toLowerCase().contains(
                parsedLoan.bankName.toLowerCase(),
              )) {
            existingLoan = a;
            break;
          }
        }
        final loanFreq = isBiweekly
            ? LoanPaymentFrequency.biweekly
            : (isWeekly
                  ? LoanPaymentFrequency.weekly
                  : LoanPaymentFrequency.monthly);
        final loanAcc = Account(
          id: existingLoan?.id ?? _uuid.v4(),
          name: existingLoan?.name ?? parsedLoan.bankName,
          institution: parsedLoan.bankName,
          type: AccountType.loan,
          balance: parsedLoan.currentBalance,
          lastFourDigits: existingLoan?.lastFourDigits ?? '0000',
          creditLimit: parsedLoan.creditLimit,
          noInterestPayment: 0,
          minimumPayment: parsedLoan.minimumPayment,
          annualInterestRate: parsedLoan.annualInterestRate,
          paymentDueDay:
              existingLoan != null && !parsedLoan.paymentDueDayDetected
              ? existingLoan.paymentDueDay
              : parsedLoan.paymentDueDay,
          paymentFrequency: loanFreq,
          secondPaymentDueDay: isBiweekly
              ? (existingLoan?.secondPaymentDueDay ?? 0) > 0
                    ? existingLoan!.secondPaymentDueDay
                    : 30
              : 0,
          colorHex: existingLoan?.colorHex ?? 0xFFF59E0B,
          createdAt: existingLoan?.createdAt ?? DateTime.now(),
        );
        await _db.upsertAccount(loanAcc);

        // Also register in Pagos -> MSI/Créd.
        final recurring = RecurringItem(
          id: _uuid.v4(),
          name: plan.name,
          kind: RecurringKind.activeCredit,
          monthlyAmount: plan.monthlyPayment,
          frequency: freq,
          billingDay: 15,
          accountId: loanAcc.id,
          category: 'MSI / Crédito',
          totalInstallments: plan.totalInstallments,
          paidInstallments: plan.paidInstallments,
          totalOriginalAmount: plan.originalAmount,
          remainingBalance: plan.remainingBalance,
          interestRate: plan.interestRate,
          isActive: true,
          createdAt: DateTime.now(),
        );
        await _db.upsertRecurringItem(recurring);
        _accounts = _applyAccountOrder(await _db.getAccounts());
        _recurringItems = await _db.getRecurringItems();
        await _syncLoanRecurringItems();
        notifyListeners();

        return '✅ **¡Listo! Registré tu crédito en Cuentas y en Pagos → MSI/Créd.:**\n\n'
            '• **Crédito:** ${loanAcc.name}\n'
            '• **Saldo pendiente:** \$${plan.remainingBalance.toStringAsFixed(2)}\n'
            '• **Progreso:** ${plan.paidInstallments} de ${plan.totalInstallments} pagos (${freq.label.toLowerCase()})\n'
            '• **Pago estimado:** \$${plan.monthlyPayment.toStringAsFixed(2)}${freq.shortSuffix}\n'
            '• **CAT:** ${plan.interestRate.toStringAsFixed(2)}%\n\n'
            '${plan.interestRate > 100 ? '⚠️ **Tip Avalancha:** Este CAT es muy alto; cualquier dinero extra te conviene abonarlo aquí primero para ahorrar intereses.' : 'Ya lo tengo en cuenta para tus planes de pago.'}';
      }
    }

    if (_accounts.isEmpty) return null;

    final isExpenseIntent = RegExp(
      r'\b(compr[eé]|gast[eé]|pagu[eé]|registra\w*\s+(?:un\s+)?(?:gasto|egreso|compra|pago|esto|ticket)|agrega\w*\s+(?:un\s+)?(?:gasto|egreso|compra|esto|ticket)|anota\w*\s+(?:un\s+)?(?:gasto|egreso|compra|esto)|met[eé]\s+(?:un\s+)?(?:gasto|egreso|esto))\b',
    ).hasMatch(normLower);
    final isIncomeIntent = RegExp(
      r'\b(me\s+depositaron|recib[ií]|cobr[eé]|registra\w*\s+(?:un\s+)?(?:ingreso|dep[oó]sito|n[oó]mina|salario)|agrega\w*\s+(?:un\s+)?(?:ingreso|dep[oó]sito))\b',
    ).hasMatch(normLower);

    if (!isExpenseIntent && !isIncomeIntent) return null;
    // Don't hijack hypothetical questions ("si te paso...", "¿puedes registrar...?")
    if (lower.startsWith('si ') ||
        lower.contains('¿puedes') ||
        lower.contains('puedes ') ||
        lower.contains('lo puedes')) {
      return null;
    }

    // 1. Extract amount from message first, else from receipt photo OCR
    double? amount;
    final msgAmt = RegExp(
      r'(?:\$\s*|de\s+\$?\s*|por\s+\$?\s*)([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    ).firstMatch(question);
    if (msgAmt != null) {
      amount = double.tryParse(msgAmt.group(1)!.replaceAll(',', ''));
    }
    if ((amount == null || amount <= 0) &&
        attachmentText != null &&
        attachmentText.trim().isNotEmpty) {
      final totalMatch = RegExp(
        r'(?:total(?:\s+a\s+pagar)?|importe|monto)[\s:=]*\$?\s*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{2})|[0-9]+\.[0-9]{2})',
        caseSensitive: false,
      ).firstMatch(attachmentText);
      if (totalMatch != null) {
        amount = double.tryParse(totalMatch.group(1)!.replaceAll(',', ''));
      } else {
        // Fallback: largest currency figure on the ticket
        final allAmts =
            RegExp(
                  r'\$\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})',
                )
                .allMatches(attachmentText)
                .map(
                  (m) =>
                      double.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0.0,
                )
                .where((v) => v > 0)
                .toList();
        if (allAmts.isNotEmpty) {
          allAmts.sort();
          amount = allAmts.last;
        }
      }
    }

    if (amount == null || amount <= 0) {
      return 'Con gusto lo registro por ti, solo dime el **monto** (por ejemplo: *"Compré tacos de \$150 con la RappiCard"* o adjunta una foto clara del ticket).';
    }

    // 2. Match target account by name or institution
    Account? targetAccount;
    for (final a in _accounts) {
      final nameLow = a.name.toLowerCase();
      final instLow = a.institution.toLowerCase();
      final shortName = nameLow
          .replaceAll('crédito', '')
          .replaceAll('credito', '')
          .replaceAll('card', '')
          .trim();
      if (lower.contains(nameLow) ||
          lower.contains(instLow) ||
          (shortName.length >= 3 && lower.contains(shortName))) {
        targetAccount = a;
        break;
      }
    }
    targetAccount ??= _accounts.first;

    // 3. Extract merchant / concept
    String title = isIncomeIntent
        ? 'Ingreso registrado con Cify'
        : 'Compra registrada con Cify';
    final enMatch = RegExp(
      r'(?:\ben\s+|\bde\s+)([a-zA-ZáéíóúñÁÉÍÓÚÑ0-9\s]{2,35}?)(?:\s+(?:con|en\s+mi|por|\$|\d)|$)',
      caseSensitive: false,
    ).firstMatch(question);
    if (enMatch != null) {
      final cand = enMatch.group(1)!.trim();
      if (cand.length >= 2 &&
          !cand.toLowerCase().contains(
            targetAccount.institution.toLowerCase(),
          )) {
        title = cand[0].toUpperCase() + cand.substring(1);
      }
    } else if (attachmentText != null && attachmentText.trim().isNotEmpty) {
      final firstGood = attachmentText
          .split('\n')
          .map((l) => l.trim())
          .firstWhere(
            (l) => l.length >= 3 && !RegExp(r'^[\d\s\$.,:/-]+$').hasMatch(l),
            orElse: () => title,
          );
      title = firstGood.length > 36 ? firstGood.substring(0, 36) : firstGood;
    }

    final txType = isIncomeIntent
        ? TransactionType.income
        : TransactionType.expense;
    final category = MerchantCategorizer.categorize(
      title,
      isPaymentOrRefund: isIncomeIntent,
      notes: question,
    );

    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: targetAccount.id,
      title: title,
      amount: amount,
      type: txType,
      category: category,
      date: DateTime.now(),
      source: TransactionSource.manual,
      notes: 'Registrado automáticamente por Cify',
    );
    await addTransaction(tx);

    final updatedAcc = accountById(targetAccount.id) ?? targetAccount;
    final sign = isIncomeIntent ? '+' : '-';
    return '✅ **¡Listo! Registré el movimiento en tu cuenta:**\n\n'
        '• **Concepto:** $title ($category)\n'
        '• **Monto:** $sign\$${amount.toStringAsFixed(2)}\n'
        '• **Cuenta:** ${updatedAcc.name}\n'
        '• **Nuevo saldo:** \$${updatedAcc.balance.toStringAsFixed(2)}\n\n'
        'Ya aparece en tu **Inicio** y puedes tocarlo en cualquier momento si quieres editarlo.';
  }

  Future<String?> _extractLocalDocumentText(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final lower = filePath.toLowerCase();
      String raw;
      if (lower.endsWith('.pdf')) {
        final bytes = await file.readAsBytes();
        final doc = PdfDocument(inputBytes: bytes);
        try {
          if (doc.pages.count == 0) return null;
          final extractor = PdfTextExtractor(doc);
          final maxPages = doc.pages.count < 12 ? doc.pages.count : 12;
          raw = extractor.extractText(
            startPageIndex: 0,
            endPageIndex: maxPages - 1,
          );
        } finally {
          doc.dispose();
        }
      } else {
        raw = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      }
      final cleaned = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleaned.isEmpty) return null;
      return cleaned.length > 4500 ? cleaned.substring(0, 4500) : cleaned;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearChat() async {
    await _db.clearChatMessages();
    _chatMessages = await _db.getChatMessages();
    notifyListeners();
  }

  Future<void> _loadSavedChatSessions() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/cify_chat_history.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is List) {
          _savedChatSessions =
              decoded
                  .whereType<Map<String, dynamic>>()
                  .map(SavedChatSession.fromMap)
                  .toList()
                ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        }
      }
    } catch (_) {}
  }

  Future<void> _saveChatSessions() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/cify_chat_history.json');
      await file.writeAsString(
        jsonEncode(_savedChatSessions.map((s) => s.toMap()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _archiveCurrentChatIfNonEmpty() async {
    final userMsgs = _chatMessages.where((m) => m.isUser).toList();
    if (userMsgs.isEmpty) return;

    final firstPrompt = userMsgs.first.text.replaceAll('\n', ' ').trim();
    final title = firstPrompt.length > 48
        ? '${firstPrompt.substring(0, 48)}…'
        : firstPrompt;

    // Avoid duplicate archive if the exact same last message ID is already saved
    final lastId = _chatMessages.last.id;
    _savedChatSessions.removeWhere(
      (s) => s.messages.isNotEmpty && s.messages.last.id == lastId,
    );

    _savedChatSessions.insert(
      0,
      SavedChatSession(
        id: _uuid.v4(),
        title: title.isNotEmpty ? title : 'Conversación con Cify',
        updatedAt: DateTime.now(),
        messages: List<ChatMessage>.from(_chatMessages),
        summaryFacts: _activeSessionSummary,
        lastAttachmentText: _activeSessionLastAttachment,
      ),
    );
    if (_savedChatSessions.length > 50) {
      _savedChatSessions = _savedChatSessions.take(50).toList();
    }
    await _saveChatSessions();
  }

  Future<void> startNewChatSession() async {
    await _archiveCurrentChatIfNonEmpty();
    _activeSessionSummary = '';
    _activeSessionLastAttachment = null;
    await _db.clearChatMessages();
    _chatMessages = await _db.getChatMessages();
    notifyListeners();
  }

  Future<void> loadChatSession(SavedChatSession session) async {
    await _archiveCurrentChatIfNonEmpty();
    _activeSessionSummary = session.summaryFacts;
    _activeSessionLastAttachment = session.lastAttachmentText;
    await _db.clearChatMessages();
    for (final msg in session.messages) {
      if (msg.id == 'msg_welcome') continue;
      await _db.insertChatMessage(msg);
    }
    _chatMessages = await _db.getChatMessages();
    notifyListeners();
  }

  Future<void> renameChatSession(String sessionId, String newTitle) async {
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    _savedChatSessions = _savedChatSessions
        .map((s) => s.id == sessionId ? s.copyWith(title: clean) : s)
        .toList();
    await _saveChatSessions();
    notifyListeners();
  }

  Future<void> deleteChatSession(String sessionId) async {
    final target = _savedChatSessions.where((s) => s.id == sessionId).toList();
    for (final s in target) {
      // Also delete any local media thumbnails belonging exclusively to this chat
      for (final m in s.messages) {
        for (final line in m.text.split('\n')) {
          final t = line.trim();
          if (t.startsWith('[IMG:') && t.endsWith(']')) {
            final p = t.substring(5, t.length - 1);
            try {
              final f = File(p);
              if (await f.exists()) await f.delete();
            } catch (_) {}
          }
        }
      }
    }
    _savedChatSessions.removeWhere((s) => s.id == sessionId);
    await _saveChatSessions();
    notifyListeners();
  }

  /// Estimates total disk footprint (text + attached images) of a saved chat session in bytes.
  int estimateChatSessionBytes(SavedChatSession session) {
    int total = utf8.encode(jsonEncode(session.toMap())).length;
    for (final m in session.messages) {
      for (final line in m.text.split('\n')) {
        final t = line.trim();
        if (t.startsWith('[IMG:') && t.endsWith(']')) {
          final p = t.substring(5, t.length - 1);
          try {
            final f = File(p);
            if (f.existsSync()) total += f.lengthSync();
          } catch (_) {}
        }
      }
    }
    return total;
  }

  int get totalChatStorageBytes => _savedChatSessions.fold<int>(
    0,
    (sum, s) => sum + estimateChatSessionBytes(s),
  );

  // ---- Local Preferences, Privacy Mode, Budgets, Savings Goals, Zenfi/Buró ----

  Future<void> toggleHideBalances() async {
    _prefs = _prefs.copyWith(hideBalances: !_prefs.hideBalances);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    if (_prefs.themeMode == value) return;
    _prefs = _prefs.copyWith(themeMode: value);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  Future<void> updateNotificationPrefs(NotificationPrefs newPrefs) async {
    _prefs = _prefs.copyWith(notificationPrefs: newPrefs);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }
  }

  Future<void> setCategoryBudget(String category, double? monthlyLimit) async {
    final next = Map<String, double>.from(_prefs.categoryBudgets);
    if (monthlyLimit == null || monthlyLimit <= 0) {
      next.remove(category);
    } else {
      next[category] = monthlyLimit;
    }
    _prefs = _prefs.copyWith(categoryBudgets: next);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  Future<void> saveSavingsGoal(SavingsGoal goal) async {
    final next = List<SavingsGoal>.from(_prefs.savingsGoals);
    final idx = next.indexWhere((g) => g.id == goal.id);
    if (idx >= 0) {
      next[idx] = goal;
    } else {
      next.add(goal);
    }
    _prefs = _prefs.copyWith(savingsGoals: next);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  Future<void> deleteSavingsGoal(String id) async {
    final next = _prefs.savingsGoals.where((g) => g.id != id).toList();
    _prefs = _prefs.copyWith(savingsGoals: next);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  Future<void> addCreditScoreEntry(CreditScoreEntry entry) async {
    final next = List<CreditScoreEntry>.from(_prefs.creditScores)..add(entry);
    next.sort((a, b) => a.date.compareTo(b.date));
    var updatedNotif = _prefs.notificationPrefs;
    if (entry.nextUpdateDate != null) {
      updatedNotif = updatedNotif.copyWith(
        zenfiUpdateDay: entry.nextUpdateDate!.day.clamp(1, 28),
      );
    }
    _prefs = _prefs.copyWith(
      creditScores: next,
      notificationPrefs: updatedNotif,
    );
    notifyListeners();
    await LocalPrefsService.save(_prefs);
    if (_permissionsStatus.postNotificationsGranted) {
      await syncPaymentReminders();
    }
  }

  Future<void> deleteCreditScoreEntry(String id) async {
    final next = _prefs.creditScores.where((c) => c.id != id).toList();
    _prefs = _prefs.copyWith(creditScores: next);
    notifyListeners();
    await LocalPrefsService.save(_prefs);
  }

  /// Total amount due across credit cards, active loans/MSI, and subscriptions
  /// within the next 7 days.
  double get upcoming7DaysDueAmount {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final limit = today.add(const Duration(days: 6));
    double total = 0.0;

    final coveredLoanAccountIds = activeCredits
        .where(
          (c) =>
              c.isActive &&
              c.accountId != null &&
              accountById(c.accountId!)?.type == AccountType.loan,
        )
        .map((c) => c.accountId!)
        .toSet();

    final cardsWithNoInterestPayment = _accounts
        .where(
          (a) =>
              a.type == AccountType.creditCard &&
              a.balance > 0 &&
              a.noInterestPayment > 0,
        )
        .map((a) => a.id)
        .toSet();

    for (final item in [...subscriptions, ...activeCredits]) {
      if (!item.isActive) continue;
      if (item.kind == RecurringKind.activeCredit && item.accountId != null) {
        if (cardsWithNoInterestPayment.contains(item.accountId)) {
          continue;
        }
        final linkedAcc = accountById(item.accountId!);
        if (linkedAcc != null &&
            linkedAcc.type == AccountType.loan &&
            linkedAcc.balance <= 0.01) {
          continue;
        }
      }
      final nextDate = item.nextPaymentDate(today);
      if (!nextDate.isAfter(limit)) {
        total += item.monthlyAmount;
      }
    }
    for (final acc in _accounts) {
      if (!acc.type.isDebt || acc.balance <= 0) continue;
      if (acc.type == AccountType.loan &&
          coveredLoanAccountIds.contains(acc.id)) {
        continue;
      }
      final installmentAmt = acc.type == AccountType.loan
          ? acc.recommendedPayment
          : (acc.noInterestPayment > 0
                ? acc.noInterestPayment
                : acc.recommendedPayment);
      var cursor = today;
      var safety = 0;
      while (safety < 3) {
        final due = acc.nextPaymentDueDate(cursor);
        if (due.isAfter(limit)) break;
        total += installmentAmt;
        if (acc.type != AccountType.loan ||
            acc.paymentFrequency == LoanPaymentFrequency.monthly) {
          break;
        }
        cursor = due.add(const Duration(days: 1));
        safety++;
      }
    }
    return total;
  }

  /// Builds the live preview of every scheduled notification for the Notification Center.
  List<ScheduledAlertItem> get upcomingScheduledAlerts {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final np = _prefs.notificationPrefs;
    final list = <ScheduledAlertItem>[];

    DateTime nextOccurrence(int day, int daysBefore) {
      final maxDay = DateTime(today.year, today.month + 1, 0).day;
      var target = DateTime(
        today.year,
        today.month,
        day.clamp(1, maxDay),
      ).subtract(Duration(days: daysBefore));
      if (target.isBefore(today)) {
        final nextMax = DateTime(today.year, today.month + 2, 0).day;
        target = DateTime(
          today.year,
          today.month + 1,
          day.clamp(1, nextMax),
        ).subtract(Duration(days: daysBefore));
      }
      return target;
    }

    for (final acc in _accounts) {
      if (acc.type == AccountType.creditCard) {
        list.add(
          ScheduledAlertItem(
            title: 'Corte: ${acc.name}',
            subtitle:
                '${np.cutDaysBefore} día(s) antes del corte (día ${acc.effectiveCutDay})',
            category: 'Corte',
            triggerDate: nextOccurrence(acc.effectiveCutDay, np.cutDaysBefore),
            enabled: np.cutDayEnabled,
            accountId: acc.id,
          ),
        );
        if (shouldRemindMonthlyCashback(acc)) {
          list.add(
            ScheduledAlertItem(
              title: 'Categorías de cashback: ${acc.name}',
              subtitle: 'Recordatorio el día 1 de cada mes para elegir tus categorías/comercios del mes',
              category: 'Cashback',
              triggerDate: nextOccurrence(1, 0),
              enabled: np.cashbackReminderEnabled,
              accountId: acc.id,
            ),
          );
        }
      }
      if (acc.type.isDebt && acc.balance > 0) {
        final nextDue = acc.nextPaymentDueDate(today);
        var trigger = nextDue.subtract(Duration(days: np.paymentDueDaysBefore));
        if (trigger.isBefore(today)) {
          trigger = acc
              .nextPaymentDueDate(nextDue.add(const Duration(days: 1)))
              .subtract(Duration(days: np.paymentDueDaysBefore));
        }
        final scheduleNote = acc.type == AccountType.loan
            ? acc.paymentScheduleShortLabel
            : 'día ${acc.paymentDueDay}';
        list.add(
          ScheduledAlertItem(
            title: acc.type == AccountType.loan
                ? 'Cuota: ${acc.name}'
                : 'Pago límite: ${acc.name}',
            subtitle:
                '${np.paymentDueDaysBefore} día(s) antes • $scheduleNote (cuota \$${acc.recommendedPayment.toStringAsFixed(0)})',
            category: 'Pago',
            triggerDate: trigger,
            enabled: np.paymentDueEnabled,
            accountId: acc.id,
          ),
        );
      }
    }

    for (final sub in subscriptions) {
      if (!sub.isActive) continue;
      final nextDue = sub.nextPaymentDate(today);
      list.add(
        ScheduledAlertItem(
          title: 'Suscripción: ${sub.name}',
          subtitle:
              '\$${sub.monthlyAmount.toStringAsFixed(2)}${sub.frequency.shortSuffix} • ${np.subscriptionDaysBefore} día(s) antes',
          category: 'Suscripción',
          triggerDate: nextDue.subtract(
            Duration(days: np.subscriptionDaysBefore),
          ),
          enabled: np.subscriptionsEnabled,
          recurringId: sub.id,
        ),
      );
    }

    list.add(
      ScheduledAlertItem(
        title: 'Actualizar Buró / Zenfi',
        subtitle:
            'Recordatorio mensual cada día ${np.zenfiUpdateDay} para actualizar tu score',
        category: 'Buró / Zenfi',
        triggerDate: nextOccurrence(np.zenfiUpdateDay, 0),
        enabled: np.zenfiReminderEnabled,
      ),
    );

    list.sort((a, b) => a.triggerDate.compareTo(b.triggerDate));
    return list;
  }

  Future<String> exportBackupToLocalFile() async {
    final jsonStr = await _db.exportBackupJson();
    final dir = await getApplicationDocumentsDirectory();
    final file = File(
      '${dir.path}/financify_backup_${DateTime.now().millisecondsSinceEpoch}.json',
    );
    await file.writeAsString(jsonStr);
    return file.path;
  }

  Future<String> exportBackupJsonString() => _db.exportBackupJson();

  Future<void> importBackupJsonString(String jsonStr) async {
    await _db.importBackupJson(jsonStr);
    _accounts = _applyAccountOrder(await _db.getAccounts());
    _transactions = await _db.getTransactions();
    _recurringItems = await _db.getRecurringItems();
    await cleanAndRecalibrateHistory(notify: false);
    await _syncLoanRecurringItems();
    notifyListeners();
  }

  Future<String> exportMonthlyCsvToLocalFile({DateTime? month}) async {
    final csv = await _db.exportTransactionsCsv(month: month);
    final dir = await getApplicationDocumentsDirectory();
    final suffix = month != null
        ? '${month.year}_${month.month.toString().padLeft(2, '0')}'
        : 'completo';
    final file = File('${dir.path}/financify_historial_$suffix.csv');
    await file.writeAsString(csv);
    return file.path;
  }

  Future<void> _applyBalanceDelta(
    String accountId,
    FinanceTransaction tx, {
    required bool isRevert,
  }) async {
    final acc = accountById(accountId);
    if (acc == null) return;

    final sign = isRevert ? -1.0 : 1.0;
    final delta = signedBalanceDeltaFor(acc, tx) * sign;

    var newRewards = acc.accumulatedRewards;
    if ((acc.type == AccountType.creditCard || acc.type == AccountType.debit) &&
        tx.type == TransactionType.expense &&
        acc.rewardType != RewardType.none) {
      final effectiveRate = acc.effectiveRewardRateFor(
        title: tx.title,
        category: tx.category,
      );
      if (effectiveRate > 0) {
        final rewardDelta = acc.rewardType == RewardType.cashback
            ? (tx.amount * (effectiveRate / 100.0)) * sign
            : ((tx.amount / 100.0) * effectiveRate) * sign;
        newRewards = (acc.accumulatedRewards + rewardDelta).clamp(
          0.0,
          double.infinity,
        );
      }
    }

    final updated = acc.copyWith(
      balance: acc.type.isDebt
          ? (acc.balance + delta)
          : (acc.balance + delta).clamp(0.0, double.infinity),
      accumulatedRewards: newRewards,
    );
    await _db.upsertAccount(updated);
  }

  /// Matches an incoming movement against existing transactions on the same account
  /// (exact accent-insensitive match OR same amount within ±1 day sharing a significant word,
  /// e.g. "Metrobus" vs "Metrobús" or "A Carlos Torres" vs "Carlos Torres").
  static FinanceTransaction? _findFuzzyDuplicate(
    List<FinanceTransaction> existing,
    DateTime date,
    double amount,
    String title,
  ) {
    String norm(String s) =>
        normalizeText(s)
            .replaceFirst(RegExp(r'^(?:a|de|para)\s+'), '')
            .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

    final targetNorm = norm(title);
    final targetWords = targetNorm
        .split(' ')
        .where((w) => w.length >= 4)
        .toSet();

    for (final t in existing) {
      if ((t.amount - amount).abs() > 0.01) continue;
      final dayDiff = (DateTime(
        t.date.year,
        t.date.month,
        t.date.day,
      ).difference(DateTime(date.year, date.month, date.day)).inDays).abs();
      if (dayDiff > 1) continue;

      final existingNorm = norm(t.title);
      if (existingNorm == targetNorm) return t;
      if (existingNorm.contains(targetNorm) ||
          targetNorm.contains(existingNorm)) {
        return t;
      }
      if (targetWords.isNotEmpty) {
        final existingWords = existingNorm
            .split(' ')
            .where((w) => w.length >= 4)
            .toSet();
        if (targetWords.intersection(existingWords).isNotEmpty) {
          return t;
        }
      }
    }
    return null;
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    super.dispose();
  }
}
