class ZenfiScanResult {
  final int? score;
  final double? utilizationPct;
  final double? onTimePct;
  final int? inquiries;
  final DateTime? nextUpdateDate;

  const ZenfiScanResult({
    this.score,
    this.utilizationPct,
    this.onTimePct,
    this.inquiries,
    this.nextUpdateDate,
  });
}

/// 100% local OCR parser for Zenfi & Buró de Crédito screenshots / reports.
class ZenfiParser {
  static const Map<String, int> _months = {
    'ene': 1,
    'enero': 1,
    'feb': 2,
    'febrero': 2,
    'mar': 3,
    'marzo': 3,
    'abr': 4,
    'abril': 4,
    'may': 5,
    'mayo': 5,
    'jun': 6,
    'junio': 6,
    'jul': 7,
    'julio': 7,
    'ago': 8,
    'agosto': 8,
    'sep': 9,
    'sept': 9,
    'septiembre': 9,
    'oct': 10,
    'octubre': 10,
    'nov': 11,
    'noviembre': 11,
    'dic': 12,
    'diciembre': 12,
  };

  static ZenfiScanResult parseOcrText(String rawText, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final text = rawText.replaceAll('\r\n', '\n');

    // 1. Score (300..850) near "score", "calificación", "puntos", "buró", or standalone big 3-digit
    int? score;
    final labeledScore = RegExp(
      r'(?:score|calificaci[oó]n|puntaje|tu\s+score|mi\s+score|bur[oó])[\s\S]{0,30}?\b([3-8]\d{2})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (labeledScore != null) {
      final v = int.tryParse(labeledScore.group(1)!);
      if (v != null && v >= 300 && v <= 850) score = v;
    }
    if (score == null) {
      final ptsMatch = RegExp(
        r'\b([3-8]\d{2})\s*(?:pts|puntos|/\s*850)\b',
        caseSensitive: false,
      ).firstMatch(text);
      if (ptsMatch != null) {
        final v = int.tryParse(ptsMatch.group(1)!);
        if (v != null && v >= 300 && v <= 850) score = v;
      }
    }
    if (score == null) {
      for (final line in text.split('\n')) {
        final m = RegExp(r'^\s*([3-8]\d{2})\s*$').firstMatch(line);
        if (m != null) {
          final v = int.tryParse(m.group(1)!);
          if (v != null && v >= 400 && v <= 850) {
            score = v;
            break;
          }
        }
      }
    }

    // 2. Utilization %
    double? utilizationPct;
    final utilMatch = RegExp(
      r'(?:uso\s+de\s+cr[eé]dito|utilizaci[oó]n|uso\s+de\s+tus\s+cr[eé]ditos)[\s\S]{0,35}?(\d{1,3}(?:[.,]\d{1,2})?)\s*%',
      caseSensitive: false,
    ).firstMatch(text);
    if (utilMatch != null) {
      final parsed = double.tryParse(utilMatch.group(1)!.replaceAll(',', '.'));
      if (parsed != null) {
        utilizationPct = parsed.clamp(0.0, 100.0).toDouble();
      }
    }

    // 3. On-time payments %
    double? onTimePct;
    final onTimeMatch = RegExp(
      r'(?:puntualidad|pagos\s+a\s+tiempo)[\s\S]{0,35}?(\d{1,3}(?:[.,]\d{1,2})?)\s*%',
      caseSensitive: false,
    ).firstMatch(text);
    if (onTimeMatch != null) {
      final parsed = double.tryParse(
        onTimeMatch.group(1)!.replaceAll(',', '.'),
      );
      if (parsed != null) {
        onTimePct = parsed.clamp(0.0, 100.0).toDouble();
      }
    }

    // 4. Inquiries (consultas)
    int? inquiries;
    final inqMatch = RegExp(
      r'consultas?[\s\S]{0,25}?\b(\d{1,2})\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (inqMatch != null) {
      inquiries = int.tryParse(inqMatch.group(1)!);
    }

    // 5. Next update date:
    //    - "Próxima actualización: 15 de feb" / "Se actualiza el 15 feb 2027"
    //    - "Se actualiza en 12 días" / "Actualización en 8 días"
    DateTime? nextUpdateDate;
    final inDaysMatch = RegExp(
      r'(?:actualiza\w*|pr[oó]xima\s+actualizaci[oó]n)[\s\S]{0,25}?en\s+(\d{1,2})\s+d[ií]as?',
      caseSensitive: false,
    ).firstMatch(text);
    if (inDaysMatch != null) {
      final days = int.tryParse(inDaysMatch.group(1)!);
      if (days != null && days >= 0 && days <= 90) {
        final d = ref.add(Duration(days: days));
        nextUpdateDate = DateTime(d.year, d.month, d.day);
      }
    }
    if (nextUpdateDate == null) {
      final dateMatch = RegExp(
        r'(?:pr[oó]xima\s+actualizaci[oó]n|se\s+actualiza\s+el|actualiza\s+el)[\s:=|]*(\d{1,2})\s*(?:de\s+|/|-|\s+)([a-zA-Z]{3,10}|\d{1,2})(?:\s*(?:de\s+|/|-|\s+)(20\d{2}))?',
        caseSensitive: false,
      ).firstMatch(text);
      if (dateMatch != null) {
        final day = int.tryParse(dateMatch.group(1)!);
        final rawM = dateMatch.group(2)!.toLowerCase();
        final month = _months[rawM] ?? int.tryParse(rawM);
        final hasExplicitYear = dateMatch.group(3) != null;
        final year = hasExplicitYear
            ? int.tryParse(dateMatch.group(3)!)
            : ref.year;
        if (day != null &&
            month != null &&
            year != null &&
            month >= 1 &&
            month <= 12 &&
            day >= 1 &&
            day <= 31) {
          final maxDay = DateTime(year, month + 1, 0).day;
          if (day <= maxDay) {
            var cand = DateTime(year, month, day);
            if (!hasExplicitYear &&
                cand.isBefore(DateTime(ref.year, ref.month, ref.day))) {
              final nextYearMax = DateTime(year + 1, month + 1, 0).day;
              cand = DateTime(year + 1, month, day.clamp(1, nextYearMax));
            }
            nextUpdateDate = cand;
          }
        }
      }
    }

    return ZenfiScanResult(
      score: score,
      utilizationPct: utilizationPct,
      onTimePct: onTimePct,
      inquiries: inquiries,
      nextUpdateDate: nextUpdateDate,
    );
  }
}
