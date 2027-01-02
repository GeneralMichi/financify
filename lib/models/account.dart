import 'dart:math' as math;
import 'dart:convert';

enum AccountType {
  debit,
  creditCard,
  loan,
  savings,
  cetes,
  revolutSavings,
  other,
}

extension AccountTypeX on AccountType {
  String get label {
    switch (this) {
      case AccountType.debit:
        return 'Débito';
      case AccountType.creditCard:
        return 'Tarjeta de Crédito (TDC)';
      case AccountType.loan:
        return 'Crédito / Préstamo';
      case AccountType.savings:
        return 'Cuenta de Ahorro';
      case AccountType.cetes:
        return 'Cetes / Inversión';
      case AccountType.revolutSavings:
        return 'Apartado Rendimiento Diario (Revolut/Fintech)';
      case AccountType.other:
        return 'Otro instrumento';
    }
  }

  String get shortLabel {
    switch (this) {
      case AccountType.debit:
        return 'Débito';
      case AccountType.creditCard:
        return 'TDC';
      case AccountType.loan:
        return 'Préstamo';
      case AccountType.savings:
        return 'Ahorro';
      case AccountType.cetes:
        return 'Cetes';
      case AccountType.revolutSavings:
        return 'Apartado';
      case AccountType.other:
        return 'Otro';
    }
  }

  bool get isDebt => this == AccountType.creditCard || this == AccountType.loan;

  bool get isInvestmentOrSavings =>
      this == AccountType.savings ||
      this == AccountType.cetes ||
      this == AccountType.revolutSavings;

  bool get accruesDaily => this == AccountType.revolutSavings;

  static AccountType fromString(String value) {
    return AccountType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AccountType.debit,
    );
  }
}

/// Payment cadence for loans/credits (e.g. Kueski, DiDi Préstamos, Coppel, etc.).
enum LoanPaymentFrequency { weekly, biweekly, monthly }

extension LoanPaymentFrequencyX on LoanPaymentFrequency {
  String get label {
    switch (this) {
      case LoanPaymentFrequency.weekly:
        return 'Semanal';
      case LoanPaymentFrequency.biweekly:
        return 'Quincenal';
      case LoanPaymentFrequency.monthly:
        return 'Mensual';
    }
  }

  String get installmentLabel {
    switch (this) {
      case LoanPaymentFrequency.weekly:
        return 'Pago semanal';
      case LoanPaymentFrequency.biweekly:
        return 'Pago quincenal';
      case LoanPaymentFrequency.monthly:
        return 'Pago mensual';
    }
  }

  String get shortSuffix {
    switch (this) {
      case LoanPaymentFrequency.weekly:
        return 'sem';
      case LoanPaymentFrequency.biweekly:
        return 'qna';
      case LoanPaymentFrequency.monthly:
        return 'mes';
    }
  }

  String periodPlural(int count) {
    switch (this) {
      case LoanPaymentFrequency.weekly:
        return count == 1 ? 'semana' : 'semanas';
      case LoanPaymentFrequency.biweekly:
        return count == 1 ? 'quincena' : 'quincenas';
      case LoanPaymentFrequency.monthly:
        return count == 1 ? 'mes' : 'meses';
    }
  }

  static LoanPaymentFrequency fromString(String value) {
    return LoanPaymentFrequency.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LoanPaymentFrequency.monthly,
    );
  }

  static const List<String> weekdayNames = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  static const List<String> weekdayShorts = [
    'Lun',
    'Mar',
    'Mié',
    'Jue',
    'Vie',
    'Sáb',
    'Dom',
  ];

  static String weekdayName(int day1To7) =>
      weekdayNames[(day1To7.clamp(1, 7)) - 1];

  static String weekdayShort(int day1To7) =>
      weekdayShorts[(day1To7.clamp(1, 7)) - 1];
}

/// Mutually exclusive rewards model for credit cards.
enum RewardType { none, cashback, points }

extension RewardTypeX on RewardType {
  String get label {
    switch (this) {
      case RewardType.none:
        return 'Sin recompensas';
      case RewardType.cashback:
        return 'Cashback';
      case RewardType.points:
        return 'Puntos';
    }
  }

  static RewardType fromString(String value) {
    return RewardType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RewardType.none,
    );
  }
}

/// A single cashback or points rule for a specific category or merchant.
class CashbackTier {
  final String
  label; // e.g. "Rappi / Recargas", "Gasolina", "Telefonía e internet"
  final double rate; // e.g. 3.0 for 3%
  final List<String> keywords; // optional matching terms

  const CashbackTier({
    required this.label,
    required this.rate,
    this.keywords = const [],
  });

  Map<String, dynamic> toMap() => {
    'label': label,
    'rate': rate,
    'keywords': keywords,
  };

  factory CashbackTier.fromMap(Map<String, dynamic> map) => CashbackTier(
    label: (map['label'] as String?) ?? '',
    rate: ((map['rate'] as num?) ?? 0).toDouble(),
    keywords: ((map['keywords'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList(),
  );
}

class CashbackPresets {
  static const List<CashbackTier> rappiCard = [
    CashbackTier(label: 'Compras generales', rate: 1.0, keywords: ['general']),
    CashbackTier(
      label: 'Rappi / RappiTravel / Recargas',
      rate: 3.0,
      keywords: ['rappi', 'recarga', 'rappitravel'],
    ),
    CashbackTier(
      label: 'Rappi Pro Black',
      rate: 5.0,
      keywords: ['rappi pro', 'pro black'],
    ),
  ];

  static const List<CashbackTier> plataCard = [
    CashbackTier(
      label: 'Categorías elegidas del mes (x4)',
      rate: 5.0,
      keywords: [
        'entretenimiento',
        'transporte',
        'alimentos',
        'compras',
        'ropa',
        'cine',
        'musica',
      ],
    ),
    CashbackTier(
      label: 'Aliados Plata (Coppel, HP, etc.)',
      rate: 6.0,
      keywords: ['coppel', 'despegar', 'stubhub', 'hp'],
    ),
  ];

  static const List<CashbackTier> didiCard = [
    CashbackTier(
      label: 'Categoría elegible del mes (ej. Telefonía/Internet)',
      rate: 6.0,
      keywords: [
        'telcel',
        'at&t',
        'telmex',
        'izzi',
        'totalplay',
        'telefonia',
        'internet',
      ],
    ),
    CashbackTier(
      label: 'DiDi, Gasolina y Supermercados',
      rate: 2.0,
      keywords: [
        'didi',
        'gasolina',
        'pemex',
        'walmart',
        'heb',
        'soriana',
        'supermercado',
        'alimentos',
      ],
    ),
  ];

  static const List<CashbackTier> santanderLikeU = [
    CashbackTier(
      label: 'Farmacias',
      rate: 6.0,
      keywords: [
        'farmacia',
        'del ahorro',
        'guadalajara',
        'san pablo',
        'benavides',
        'salud',
      ],
    ),
    CashbackTier(
      label: 'Restaurantes y Entretenimiento',
      rate: 5.0,
      keywords: [
        'restaurante',
        'alimentos',
        'entretenimiento',
        'cine',
        'starbucks',
      ],
    ),
    CashbackTier(
      label: 'Gasolineras',
      rate: 4.0,
      keywords: ['gasolina', 'pemex', 'bp', 'mobil', 'shell'],
    ),
  ];

  static const List<CashbackTier> hsbc2Now = [
    CashbackTier(label: 'Todas las compras', rate: 2.0, keywords: ['general']),
  ];

  static const List<CashbackTier> costcoBanamex = [
    CashbackTier(label: 'Costco', rate: 3.0, keywords: ['costco']),
    CashbackTier(label: 'Compras generales', rate: 2.0, keywords: ['general']),
  ];

  static const List<CashbackTier> heyBanco = [
    CashbackTier(
      label: 'Tarjeta virtual',
      rate: 2.0,
      keywords: ['amazon', 'mercado libre', 'uber', 'online'],
    ),
    CashbackTier(label: 'Tarjeta física', rate: 1.0, keywords: ['general']),
  ];

  /// Official Revolut Mexico RevPoints earning rates per $100 MXN spent,
  /// separated accurately by Debit vs Credit card for every plan.
  static const List<
    ({
      String name,
      double debitPointsPer100Mxn,
      double creditPointsPer100Mxn,
      String detail,
    })
  >
  revolutPlans = [
    (
      name: 'Standard',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 3.5,
      detail: 'Débito 1x · Crédito 3.5x',
    ),
    (
      name: 'Plus',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 3.5,
      detail: 'Débito 1x · Crédito 3.5x',
    ),
    (
      name: 'Premium',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 6.0,
      detail: 'Débito 1x · Crédito 6x',
    ),
    (
      name: 'Metal',
      debitPointsPer100Mxn: 2.0,
      creditPointsPer100Mxn: 7.0,
      detail: 'Débito 2x · Crédito 7x',
    ),
    (
      name: 'Ultra',
      debitPointsPer100Mxn: 4.0,
      creditPointsPer100Mxn: 9.0,
      detail: 'Débito 4x · Crédito 9x',
    ),
  ];

  /// Automatically resolves default cashback or points rules from a bank or card name.
  static ({RewardType rewardType, double baseRate, List<CashbackTier> tiers})?
  forBankName(String nameOrInstitution) {
    final low = nameOrInstitution.toLowerCase();
    if (low.contains('rappi')) {
      return (rewardType: RewardType.cashback, baseRate: 1.0, tiers: rappiCard);
    }
    if (low.contains('plata')) {
      return (rewardType: RewardType.cashback, baseRate: 0.0, tiers: plataCard);
    }
    if (low.contains('didi') &&
        !low.contains('préstamo') &&
        !low.contains('prestamo')) {
      return (rewardType: RewardType.cashback, baseRate: 1.0, tiers: didiCard);
    }
    if (low.contains('revolut')) {
      return (
        rewardType: RewardType.points,
        baseRate: 0.5, // Standard default; selectable up to Ultra
        tiers: const [],
      );
    }
    if (low.contains('likeu') || low.contains('like u')) {
      return (
        rewardType: RewardType.cashback,
        baseRate: 0.0,
        tiers: santanderLikeU,
      );
    }
    if (low.contains('2now') || low.contains('hsbc')) {
      return (rewardType: RewardType.cashback, baseRate: 2.0, tiers: hsbc2Now);
    }
    if (low.contains('costco')) {
      return (
        rewardType: RewardType.cashback,
        baseRate: 2.0,
        tiers: costcoBanamex,
      );
    }
    if (low.contains('hey')) {
      return (rewardType: RewardType.cashback, baseRate: 1.0, tiers: heyBanco);
    }
    if (low.contains('bbva')) {
      final rate = low.contains('platin')
          ? 15.0
          : (low.contains('oro') ? 11.0 : 9.0);
      return (rewardType: RewardType.points, baseRate: rate, tiers: const []);
    }
    if (low.contains('banamex') || low.contains('citibanamex')) {
      return (
        rewardType: RewardType.points,
        baseRate: low.contains('oro') ? 7.0 : 5.0,
        tiers: const [],
      );
    }
    if (low.contains('banorte') ||
        low.contains('oneup') ||
        low.contains('one up')) {
      return (rewardType: RewardType.points, baseRate: 1.0, tiers: const []);
    }
    if (low.contains('klar')) {
      return (
        rewardType: RewardType.cashback,
        baseRate: low.contains('platin') ? 2.0 : 1.0,
        tiers: const [
          CashbackTier(
            label: 'Comercios participantes Klar',
            rate: 3.0,
            keywords: ['klar', 'restaurante', 'delivery', 'streaming'],
          ),
        ],
      );
    }
    if (low.contains('mercado pago') || low.contains('mercadopago')) {
      return (
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: const [
          CashbackTier(
            label: 'Mercado Libre / Promos',
            rate: 2.0,
            keywords: ['mercado libre', 'mercadolibre', 'mercadopago'],
          ),
        ],
      );
    }
    if (low.contains('volaris') || low.contains('invex')) {
      return (
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: const [
          CashbackTier(
            label: 'Monedero Volaris',
            rate: 2.0,
            keywords: ['volaris', 'viajes'],
          ),
        ],
      );
    }
    if (low.contains('amex') || low.contains('american express')) {
      return (rewardType: RewardType.points, baseRate: 5.0, tiers: const []);
    }
    return null;
  }
}

class Account {
  final String id;
  final String name;
  final String institution;
  final AccountType type;
  final double balance;
  final String lastFourDigits;

  // Credit / Debt specific fields
  final double creditLimit;
  final double noInterestPayment;
  final double minimumPayment;
  final double annualInterestRate; // CAT or investment annual yield %
  final int paymentDueDay;
  final int statementCutDay; // 1..31; 0 = auto-estimated from paymentDueDay
  final LoanPaymentFrequency
  paymentFrequency; // weekly / biweekly / monthly (loans)
  final int
  secondPaymentDueDay; // 1..31; used when loan paymentFrequency == biweekly

  // Mutually exclusive rewards for credit cards
  final RewardType rewardType;
  final double rewardRate; // base % cashback or points per $100
  final double accumulatedRewards; // MXN for cashback, or points count
  final List<CashbackTier> rewardTiers;

  // Investment tracking
  final double principalInvested;
  final int colorHex;
  final DateTime createdAt;

  // Sub-account / Pocket linking (e.g. Revolut Savings -> Revolut MXN, Cajita Nu -> Cuenta Nu)
  final String? parentAccountId;

  // Last YYYY-MM when the user updated rotating monthly cashback categories (e.g. Plata)
  final String? cashbackCategoriesMonth;

  const Account({
    required this.id,
    required this.name,
    required this.institution,
    required this.type,
    required this.balance,
    this.lastFourDigits = '0000',
    this.creditLimit = 0,
    this.noInterestPayment = 0,
    this.minimumPayment = 0,
    this.annualInterestRate = 0,
    this.paymentDueDay = 15,
    this.statementCutDay = 0,
    this.paymentFrequency = LoanPaymentFrequency.monthly,
    this.secondPaymentDueDay = 0,
    this.rewardType = RewardType.none,
    this.rewardRate = 0,
    this.accumulatedRewards = 0,
    this.rewardTiers = const [],
    this.principalInvested = 0,
    this.colorHex = 0xFF7B9BFF,
    required this.createdAt,
    this.parentAccountId,
    this.cashbackCategoriesMonth,
  });

  /// Second day of the month for biweekly loans (e.g. 15 & 30, or 1 & 15).
  int get effectiveSecondPaymentDay {
    if (secondPaymentDueDay >= 1 && secondPaymentDueDay <= 31) {
      return secondPaymentDueDay;
    }
    if (paymentDueDay <= 15) return (paymentDueDay + 15).clamp(1, 30);
    return (paymentDueDay - 15).clamp(1, 28);
  }

  /// Human-readable payment schedule label for detail views.
  String get paymentScheduleLabel {
    if (type != AccountType.loan) {
      return 'Día $paymentDueDay de cada mes';
    }
    switch (paymentFrequency) {
      case LoanPaymentFrequency.weekly:
        return 'Todos los ${LoanPaymentFrequencyX.weekdayName(paymentDueDay)}';
      case LoanPaymentFrequency.biweekly:
        final d1 = paymentDueDay.clamp(1, 31);
        final d2 = effectiveSecondPaymentDay.clamp(1, 31);
        final first = d1 <= d2 ? d1 : d2;
        final second = d1 <= d2 ? d2 : d1;
        return 'Días $first y $second de cada mes';
      case LoanPaymentFrequency.monthly:
        return 'Día $paymentDueDay de cada mes';
    }
  }

  /// Compact schedule label for cards and ecosystem rows.
  String get paymentScheduleShortLabel {
    if (type != AccountType.loan) {
      return 'Pago día $paymentDueDay';
    }
    switch (paymentFrequency) {
      case LoanPaymentFrequency.weekly:
        return 'Semanal (${LoanPaymentFrequencyX.weekdayShort(paymentDueDay)})';
      case LoanPaymentFrequency.biweekly:
        final d1 = paymentDueDay.clamp(1, 31);
        final d2 = effectiveSecondPaymentDay.clamp(1, 31);
        final first = d1 <= d2 ? d1 : d2;
        final second = d1 <= d2 ? d2 : d1;
        return 'Quincenal ($first y $second)';
      case LoanPaymentFrequency.monthly:
        return 'Mensual (día $paymentDueDay)';
    }
  }

  /// Computes the next payment due date on or after [fromDate].
  DateTime nextPaymentDueDate(DateTime fromDate) {
    final today = DateTime(fromDate.year, fromDate.month, fromDate.day);
    if (type == AccountType.loan) {
      if (paymentFrequency == LoanPaymentFrequency.weekly) {
        final targetWeekday = paymentDueDay.clamp(1, 7);
        final delta = (targetWeekday - today.weekday + 7) % 7;
        return today.add(Duration(days: delta));
      }
      if (paymentFrequency == LoanPaymentFrequency.biweekly) {
        final days = [
          paymentDueDay.clamp(1, 31),
          effectiveSecondPaymentDay.clamp(1, 31),
        ]..sort();
        final candidates = <DateTime>[];
        for (var mOffset = 0; mOffset <= 1; mOffset++) {
          final monthStart = DateTime(today.year, today.month + mOffset, 1);
          final maxDay = DateTime(monthStart.year, monthStart.month + 1, 0).day;
          for (final d in days) {
            final dt = DateTime(
              monthStart.year,
              monthStart.month,
              d.clamp(1, maxDay),
            );
            if (!dt.isBefore(today)) {
              candidates.add(dt);
            }
          }
        }
        candidates.sort((a, b) => a.compareTo(b));
        if (candidates.isNotEmpty) return candidates.first;
      }
    }

    // Monthly default (credit cards & monthly loans)
    final maxDay = DateTime(today.year, today.month + 1, 0).day;
    var due = DateTime(today.year, today.month, paymentDueDay.clamp(1, maxDay));
    if (due.isBefore(today)) {
      final nextMax = DateTime(today.year, today.month + 2, 0).day;
      due = DateTime(
        today.year,
        today.month + 1,
        paymentDueDay.clamp(1, nextMax),
      );
    }
    return due;
  }

  /// True when a credit card / debt account has overpayment / refund credit in favor of the user.
  bool get hasCreditFavorBalance => type.isDebt && balance < 0;

  /// Positive amount in favor of the user when [balance] < 0 on a debt account.
  double get creditFavorAmount => hasCreditFavorBalance ? -balance : 0.0;

  /// Positive amount owed on a debt account (0 when paid off or in favor).
  double get debtOwedAmount => type.isDebt && balance > 0 ? balance : 0.0;

  /// Available credit line (includes any credit balance in favor of the user).
  double get availableCredit =>
      type == AccountType.creditCard && creditLimit > 0
      ? (creditLimit - balance).clamp(0.0, double.infinity)
      : 0.0;

  /// True by default ONLY for cards that require choosing rotating cashback categories
  /// every calendar month in Mexico (currently Plata Card). Users can opt-in on any other card.
  bool get supportsMonthlyCashbackCategories {
    if (type != AccountType.creditCard) return false;
    final low = '${name.toLowerCase()} ${institution.toLowerCase()}';
    return low.contains('plata');
  }

  /// True if the current month has not yet been confirmed for rotating cashback categories.
  bool needsMonthlyCashbackUpdate(DateTime now) {
    final ym = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    return cashbackCategoriesMonth != ym;
  }

  /// Effective cut day (explicit if configured, else estimated 20 days before paymentDueDay).
  int get effectiveCutDay {
    if (statementCutDay >= 1 && statementCutDay <= 31) return statementCutDay;
    final est = paymentDueDay - 20;
    return est >= 1 ? est : est + 30;
  }

  /// Estimated interest-free financing days if you make a purchase today on this card.
  int financingDaysFrom(DateTime today) {
    final base = DateTime(today.year, today.month, today.day);
    final cutDay = effectiveCutDay.clamp(1, 31);
    final maxDayThisMonth = DateTime(base.year, base.month + 1, 0).day;
    var nextCut = DateTime(
      base.year,
      base.month,
      cutDay.clamp(1, maxDayThisMonth),
    );
    if (!nextCut.isAfter(base)) {
      final nextMax = DateTime(base.year, base.month + 2, 0).day;
      nextCut = DateTime(base.year, base.month + 1, cutDay.clamp(1, nextMax));
    }
    final dueDate = nextPaymentDueDate(
      DateTime(nextCut.year, nextCut.month, nextCut.day + 1),
    );
    return dueDate.difference(base).inDays;
  }

  double get estimatedAnnualYield =>
      type.isInvestmentOrSavings ? balance * (annualInterestRate / 100.0) : 0.0;

  double get estimatedMonthlyYield => estimatedAnnualYield / 12.0;

  double get estimatedDailyYield => estimatedAnnualYield / 365.0;

  double get estimatedGainSoFar =>
      type.isInvestmentOrSavings && principalInvested > 0
      ? (balance - principalInvested).clamp(0.0, double.infinity)
      : 0.0;

  /// Resolves the best applicable cashback/points rate for a transaction title & category.
  /// Returns 0.0 when no tier matches and base [rewardRate] is 0 (e.g. Plata Card outside
  /// its selected monthly categories).
  double effectiveRewardRateFor({
    required String title,
    required String category,
  }) {
    if (rewardType == RewardType.none) return 0.0;
    String norm(String s) => s
        .toLowerCase()
        .trim()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');

    String singular(String s) {
      if (s.length > 4 && s.endsWith('es') && !s.endsWith('iones')) {
        return s.substring(0, s.length - 2);
      }
      if (s.length > 3 && s.endsWith('s') && !s.endsWith('is')) {
        return s.substring(0, s.length - 1);
      }
      return s;
    }

    bool wholeWordContains(String text, String word) {
      if (text.isEmpty || word.isEmpty) return false;
      final pattern = RegExp(
        '(?:^|[^a-z0-9])${RegExp.escape(word)}(?:[^a-z0-9]|\$)',
      );
      return pattern.hasMatch(text);
    }

    // Split compound labels like "Ropa / Moda" or "Telefonía e internet" into
    // comparable category tokens for exact category-to-category matching.
    List<String> categoryTokens(String raw) {
      final n = norm(raw);
      if (n.isEmpty) return const [];
      final parts = n
          .split(RegExp(r'\s*(?:/|,|\by\b|\be\b)\s*'))
          .map((p) => singular(p.trim()))
          .where((p) => p.length >= 2)
          .toList();
      final full = singular(n);
      if (!parts.contains(full)) parts.add(full);
      return parts;
    }

    final normTitle = norm(title);
    final catTokens = categoryTokens(category);
    final hasAnyGeneralTier = rewardTiers.any(
      (t) => t.keywords.any((k) {
        final nk = norm(k);
        return nk == 'general' || nk == 'todas' || nk == 'todas las compras';
      }),
    );
    // Avoid letting a stale category rate (e.g. Plata's legacy rewardRate=5.0)
    // leak into unmatched categories when explicit rewardTiers are configured.
    double best = rewardTiers.isEmpty
        ? rewardRate
        : (hasAnyGeneralTier
              ? 0.0
              : (rewardRate > 0 && rewardRate <= 2.0 ? rewardRate : 0.0));
    for (final tier in rewardTiers) {
      final normLabel = norm(tier.label);
      final isGeneralTier = tier.keywords.any((k) {
        final nk = norm(k);
        return nk == 'general' || nk == 'todas' || nk == 'todas las compras';
      });

      // 1. Exact category-to-category match (never runs merchant keywords like 'ado'
      //    against category names like 'Supermercados')
      bool categoryMatch = false;
      if (catTokens.isNotEmpty && normLabel.isNotEmpty) {
        final tierTokens = categoryTokens(tier.label);
        categoryMatch = catTokens.any((ct) => tierTokens.contains(ct));
      }

      // 2. Merchant-name match (ONLY when an actual merchant title is provided,
      //    using whole-word boundaries so 'ado' never matches 'supermercado')
      bool merchantMatch = false;
      if (normTitle.isNotEmpty) {
        if (normLabel.isNotEmpty && wholeWordContains(normTitle, normLabel)) {
          merchantMatch = true;
        } else {
          merchantMatch = tier.keywords.any((k) {
            final nk = norm(k);
            return nk.isNotEmpty &&
                nk != 'general' &&
                nk != 'todas' &&
                nk != 'todas las compras' &&
                wholeWordContains(normTitle, nk);
          });
        }
      }

      if ((isGeneralTier || categoryMatch || merchantMatch) &&
          tier.rate > best) {
        best = tier.rate;
      }
    }
    return best;
  }

  /// Smart local prediction for recommended payment on credit cards/loans.
  double get recommendedPayment {
    if (!type.isDebt || balance <= 0) return 0.0;
    if (type == AccountType.loan && minimumPayment > 0) {
      return minimumPayment.clamp(0.0, balance);
    }
    if (noInterestPayment > 0) {
      return noInterestPayment.clamp(0.0, balance);
    }
    final fallbackMin = minimumPayment > 0
        ? minimumPayment
        : (balance * 0.05).clamp(200.0, balance);
    return (fallbackMin * 2.0).clamp(fallbackMin, balance);
  }

  String get recommendedPaymentReason {
    if (!type.isDebt || balance <= 0) return 'Sin saldo pendiente';
    if (type == AccountType.loan && minimumPayment > 0) {
      return 'Cuota ${paymentFrequency.label.toLowerCase()} programada (${paymentScheduleLabel.toLowerCase()}).';
    }
    if (noInterestPayment > 0) {
      final monthlyRate =
          (annualInterestRate > 0 ? annualInterestRate : 60.0) / 100.0 / 12.0;
      final avoidedInterest =
          ((noInterestPayment - minimumPayment).clamp(0.0, balance)) *
          monthlyRate;
      return 'Cubre el pago para no generar intereses (evitas aprox. \$${avoidedInterest.toStringAsFixed(0)} en intereses este mes).';
    }
    return 'Sugerido por encima del mínimo para reducir intereses y acortar el plazo.';
  }

  /// Payment periods per year for loans (52 weekly, 24 biweekly, 12 monthly).
  int get loanPeriodsPerYear {
    switch (paymentFrequency) {
      case LoanPaymentFrequency.weekly:
        return 52;
      case LoanPaymentFrequency.biweekly:
        return 24;
      case LoanPaymentFrequency.monthly:
        return 12;
    }
  }

  /// Estimated interest accrued per payment period on the remaining balance.
  double get estimatedInterestPerPeriod {
    if (annualInterestRate <= 0 || balance <= 0) return 0.0;
    return balance * (annualInterestRate / 100.0) / loanPeriodsPerYear;
  }

  /// Estimated remaining payments using the amortization formula with the
  /// periodic rate of the selected frequency. Falls back to balance / installment
  /// when the installment doesn't even cover the interest.
  int? get estimatedRemainingPayments {
    if (minimumPayment <= 0 || balance <= 0) return null;
    final r = annualInterestRate / 100.0 / loanPeriodsPerYear;
    if (r <= 0 || minimumPayment <= r * balance) {
      return (balance / minimumPayment).ceil();
    }
    final n = -math.log(1 - (r * balance / minimumPayment)) / math.log(1 + r);
    return n.ceil();
  }

  Account copyWith({
    String? id,
    String? name,
    String? institution,
    AccountType? type,
    double? balance,
    String? lastFourDigits,
    double? creditLimit,
    double? noInterestPayment,
    double? minimumPayment,
    double? annualInterestRate,
    int? paymentDueDay,
    int? statementCutDay,
    LoanPaymentFrequency? paymentFrequency,
    int? secondPaymentDueDay,
    RewardType? rewardType,
    double? rewardRate,
    double? accumulatedRewards,
    List<CashbackTier>? rewardTiers,
    double? principalInvested,
    int? colorHex,
    DateTime? createdAt,
    String? parentAccountId,
    bool clearParentAccount = false,
    String? cashbackCategoriesMonth,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      institution: institution ?? this.institution,
      type: type ?? this.type,
      balance: balance ?? this.balance,
      lastFourDigits: lastFourDigits ?? this.lastFourDigits,
      creditLimit: creditLimit ?? this.creditLimit,
      noInterestPayment: noInterestPayment ?? this.noInterestPayment,
      minimumPayment: minimumPayment ?? this.minimumPayment,
      annualInterestRate: annualInterestRate ?? this.annualInterestRate,
      paymentDueDay: paymentDueDay ?? this.paymentDueDay,
      statementCutDay: statementCutDay ?? this.statementCutDay,
      paymentFrequency: paymentFrequency ?? this.paymentFrequency,
      secondPaymentDueDay: secondPaymentDueDay ?? this.secondPaymentDueDay,
      rewardType: rewardType ?? this.rewardType,
      rewardRate: rewardRate ?? this.rewardRate,
      accumulatedRewards: accumulatedRewards ?? this.accumulatedRewards,
      rewardTiers: rewardTiers ?? this.rewardTiers,
      principalInvested: principalInvested ?? this.principalInvested,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
      parentAccountId: clearParentAccount
          ? null
          : (parentAccountId ?? this.parentAccountId),
      cashbackCategoriesMonth:
          cashbackCategoriesMonth ?? this.cashbackCategoriesMonth,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'institution': institution,
      'type': type.name,
      'balance': balance,
      'last_four_digits': lastFourDigits,
      'credit_limit': creditLimit,
      'no_interest_payment': noInterestPayment,
      'minimum_payment': minimumPayment,
      'annual_interest_rate': annualInterestRate,
      'payment_due_day': paymentDueDay,
      'statement_cut_day': statementCutDay,
      'payment_frequency': paymentFrequency.name,
      'second_payment_due_day': secondPaymentDueDay,
      'reward_type': rewardType.name,
      'reward_rate': rewardRate,
      'accumulated_rewards': accumulatedRewards,
      'reward_tiers_json': jsonEncode(
        rewardTiers.map((t) => t.toMap()).toList(),
      ),
      'principal_invested': principalInvested,
      'color_hex': colorHex,
      'created_at': createdAt.toIso8601String(),
      'parent_account_id': parentAccountId,
      'cashback_categories_month': cashbackCategoriesMonth,
    };
  }

  factory Account.fromMap(Map<String, dynamic> map) {
    final rawTiers = map['reward_tiers_json'] as String?;
    List<CashbackTier> parsedTiers = const [];
    if (rawTiers != null && rawTiers.isNotEmpty) {
      try {
        final list = jsonDecode(rawTiers) as List<dynamic>;
        parsedTiers = list
            .map(
              (e) => CashbackTier.fromMap(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      } catch (_) {}
    }

    return Account(
      id: map['id'] as String,
      name: map['name'] as String,
      institution: (map['institution'] as String?) ?? '',
      type: AccountTypeX.fromString(map['type'] as String),
      balance: (map['balance'] as num).toDouble(),
      lastFourDigits: (map['last_four_digits'] as String?) ?? '0000',
      creditLimit: ((map['credit_limit'] as num?) ?? 0).toDouble(),
      noInterestPayment: ((map['no_interest_payment'] as num?) ?? 0).toDouble(),
      minimumPayment: ((map['minimum_payment'] as num?) ?? 0).toDouble(),
      annualInterestRate: ((map['annual_interest_rate'] as num?) ?? 0)
          .toDouble(),
      paymentDueDay: (map['payment_due_day'] as int?) ?? 15,
      statementCutDay: (map['statement_cut_day'] as int?) ?? 0,
      paymentFrequency: LoanPaymentFrequencyX.fromString(
        (map['payment_frequency'] as String?) ?? 'monthly',
      ),
      secondPaymentDueDay: (map['second_payment_due_day'] as int?) ?? 0,
      rewardType: RewardTypeX.fromString(
        (map['reward_type'] as String?) ?? 'none',
      ),
      rewardRate: ((map['reward_rate'] as num?) ?? 0).toDouble(),
      accumulatedRewards: ((map['accumulated_rewards'] as num?) ?? 0)
          .toDouble(),
      rewardTiers: parsedTiers,
      principalInvested: ((map['principal_invested'] as num?) ?? 0).toDouble(),
      colorHex: (map['color_hex'] as int?) ?? 0xFF7B9BFF,
      createdAt: DateTime.parse(map['created_at'] as String),
      parentAccountId: map['parent_account_id'] as String?,
      cashbackCategoriesMonth: map['cashback_categories_month'] as String?,
    );
  }
}
