import '../models/account.dart';

class BankRewardProfile {
  final RewardType rewardType;
  final double baseRate;
  final List<CashbackTier> tiers;
  final String summary;

  const BankRewardProfile({
    this.rewardType = RewardType.none,
    this.baseRate = 0.0,
    this.tiers = const [],
    this.summary = 'Sin recompensas base',
  });
}

class RevolutPlanSpec {
  final String name;
  final String monthlyFeeMxn;
  final double debitPointsPer100Mxn;
  final double creditPointsPer100Mxn;

  const RevolutPlanSpec({
    required this.name,
    required this.monthlyFeeMxn,
    required this.debitPointsPer100Mxn,
    required this.creditPointsPer100Mxn,
  });

  double rateForAccountType(AccountType type) => type == AccountType.creditCard
      ? creditPointsPer100Mxn
      : debitPointsPer100Mxn;
}

class BankSubscriptionPlan {
  final String name;
  final String monthlyFee;
  final double baseRate;
  final double? allPurchasesTierRate;
  final double? monthlyCapMxn;
  final List<CashbackTier> tiers;
  final String summary;

  const BankSubscriptionPlan({
    required this.name,
    required this.monthlyFee,
    this.baseRate = 0.0,
    this.allPurchasesTierRate,
    this.monthlyCapMxn,
    this.tiers = const [],
    required this.summary,
  });
}

class CashbackCategorySpec {
  final String label;
  final String group;
  final List<String> keywords;

  const CashbackCategorySpec({
    required this.label,
    required this.group,
    required this.keywords,
  });
}

/// Unified catalog of Mexican cashback categories so every card (DiDi, Plata,
/// Klar, Santander LikeU, Rappi, Falabella, Banamex Costco, etc.) uses
/// consistent labels and clean whole-word merchant keywords.
class CashbackCategoryCatalog {
  static const List<CashbackCategorySpec> all = [
    CashbackCategorySpec(
      label: 'Todas las compras',
      group: 'General',
      keywords: ['general', 'todas las compras'],
    ),
    CashbackCategorySpec(
      label: 'Alimentos / Restaurantes',
      group: 'Diarias',
      keywords: [
        'alimentos',
        'restaurantes',
        'comida',
        'starbucks',
        'vips',
        'mcdonalds',
        'uber eats',
        'didi food',
        'rappi',
        'cafe',
        'tacos',
      ],
    ),
    CashbackCategorySpec(
      label: 'Supermercados',
      group: 'Diarias',
      keywords: [
        'supermercado',
        'supermercados',
        'walmart',
        'soriana',
        'chedraui',
        'heb',
        'la comer',
        'bodega aurrera',
        'city market',
        'oxxo',
      ],
    ),
    CashbackCategorySpec(
      label: 'Clubes de mayoreo',
      group: 'Diarias',
      keywords: ['clubes de mayoreo', 'costco', 'sams', 'sam\'s', 'city club'],
    ),
    CashbackCategorySpec(
      label: 'Gasolina',
      group: 'Diarias',
      keywords: [
        'gasolina',
        'gasolineras',
        'pemex',
        'shell',
        'mobil',
        'bp',
        'oxxo gas',
      ],
    ),
    CashbackCategorySpec(
      label: 'Farmacias',
      group: 'Diarias',
      keywords: [
        'farmacia',
        'farmacias',
        'similares',
        'benavides',
        'guadalajara',
        'san pablo',
        'del ahorro',
      ],
    ),
    CashbackCategorySpec(
      label: 'Salud / Hospitales',
      group: 'Diarias',
      keywords: [
        'salud',
        'hospital',
        'doctor',
        'clinica',
        'laboratorio',
        'dentista',
      ],
    ),
    CashbackCategorySpec(
      label: 'Transporte',
      group: 'Movilidad y Viajes',
      keywords: [
        'transporte',
        'uber',
        'didi',
        'cabify',
        'metro',
        'metrobus',
        'ecobici',
      ],
    ),
    CashbackCategorySpec(
      label: 'Autobuses foráneos',
      group: 'Movilidad y Viajes',
      keywords: [
        'autobuses foraneos',
        'ado',
        'etn',
        'primera plus',
        'estrella blanca',
        'futura',
        'omnibus',
      ],
    ),
    CashbackCategorySpec(
      label: 'Aerolíneas',
      group: 'Movilidad y Viajes',
      keywords: [
        'aerolineas',
        'volaris',
        'viva aerobus',
        'aeromexico',
        'vuelos',
      ],
    ),
    CashbackCategorySpec(
      label: 'Hoteles / Viajes',
      group: 'Movilidad y Viajes',
      keywords: [
        'hoteles',
        'viajes',
        'airbnb',
        'booking',
        'expedia',
        'despegar',
      ],
    ),
    CashbackCategorySpec(
      label: 'Casetas / Estacionamiento',
      group: 'Movilidad y Viajes',
      keywords: ['casetas', 'estacionamiento', 'pase', 'televia', 'capufe'],
    ),
    CashbackCategorySpec(
      label: 'Ropa / Moda',
      group: 'Entretenimiento y Estilo de vida',
      keywords: [
        'ropa',
        'moda',
        'zara',
        'h&m',
        'bershka',
        'pull&bear',
        'shein',
        'liverpool',
        'palacio de hierro',
        'nike',
        'adidas',
      ],
    ),
    CashbackCategorySpec(
      label: 'Entretenimiento',
      group: 'Entretenimiento y Estilo de vida',
      keywords: [
        'entretenimiento',
        'ticketmaster',
        'boletia',
        'conciertos',
        'teatro',
      ],
    ),
    CashbackCategorySpec(
      label: 'Cines y teatros',
      group: 'Entretenimiento y Estilo de vida',
      keywords: ['cines', 'teatros', 'cinepolis', 'cinemex'],
    ),
    CashbackCategorySpec(
      label: 'Música / Streaming',
      group: 'Entretenimiento y Estilo de vida',
      keywords: [
        'musica',
        'spotify',
        'apple music',
        'youtube music',
        'deezer',
        'tidal',
        'netflix',
        'disney',
        'hbo',
        'prime video',
      ],
    ),
    CashbackCategorySpec(
      label: 'Videojuegos',
      group: 'Entretenimiento y Estilo de vida',
      keywords: [
        'videojuegos',
        'steam',
        'xbox',
        'playstation',
        'nintendo',
        'epic games',
        'riot',
      ],
    ),
    CashbackCategorySpec(
      label: 'Gimnasios / Deportes',
      group: 'Entretenimiento y Estilo de vida',
      keywords: [
        'gimnasios',
        'deportes',
        'smart fit',
        'sport city',
        'decathlon',
        'innovasport',
      ],
    ),
    CashbackCategorySpec(
      label: 'Belleza / Cuidado personal',
      group: 'Entretenimiento y Estilo de vida',
      keywords: ['belleza', 'sephora', 'sally', 'estetica', 'barberia'],
    ),
    CashbackCategorySpec(
      label: 'Telefonía e internet',
      group: 'Servicios y Hogar',
      keywords: [
        'telefonia',
        'internet',
        'telcel',
        'at&t',
        'movistar',
        'bait',
        'telmex',
        'izzi',
        'totalplay',
        'megacable',
      ],
    ),
    CashbackCategorySpec(
      label: 'Pago de servicios',
      group: 'Servicios y Hogar',
      keywords: [
        'pago de servicios',
        'cfe',
        'agua',
        'naturgy',
        'luz',
        'predial',
      ],
    ),
    CashbackCategorySpec(
      label: 'Escuelas / Educación',
      group: 'Servicios y Hogar',
      keywords: [
        'escuelas',
        'educacion',
        'colegiatura',
        'universidad',
        'udemy',
        'coursera',
        'platzi',
      ],
    ),
    CashbackCategorySpec(
      label: 'Tiendas de mascotas',
      group: 'Servicios y Hogar',
      keywords: ['mascotas', 'petco', 'maskota', 'veterinaria'],
    ),
    CashbackCategorySpec(
      label: 'Hogar / Ferretería',
      group: 'Servicios y Hogar',
      keywords: ['hogar', 'home depot', 'ikea', 'ferreteria', 'sodimac'],
    ),
    CashbackCategorySpec(
      label: 'Compras en línea',
      group: 'Servicios y Hogar',
      keywords: [
        'compras',
        'amazon',
        'mercado libre',
        'mercadolibre',
        'temu',
        'aliexpress',
        'apple',
      ],
    ),
    CashbackCategorySpec(
      label: 'Suscripciones',
      group: 'Servicios y Hogar',
      keywords: [
        'suscripciones',
        'netflix',
        'spotify',
        'icloud',
        'google one',
        'chatgpt',
        'openai',
        'youtube',
      ],
    ),
  ];

  static CashbackCategorySpec? findByLabel(String raw) {
    final norm = _norm(raw);
    for (final c in all) {
      if (_norm(c.label) == norm) return c;
    }
    return null;
  }

  static List<CashbackCategorySpec> search(String query) {
    final q = _norm(query);
    if (q.isEmpty) return all;
    return all.where((c) {
      if (_norm(c.label).contains(q) || _norm(c.group).contains(q)) return true;
      return c.keywords.any((k) => _norm(k).contains(q));
    }).toList();
  }

  static String _norm(String s) => s
      .toLowerCase()
      .trim()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n');
}

class MexicanBankInfo {
  final String id;
  final String name;
  final String category; // 'Banco tradicional' | 'Fintech / Digital' | 'SOFIPO / Inversión' | 'Crédito / Departamental'
  final List<String> aliases;
  final int brandColorHex;
  final bool supportsPockets;
  final bool supportsMonthlyRotatingCashback;
  final double typicalSavingsRate;
  final BankRewardProfile debitReward;
  final BankRewardProfile creditReward;

  const MexicanBankInfo({
    required this.id,
    required this.name,
    required this.category,
    this.aliases = const [],
    required this.brandColorHex,
    this.supportsPockets = false,
    this.supportsMonthlyRotatingCashback = false,
    this.typicalSavingsRate = 0.0,
    this.debitReward = const BankRewardProfile(),
    this.creditReward = const BankRewardProfile(),
  });

  BankRewardProfile rewardFor(AccountType type) {
    if (type == AccountType.creditCard) return creditReward;
    if (type == AccountType.debit) return debitReward;
    return const BankRewardProfile();
  }
}

/// Complete local catalog of Mexican banks, neobanks, fintechs, SOFIPOs, and
/// store/credit issuers with accurate Debit, Credit, and Savings/Pockets metadata.
class MexicanBankCatalog {
  /// Official Revolut Mexico RevPoints earning rates per $100 MXN spent,
  /// separated accurately by Debit vs Credit card for every plan.
  static const List<RevolutPlanSpec> revolutPlans = [
    RevolutPlanSpec(
      name: 'Standard',
      monthlyFeeMxn: 'Gratis',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 3.5,
    ),
    RevolutPlanSpec(
      name: 'Plus',
      monthlyFeeMxn: '\$79/mes',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 3.5,
    ),
    RevolutPlanSpec(
      name: 'Premium',
      monthlyFeeMxn: '\$149/mes',
      debitPointsPer100Mxn: 1.0,
      creditPointsPer100Mxn: 6.0,
    ),
    RevolutPlanSpec(
      name: 'Metal',
      monthlyFeeMxn: '\$349/mes',
      debitPointsPer100Mxn: 2.0,
      creditPointsPer100Mxn: 7.0,
    ),
    RevolutPlanSpec(
      name: 'Ultra',
      monthlyFeeMxn: '\$1,199/mes',
      debitPointsPer100Mxn: 4.0,
      creditPointsPer100Mxn: 9.0,
    ),
  ];

  /// Subscription/membership plans for Mexican banks whose cashback changes by plan.
  static const Map<String, List<BankSubscriptionPlan>>
  subscriptionPlansByBankId = {
    'plata': [
      BankSubscriptionPlan(
        name: 'Estándar',
        monthlyFee: 'Gratis',
        baseRate: 0.0,
        allPurchasesTierRate: 0.5,
        monthlyCapMxn: 1000.0,
        summary:
            '3 categorías/mes • 0.5% en Todas las compras • Tope \$1,000/mes',
      ),
      BankSubscriptionPlan(
        name: 'Plata Plus',
        monthlyFee: '\$99/mes',
        baseRate: 0.0,
        allPurchasesTierRate: 1.0,
        monthlyCapMxn: 3000.0,
        summary:
            '4 categorías/mes • 1% en Todas las compras • Tope \$3,000/mes',
      ),
    ],
    'klar': [
      BankSubscriptionPlan(
        name: 'Estándar',
        monthlyFee: 'Gratis',
        baseRate: 0.0,
        tiers: [],
        summary: 'Sin cashback base',
      ),
      BankSubscriptionPlan(
        name: 'Klar Plus',
        monthlyFee: 'Gasto ≥ \$2,500',
        baseRate: 0.0,
        tiers: [
          CashbackTier(
            label: 'Delivery',
            rate: 2.0,
            keywords: ['rappi', 'uber eats', 'didi food', 'alimentos'],
          ),
          CashbackTier(
            label: 'Supermercados',
            rate: 1.0,
            keywords: [
              'supermercado',
              'walmart',
              'costco',
              'soriana',
              'chedraui',
              'sams',
            ],
          ),
          CashbackTier(
            label: 'Suscripciones',
            rate: 1.0,
            keywords: ['suscripciones', 'netflix', 'spotify', 'disney'],
          ),
        ],
        summary: '1%–2% en delivery, supermercados y suscripciones',
      ),
      BankSubscriptionPlan(
        name: 'Klar Platino',
        monthlyFee: 'Nivel Platino',
        baseRate: 0.0,
        tiers: [
          CashbackTier(
            label: 'Supermercados',
            rate: 6.0,
            keywords: [
              'supermercado',
              'walmart',
              'costco',
              'soriana',
              'chedraui',
              'sams',
            ],
          ),
          CashbackTier(
            label: 'Suscripciones',
            rate: 6.0,
            keywords: ['suscripciones', 'netflix', 'spotify', 'disney'],
          ),
          CashbackTier(
            label: 'Delivery',
            rate: 3.0,
            keywords: ['rappi', 'uber eats', 'didi food', 'alimentos'],
          ),
        ],
        summary: 'Hasta 6% en supermercados y suscripciones',
      ),
    ],
    'mercadopago': [
      BankSubscriptionPlan(
        name: 'Sin Meli+',
        monthlyFee: 'Gratis',
        baseRate: 0.0,
        tiers: [],
        summary: 'Sin cashback base en tarjeta',
      ),
      BankSubscriptionPlan(
        name: 'Meli+',
        monthlyFee: 'Suscripción',
        baseRate: 0.0,
        tiers: [
          CashbackTier(
            label: 'Mercado Libre',
            rate: 2.0,
            keywords: ['mercado libre', 'mercadolibre', 'compras'],
          ),
        ],
        summary: '2% de cashback en Mercado Libre con TDC Mercado Pago',
      ),
    ],
    'rappicard': [
      BankSubscriptionPlan(
        name: 'Estándar',
        monthlyFee: 'Gratis',
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Todas las compras',
            rate: 1.0,
            keywords: ['general'],
          ),
          CashbackTier(label: 'Rappi', rate: 3.0, keywords: ['rappi']),
          CashbackTier(
            label: 'RappiTravel',
            rate: 5.0,
            keywords: ['rappitravel', 'vuelo', 'hotel'],
          ),
        ],
        summary: '1% en todas las compras • 3% en app Rappi',
      ),
      BankSubscriptionPlan(
        name: 'Rappi Pro Black',
        monthlyFee: '~\$109/mes',
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Todas las compras',
            rate: 1.0,
            keywords: ['general'],
          ),
          CashbackTier(label: 'Rappi', rate: 5.0, keywords: ['rappi']),
          CashbackTier(
            label: 'RappiTravel',
            rate: 5.0,
            keywords: ['rappitravel', 'vuelo', 'hotel'],
          ),
        ],
        summary: '1% general • hasta 5% en app Rappi + envíos gratis',
      ),
    ],
    'heybanco': [
      BankSubscriptionPlan(
        name: 'Estándar',
        monthlyFee: 'Gratis',
        baseRate: 0.0,
        tiers: [],
        summary: 'Sin cashback preferencial',
      ),
      BankSubscriptionPlan(
        name: 'Hey Pro / Fan Hey',
        monthlyFee: '6 compras o Fan',
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Todas las compras',
            rate: 1.0,
            keywords: ['general'],
          ),
          CashbackTier(
            label: 'Compras en línea',
            rate: 2.0,
            keywords: ['compras', 'amazon', 'mercado libre'],
          ),
        ],
        summary: '1% física • 2% virtual • Tasa preferencial Inversión Hey',
      ),
    ],
  };

  static List<BankSubscriptionPlan> plansForBank(String institutionOrName) {
    final bank = findByName(institutionOrName);
    if (bank == null) return const [];
    return subscriptionPlansByBankId[bank.id] ?? const [];
  }

  static const List<MexicanBankInfo> banks = [
    // --- FINTECHS / NEOBANCOS POPULARES EN MÉXICO ---
    MexicanBankInfo(
      id: 'revolut',
      name: 'Revolut',
      category: 'Fintech / Digital',
      aliases: ['revolut', 'revpoints', 'rendimientos diarios'],
      brandColorHex: 0xFF1F2937,
      supportsPockets: true,
      typicalSavingsRate: 15.0,
      debitReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'RevPoints Débito (1–4 pts / \$100 según plan)',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 3.5,
        summary: 'RevPoints Crédito (3.5–9 pts / \$100 según plan)',
      ),
    ),
    MexicanBankInfo(
      id: 'nu',
      name: 'Nu México',
      category: 'Fintech / Digital',
      aliases: ['nu', 'nubank', 'cuenta nu', 'cajita nu', 'moradita'],
      brandColorHex: 0xFF7C3AED,
      supportsPockets: true,
      typicalSavingsRate: 12.0,
      debitReward: BankRewardProfile(
        summary: 'Cuenta Nu + Cajitas con rendimiento',
      ),
      creditReward: BankRewardProfile(
        summary: 'Sin anualidad ni cashback base',
      ),
    ),
    MexicanBankInfo(
      id: 'plata',
      name: 'Plata Card',
      category: 'Fintech / Digital',
      aliases: ['plata', 'plata card', 'platacard', 'plata+'],
      brandColorHex: 0xFFEA580C,
      supportsMonthlyRotatingCashback: true,
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 0.0,
        tiers: CashbackPresets.plataCard,
        summary: 'Eliges 4 categorías cada mes (hasta 5%–15%)',
      ),
    ),
    MexicanBankInfo(
      id: 'didi',
      name: 'DiDi',
      category: 'Fintech / Digital',
      aliases: [
        'didi',
        'didicard',
        'didi card',
        'didicuenta',
        'didi cuenta',
        'didi prestamos',
      ],
      brandColorHex: 0xFFF97316,
      supportsPockets: true,
      typicalSavingsRate: 15.0,
      debitReward: BankRewardProfile(
        summary: 'DiDi Cuenta con rendimiento diario',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: CashbackPresets.didiCard,
        summary: '1%–3% general + hasta 6% en categoría elegible',
      ),
    ),
    MexicanBankInfo(
      id: 'rappicard',
      name: 'RappiCard',
      category: 'Fintech / Digital',
      aliases: ['rappi', 'rappicard', 'rappi card', 'rappicuenta'],
      brandColorHex: 0xFF0F172A,
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: CashbackPresets.rappiCard,
        summary: '1% general, 3% en Rappi/Recargas, 5% Rappi Pro Black',
      ),
    ),
    MexicanBankInfo(
      id: 'mercadopago',
      name: 'Mercado Pago',
      category: 'Fintech / Digital',
      aliases: ['mercado pago', 'mercadopago', 'mercadolibre', 'mercado libre'],
      brandColorHex: 0xFF0284C7,
      supportsPockets: true,
      typicalSavingsRate: 14.0,
      debitReward: BankRewardProfile(summary: 'Cuenta remunerada + apartados'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Mercado Libre / Mercado Pago',
            rate: 2.0,
            keywords: ['mercado libre', 'mercadolibre', 'mercadopago', 'meli'],
          ),
        ],
        summary: 'Sin anualidad + MSI en Mercado Libre',
      ),
    ),
    MexicanBankInfo(
      id: 'klar',
      name: 'Klar',
      category: 'Fintech / Digital',
      aliases: ['klar', 'klar plus', 'klar platino'],
      brandColorHex: 0xFF111827,
      supportsPockets: true,
      typicalSavingsRate: 11.0,
      debitReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Categorías Klar Plus / Platino',
            rate: 2.0,
            keywords: ['supermercado', 'transporte', 'gasolina', 'alimentos'],
          ),
        ],
        summary: 'Cashback con Klar Plus/Platino + inversiones',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Categorías Klar Plus / Platino',
            rate: 3.0,
            keywords: [
              'supermercado',
              'transporte',
              'gasolina',
              'alimentos',
              'streaming',
            ],
          ),
        ],
        summary: '1%–6% cashback según nivel Klar Plus/Platino',
      ),
    ),
    MexicanBankInfo(
      id: 'stori',
      name: 'Stori / Stori+',
      category: 'Fintech / Digital',
      aliases: ['stori', 'stori+', 'stori cuenta', 'stori black'],
      brandColorHex: 0xFF059669,
      supportsPockets: true,
      typicalSavingsRate: 13.0,
      debitReward: BankRewardProfile(summary: 'Stori Cuenta+ con rendimiento'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        summary: 'Stori Black: 1% cashback sin anualidad',
      ),
    ),
    MexicanBankInfo(
      id: 'uala',
      name: 'Ualá',
      category: 'Fintech / Digital',
      aliases: ['uala', 'ualá', 'abc capital'],
      brandColorHex: 0xFF2563EB,
      supportsPockets: true,
      typicalSavingsRate: 13.0,
      debitReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Puntos Ualá+ / cashback en aliados + rendimiento',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Sin anualidad + Puntos Ualá+',
      ),
    ),
    MexicanBankInfo(
      id: 'heybanco',
      name: 'Hey Banco',
      category: 'Fintech / Digital',
      aliases: ['hey', 'hey banco', 'heybanco', 'banregio hey'],
      brandColorHex: 0xFF0F172A,
      supportsPockets: true,
      typicalSavingsRate: 10.0,
      debitReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        summary: 'Cashback en promos / membresía Hey Pro',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: CashbackPresets.heyBanco,
        summary: '1% física / 2% virtual (según plan Hey Pro)',
      ),
    ),
    MexicanBankInfo(
      id: 'spin',
      name: 'Spin by OXXO',
      category: 'Fintech / Digital',
      aliases: ['spin', 'oxxo', 'spin premia'],
      brandColorHex: 0xFFDC2626,
      debitReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 10.0,
        summary: 'Puntos Spin Premia (1 pt / \$10 en OXXO y aliados)',
      ),
    ),
    MexicanBankInfo(
      id: 'openbank',
      name: 'Openbank México',
      category: 'Fintech / Digital',
      aliases: ['openbank', 'open bank'],
      brandColorHex: 0xFF0E7490,
      supportsPockets: true,
      typicalSavingsRate: 10.0,
      debitReward: BankRewardProfile(summary: 'Cuenta remunerada Openbank'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 3.0,
        summary: 'Hasta 3% cashback en compras en línea',
      ),
    ),
    MexicanBankInfo(
      id: 'bineo',
      name: 'Bineo (Banorte Digital)',
      category: 'Fintech / Digital',
      aliases: ['bineo'],
      brandColorHex: 0xFF1D4ED8,
      supportsPockets: true,
      debitReward: BankRewardProfile(summary: 'Bolsillos digitales Bineo'),
    ),
    MexicanBankInfo(
      id: 'albo',
      name: 'Albo',
      category: 'Fintech / Digital',
      aliases: ['albo'],
      brandColorHex: 0xFF1E40AF,
      supportsPockets: true,
      debitReward: BankRewardProfile(summary: 'Espacios de ahorro Albo'),
    ),
    MexicanBankInfo(
      id: 'fondeadora',
      name: 'Fondeadora',
      category: 'Fintech / Digital',
      aliases: ['fondeadora'],
      brandColorHex: 0xFF111827,
      debitReward: BankRewardProfile(summary: 'Cuenta digital Fondeadora'),
    ),
    MexicanBankInfo(
      id: 'cuenca',
      name: 'Cuenca',
      category: 'Fintech / Digital',
      aliases: ['cuenca'],
      brandColorHex: 0xFF0369A1,
      debitReward: BankRewardProfile(summary: 'Cuenta digital Cuenca'),
    ),

    // --- BANCOS TRADICIONALES EN MÉXICO ---
    MexicanBankInfo(
      id: 'bbva',
      name: 'BBVA México',
      category: 'Banco tradicional',
      aliases: ['bbva', 'bancomer', 'puntos bbva'],
      brandColorHex: 0xFF1D4ED8,
      supportsPockets: true,
      debitReward: BankRewardProfile(
        summary: 'Sin puntos base (Apartados BBVA)',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 9.0,
        summary: 'Puntos BBVA (9% Azul, 11% Oro, 15% Platinum)',
      ),
    ),
    MexicanBankInfo(
      id: 'banamex',
      name: 'Banamex (Citibanamex)',
      category: 'Banco tradicional',
      aliases: [
        'banamex',
        'citibanamex',
        'citi',
        'puntos premia',
        'costco banamex',
        'joy',
      ],
      brandColorHex: 0xFF0369A1,
      debitReward: BankRewardProfile(summary: 'Sin recompensas base en débito'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 5.0,
        summary: 'Puntos Premia / ThankYou (o 2%–3% en Costco)',
      ),
    ),
    MexicanBankInfo(
      id: 'santander',
      name: 'Santander México',
      category: 'Banco tradicional',
      aliases: [
        'santander',
        'likeu',
        'like u',
        'cashback baby',
        'fiesta rewards',
      ],
      brandColorHex: 0xFFB91C1C,
      debitReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 0.0,
        tiers: [
          CashbackTier(
            label: 'Farmacias (Cashback Baby)',
            rate: 3.0,
            keywords: [
              'farmacia',
              'del ahorro',
              'guadalajara',
              'san pablo',
              'salud',
            ],
          ),
          CashbackTier(
            label: 'Restaurantes y Entretenimiento',
            rate: 2.0,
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
            rate: 1.0,
            keywords: ['gasolina', 'pemex', 'bp', 'mobil', 'shell'],
          ),
        ],
        summary: 'LikeU Débito: 1% gas, 2% rest/entret, 3% farmacias',
      ),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 0.0,
        tiers: CashbackPresets.santanderLikeU,
        summary: 'LikeU Crédito: 4% gas, 5% rest/entret, 6% farmacias',
      ),
    ),
    MexicanBankInfo(
      id: 'hsbc',
      name: 'HSBC México',
      category: 'Banco tradicional',
      aliases: ['hsbc', '2now', 'hsbc 2now', 'hsbc zero', 'hsbc viva'],
      brandColorHex: 0xFFDC2626,
      debitReward: BankRewardProfile(summary: 'Sin recompensas base en débito'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 2.0,
        tiers: CashbackPresets.hsbc2Now,
        summary: 'HSBC 2Now: 2% cashback en todas las compras',
      ),
    ),
    MexicanBankInfo(
      id: 'banorte',
      name: 'Banorte',
      category: 'Banco tradicional',
      aliases: ['banorte', 'one up', 'recompensa total'],
      brandColorHex: 0xFFDC2626,
      debitReward: BankRewardProfile(summary: 'Sin recompensas base en débito'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Recompensa Total Banorte (puntos por compra)',
      ),
    ),
    MexicanBankInfo(
      id: 'scotiabank',
      name: 'Scotiabank',
      category: 'Banco tradicional',
      aliases: ['scotiabank', 'scotia', 'scotia puntos'],
      brandColorHex: 0xFFB91C1C,
      debitReward: BankRewardProfile(summary: 'Sin recompensas base en débito'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'ScotiaPuntos / Travel',
      ),
    ),
    MexicanBankInfo(
      id: 'banregio',
      name: 'Banregio',
      category: 'Banco tradicional',
      aliases: ['banregio', 'tarjeta mas', 'banregio platinum'],
      brandColorHex: 0xFFEA580C,
      debitReward: BankRewardProfile(summary: 'Sin recompensas base en débito'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Todas las compras (Banregio)',
            rate: 1.25,
            keywords: ['general'],
          ),
        ],
        summary: '1%–2% cashback según tarjeta Banregio',
      ),
    ),
    MexicanBankInfo(
      id: 'inbursa',
      name: 'Inbursa',
      category: 'Banco tradicional',
      aliases: ['inbursa', 'ct', 'walmart inbursa', 'sams inbursa'],
      brandColorHex: 0xFF1E3A8A,
      debitReward: BankRewardProfile(summary: 'Cuenta CT / Inbursa'),
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        tiers: [
          CashbackTier(
            label: 'Walmart / Sam\'s / Bodega',
            rate: 3.0,
            keywords: ['walmart', 'sams', 'bodega aurrera'],
          ),
        ],
        summary: 'Puntos Inbursa o 3% en Walmart/Sam\'s',
      ),
    ),
    MexicanBankInfo(
      id: 'azteca',
      name: 'Banco Azteca',
      category: 'Banco tradicional',
      aliases: ['azteca', 'banco azteca', 'guardadito', 'oro azteca'],
      brandColorHex: 0xFF15803D,
      supportsPockets: true,
      debitReward: BankRewardProfile(summary: 'Guardadito / Alcancía'),
      creditReward: BankRewardProfile(summary: 'Tarjeta Oro / Azteca'),
    ),
    MexicanBankInfo(
      id: 'bancoppel',
      name: 'BanCoppel',
      category: 'Banco tradicional',
      aliases: ['bancoppel', 'coppel'],
      brandColorHex: 0xFF1D4ED8,
      debitReward: BankRewardProfile(summary: 'Cuenta Efectiva BanCoppel'),
      creditReward: BankRewardProfile(summary: 'Sin anualidad BanCoppel'),
    ),
    MexicanBankInfo(
      id: 'afirme',
      name: 'Afirme',
      category: 'Banco tradicional',
      aliases: ['afirme', 'banca afirme'],
      brandColorHex: 0xFF047857,
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Bonus Afirme',
      ),
    ),
    MexicanBankInfo(
      id: 'banbajio',
      name: 'BanBajío',
      category: 'Banco tradicional',
      aliases: ['banbajio', 'banco del bajio', 'bajio'],
      brandColorHex: 0xFF6D28D9,
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        summary: 'Cashback BanBajío',
      ),
    ),
    MexicanBankInfo(
      id: 'banjercito',
      name: 'Banjercito',
      category: 'Banco tradicional',
      aliases: ['banjercito'],
      brandColorHex: 0xFF065F46,
    ),
    MexicanBankInfo(
      id: 'mifel',
      name: 'Banca Mifel',
      category: 'Banco tradicional',
      aliases: ['mifel', 'banca mifel'],
      brandColorHex: 0xFF1E40AF,
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Puntos Mifel',
      ),
    ),
    MexicanBankInfo(
      id: 'multiva',
      name: 'Banco Multiva',
      category: 'Banco tradicional',
      aliases: ['multiva'],
      brandColorHex: 0xFF374151,
    ),
    MexicanBankInfo(
      id: 'bxmas',
      name: 'Banco Ve por Más (Bx+)',
      category: 'Banco tradicional',
      aliases: ['bx+', 've por mas', 've por más'],
      brandColorHex: 0xFF0F766E,
    ),
    MexicanBankInfo(
      id: 'amex',
      name: 'American Express',
      category: 'Banco tradicional',
      aliases: [
        'amex',
        'american express',
        'membership rewards',
        'gold elite',
        'platinum',
      ],
      brandColorHex: 0xFF0284C7,
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Membership Rewards (1–3 pts por USD)',
      ),
    ),
    MexicanBankInfo(
      id: 'invex',
      name: 'INVEX (Volaris / Now)',
      category: 'Banco tradicional',
      aliases: ['invex', 'volaris', 'invex volaris', 'now bank'],
      brandColorHex: 0xFF7C3AED,
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        summary: '1%–2% en Monedero Volaris',
      ),
    ),

    // --- SOFIPOS / INVERSIÓN / AHORRO EN MÉXICO ---
    MexicanBankInfo(
      id: 'cetesdirecto',
      name: 'Cetesdirecto',
      category: 'SOFIPO / Inversión',
      aliases: ['cetes', 'cetesdirecto', 'bonddia', 'udibonos'],
      brandColorHex: 0xFF059669,
      supportsPockets: true,
      typicalSavingsRate: 10.0,
    ),
    MexicanBankInfo(
      id: 'gbm',
      name: 'GBM+ (Smart Cash)',
      category: 'SOFIPO / Inversión',
      aliases: ['gbm', 'gbm+', 'smart cash'],
      brandColorHex: 0xFF111827,
      supportsPockets: true,
      typicalSavingsRate: 9.0,
    ),
    MexicanBankInfo(
      id: 'finsus',
      name: 'Finsus',
      category: 'SOFIPO / Inversión',
      aliases: ['finsus', 'financiera sustentable'],
      brandColorHex: 0xFF1D4ED8,
      supportsPockets: true,
      typicalSavingsRate: 12.0,
    ),
    MexicanBankInfo(
      id: 'kubo',
      name: 'Kubo Financiero',
      category: 'SOFIPO / Inversión',
      aliases: ['kubo', 'kubo financiero'],
      brandColorHex: 0xFF0EA5E9,
      supportsPockets: true,
      typicalSavingsRate: 11.5,
    ),
    MexicanBankInfo(
      id: 'supertasas',
      name: 'SuperTasas',
      category: 'SOFIPO / Inversión',
      aliases: ['supertasas', 'super tasas', 'crediclub'],
      brandColorHex: 0xFF16A34A,
      supportsPockets: true,
      typicalSavingsRate: 11.5,
    ),
    MexicanBankInfo(
      id: 'dinn',
      name: 'DINN (Actinver)',
      category: 'SOFIPO / Inversión',
      aliases: ['dinn', 'actinver'],
      brandColorHex: 0xFF2563EB,
      supportsPockets: true,
      typicalSavingsRate: 9.5,
    ),

    // --- CRÉDITO / DEPARTAMENTALES ---
    MexicanBankInfo(
      id: 'vexi',
      name: 'Vexi (Amex / Carnet)',
      category: 'Crédito / Departamental',
      aliases: ['vexi', 'vexi amex'],
      brandColorHex: 0xFF4F46E5,
      creditReward: BankRewardProfile(
        rewardType: RewardType.cashback,
        baseRate: 1.0,
        summary: '1%–2% cashback según nivel Vexi',
      ),
    ),
    MexicanBankInfo(
      id: 'kueski',
      name: 'Kueski / Kueski Pay',
      category: 'Crédito / Departamental',
      aliases: ['kueski', 'kueski pay'],
      brandColorHex: 0xFF0284C7,
    ),
    MexicanBankInfo(
      id: 'liverpool',
      name: 'Liverpool / Suburbia',
      category: 'Crédito / Departamental',
      aliases: ['liverpool', 'suburbia', 'visa liverpool'],
      brandColorHex: 0xFFBE185D,
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Puntos Rosas / Monedero Electrónico',
      ),
    ),
    MexicanBankInfo(
      id: 'palacio',
      name: 'El Palacio de Hierro',
      category: 'Crédito / Departamental',
      aliases: ['palacio de hierro', 'palacio'],
      brandColorHex: 0xFFB45309,
      creditReward: BankRewardProfile(
        rewardType: RewardType.points,
        baseRate: 1.0,
        summary: 'Puntos Palacio',
      ),
    ),
  ];

  /// Looks up a bank in the Mexican catalog by exact name, id, or alias match.
  static MexicanBankInfo? findByName(String raw) {
    final q = raw.toLowerCase().trim();
    if (q.isEmpty) return null;
    for (final b in banks) {
      if (b.id == q || b.name.toLowerCase() == q) return b;
    }
    bool aliasMatches(String alias) {
      if (alias.length <= 3) {
        return RegExp(
          r'(?:^|[^a-záéíóúüñ0-9])' +
              RegExp.escape(alias) +
              r'(?:$|[^a-záéíóúüñ0-9])',
        ).hasMatch(q);
      }
      return q.contains(alias);
    }

    for (final b in banks) {
      final nameLow = b.name.toLowerCase();
      if (aliasMatches(nameLow) || b.aliases.any(aliasMatches)) {
        return b;
      }
    }
    return null;
  }

  /// Searches the catalog by query across name, category, and aliases.
  static List<MexicanBankInfo> search(String query) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return banks;
    return banks.where((b) {
      return b.name.toLowerCase().contains(q) ||
          b.category.toLowerCase().contains(q) ||
          b.aliases.any((a) => a.contains(q));
    }).toList();
  }
}
