enum RecurringKind { subscription, activeCredit, fixedIncome }

enum PaymentFrequency { daily, weekly, biweekly, monthly }

extension PaymentFrequencyX on PaymentFrequency {
  String get label {
    switch (this) {
      case PaymentFrequency.daily:
        return 'Diario';
      case PaymentFrequency.weekly:
        return 'Semanal';
      case PaymentFrequency.biweekly:
        return 'Quincenal';
      case PaymentFrequency.monthly:
        return 'Mensual';
    }
  }

  String get shortSuffix {
    switch (this) {
      case PaymentFrequency.daily:
        return '/día';
      case PaymentFrequency.weekly:
        return '/sem';
      case PaymentFrequency.biweekly:
        return '/quincena';
      case PaymentFrequency.monthly:
        return '/mes';
    }
  }

  String get amountFieldLabel {
    switch (this) {
      case PaymentFrequency.daily:
        return 'Monto diario (MXN)';
      case PaymentFrequency.weekly:
        return 'Monto semanal (MXN)';
      case PaymentFrequency.biweekly:
        return 'Monto quincenal (MXN)';
      case PaymentFrequency.monthly:
        return 'Monto mensual (MXN)';
    }
  }

  double get monthlyMultiplier {
    switch (this) {
      case PaymentFrequency.daily:
        return 30.0;
      case PaymentFrequency.weekly:
        return 4.33;
      case PaymentFrequency.biweekly:
        return 2.0;
      case PaymentFrequency.monthly:
        return 1.0;
    }
  }

  static PaymentFrequency fromString(String? value) {
    return PaymentFrequency.values.firstWhere(
      (e) => e.name == value,
      orElse: () => PaymentFrequency.monthly,
    );
  }
}

extension RecurringKindX on RecurringKind {
  String get label {
    switch (this) {
      case RecurringKind.subscription:
        return 'Suscripción';
      case RecurringKind.activeCredit:
        return 'Crédito / MSI activo';
      case RecurringKind.fixedIncome:
        return 'Ingreso fijo / Salario';
    }
  }

  static RecurringKind fromString(String value) {
    return RecurringKind.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RecurringKind.subscription,
    );
  }
}

enum BiweeklyScheduleMode { every14Days, fixedMonthDays }

extension BiweeklyScheduleModeX on BiweeklyScheduleMode {
  String get label {
    switch (this) {
      case BiweeklyScheduleMode.every14Days:
        return 'Cada 14 días';
      case BiweeklyScheduleMode.fixedMonthDays:
        return '2 días fijos del mes';
    }
  }

  static BiweeklyScheduleMode fromString(String? value) {
    return BiweeklyScheduleMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => BiweeklyScheduleMode.fixedMonthDays,
    );
  }
}

/// Represents either a recurring subscription (Spotify, Netflix, Revolut Metal, Rappi Pro),
/// an active credit / installment plan (MSI, MCI, personal loan),
/// or a fixed income / salary (Diario, Semanal, Quincenal, Mensual).
class RecurringItem {
  final String id;
  final String name;
  final RecurringKind kind;
  final double monthlyAmount; // Per-period amount according to [frequency]
  final PaymentFrequency frequency;
  final BiweeklyScheduleMode biweeklyMode;
  final int billingDay;
  final int
  secondBillingDay; // Used when frequency == biweekly && fixedMonthDays
  final DateTime? anchorDate; // Used when frequency == biweekly && every14Days
  final String? accountId;
  final String category;

  // For active credits / MSI / MCI
  final int totalInstallments; // 0 for open-ended subscriptions
  final int paidInstallments;
  final double totalOriginalAmount;
  final double remainingBalance;
  final double interestRate; // 0% for MSI
  final bool isActive;
  final DateTime createdAt;

  const RecurringItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.monthlyAmount,
    this.frequency = PaymentFrequency.monthly,
    this.biweeklyMode = BiweeklyScheduleMode.fixedMonthDays,
    this.billingDay = 1,
    this.secondBillingDay = 30,
    this.anchorDate,
    this.accountId,
    this.category = 'Suscripciones',
    this.totalInstallments = 0,
    this.paidInstallments = 0,
    this.totalOriginalAmount = 0,
    this.remainingBalance = 0,
    this.interestRate = 0,
    this.isActive = true,
    required this.createdAt,
  });

  /// Monthly equivalent taking [frequency] into account (e.g. Quincenal = x2/mes).
  double get effectiveMonthlyAmount =>
      monthlyAmount * frequency.monthlyMultiplier;

  /// Human-readable schedule summary (e.g. "Cada 14 días", "Días 15 y 30", "Día 18").
  String get scheduleLabel {
    switch (frequency) {
      case PaymentFrequency.daily:
        return 'Diario';
      case PaymentFrequency.weekly:
        return 'Semanal (cada 7 días)';
      case PaymentFrequency.biweekly:
        if (biweeklyMode == BiweeklyScheduleMode.every14Days) {
          return 'Quincenal (cada 14 días)';
        }
        return 'Quincenal (días $billingDay y $secondBillingDay)';
      case PaymentFrequency.monthly:
        return 'Día $billingDay de cada mes';
    }
  }

  /// Next scheduled payment/deposit date on or after [from].
  DateTime nextPaymentDate(DateTime from) {
    final today = DateTime(from.year, from.month, from.day);
    switch (frequency) {
      case PaymentFrequency.daily:
        return today;
      case PaymentFrequency.weekly:
        final base = anchorDate ?? createdAt;
        final anchor = DateTime(base.year, base.month, base.day);
        final diff = today.difference(anchor).inDays;
        if (diff < 0) return anchor;
        final rem = (7 - (diff % 7)) % 7;
        return DateTime(today.year, today.month, today.day + rem);
      case PaymentFrequency.biweekly:
        if (biweeklyMode == BiweeklyScheduleMode.every14Days) {
          final base = anchorDate ?? createdAt;
          final anchor = DateTime(base.year, base.month, base.day);
          final diff = today.difference(anchor).inDays;
          if (diff < 0) return anchor;
          final rem = (14 - (diff % 14)) % 14;
          return DateTime(today.year, today.month, today.day + rem);
        }
        final d1 = billingDay.clamp(1, 31);
        final d2 = secondBillingDay.clamp(1, 31);
        final days = [d1, d2]..sort();
        final maxDayThisMonth = DateTime(today.year, today.month + 1, 0).day;
        for (final d in days) {
          final cand = DateTime(
            today.year,
            today.month,
            d.clamp(1, maxDayThisMonth),
          );
          if (!cand.isBefore(today)) return cand;
        }
        final nextMonthMax = DateTime(today.year, today.month + 2, 0).day;
        return DateTime(
          today.year,
          today.month + 1,
          days.first.clamp(1, nextMonthMax),
        );
      case PaymentFrequency.monthly:
        final maxDayThisMonth = DateTime(today.year, today.month + 1, 0).day;
        final cand = DateTime(
          today.year,
          today.month,
          billingDay.clamp(1, maxDayThisMonth),
        );
        if (!cand.isBefore(today)) return cand;
        final nextMonthMax = DateTime(today.year, today.month + 2, 0).day;
        return DateTime(
          today.year,
          today.month + 1,
          billingDay.clamp(1, nextMonthMax),
        );
    }
  }

  int get remainingInstallments =>
      (totalInstallments - paidInstallments).clamp(0, totalInstallments);

  bool get isPendingConfirmation =>
      !isActive && category.toLowerCase().contains('pendiente');

  double get progress => totalInstallments > 0
      ? (paidInstallments / totalInstallments).clamp(0.0, 1.0)
      : 0.0;

  RecurringItem copyWith({
    String? id,
    String? name,
    RecurringKind? kind,
    double? monthlyAmount,
    PaymentFrequency? frequency,
    BiweeklyScheduleMode? biweeklyMode,
    int? billingDay,
    int? secondBillingDay,
    DateTime? anchorDate,
    String? accountId,
    String? category,
    int? totalInstallments,
    int? paidInstallments,
    double? totalOriginalAmount,
    double? remainingBalance,
    double? interestRate,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return RecurringItem(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      monthlyAmount: monthlyAmount ?? this.monthlyAmount,
      frequency: frequency ?? this.frequency,
      biweeklyMode: biweeklyMode ?? this.biweeklyMode,
      billingDay: billingDay ?? this.billingDay,
      secondBillingDay: secondBillingDay ?? this.secondBillingDay,
      anchorDate: anchorDate ?? this.anchorDate,
      accountId: accountId ?? this.accountId,
      category: category ?? this.category,
      totalInstallments: totalInstallments ?? this.totalInstallments,
      paidInstallments: paidInstallments ?? this.paidInstallments,
      totalOriginalAmount: totalOriginalAmount ?? this.totalOriginalAmount,
      remainingBalance: remainingBalance ?? this.remainingBalance,
      interestRate: interestRate ?? this.interestRate,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'monthly_amount': monthlyAmount,
    'frequency': frequency.name,
    'biweekly_mode': biweeklyMode.name,
    'billing_day': billingDay,
    'second_billing_day': secondBillingDay,
    'anchor_date': anchorDate?.toIso8601String(),
    'account_id': accountId,
    'category': category,
    'total_installments': totalInstallments,
    'paid_installments': paidInstallments,
    'total_original_amount': totalOriginalAmount,
    'remaining_balance': remainingBalance,
    'interest_rate': interestRate,
    'is_active': isActive ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
  };

  factory RecurringItem.fromMap(Map<String, dynamic> map) => RecurringItem(
    id: map['id'] as String,
    name: map['name'] as String,
    kind: RecurringKindX.fromString(map['kind'] as String),
    monthlyAmount: ((map['monthly_amount'] as num?) ?? 0).toDouble(),
    frequency: PaymentFrequencyX.fromString(map['frequency'] as String?),
    biweeklyMode: BiweeklyScheduleModeX.fromString(
      map['biweekly_mode'] as String?,
    ),
    billingDay: (map['billing_day'] as int?) ?? 1,
    secondBillingDay: (map['second_billing_day'] as int?) ?? 30,
    anchorDate: map['anchor_date'] != null
        ? DateTime.tryParse(map['anchor_date'] as String)
        : null,
    accountId: map['account_id'] as String?,
    category: (map['category'] as String?) ?? 'Suscripciones',
    totalInstallments: (map['total_installments'] as int?) ?? 0,
    paidInstallments: (map['paid_installments'] as int?) ?? 0,
    totalOriginalAmount: ((map['total_original_amount'] as num?) ?? 0)
        .toDouble(),
    remainingBalance: ((map['remaining_balance'] as num?) ?? 0).toDouble(),
    interestRate: ((map['interest_rate'] as num?) ?? 0).toDouble(),
    isActive: ((map['is_active'] as int?) ?? 1) == 1,
    createdAt: DateTime.parse(map['created_at'] as String),
  );
}

/// Detects known recurring subscription merchants and payroll/salary deposits
/// from imported statements, OCR screenshots, and bank notifications.
class SubscriptionDetector {
  static const Map<String, String> _knownMerchants = {
    'smartfit': 'SmartFit',
    'smart fit': 'SmartFit',
    'spotify': 'Spotify',
    'netflix': 'Netflix',
    'youtube': 'YouTube Premium',
    'amazon prime': 'Amazon Prime',
    'prime video': 'Amazon Prime',
    'disney': 'Disney+',
    'hbo': 'Max (HBO)',
    'max.com': 'Max (HBO)',
    'apple.com/bill': 'Apple / iCloud',
    'icloud': 'Apple iCloud+',
    'google one': 'Google One',
    'google storage': 'Google One',
    'google play': 'Google Play (Suscripción)',
    'boo dating': 'Boo Dating App',
    'rappi pro': 'Rappi Pro',
    'uber one': 'Uber One',
    'uber pass': 'Uber One',
    'revolut ultra': 'Revolut Ultra',
    'revolut metal': 'Revolut Metal',
    'revolut premium': 'Revolut Premium',
    'revolut plus': 'Revolut Plus',
    'telmex': 'Telmex',
    'totalplay': 'Totalplay',
    'izzi': 'izzi',
    'megacable': 'Megacable',
    'telcel': 'Telcel',
    'at&t': 'AT&T',
    'movistar': 'Movistar',
    'bait': 'BAIT',
    'chatgpt': 'ChatGPT Plus',
    'openai': 'OpenAI / ChatGPT',
    'claude': 'Claude Pro',
    'anthropic': 'Claude Pro',
    'cursor': 'Cursor Pro',
    'github': 'GitHub Copilot / Pro',
    'crunchyroll': 'Crunchyroll',
    'paramount': 'Paramount+',
    'vix': 'ViX Premium',
    'star+': 'Star+',
    'deezer': 'Deezer',
    'tidal': 'TIDAL',
    'discord': 'Discord Nitro',
    'duolingo': 'Duolingo Super',
    'patreon': 'Patreon',
    'notion': 'Notion',
    'xbox': 'Xbox Game Pass',
    'playstation': 'PlayStation Plus',
    'nintendo': 'Nintendo Switch Online',
    'adobe': 'Adobe Creative Cloud',
    'canva': 'Canva Pro',
    'microsoft 365': 'Microsoft 365',
    'office 365': 'Microsoft 365',
    'dropbox': 'Dropbox',
    'nordvpn': 'NordVPN',
    'proton': 'Proton',
    '1password': '1Password',
    'totalpass': 'TotalPass',
    'wellhub': 'Wellhub / Gympass',
    'sport world': 'Sport World',
    'anytime fitness': 'Anytime Fitness',
    'planet fitness': 'Planet Fitness',
    'meli+': 'Meli+',
    'mercado libre': 'Meli+',
  };

  /// Returns a clean canonical subscription name if [merchantTitle] matches a known
  /// subscription service, or null otherwise.
  static String? matchSubscriptionName(String merchantTitle) {
    final lower = merchantTitle.toLowerCase();
    for (final entry in _knownMerchants.entries) {
      if (lower.contains(entry.key)) {
        // Avoid matching regular Mercado Libre purchases unless "meli+" or "suscrip"
        if (entry.key == 'mercado libre' &&
            !lower.contains('suscrip') &&
            !lower.contains('meli+')) {
          continue;
        }
        return entry.value;
      }
    }
    return null;
  }

  /// Returns true if an incoming transaction looks like a salary / payroll deposit.
  static bool looksLikeSalary(String title, String rawText) {
    final combined = '${title.toLowerCase()} ${rawText.toLowerCase()}';
    const salaryKeywords = [
      'nómina',
      'nomina',
      'salario',
      'sueldo',
      'quincena',
      'payroll',
      'pago de nómina',
      'pago de nomina',
      'honorarios',
    ];
    return salaryKeywords.any(combined.contains);
  }
}
