import '../models/account.dart';

class RewardsScreenshotResult {
  final List<CashbackTier> tiers;
  final double? accumulatedRewards;
  final RewardType? detectedRewardType;

  const RewardsScreenshotResult({
    this.tiers = const [],
    this.accumulatedRewards,
    this.detectedRewardType,
  });

  bool get hasAnything => tiers.isNotEmpty || accumulatedRewards != null;
}

/// 100% local OCR parser for credit/debit card cashback & rewards screenshots
/// (Plata Card, DiDi Card, RappiCard, Santander LikeU, HSBC 2Now, BBVA, Revolut, etc.).
class CashbackScreenshotParser {
  static const Map<String, ({String labelEs, List<String> keywords})>
  _categoryDict = {
    'clothing': (
      labelEs: 'Ropa',
      keywords: [
        'ropa',
        'clothing',
        'zara',
        'h&m',
        'pull&bear',
        'bershka',
        'shein',
        'liverpool',
        'palacio',
        'nike',
        'adidas',
      ],
    ),
    'ropa': (
      labelEs: 'Ropa',
      keywords: ['ropa', 'clothing', 'zara', 'h&m', 'shein', 'liverpool'],
    ),
    'entertainment': (
      labelEs: 'Entretenimiento',
      keywords: [
        'entretenimiento',
        'entertainment',
        'cine',
        'cinepolis',
        'cinemex',
        'ticketmaster',
        'steam',
        'xbox',
        'playstation',
        'nintendo',
        'riot',
      ],
    ),
    'entretenimiento': (
      labelEs: 'Entretenimiento',
      keywords: [
        'entretenimiento',
        'entertainment',
        'cine',
        'cinepolis',
        'cinemex',
        'ticketmaster',
        'videojuegos',
      ],
    ),
    'music': (
      labelEs: 'Música',
      keywords: [
        'musica',
        'música',
        'music',
        'spotify',
        'apple music',
        'youtube music',
        'deezer',
        'tidal',
      ],
    ),
    'música': (
      labelEs: 'Música',
      keywords: ['musica', 'música', 'music', 'spotify', 'apple music'],
    ),
    'musica': (
      labelEs: 'Música',
      keywords: ['musica', 'música', 'music', 'spotify', 'apple music'],
    ),
    'transportation': (
      labelEs: 'Transporte',
      keywords: [
        'transporte',
        'transportation',
        'uber',
        'didi',
        'cabify',
        'metro',
        'metrobus',
        'ado',
        'casetas',
        'estacionamiento',
      ],
    ),
    'transporte': (
      labelEs: 'Transporte',
      keywords: ['transporte', 'transportation', 'uber', 'didi', 'cabify'],
    ),
    'restaurants': (
      labelEs: 'Restaurantes',
      keywords: [
        'restaurantes',
        'restaurants',
        'alimentos',
        'comida',
        'taqueria',
        'starbucks',
        'cafeteria',
        'mcdonalds',
        'uber eats',
        'rappi',
      ],
    ),
    'restaurantes': (
      labelEs: 'Restaurantes',
      keywords: ['restaurantes', 'alimentos', 'comida', 'starbucks', 'cafe'],
    ),
    'dining': (
      labelEs: 'Restaurantes',
      keywords: ['restaurantes', 'alimentos', 'comida', 'dining'],
    ),
    'food': (
      labelEs: 'Alimentos',
      keywords: ['alimentos', 'comida', 'food', 'restaurantes'],
    ),
    'groceries': (
      labelEs: 'Supermercados',
      keywords: [
        'supermercado',
        'supermercados',
        'groceries',
        'walmart',
        'soriana',
        'chedraui',
        'heb',
        'costco',
        'sams',
        'la comer',
      ],
    ),
    'supermercados': (
      labelEs: 'Supermercados',
      keywords: [
        'supermercado',
        'walmart',
        'soriana',
        'chedraui',
        'heb',
        'costco',
      ],
    ),
    'supermercado': (
      labelEs: 'Supermercados',
      keywords: [
        'supermercado',
        'walmart',
        'soriana',
        'chedraui',
        'heb',
        'costco',
      ],
    ),
    'gas': (
      labelEs: 'Gasolina',
      keywords: [
        'gasolina',
        'gasolineras',
        'gas',
        'pemex',
        'bp',
        'mobil',
        'shell',
        'o500',
      ],
    ),
    'gasolina': (
      labelEs: 'Gasolina',
      keywords: ['gasolina', 'gasolineras', 'pemex', 'bp', 'mobil', 'shell'],
    ),
    'gasolineras': (
      labelEs: 'Gasolina',
      keywords: ['gasolina', 'gasolineras', 'pemex', 'bp', 'mobil', 'shell'],
    ),
    'pharmacy': (
      labelEs: 'Farmacias',
      keywords: [
        'farmacia',
        'farmacias',
        'salud',
        'del ahorro',
        'guadalajara',
        'benavides',
        'san pablo',
        'similares',
      ],
    ),
    'farmacias': (
      labelEs: 'Farmacias',
      keywords: [
        'farmacia',
        'farmacias',
        'salud',
        'del ahorro',
        'guadalajara',
        'san pablo',
      ],
    ),
    'health': (
      labelEs: 'Salud',
      keywords: [
        'salud',
        'health',
        'farmacia',
        'hospital',
        'doctor',
        'clinica',
      ],
    ),
    'salud': (
      labelEs: 'Salud',
      keywords: ['salud', 'farmacia', 'hospital', 'doctor', 'clinica'],
    ),
    'beauty': (
      labelEs: 'Belleza',
      keywords: [
        'belleza',
        'beauty',
        'sephora',
        'sally',
        'estetica',
        'barberia',
      ],
    ),
    'belleza': (
      labelEs: 'Belleza',
      keywords: ['belleza', 'sephora', 'estetica', 'barberia'],
    ),
    'sports': (
      labelEs: 'Deportes',
      keywords: [
        'deportes',
        'sports',
        'gym',
        'smartfit',
        'innovasport',
        'decathlon',
      ],
    ),
    'deportes': (
      labelEs: 'Deportes',
      keywords: ['deportes', 'gym', 'smartfit', 'innovasport', 'decathlon'],
    ),
    'pets': (
      labelEs: 'Mascotas',
      keywords: ['mascotas', 'pets', 'petco', 'veterinaria'],
    ),
    'mascotas': (
      labelEs: 'Mascotas',
      keywords: ['mascotas', 'petco', 'veterinaria'],
    ),
    'travel': (
      labelEs: 'Viajes',
      keywords: [
        'viajes',
        'travel',
        'aeromexico',
        'volaris',
        'viva',
        'airbnb',
        'hotel',
        'booking',
      ],
    ),
    'viajes': (
      labelEs: 'Viajes',
      keywords: ['viajes', 'aeromexico', 'volaris', 'viva', 'airbnb', 'hotel'],
    ),
    'telecom': (
      labelEs: 'Telefonía e Internet',
      keywords: [
        'telefonia',
        'internet',
        'telcel',
        'at&t',
        'telmex',
        'izzi',
        'totalplay',
      ],
    ),
    'telefonía': (
      labelEs: 'Telefonía e Internet',
      keywords: [
        'telefonia',
        'internet',
        'telcel',
        'at&t',
        'telmex',
        'izzi',
        'totalplay',
      ],
    ),
    'telefonia': (
      labelEs: 'Telefonía e Internet',
      keywords: [
        'telefonia',
        'internet',
        'telcel',
        'at&t',
        'telmex',
        'izzi',
        'totalplay',
      ],
    ),
    'internet': (
      labelEs: 'Telefonía e Internet',
      keywords: [
        'telefonia',
        'internet',
        'telcel',
        'at&t',
        'telmex',
        'izzi',
        'totalplay',
      ],
    ),
    'electronics': (
      labelEs: 'Electrónica',
      keywords: [
        'electronica',
        'electronics',
        'apple',
        'samsung',
        'best buy',
        'amazon',
        'mercado libre',
      ],
    ),
    'electrónica': (
      labelEs: 'Electrónica',
      keywords: ['electronica', 'apple', 'samsung', 'amazon', 'mercado libre'],
    ),
    'books': (
      labelEs: 'Libros / Educación',
      keywords: ['libros', 'books', 'gandhi', 'porrua', 'educacion', 'udemy'],
    ),
    'home': (
      labelEs: 'Hogar',
      keywords: ['hogar', 'home', 'home depot', 'ikea', 'sodimac'],
    ),
    'hogar': (
      labelEs: 'Hogar',
      keywords: ['hogar', 'home depot', 'ikea', 'sodimac'],
    ),
    'streaming': (
      labelEs: 'Streaming / Suscripciones',
      keywords: [
        'streaming',
        'suscripciones',
        'netflix',
        'disney',
        'hbo',
        'prime',
        'spotify',
      ],
    ),
    'delivery': (
      labelEs: 'Delivery',
      keywords: ['delivery', 'rappi', 'uber eats', 'didi food'],
    ),
  };

  static final RegExp _noiseLine = RegExp(
    r'^(?:selected\s+categories|categor[ií]as\s+(?:elegidas|seleccionadas)|cashback|recompensas|mis\s+categor[ií]as|beneficios|continuar|guardar|confirmar|listo|editar|cambiar|ver\s+m[aá]s|\?|\d{1,2}:\d{2}|january|february|march|april|may|june|july|august|september|october|november|december|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre)$',
    caseSensitive: false,
  );

  static CashbackTier _buildTier(String rawLabel, double rate) {
    final cleaned = rawLabel
        .replaceAll(RegExp(r'[•·|?>]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final low = cleaned.toLowerCase();

    for (final entry in _categoryDict.entries) {
      if (low == entry.key || low.contains(entry.key)) {
        return CashbackTier(
          label: entry.value.labelEs,
          rate: rate,
          keywords: entry.value.keywords,
        );
      }
    }
    return CashbackTier(label: cleaned, rate: rate, keywords: [low]);
  }

  /// Parses OCR text from any bank cashback / categories screenshot into [CashbackTier] rules.
  static List<CashbackTier> parseOcrText(String rawText) {
    final lines = rawText
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final result = <CashbackTier>[];
    final seenLabels = <String>{};

    void addUnique(CashbackTier tier) {
      final key = '${tier.label.toLowerCase()}_${tier.rate}';
      if (tier.label.length < 2 || tier.rate <= 0 || tier.rate > 50) return;
      if (seenLabels.add(key)) {
        result.add(tier);
      }
    }

    double? activeSectionRate;

    for (final rawLine in lines) {
      // Remove trailing isolated "?" icon artifacts from Plata Card UI
      final line = rawLine.replaceAll(RegExp(r'\s*[|]?\s*\?\s*$'), '').trim();
      if (line.isEmpty || _noiseLine.hasMatch(line)) continue;

      // 1. Section header like "5% On all cards", "5% en todas tus tarjetas", "6% Aliados"
      final sectionHeader = RegExp(
        r'^(\d{1,2}(?:\.\d{1,2})?)\s*%\s+(?:on\s+all\s+cards|en\s+todas\s+tus\s+tarjetas|en\s+todas\s+las\s+tarjetas|en\s+estas\s+categor[ií]as|categor[ií]as\s+elegidas|para\s+este\s+mes|de\s+cashback)',
        caseSensitive: false,
      ).firstMatch(line);
      if (sectionHeader != null) {
        activeSectionRate = double.tryParse(sectionHeader.group(1)!);
        continue;
      }

      // 2. Standalone rate line like "5%" or "6% cashback"
      final standaloneRate = RegExp(
        r'^(\d{1,2}(?:\.\d{1,2})?)\s*%(?:\s*cashback)?$',
        caseSensitive: false,
      ).firstMatch(line);
      if (standaloneRate != null) {
        activeSectionRate = double.tryParse(standaloneRate.group(1)!);
        continue;
      }

      // 3. Inline "5% Restaurantes" or "6% Telefonía e internet"
      final inlinePrefix = RegExp(
        r'^(\d{1,2}(?:\.\d{1,2})?)\s*%\s*(?:en\s+|de\s+|cashback\s+en\s+)?(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (inlinePrefix != null) {
        final r = double.tryParse(inlinePrefix.group(1)!);
        final lbl = inlinePrefix.group(2)!.trim();
        if (r != null &&
            r > 0 &&
            r <= 50 &&
            lbl.length >= 2 &&
            !_noiseLine.hasMatch(lbl)) {
          addUnique(_buildTier(lbl, r));
          continue;
        }
      }

      // 4. Inline suffix "Restaurantes 5%" or "Gasolineras | 4%"
      final inlineSuffix = RegExp(
        r'^([A-Za-zÁÉÍÓÚÑáéíóúñ&/\s]{2,40})[\s|:•-]+(\d{1,2}(?:\.\d{1,2})?)\s*%$',
        caseSensitive: false,
      ).firstMatch(line);
      if (inlineSuffix != null) {
        final lbl = inlineSuffix.group(1)!.trim();
        final r = double.tryParse(inlineSuffix.group(2)!);
        if (r != null && r > 0 && r <= 50 && !_noiseLine.hasMatch(lbl)) {
          addUnique(_buildTier(lbl, r));
          continue;
        }
      }

      // 5. Category item belonging to an active section header (e.g. Plata Card "5% On all cards" -> Clothing, Entertainment, Music, Transportation)
      if (activeSectionRate != null) {
        // Ignore status bar numbers, battery, very short tokens, or long sentences
        if (line.length >= 3 &&
            line.length <= 36 &&
            !RegExp(r'^\d').hasMatch(line) &&
            !line.contains('\$')) {
          addUnique(_buildTier(line, activeSectionRate));
        }
      }
    }

    return result;
  }

  /// Parses both category `%` tiers AND accumulated cashback ($) or points balance
  /// from any bank rewards screenshot (RappiCard, Plata, DiDi, BBVA, Banamex, Revolut, etc.).
  static RewardsScreenshotResult parseRewardsScreenshot(String rawText) {
    final tiers = parseOcrText(rawText);
    final normalized = rawText.replaceAll('\r\n', '\n');

    double? parseNum(String raw) =>
        double.tryParse(raw.replaceAll(',', '').trim());

    double? cashbackAmt;
    final cashbackPatterns = [
      RegExp(
        r'(?:tu\s+cashback|saldo\s+(?:de\s+)?cashback|cashback\s+(?:acumulado|disponible|ganado|total|actual|por\s+usar|a\s+favor|del\s+mes)|recompensas\s+disponibles)[\s:\n]{0,24}\$\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'\$\s*([0-9,]+(?:\.[0-9]{1,2})?)\s*(?:mxn)?[\s\n]{1,16}(?:en\s+|de\s+)?cashback(?:\s+(?:acumulado|disponible|ganado|total))?',
        caseSensitive: false,
      ),
      RegExp(
        r'cashback[\s:\n]{0,12}\$\s*([0-9,]+(?:\.[0-9]{1,2})?)',
        caseSensitive: false,
      ),
    ];
    for (final re in cashbackPatterns) {
      final m = re.firstMatch(normalized);
      if (m != null) {
        final v = parseNum(m.group(1)!);
        if (v != null && v >= 0 && v < 1000000) {
          cashbackAmt = v;
          break;
        }
      }
    }

    double? pointsAmt;
    final pointsPatterns = [
      RegExp(
        r'(?:rappi\s*puntos|puntos\s+(?:disponibles|acumulados|totales|bbva|premia|rappi|banorte|amex)|revpoints|membership\s+rewards)[\s:\n]{0,24}([0-9,]+(?:\.[0-9]{1,2})?)(?!\s*(?:/|por\s+cada|x\b|%))',
        caseSensitive: false,
      ),
      RegExp(
        r'([0-9,]+(?:\.[0-9]{1,2})?)\s*(?:pts|puntos(?:\s+(?:disponibles|acumulados|bbva|premia|rappi))?|rappi\s*puntos|revpoints)(?!\s*(?:/|por\s+cada))',
        caseSensitive: false,
      ),
    ];
    for (final re in pointsPatterns) {
      for (final m in re.allMatches(normalized)) {
        // Ignore rate phrases like "6 puntos / $100" or "1 punto por cada $10"
        final tail = normalized
            .substring(m.end, (m.end + 18).clamp(0, normalized.length))
            .toLowerCase();
        if (tail.contains('/ \$') ||
            tail.contains('/\$') ||
            tail.contains('por cada') ||
            tail.contains('gastados')) {
          continue;
        }
        final v = parseNum(m.group(1)!);
        if (v != null && v >= 0 && v < 10000000) {
          pointsAmt = v;
          break;
        }
      }
      if (pointsAmt != null) break;
    }

    if (cashbackAmt != null) {
      return RewardsScreenshotResult(
        tiers: tiers,
        accumulatedRewards: cashbackAmt,
        detectedRewardType: RewardType.cashback,
      );
    }
    if (pointsAmt != null) {
      return RewardsScreenshotResult(
        tiers: tiers,
        accumulatedRewards: pointsAmt,
        detectedRewardType: RewardType.points,
      );
    }
    return RewardsScreenshotResult(
      tiers: tiers,
      detectedRewardType: tiers.isNotEmpty ? RewardType.cashback : null,
    );
  }
}
