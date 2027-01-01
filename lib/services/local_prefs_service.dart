import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class NotificationPrefs {
  final bool cutDayEnabled;
  final int cutDaysBefore;
  final bool paymentDueEnabled;
  final int paymentDueDaysBefore;
  final bool subscriptionsEnabled;
  final int subscriptionDaysBefore;
  final bool zenfiReminderEnabled;
  final int zenfiUpdateDay;
  final bool cashbackReminderEnabled;

  const NotificationPrefs({
    this.cutDayEnabled = true,
    this.cutDaysBefore = 1,
    this.paymentDueEnabled = true,
    this.paymentDueDaysBefore = 3,
    this.subscriptionsEnabled = true,
    this.subscriptionDaysBefore = 1,
    this.zenfiReminderEnabled = true,
    this.zenfiUpdateDay = 1,
    this.cashbackReminderEnabled = true,
  });

  NotificationPrefs copyWith({
    bool? cutDayEnabled,
    int? cutDaysBefore,
    bool? paymentDueEnabled,
    int? paymentDueDaysBefore,
    bool? subscriptionsEnabled,
    int? subscriptionDaysBefore,
    bool? zenfiReminderEnabled,
    int? zenfiUpdateDay,
    bool? cashbackReminderEnabled,
  }) {
    return NotificationPrefs(
      cutDayEnabled: cutDayEnabled ?? this.cutDayEnabled,
      cutDaysBefore: cutDaysBefore ?? this.cutDaysBefore,
      paymentDueEnabled: paymentDueEnabled ?? this.paymentDueEnabled,
      paymentDueDaysBefore: paymentDueDaysBefore ?? this.paymentDueDaysBefore,
      subscriptionsEnabled: subscriptionsEnabled ?? this.subscriptionsEnabled,
      subscriptionDaysBefore:
          subscriptionDaysBefore ?? this.subscriptionDaysBefore,
      zenfiReminderEnabled: zenfiReminderEnabled ?? this.zenfiReminderEnabled,
      zenfiUpdateDay: zenfiUpdateDay ?? this.zenfiUpdateDay,
      cashbackReminderEnabled:
          cashbackReminderEnabled ?? this.cashbackReminderEnabled,
    );
  }

  Map<String, dynamic> toMap() => {
        'cutDayEnabled': cutDayEnabled,
        'cutDaysBefore': cutDaysBefore,
        'paymentDueEnabled': paymentDueEnabled,
        'paymentDueDaysBefore': paymentDueDaysBefore,
        'subscriptionsEnabled': subscriptionsEnabled,
        'subscriptionDaysBefore': subscriptionDaysBefore,
        'zenfiReminderEnabled': zenfiReminderEnabled,
        'zenfiUpdateDay': zenfiUpdateDay,
        'cashbackReminderEnabled': cashbackReminderEnabled,
      };

  factory NotificationPrefs.fromMap(Map<String, dynamic> map) =>
      NotificationPrefs(
        cutDayEnabled: (map['cutDayEnabled'] as bool?) ?? true,
        cutDaysBefore: (map['cutDaysBefore'] as int?) ?? 1,
        paymentDueEnabled: (map['paymentDueEnabled'] as bool?) ?? true,
        paymentDueDaysBefore: (map['paymentDueDaysBefore'] as int?) ?? 3,
        subscriptionsEnabled: (map['subscriptionsEnabled'] as bool?) ?? true,
        subscriptionDaysBefore: (map['subscriptionDaysBefore'] as int?) ?? 1,
        zenfiReminderEnabled: (map['zenfiReminderEnabled'] as bool?) ?? true,
        zenfiUpdateDay: (map['zenfiUpdateDay'] as int?) ?? 1,
        cashbackReminderEnabled:
            (map['cashbackReminderEnabled'] as bool?) ?? true,
      );
}

class SavingsGoal {
  final String id;
  final String name;
  final double targetAmount;
  final String? accountId;
  final DateTime createdAt;

  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.accountId,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'targetAmount': targetAmount,
        'accountId': accountId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavingsGoal.fromMap(Map<String, dynamic> map) => SavingsGoal(
        id: (map['id'] as String?) ?? '',
        name: (map['name'] as String?) ?? 'Meta',
        targetAmount: ((map['targetAmount'] as num?) ?? 0).toDouble(),
        accountId: map['accountId'] as String?,
        createdAt: DateTime.tryParse((map['createdAt'] as String?) ?? '') ??
            DateTime.now(),
      );
}

class CreditScoreEntry {
  final String id;
  final DateTime date;
  final int score; // 300..850
  final double? utilizationPct;
  final double? onTimePct;
  final int? inquiries;
  final DateTime? nextUpdateDate;
  final String source; // 'Zenfi' | 'Buró Especial' | 'Manual'

  const CreditScoreEntry({
    required this.id,
    required this.date,
    required this.score,
    this.utilizationPct,
    this.onTimePct,
    this.inquiries,
    this.nextUpdateDate,
    this.source = 'Zenfi',
  });

  String get ratingLabel {
    if (score >= 700) return 'Excelente';
    if (score >= 650) return 'Bueno';
    if (score >= 580) return 'Regular';
    return 'Por mejorar';
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'score': score,
        'utilizationPct': utilizationPct,
        'onTimePct': onTimePct,
        'inquiries': inquiries,
        'nextUpdateDate': nextUpdateDate?.toIso8601String(),
        'source': source,
      };

  factory CreditScoreEntry.fromMap(Map<String, dynamic> map) =>
      CreditScoreEntry(
        id: (map['id'] as String?) ?? '',
        date: DateTime.tryParse((map['date'] as String?) ?? '') ?? DateTime.now(),
        score: (map['score'] as int?) ?? 600,
        utilizationPct: (map['utilizationPct'] as num?)?.toDouble(),
        onTimePct: (map['onTimePct'] as num?)?.toDouble(),
        inquiries: map['inquiries'] as int?,
        nextUpdateDate: map['nextUpdateDate'] != null
            ? DateTime.tryParse(map['nextUpdateDate'] as String)
            : null,
        source: (map['source'] as String?) ?? 'Zenfi',
      );
}

class LocalPrefsData {
  final bool hideBalances;
  final NotificationPrefs notificationPrefs;
  final Map<String, double> categoryBudgets;
  final List<SavingsGoal> savingsGoals;
  final List<CreditScoreEntry> creditScores;
  final List<String> dismissedRecurringNames;
  final Map<String, bool> monthlyCashbackOverrides;
  final String themeMode; // 'dark', 'light', 'system'
  final String bankHolderName; // Legal full name used by banks in SPEI/transfers

  const LocalPrefsData({
    this.hideBalances = false,
    this.notificationPrefs = const NotificationPrefs(),
    this.categoryBudgets = const {},
    this.savingsGoals = const [],
    this.creditScores = const [],
    this.dismissedRecurringNames = const [],
    this.monthlyCashbackOverrides = const {},
    this.themeMode = 'dark',
    this.bankHolderName = '',
  });

  LocalPrefsData copyWith({
    bool? hideBalances,
    NotificationPrefs? notificationPrefs,
    Map<String, double>? categoryBudgets,
    List<SavingsGoal>? savingsGoals,
    List<CreditScoreEntry>? creditScores,
    List<String>? dismissedRecurringNames,
    Map<String, bool>? monthlyCashbackOverrides,
    String? themeMode,
    String? bankHolderName,
  }) {
    return LocalPrefsData(
      hideBalances: hideBalances ?? this.hideBalances,
      notificationPrefs: notificationPrefs ?? this.notificationPrefs,
      categoryBudgets: categoryBudgets ?? this.categoryBudgets,
      savingsGoals: savingsGoals ?? this.savingsGoals,
      creditScores: creditScores ?? this.creditScores,
      dismissedRecurringNames:
          dismissedRecurringNames ?? this.dismissedRecurringNames,
      monthlyCashbackOverrides:
          monthlyCashbackOverrides ?? this.monthlyCashbackOverrides,
      themeMode: themeMode ?? this.themeMode,
      bankHolderName: bankHolderName ?? this.bankHolderName,
    );
  }

  Map<String, dynamic> toMap() => {
        'hideBalances': hideBalances,
        'notificationPrefs': notificationPrefs.toMap(),
        'categoryBudgets': categoryBudgets,
        'savingsGoals': savingsGoals.map((g) => g.toMap()).toList(),
        'creditScores': creditScores.map((c) => c.toMap()).toList(),
        'dismissedRecurringNames': dismissedRecurringNames,
        'monthlyCashbackOverrides': monthlyCashbackOverrides,
        'themeMode': themeMode,
        'bankHolderName': bankHolderName,
      };

  factory LocalPrefsData.fromMap(Map<String, dynamic> map) {
    final rawBudgets = map['categoryBudgets'] as Map<String, dynamic>? ?? {};
    final budgets = <String, double>{};
    rawBudgets.forEach((k, v) {
      if (v is num && v > 0) budgets[k] = v.toDouble();
    });
    final goals = (map['savingsGoals'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SavingsGoal.fromMap)
        .toList();
    final scores = (map['creditScores'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(CreditScoreEntry.fromMap)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final dismissed =
        (map['dismissedRecurringNames'] as List<dynamic>? ?? const [])
            .map((e) => e.toString().toLowerCase().trim())
            .where((e) => e.isNotEmpty)
            .toList();
    final rawOverrides =
        map['monthlyCashbackOverrides'] as Map<String, dynamic>? ?? {};
    final overrides = <String, bool>{};
    rawOverrides.forEach((k, v) {
      if (v is bool) overrides[k] = v;
    });
    final rawTheme = (map['themeMode'] as String?) ?? 'dark';
    final safeTheme =
        (rawTheme == 'light' || rawTheme == 'system' || rawTheme == 'dark')
            ? rawTheme
            : 'dark';
    final rawHolder = (map['bankHolderName'] as String?)?.trim() ?? '';

    return LocalPrefsData(
      hideBalances: (map['hideBalances'] as bool?) ?? false,
      notificationPrefs: map['notificationPrefs'] is Map<String, dynamic>
          ? NotificationPrefs.fromMap(
              map['notificationPrefs'] as Map<String, dynamic>,
            )
          : const NotificationPrefs(),
      categoryBudgets: budgets,
      savingsGoals: goals,
      creditScores: scores,
      dismissedRecurringNames: dismissed,
      monthlyCashbackOverrides: overrides,
      themeMode: safeTheme,
      bankHolderName: rawHolder,
    );
  }
}

class LocalPrefsService {
  static Future<LocalPrefsData> load() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/financify_prefs.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic>) {
          return LocalPrefsData.fromMap(decoded);
        }
      }
    } catch (_) {}
    return const LocalPrefsData();
  }

  static Future<void> save(LocalPrefsData data) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/financify_prefs.json');
      await file.writeAsString(jsonEncode(data.toMap()));
    } catch (_) {}
  }
}
