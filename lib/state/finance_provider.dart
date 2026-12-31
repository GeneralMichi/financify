import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../data/database_helper.dart';
import '../models/account.dart';
import '../models/chat_message.dart';
import '../models/transaction.dart';
import '../services/hybrid_ai_advisor.dart';
import '../services/native_bridge.dart';
import '../services/notification_parser.dart';

class FinanceProvider extends ChangeNotifier {
  final DatabaseHelper _db;
  final Uuid _uuid = const Uuid();

  List<Account> _accounts = [];
  List<FinanceTransaction> _transactions = [];
  List<ChatMessage> _chatMessages = [];
  bool _isLoading = true;
  bool _isAdvisorThinking = false;
  bool _notificationPermissionGranted = false;
  bool _preferOnDeviceLlm = true;
  LocalAiCapability _aiCapability = const LocalAiCapability(
    engineName: 'Motor Financiero Local',
    isOnDeviceLlmReady: false,
    platformDetails: '100% offline en tu dispositivo',
  );

  StreamSubscription<NativeBankNotificationEvent>? _notifSub;

  FinanceProvider({DatabaseHelper? db}) : _db = db ?? DatabaseHelper.instance;

  List<Account> get accounts => List.unmodifiable(_accounts);
  List<FinanceTransaction> get transactions => List.unmodifiable(_transactions);
  List<ChatMessage> get chatMessages => List.unmodifiable(_chatMessages);
  bool get isLoading => _isLoading;
  bool get isAdvisorThinking => _isAdvisorThinking;
  bool get notificationPermissionGranted => _notificationPermissionGranted;
  bool get preferOnDeviceLlm => _preferOnDeviceLlm;
  LocalAiCapability get aiCapability => _aiCapability;

  double get totalAssets => _accounts
      .where((a) => !a.type.isDebt)
      .fold(0.0, (sum, a) => sum + a.balance);

  double get totalDebt => _accounts
      .where((a) => a.type.isDebt)
      .fold(0.0, (sum, a) => sum + a.balance);

  double get netConsolidatedBalance => totalAssets - totalDebt;

  double get totalSavingsAndInvestments => _accounts
      .where((a) => a.type.isInvestmentOrSavings)
      .fold(0.0, (sum, a) => sum + a.balance);

  double get currentMonthIncome => _sumMonth(TransactionType.income);
  double get currentMonthExpense => _sumMonth(TransactionType.expense);

  double _sumMonth(TransactionType type) {
    final now = DateTime.now();
    return _transactions
        .where(
          (t) =>
              t.type == type &&
              t.date.year == now.year &&
              t.date.month == now.month,
        )
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    _chatMessages = await _db.getChatMessages();
    _notificationPermissionGranted =
        await NativeBridge.isNotificationAccessGranted();
    _aiCapability = await NativeBridge.detectLocalAiCapability();

    _notifSub?.cancel();
    _notifSub = NativeBridge.notificationStream().listen((event) {
      ingestBankNotification(
        packageName: event.packageName,
        title: event.title,
        text: event.text,
      );
    });

    _isLoading = false;
    notifyListeners();
  }

  Future<void> refreshNativeStatus() async {
    _notificationPermissionGranted =
        await NativeBridge.isNotificationAccessGranted();
    _aiCapability = await NativeBridge.detectLocalAiCapability();
    notifyListeners();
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
    _accounts = await _db.getAccounts();
    notifyListeners();
  }

  Future<void> deleteAccount(String id) async {
    await _db.deleteAccount(id);
    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  Future<void> addTransaction(FinanceTransaction tx) async {
    await _db.upsertTransaction(tx);
    await _applyBalanceDelta(tx.accountId, tx, isRevert: false);
    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  Future<void> updateTransaction(
    FinanceTransaction oldTx,
    FinanceTransaction updatedTx,
  ) async {
    await _applyBalanceDelta(oldTx.accountId, oldTx, isRevert: true);
    await _db.upsertTransaction(updatedTx);
    await _applyBalanceDelta(updatedTx.accountId, updatedTx, isRevert: false);
    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  Future<void> deleteTransaction(FinanceTransaction tx) async {
    await _db.deleteTransaction(tx.id);
    await _applyBalanceDelta(tx.accountId, tx, isRevert: true);
    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  /// Registers a credit card payment (reduces card debt & noInterestPayment).
  Future<void> registerCreditCardPayment({
    required Account card,
    required double amount,
  }) async {
    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: card.id,
      title: 'Pago a ${card.name}',
      amount: amount,
      type: TransactionType.creditPayment,
      category: 'Pago de Tarjeta',
      date: DateTime.now(),
      source: TransactionSource.manual,
      notes: 'Pago registrado desde Detalle de Tarjeta',
    );
    await _db.upsertTransaction(tx);

    final updatedCard = card.copyWith(
      balance: (card.balance - amount).clamp(0.0, double.infinity),
      noInterestPayment:
          (card.noInterestPayment - amount).clamp(0.0, double.infinity),
    );
    await _db.upsertAccount(updatedCard);

    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
    notifyListeners();
  }

  /// Parses an incoming (or simulated) bank notification and records it locally.
  Future<FinanceTransaction?> ingestBankNotification({
    required String packageName,
    required String title,
    required String text,
  }) async {
    final parsed = BankNotificationParser.parse(
      packageName: packageName,
      title: title,
      text: text,
    );
    if (parsed == null) return null;

    final target = BankNotificationParser.matchAccount(parsed, _accounts);
    if (target == null) return null;

    final tx = FinanceTransaction(
      id: _uuid.v4(),
      accountId: target.id,
      title: parsed.title,
      amount: parsed.amount,
      type: parsed.type,
      category: parsed.category,
      date: DateTime.now(),
      source: TransactionSource.notification,
      notes: 'Detectado de ${parsed.bankName}',
      rawNotification: parsed.rawText,
    );

    await addTransaction(tx);
    return tx;
  }

  Future<void> sendAdvisorQuestion(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final userMsg = ChatMessage(
      id: _uuid.v4(),
      isUser: true,
      text: trimmed,
      timestamp: DateTime.now(),
    );
    await _db.insertChatMessage(userMsg);
    _chatMessages = await _db.getChatMessages();
    _isAdvisorThinking = true;
    notifyListeners();

    final reply = await HybridAiAdvisor.answer(
      question: trimmed,
      accounts: _accounts,
      transactions: _transactions,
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
    _isAdvisorThinking = false;
    notifyListeners();
  }

  Future<void> clearChat() async {
    await _db.clearChatMessages();
    _chatMessages = await _db.getChatMessages();
    notifyListeners();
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
    _accounts = await _db.getAccounts();
    _transactions = await _db.getTransactions();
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
    double delta = 0.0;

    if (acc.type.isDebt) {
      // For credit cards/loans: expense increases balance owed; creditPayment/income reduces it.
      switch (tx.type) {
        case TransactionType.expense:
          delta = tx.amount * sign;
        case TransactionType.creditPayment:
        case TransactionType.income:
        case TransactionType.interestYield:
          delta = -tx.amount * sign;
      }
    } else {
      // For debit/savings/Cetes: income/interest increases balance; expense decreases it.
      switch (tx.type) {
        case TransactionType.income:
        case TransactionType.interestYield:
          delta = tx.amount * sign;
        case TransactionType.expense:
        case TransactionType.creditPayment:
          delta = -tx.amount * sign;
      }
    }

    var newRewards = acc.accumulatedRewards;
    if (acc.type == AccountType.creditCard &&
        tx.type == TransactionType.expense &&
        acc.rewardType != RewardType.none &&
        acc.rewardRate > 0) {
      final rewardDelta = acc.rewardType == RewardType.cashback
          ? (tx.amount * (acc.rewardRate / 100.0)) * sign
          : ((tx.amount / 100.0) * acc.rewardRate) * sign;
      newRewards = (acc.accumulatedRewards + rewardDelta).clamp(0.0, double.infinity);
    }

    final updated = acc.copyWith(
      balance: (acc.balance + delta).clamp(0.0, double.infinity),
      accumulatedRewards: newRewards,
    );
    await _db.upsertAccount(updated);
  }

  @override
  void dispose() {
    _notifSub?.cancel();
    super.dispose();
  }
}
