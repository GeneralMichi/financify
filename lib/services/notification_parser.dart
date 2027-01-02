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
    'com.revolut.revolut': 'Revolut',
    'dif.tech.plata': 'Plata Card',
    'com.didiglobal.passenger': 'DiDi Card',
    'com.didiglobal.fin': 'DiDi Card',
    'com.didi.mx.fintech': 'DiDi Card',
    'com.grability.rappi': 'RappiCard',
    'com.citibanamex.banamexmobile': 'Banamex',
    'mx.bancosantander.supermovil': 'Santander',
    'com.banorte.movil': 'Banorte',
    'mx.hsbc.hsbcmexico': 'HSBC',
    'com.heybanco.app': 'Hey Banco',
    'com.mercadopago.wallet': 'Mercado Pago',
    'com.americanexpress.android.acctsvcs.mx': 'Amex',
    'com.klar.app': 'Klar',
    'com.storicard.app': 'Stori',
    'ar.com.bancar.uala': 'Ualá',
    'mx.uala.app': 'Ualá',
    'com.openbank.mx': 'Openbank',
    'com.femsa.spin': 'Spin by OXXO',
    'com.finsus.app': 'Finsus',
    'com.scotiabank.mobile.mx': 'Scotiabank',
    'com.inbursa.mobile': 'Inbursa',
    'com.bancoazteca.android': 'Banco Azteca',
    'com.bancoppel.bmovil': 'BanCoppel',
    'com.banregio.banregiomovil': 'Banregio',
    'com.google.android.apps.walletnfcrel': 'Google Wallet',
  };

  static final RegExp _amountRegex = RegExp(
    r'(?:MXN|MX\$|\$)\s?([0-9]{1,3}(?:,[0-9]{3})+(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)',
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

    final lower = fullText.toLowerCase();
    // Ignore promotional ads, super-app marketing (Rappi/Mercado Pago/DiDi),
    // eSIM offers, job alerts, and future scheduled payment reminders.
    if (_containsAny(lower, [
      'datos de viaje desde',
      'esim',
      'aplican términos',
      'aplican terminos',
      'recordatorio de pago',
      'está programado para',
      'esta programado para',
      'programado para mañana',
      'programado para manana',
      'vence mañana',
      'vence manana',
      'próximo pago',
      'proximo pago',
      'invita a tus amigos',
      'gana hasta',
      'promoción',
      'promocion',
      'ahorras ',
      'ahorra ',
      '% menos',
      '% off',
      '% de descuento',
      'descuento',
      'cupón',
      'cupon',
      'antes \$',
      'hoy \$',
      'point tap',
      'nueva terminal',
      'cobra y recibe tus ventas',
      'envío gratis',
      'envio gratis',
      'pide ahora',
      'empieza bien el día',
      'empieza bien el dia',
      'recalentado',
      'por mes.',
      'para este empleo',
      'vacante',
      'aprovecha ',
      'sin intereses hasta',
      'bonifica hasta',
    ])) {
      return null;
    }

    final amountMatch = _amountRegex.firstMatch(fullText);
    if (amountMatch == null) return null;

    final rawNum = amountMatch.group(1)!.replaceAll(',', '');
    final amount = double.tryParse(rawNum);
    if (amount == null || amount <= 0) return null;

    final TransactionType type;
    if (_containsAny(lower, [
      'rendimiento diario',
      'interés recibido',
      'interes recibido',
      'intereses pagados',
      'interés pagado',
      'interes pagado',
    ])) {
      type = TransactionType.interestYield;
    } else if (_containsAny(lower, [
      'pago a tu tarjeta',
      'pago recibido a tarjeta',
      'pago de tarjeta',
      'abono a tu tarjeta',
      'abono a tarjeta',
    ])) {
      type = TransactionType.creditPayment;
    } else if (_containsAny(lower, [
      'recibiste',
      'te envió un pago',
      'te envio un pago',
      'te envió',
      'te envio',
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
      'gastaste',
      'pagaste',
      'compra aprobada',
      'compra realizada',
      'compra por',
      'compra de',
      'compra en',
      'cargo por',
      'cargo de',
      'cargo a tu',
      'cargo realizado',
      'se realizó un cargo',
      'se realizo un cargo',
      'retiro',
      'has enviado',
      'enviaste',
      'transferencia realizada',
      'transferencia enviada',
      'transferiste',
      'pago exitoso',
      'pago realizado',
      'pago aprobado',
      'cobro de',
      'cobro por',
      'usaste tu tarjeta',
      'consumo por',
      'consumo en',
      'spei enviado',
    ])) {
      type = TransactionType.expense;
    } else {
      // No clear transactional verb: do NOT treat random super-app alerts/promos as expenses
      return null;
    }

    final lastFour = _lastFourRegex.firstMatch(fullText)?.group(1);
    final merchant = _extractMerchant(title, text, fullText, bankName, type);
    final category = _inferCategory(merchant, fullText, type);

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
  /// Returns `null` when no local account matches the bank or last-4 digits.
  static Account? matchAccount(
    ParsedBankNotification parsed,
    List<Account> accounts,
  ) {
    if (accounts.isEmpty) return null;

    if (parsed.lastFourDigits != null && parsed.lastFourDigits!.isNotEmpty) {
      for (final a in accounts) {
        if (a.lastFourDigits == parsed.lastFourDigits) return a;
      }
    }

    final bankLower = parsed.bankName.toLowerCase().trim();
    final bankRoot = bankLower
        .replaceAll(RegExp(r'\s+(card|m[eé]xico|mx)\b'), '')
        .trim();

    bool matchesToken(String token, String inst, String name) {
      if (token.isEmpty) return false;
      if (token.length <= 3) {
        final pattern = RegExp(r'\b' + RegExp.escape(token) + r'\b');
        return pattern.hasMatch(inst) || pattern.hasMatch(name);
      }
      return inst.contains(token) || name.contains(token);
    }

    bool matchesBank(Account a) {
      final inst = a.institution.toLowerCase();
      final name = a.name.toLowerCase();
      if (matchesToken(bankLower, inst, name)) return true;
      return matchesToken(bankRoot, inst, name);
    }

    final candidates = accounts.where(matchesBank).toList();
    if (candidates.isEmpty) return null;
    if (candidates.length == 1) return candidates.first;

    // Disambiguate multi-product banks (e.g. DiDi Card/Cuenta/Préstamos, Nu, Revolut).
    final rawLower = parsed.rawText.toLowerCase();
    Account? pickByTypes(List<AccountType> preferred) {
      for (final t in preferred) {
        for (final c in candidates) {
          if (c.type == t) return c;
        }
      }
      return null;
    }

    if (_containsAny(rawLower, [
      'préstamo',
      'prestamo',
      'crédito personal',
      'credito personal',
    ])) {
      final loan = pickByTypes([AccountType.loan]);
      if (loan != null) return loan;
    }
    if (parsed.type == TransactionType.creditPayment ||
        _containsAny(rawLower, [
          'tarjeta de crédito',
          'tarjeta de credito',
          'tdc',
          'didi card',
          'compra aprobada',
        ])) {
      final card = pickByTypes([AccountType.creditCard]);
      if (card != null) return card;
    }
    if (parsed.type == TransactionType.interestYield ||
        _containsAny(rawLower, [
          'rendimiento',
          'cajita',
          'ahorro',
          'remunerada',
          'didi cuenta',
        ])) {
      final sav = pickByTypes([
        AccountType.savings,
        AccountType.revolutSavings,
        AccountType.cetes,
        AccountType.debit,
      ]);
      if (sav != null) return sav;
    }
    if (parsed.type == TransactionType.income ||
        _containsAny(rawLower, [
          'depósito',
          'deposito',
          'nómina',
          'nomina',
          'spei',
          'transferencia',
        ])) {
      final dep = pickByTypes([AccountType.debit, AccountType.savings]);
      if (dep != null) return dep;
    }
    if (parsed.type == TransactionType.expense) {
      if (_containsAny(rawLower, ['tarjeta', 'card', 'crédito', 'credito'])) {
        final card = pickByTypes([AccountType.creditCard, AccountType.debit]);
        if (card != null) return card;
      }
      final debitOrCard = pickByTypes([
        AccountType.debit,
        AccountType.creditCard,
      ]);
      if (debitOrCard != null) return debitOrCard;
    }

    return candidates.first;
  }

  static String? _detectBankName(String packageName, String fullText) {
    if (knownBankPackages.containsKey(packageName)) {
      return knownBankPackages[packageName];
    }
    final lower = fullText.toLowerCase();
    const keywords = {
      'revolut': 'Revolut',
      'plata': 'Plata Card',
      'didi': 'DiDi Card',
      'rappicard': 'RappiCard',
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
      'ualá': 'Ualá',
      'uala': 'Ualá',
      'openbank': 'Openbank',
      'spin': 'Spin by OXXO',
      'finsus': 'Finsus',
      'scotiabank': 'Scotiabank',
      'inbursa': 'Inbursa',
      'cetes': 'Cetesdirecto',
    };
    for (final entry in keywords.entries) {
      if (lower.contains(entry.key)) return entry.value;
    }
    if (packageName == 'com.financify.simulator') return 'Banco Simulado';
    return null;
  }

  static String _extractMerchant(
    String title,
    String text,
    String fullText,
    String bankName,
    TransactionType type,
  ) {
    // Revolut MX sent: "Has enviado $993.32 a Juan Pérez García. Llegará en segundos"
    final sentMatch = RegExp(
      r'has\s+enviado\s+(?:M?\$|MXN\s*\$?)\s*[\d,.]+\s+a\s+([^.\n]+)',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (sentMatch != null) {
      final recipient = sentMatch.group(1)!.trim();
      if (recipient.length >= 2) return 'A $recipient';
    }

    // Revolut MX received: "María Gómez Ruiz te envió un pago. Presiona aquí..."
    final receivedMatch = RegExp(
      r'^(.+?)\s+te\s+envi[oó]\s+un\s+pago',
      caseSensitive: false,
    ).firstMatch(text.trim());
    if (receivedMatch != null) {
      final sender = receivedMatch.group(1)!.trim();
      if (sender.length >= 2) return 'De $sender';
    }

    // Revolut MX card spend: "Pagaste $95.78 en Spotify" / "Gastaste $199 en Netflix"
    final paidEnMatch = RegExp(
      r'(?:pagaste|gastaste|compra\s+de|cargo\s+de)\s+(?:M?\$|MXN\s*\$?)\s*[\d,.]+\s+en\s+([^.\n]+)',
      caseSensitive: false,
    ).firstMatch(fullText);
    if (paidEnMatch != null) {
      final merchant = paidEnMatch.group(1)!.trim();
      if (merchant.length >= 2) return merchant;
    }

    // Generic SPEI / transfer "de <sender>" or "para <recipient>"
    final match = _merchantRegex.firstMatch(fullText);
    if (match != null) {
      final candidate = match.group(1)!.trim();
      final candLow = candidate.toLowerCase();
      if (candidate.length >= 2 &&
          !candLow.startsWith('hoy') &&
          !candLow.startsWith('tu ') &&
          !candLow.startsWith('la ')) {
        return candidate;
      }
    }

    // Revolut MX / Google Wallet / modern banks often put the merchant directly in the
    // notification title (e.g., title="Amazon", text="⚒️ Gastaste $50\nGastos de hoy: $3,620")
    final cleanTitle = title.trim();
    if (cleanTitle.length >= 2 && cleanTitle.length <= 42) {
      final titleLow = cleanTitle.toLowerCase();
      final bankLow = bankName.toLowerCase();
      final isGenericTitle =
          titleLow == bankLow ||
          titleLow.contains(bankLow) ||
          _containsAny(titleLow, [
            'revolut',
            'bbva',
            'nu méxico',
            'nu mexico',
            'nubank',
            'plata',
            'didi',
            'rappi',
            'mercado pago',
            'santander',
            'banorte',
            'banamex',
            'hsbc',
            'hey banco',
            'amex',
            'klar',
            'stori',
            'ualá',
            'uala',
            'compra aprobada',
            'compra realizada',
            'cargo realizado',
            'cargo a tu',
            'pago aprobado',
            'pago recibido',
            'transferencia',
            'notificación',
            'notificacion',
            'movimiento',
            'depósito',
            'deposito',
            'retiro',
            'spei',
            'alerta',
            'aviso',
          ]);
      if (!isGenericTitle && !cleanTitle.contains('\$')) {
        return cleanTitle;
      }
    }

    switch (type) {
      case TransactionType.income:
        return 'Ingreso $bankName';
      case TransactionType.creditPayment:
        return 'Pago Tarjeta $bankName';
      case TransactionType.interestYield:
        return 'Rendimiento $bankName';
      case TransactionType.transfer:
        return 'Transferencia $bankName';
      case TransactionType.expense:
        return 'Cargo $bankName';
    }
  }

  static String _inferCategory(
    String merchant,
    String fullText,
    TransactionType type,
  ) {
    final fullLower = fullText.toLowerCase();
    if (type == TransactionType.creditPayment) return 'Pago de Tarjeta';
    if (type == TransactionType.interestYield) return 'Ahorro / Inversión';
    if (type == TransactionType.income) {
      if (_containsAny(fullLower, [
        'nómina',
        'nomina',
        'nomin',
        'salario',
        'sueldo',
        'quincena',
      ])) {
        return 'Nómina';
      }
      if (merchant.startsWith('De ') ||
          _containsAny(fullLower, [
            'te envió un pago',
            'te envio un pago',
            'transferencia',
            'spei',
          ])) {
        return 'Transferencia';
      }
      return 'Otros';
    }

    if (_containsAny(fullLower, [
      'kueski',
      'aplazo',
      'mercado credito',
      'mercado crédito',
      'baubap',
      'yo te presto',
      'préstamo',
      'prestamo',
      'kubo',
    ])) {
      return 'Pago de Crédito';
    }

    if (merchant.startsWith('A ') ||
        _containsAny(fullLower, ['has enviado', 'transferencia realizada'])) {
      return 'Transferencia';
    }

    final m = merchant.toLowerCase();
    if (_containsAny(m, [
      'netflix',
      'spotify',
      'amazon prime',
      'prime video',
      'disney',
      'icloud',
      'youtube',
      'hbo',
      'chatgpt',
      'openai',
      'google one',
      'apple.com/bill',
    ])) {
      return 'Suscripciones';
    }
    if (_containsAny(m, [
      'starbucks',
      'oxxo',
      '7-eleven',
      'walmart',
      'heb',
      'soriana',
      'chedraui',
      'costco',
      'sams',
      'uber eats',
      'didi food',
      'rappi',
      'vips',
      'mcdonald',
      'burger king',
      'dominos',
      'little caesars',
      'cafe',
      'café',
      'restaurante',
      'tacos',
    ])) {
      return 'Alimentos';
    }
    if (_containsAny(m, [
      'uber',
      'didi',
      'gasolina',
      'pemex',
      'shell',
      'mobil',
      'metro',
      'casetas',
    ])) {
      return 'Transporte';
    }
    if (_containsAny(m, [
      'amazon',
      'mercado libre',
      'mercadolibre',
      'shein',
      'temu',
      'liverpool',
      'palacio de hierro',
      'zara',
      'h&m',
      'nike',
      'adidas',
      'sephora',
      'apple',
    ])) {
      return 'Compras';
    }
    if (_containsAny(m, [
      'farmacia',
      'doctor',
      'hospital',
      'salud',
      'similares',
      'benavides',
      'guadalajara',
    ])) {
      return 'Salud';
    }
    if (_containsAny(m, [
      'cine',
      'cinepolis',
      'cinemex',
      'ticketmaster',
      'steam',
      'xbox',
      'playstation',
      'nintendo',
    ])) {
      return 'Entretenimiento';
    }
    if (_containsAny(m, [
      'cfe',
      'telmex',
      'izzi',
      'totalplay',
      'telcel',
      'at&t',
      'renta',
      'agua',
    ])) {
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
