import '../models/account.dart';
import '../models/transaction.dart';

class ParsedBankNotification {
  final String bankName;
  final String title;
  final double amount;
  final TransactionType type;
  final String category;
  final String? lastFourDigits;
  final String rawText;

  const ParsedBankNotification({
    required this.bankName,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    this.lastFourDigits,
    required this.rawText,
  });
}

/// Parses banking notifications from major Mexican banks & fintechs locally.
class BankNotificationParser {
  static const Map<String, String> knownBankPackages = {
    'com.bancomer.mbanking': 'BBVA',
    'com.nu.production': 'Nu México',
    'com.citibanamex.banamexmobile': 'Banamex',
    'mx.bancosantander.supermovil': 'Santander',
    'com.banorte.movil': 'Banorte',
    'mx.hsbc.hsbcmexico': 'HSBC',
    'com.heybanco.app': 'Hey Banco',
    'com.mercadopago.wallet': 'Mercado Pago',
    'com.americanexpress.android.acctsvcs.mx': 'Amex',
    'com.klar.app': 'Klar',
    'com.storicard.app': 'Stori',
  };

  static final RegExp _amountRegex = RegExp(
    r'(?:MXN|MX\$|\$)\s?([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _lastFourRegex = RegExp(
    r'(?:terminaci[oó]n|tarjeta|cta\.?|cuenta|\*{2,4})\s*[:#-]?\s*(\d{4})\b',
    caseSensitive: false,
  );

  static final RegExp _merchantRegex = RegExp(
    r'(?:en|comercio|establecimiento|de)\s+([A-Za-z0-9ÁÉÍÓÚÑáéíóúñ&\.\-\s]{2,36}?)(?:\s+(?:por|con|el|a las|tarjeta|terminaci[oó]n|\$|\.|,|$))',
    caseSensitive: false,
  );

  static ParsedBankNotification? parse({
    required String packageName,
    required String title,
    required String text,
  }) {
    final fullText = '$title $text'.trim();
    if (fullText.isEmpty) return null;

    final bankName = _detectBankName(packageName, fullText);
    if (bankName == null) return null;

    final amountMatch = _amountRegex.firstMatch(fullText);
    if (amountMatch == null) return null;

    final rawNum = amountMatch.group(1)!.replaceAll(',', '');
    final amount = double.tryParse(rawNum);
    if (amount == null || amount <= 0) return null;

    final lower = fullText.toLowerCase();
    final TransactionType type;
    if (_containsAny(lower, [
      'recibiste',
      'depósito',
      'deposito',
      'abono',
      'transferencia recibida',
      'nómina',
      'nomina',
      'rendimiento',
      'cashback recibido',
    ])) {
      type = TransactionType.income;
    } else if (_containsAny(lower, [
      'pago a tu tarjeta',
      'pago recibido a tarjeta',
      'pago de tarjeta',
    ])) {
      type = TransactionType.creditPayment;
    } else {
      type = TransactionType.expense;
    }

    final lastFour = _lastFourRegex.firstMatch(fullText)?.group(1);
    final merchant = _extractMerchant(fullText, bankName, type);
    final category = _inferCategory(merchant, type);

    return ParsedBankNotification(
      bankName: bankName,
      title: merchant,
      amount: amount,
      type: type,
      category: category,
      lastFourDigits: lastFour,
      rawText: fullText,
    );
  }

  /// Matches a parsed notification to the best local account.
  static Account? matchAccount(
    ParsedBankNotification parsed,
    List<Account> accounts,
  ) {
    if (accounts.isEmpty) return null;

    if (parsed.lastFourDigits != null) {
      for (final a in accounts) {
        if (a.lastFourDigits == parsed.lastFourDigits) return a;
      }
    }

    final bankLower = parsed.bankName.toLowerCase();
    for (final a in accounts) {
      if (a.institution.toLowerCase().contains(bankLower) ||
          a.name.toLowerCase().contains(bankLower)) {
        return a;
      }
    }

    return accounts.first;
  }

  static String? _detectBankName(String packageName, String fullText) {
    if (knownBankPackages.containsKey(packageName)) {
      return knownBankPackages[packageName];
    }
    final lower = fullText.toLowerCase();
    const keywords = {
      'bbva': 'BBVA',
      'nu ': 'Nu México',
      'nubank': 'Nu México',
      'banamex': 'Banamex',
      'citibanamex': 'Banamex',
      'santander': 'Santander',
      'banorte': 'Banorte',
      'hsbc': 'HSBC',
      'hey banco': 'Hey Banco',
      'mercado pago': 'Mercado Pago',
      'amex': 'Amex',
      'cetes': 'Cetesdirecto',
    };
    for (final entry in keywords.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    if (packageName == 'com.financify.simulator') return 'Banco Simulado';
    return null;
  }

  static String _extractMerchant(
    String fullText,
    String bankName,
    TransactionType type,
  ) {
    final match = _merchantRegex.firstMatch(fullText);
    if (match != null) {
      final candidate = match.group(1)!.trim();
      if (candidate.length >= 2) return candidate;
    }
    switch (type) {
      case TransactionType.income:
        return 'Ingreso $bankName';
      case TransactionType.creditPayment:
        return 'Pago Tarjeta $bankName';
      case TransactionType.interestYield:
        return 'Rendimiento $bankName';
      case TransactionType.expense:
        return 'Cargo $bankName';
    }
  }

  static String _inferCategory(String merchant, TransactionType type) {
    if (type == TransactionType.income) return 'Nómina';
    if (type == TransactionType.creditPayment) return 'Pago de Tarjeta';
    if (type == TransactionType.interestYield) return 'Ahorro / Inversión';

    final m = merchant.toLowerCase();
    if (_containsAny(m, ['starbucks', 'oxxo', 'walmart', 'heb', 'soriana', 'costco', 'uber eats', 'rappi', 'cafe', 'restaurante', 'tacos'])) {
      return 'Alimentos';
    }
    if (_containsAny(m, ['uber', 'didi', 'gasolina', 'pemex', 'shell', 'metro', 'casetas'])) {
      return 'Transporte';
    }
    if (_containsAny(m, ['netflix', 'spotify', 'amazon prime', 'disney', 'icloud', 'youtube', 'hbo'])) {
      return 'Suscripciones';
    }
    if (_containsAny(m, ['amazon', 'mercado libre', 'liverpool', 'zara', 'apple'])) {
      return 'Compras';
    }
    if (_containsAny(m, ['farmacia', 'doctor', 'hospital', 'salud', 'similares'])) {
      return 'Salud';
    }
    if (_containsAny(m, ['cine', 'cinepolis', 'cinemex', 'ticketmaster', 'steam'])) {
      return 'Entretenimiento';
    }
    if (_containsAny(m, ['cfe', 'telmex', 'izzi', 'totalplay', 'renta', 'agua'])) {
      return 'Hogar';
    }
    return 'Otros';
  }

  static bool _containsAny(String source, List<String> terms) {
    for (final term in terms) {
      if (source.contains(term)) return true;
    }
    return false;
  }
}
