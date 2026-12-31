enum AccountType {
  debit,
  creditCard,
  loan,
  savings,
  cetes,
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
      case AccountType.other:
        return 'Otro';
    }
  }

  bool get isDebt => this == AccountType.creditCard || this == AccountType.loan;

  bool get isInvestmentOrSavings =>
      this == AccountType.savings || this == AccountType.cetes;

  static AccountType fromString(String value) {
    return AccountType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AccountType.debit,
    );
  }
}

/// Mutually exclusive rewards model for credit cards.
enum RewardType {
  none,
  cashback,
  points,
}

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

  // Mutually exclusive rewards for credit cards
  final RewardType rewardType;
  final double rewardRate; // % cashback or points per $100
  final double accumulatedRewards; // MXN for cashback, or points count

  // Investment tracking
  final double principalInvested;
  final int colorHex;
  final DateTime createdAt;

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
    this.rewardType = RewardType.none,
    this.rewardRate = 0,
    this.accumulatedRewards = 0,
    this.principalInvested = 0,
    this.colorHex = 0xFF7B9BFF,
    required this.createdAt,
  });

  double get estimatedAnnualYield =>
      type.isInvestmentOrSavings ? balance * (annualInterestRate / 100.0) : 0.0;

  double get estimatedMonthlyYield => estimatedAnnualYield / 12.0;

  double get estimatedGainSoFar => type.isInvestmentOrSavings
      ? (balance - (principalInvested > 0 ? principalInvested : balance * 0.92))
          .clamp(0.0, double.infinity)
      : 0.0;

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
    RewardType? rewardType,
    double? rewardRate,
    double? accumulatedRewards,
    double? principalInvested,
    int? colorHex,
    DateTime? createdAt,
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
      rewardType: rewardType ?? this.rewardType,
      rewardRate: rewardRate ?? this.rewardRate,
      accumulatedRewards: accumulatedRewards ?? this.accumulatedRewards,
      principalInvested: principalInvested ?? this.principalInvested,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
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
      'reward_type': rewardType.name,
      'reward_rate': rewardRate,
      'accumulated_rewards': accumulatedRewards,
      'principal_invested': principalInvested,
      'color_hex': colorHex,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Account.fromMap(Map<String, dynamic> map) {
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
      annualInterestRate: ((map['annual_interest_rate'] as num?) ?? 0).toDouble(),
      paymentDueDay: (map['payment_due_day'] as int?) ?? 15,
      rewardType: RewardTypeX.fromString((map['reward_type'] as String?) ?? 'none'),
      rewardRate: ((map['reward_rate'] as num?) ?? 0).toDouble(),
      accumulatedRewards: ((map['accumulated_rewards'] as num?) ?? 0).toDouble(),
      principalInvested: ((map['principal_invested'] as num?) ?? 0).toDouble(),
      colorHex: (map['color_hex'] as int?) ?? 0xFF7B9BFF,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
