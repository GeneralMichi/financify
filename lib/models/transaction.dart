enum TransactionType { income, expense, creditPayment, interestYield, transfer }

extension TransactionTypeX on TransactionType {
  String get label {
    switch (this) {
      case TransactionType.income:
        return 'Ingreso';
      case TransactionType.expense:
        return 'Egreso';
      case TransactionType.creditPayment:
        return 'Pago de crédito';
      case TransactionType.interestYield:
        return 'Rendimiento';
      case TransactionType.transfer:
        return 'Transferencia interna';
    }
  }

  static TransactionType fromString(String value) {
    return TransactionType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TransactionType.expense,
    );
  }
}

enum TransactionSource { manual, notification }

extension TransactionSourceX on TransactionSource {
  String get label {
    switch (this) {
      case TransactionSource.manual:
        return 'Manual';
      case TransactionSource.notification:
        return 'Notificación bancaria';
    }
  }

  static TransactionSource fromString(String value) {
    return TransactionSource.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TransactionSource.manual,
    );
  }
}

class FinanceTransaction {
  final String id;
  final String accountId;
  final String title;
  final double amount;
  final TransactionType type;
  final String category;
  final DateTime date;
  final TransactionSource source;
  final String notes;
  final String? rawNotification;

  const FinanceTransaction({
    required this.id,
    required this.accountId,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.date,
    this.source = TransactionSource.manual,
    this.notes = '',
    this.rawNotification,
  });

  FinanceTransaction copyWith({
    String? id,
    String? accountId,
    String? title,
    double? amount,
    TransactionType? type,
    String? category,
    DateTime? date,
    TransactionSource? source,
    String? notes,
    String? rawNotification,
  }) {
    return FinanceTransaction(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      category: category ?? this.category,
      date: date ?? this.date,
      source: source ?? this.source,
      notes: notes ?? this.notes,
      rawNotification: rawNotification ?? this.rawNotification,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'account_id': accountId,
      'title': title,
      'amount': amount,
      'type': type.name,
      'category': category,
      'date': date.toIso8601String(),
      'source': source.name,
      'notes': notes,
      'raw_notification': rawNotification,
    };
  }

  factory FinanceTransaction.fromMap(Map<String, dynamic> map) {
    return FinanceTransaction(
      id: map['id'] as String,
      accountId: map['account_id'] as String,
      title: map['title'] as String,
      amount: (map['amount'] as num).toDouble(),
      type: TransactionTypeX.fromString(map['type'] as String),
      category: (map['category'] as String?) ?? 'Otros',
      date: DateTime.parse(map['date'] as String),
      source: TransactionSourceX.fromString(
        (map['source'] as String?) ?? 'manual',
      ),
      notes: (map['notes'] as String?) ?? '',
      rawNotification: map['raw_notification'] as String?,
    );
  }
}

class DefaultCategories {
  static const List<String> all = [
    'Alimentos',
    'Transporte',
    'Suscripciones',
    'Hogar',
    'Salud',
    'Entretenimiento',
    'Compras',
    'Nómina',
    'Ahorro / Inversión',
    'Pago de Tarjeta',
    'Otros',
  ];
}
