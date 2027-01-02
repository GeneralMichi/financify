import 'package:material_ui/material_ui.dart';

import '../data/mexican_bank_catalog.dart';

/// Vector/typographic bank emblem that adapts cleanly to both Light & Dark modes
/// and looks crisp on top of colored AccountCardWidget gradients.
class BankEmblem extends StatelessWidget {
  final String institution;
  final String? fallbackName;
  final double size;
  final bool onCard;

  const BankEmblem({
    super.key,
    required this.institution,
    this.fallbackName,
    this.size = 38,
    this.onCard = false,
  });

  @override
  Widget build(BuildContext context) {
    final query = institution.trim().isNotEmpty
        ? institution.trim()
        : (fallbackName ?? '').trim();
    final bank =
        MexicanBankCatalog.findByName(query) ??
        (fallbackName != null
            ? MexicanBankCatalog.findByName(fallbackName!)
            : null);

    final id = bank?.id ?? query.toLowerCase();
    final brandColor = bank != null
        ? Color(bank.brandColorHex)
        : const Color(0xFF4F6FEF);

    final bgColor = onCard ? Colors.white.withValues(alpha: 0.18) : brandColor;
    final fgColor = Colors.white;
    final borderColor = onCard
        ? Colors.white.withValues(alpha: 0.30)
        : brandColor.withValues(alpha: 0.22);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: borderColor, width: 1),
      ),
      alignment: Alignment.center,
      child: _buildGlyph(id, query, fgColor, size),
    );
  }

  Widget _buildGlyph(String id, String rawName, Color fg, double s) {
    if (id.contains('hsbc')) {
      return CustomPaint(
        size: Size(s * 0.62, s * 0.42),
        painter: _HsbcHexPainter(color: fg),
      );
    }
    if (id.contains('santander')) {
      return CustomPaint(
        size: Size(s * 0.56, s * 0.56),
        painter: _SantanderFlamePainter(color: fg),
      );
    }
    if (id.contains('didi')) {
      return CustomPaint(
        size: Size(s * 0.54, s * 0.54),
        painter: _DidiMarkPainter(color: fg),
      );
    }

    final (label, fontSizeFactor, letterSpacing, isItalic) = switch (id) {
      'revolut' => ('R', 0.54, -0.5, false),
      'nu' => ('nu', 0.44, -0.8, false),
      'plata' => ('P', 0.52, 0.0, true),
      'rappicard' => ('Rappi', 0.24, -0.3, true),
      'bbva' => ('BBVA', 0.25, 0.2, false),
      'banamex' => ('bnx', 0.31, -0.4, false),
      'banorte' => ('B', 0.50, 0.0, false),
      'hey_banco' || 'heybanco' => ('hey', 0.33, -0.4, false),
      'mercado_pago' || 'mercadopago' => ('MP', 0.36, -0.3, false),
      'amex' => ('AMEX', 0.23, 0.3, false),
      'klar' => ('K', 0.52, 0.0, false),
      'stori' => ('S', 0.52, 0.0, false),
      'uala' => ('ualá', 0.28, -0.4, false),
      'openbank' => ('open', 0.26, -0.3, false),
      'spin' => ('spin', 0.28, -0.3, false),
      'cetesdirecto' => ('CETES', 0.20, 0.1, false),
      'scotiabank' => ('S', 0.50, 0.0, false),
      'inbursa' => ('INB', 0.28, 0.0, false),
      'banco_azteca' => ('BAZ', 0.28, 0.1, false),
      'bancoppel' => ('BC', 0.36, 0.0, false),
      'banregio' => ('br', 0.40, -0.4, false),
      'finsus' => ('FIN', 0.28, 0.1, false),
      'gbm' => ('GBM', 0.27, 0.1, false),
      'bineo' => ('b.', 0.44, -0.5, false),
      'vexi' => ('V', 0.50, 0.0, false),
      _ => (_initials(rawName), 0.38, 0.0, false),
    };

    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(
        color: fg,
        fontSize: s * fontSizeFactor,
        fontWeight: FontWeight.w900,
        fontStyle: isItalic ? FontStyle.italic : FontStyle.normal,
        letterSpacing: letterSpacing,
        height: 1.0,
      ),
    );
  }

  static String _initials(String raw) {
    final parts = raw
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'B';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length.clamp(1, 2))
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }
}

class _HsbcHexPainter extends CustomPainter {
  final Color color;
  const _HsbcHexPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final w = size.width;
    final h = size.height;
    final midY = h / 2;
    final leftTri = Path()
      ..moveTo(0, midY)
      ..lineTo(w * 0.28, 0)
      ..lineTo(w * 0.28, h)
      ..close();
    final rightTri = Path()
      ..moveTo(w, midY)
      ..lineTo(w * 0.72, 0)
      ..lineTo(w * 0.72, h)
      ..close();
    final topTri = Path()
      ..moveTo(w * 0.28, 0)
      ..lineTo(w * 0.72, 0)
      ..lineTo(w * 0.5, midY * 0.85)
      ..close();
    final bottomTri = Path()
      ..moveTo(w * 0.28, h)
      ..lineTo(w * 0.72, h)
      ..lineTo(w * 0.5, h - midY * 0.85)
      ..close();
    canvas.drawPath(leftTri, paint);
    canvas.drawPath(rightTri, paint);
    canvas.drawPath(topTri, paint);
    canvas.drawPath(bottomTri, paint);
  }

  @override
  bool shouldRepaint(covariant _HsbcHexPainter old) => old.color != color;
}

class _SantanderFlamePainter extends CustomPainter {
  final Color color;
  const _SantanderFlamePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.12
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;
    // Three rising flame strokes
    for (final dx in [-0.22, 0.0, 0.22]) {
      final cx = w * (0.5 + dx);
      final p = Path()
        ..moveTo(cx, h * 0.82)
        ..quadraticBezierTo(cx - w * 0.08, h * 0.5, cx + w * 0.04, h * 0.18);
      canvas.drawPath(p, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SantanderFlamePainter old) =>
      old.color != color;
}

class _DidiMarkPainter extends CustomPainter {
  final Color color;
  const _DidiMarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.18
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.18, h * 0.24)
      ..lineTo(w * 0.18, h * 0.54)
      ..arcToPoint(
        Offset(w * 0.82, h * 0.54),
        radius: Radius.circular(w * 0.32),
        clockwise: false,
      )
      ..lineTo(w * 0.82, h * 0.36)
      ..lineTo(w * 0.44, h * 0.36);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _DidiMarkPainter old) => old.color != color;
}
