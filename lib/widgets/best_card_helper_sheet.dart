import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/account.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import 'bank_emblem.dart';

class BestCardHelperSheet extends StatefulWidget {
  const BestCardHelperSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const BestCardHelperSheet(),
    );
  }

  @override
  State<BestCardHelperSheet> createState() => _BestCardHelperSheetState();
}

class _BestCardHelperSheetState extends State<BestCardHelperSheet> {
  final _merchantCtrl = TextEditingController();
  String _selectedCategory = 'Alimentos';

  static const List<String> _baseCategories = [
    'Alimentos',
    'Supermercados',
    'Gasolina',
    'Transporte',
    'Entretenimiento',
    'Ropa',
    'Música',
    'Telefonía e internet',
    'Compras',
    'Farmacias',
    'Salud',
  ];

  @override
  void dispose() {
    _merchantCtrl.dispose();
    super.dispose();
  }

  static String _singularKey(String norm) {
    if (norm.length > 4 && norm.endsWith('es') && !norm.endsWith('iones')) {
      return norm.substring(0, norm.length - 2);
    }
    if (norm.length > 3 && norm.endsWith('s') && !norm.endsWith('is')) {
      return norm.substring(0, norm.length - 1);
    }
    return norm;
  }

  static bool _isAppSpecificPromoTier(String normLabel) {
    return normLabel.contains('didi pago') ||
        normLabel.contains('didi tiempo') ||
        normLabel.contains('tiempo aire') ||
        normLabel.contains('pago de servicios') ||
        normLabel.contains('rappitravel') ||
        normLabel.contains('aliados');
  }

  List<String> _buildCategoriesFor(List<Account> cards) {
    final result = <String>[];
    final seen = <String>{};
    void addIfNew(String raw) {
      final clean = raw.trim();
      if (clean.isEmpty) return;
      final norm = FinanceProvider.normalizeText(clean);
      if (norm.contains('general') || norm.contains('todas')) return;
      if (_isAppSpecificPromoTier(norm)) return;
      final key = _singularKey(norm);
      if (seen.add(key)) result.add(clean);
    }

    // Prioritize custom categories configured/scanned on the user's own cards
    for (final c in cards) {
      for (final t in c.rewardTiers) {
        if (t.label.length <= 28) addIfNew(t.label);
      }
    }
    for (final b in _baseCategories) {
      addIfNew(b);
    }
    return result;
  }

  List<String> _buildAppPromoTips(
    List<Account> cards,
    String selectedCategory,
  ) {
    final tips = <String>[];
    final catNorm = FinanceProvider.normalizeText(selectedCategory);

    for (final c in cards) {
      final bankNorm = FinanceProvider.normalizeText(
        '${c.institution} ${c.name}',
      );
      if (bankNorm.contains('didi')) {
        if (catNorm.contains('telef') ||
            catNorm.contains('internet') ||
            catNorm.contains('servicio') ||
            catNorm.contains('hogar')) {
          tips.add(
            'Tip ${c.name}: Pagando tiempo aire o servicios directamente desde la app de DiDi (o con tu categoría favorita activa) puedes obtener hasta 6% de cashback.',
          );
        } else if (catNorm.contains('transporte') ||
            catNorm.contains('aliment')) {
          tips.add(
            'Tip ${c.name}: En viajes DiDi y DiDi Food dentro de la app de DiDi obtienes hasta 3% de cashback.',
          );
        }
      } else if (bankNorm.contains('rappi')) {
        final rappiTier = c.rewardTiers.where((t) {
          final n = FinanceProvider.normalizeText(t.label);
          return n == 'rappi' || n.contains('en rappi');
        }).toList();
        if (catNorm.contains('aliment') || catNorm.contains('supermercad')) {
          final rate = rappiTier.isNotEmpty ? rappiTier.first.rate : 3.0;
          final pct = rate % 1 == 0 ? '${rate.toStringAsFixed(0)}%' : '$rate%';
          tips.add(
            'Tip ${c.name}: Pagando dentro de la app de Rappi recibes $pct de cashback (y 5% en RappiTravel).',
          );
        }
      } else if (bankNorm.contains('mercado pago')) {
        if (catNorm.contains('compra')) {
          tips.add(
            'Tip ${c.name}: Con suscripción Meli+ recibes 2% de cashback en compras dentro de Mercado Libre.',
          );
        }
      } else if (bankNorm.contains('costco')) {
        if (catNorm.contains('supermercad') ||
            catNorm.contains('mayoreo') ||
            catNorm.contains('gasolina')) {
          tips.add(
            'Tip ${c.name}: Comprando en Costco (tienda, en línea o gasolinera Costco) obtienes 3% de reembolso anual.',
          );
        }
      } else if (bankNorm.contains('spin')) {
        if (catNorm.contains('aliment') ||
            catNorm.contains('supermercad') ||
            catNorm.contains('gasolina')) {
          tips.add(
            'Tip ${c.name}: Acumulas puntos Spin Premia extra en OXXO, OXXO Gas y Volaris.',
          );
        }
      } else if (bankNorm.contains('banorte')) {
        if (catNorm.contains('compra') || catNorm.contains('supermercad')) {
          tips.add(
            'Tip ${c.name}: Revisa tus promos activas en Tarjeta Favorita Banorte antes de pagar.',
          );
        }
      }
    }
    return tips;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final cards = provider.accounts
        .where((a) => a.type == AccountType.creditCard)
        .toList();
    final categories = _buildCategoriesFor(cards);
    if (!categories.contains(_selectedCategory) && categories.isNotEmpty) {
      _selectedCategory = categories.first;
    }

    final now = DateTime.now();
    final queryMerchant = _merchantCtrl.text.trim();
    final promoTips = _buildAppPromoTips(cards, _selectedCategory);

    final ranked = cards.map((card) {
      final rate = card.effectiveRewardRateFor(
        category: _selectedCategory,
        title: queryMerchant,
      );
      final financingDays = card.financingDaysFrom(now);
      // Weighted score: prioritize cashback/points rate heavily, then financing days.
      final score = (rate * 12.0) + (financingDays * 0.45);
      return (
        card: card,
        rate: rate,
        financingDays: financingDays,
        score: score,
      );
    }).toList()..sort((a, b) => b.score.compareTo(a.score));

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, bottomInset + 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '¿Con qué tarjeta pagar hoy?',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Compara tu cashback por categoría + días de financiamiento según tu fecha de corte.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: categories.map((cat) {
                  final sel = _selectedCategory == cat;
                  return ChoiceChip(
                    label: Text(
                      cat,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        color: sel
                            ? AppColors.onPrimary
                            : AppColors.textSecondary,
                      ),
                    ),
                    selected: sel,
                    showCheckmark: false,
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surfaceElevated,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _merchantCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Comercio (opcional)',
                  hintText: 'Ej. Walmart, Telcel, Uber, Zara...',
                  prefixIcon: Icon(Icons.storefront_outlined, size: 18),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              if (ranked.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Agrega al menos una tarjeta de crédito para comparar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                ...List.generate(ranked.length, (i) {
                  final r = ranked[i];
                  final isWinner = i == 0;
                  final isPoints = r.card.rewardType == RewardType.points;
                  final rateText = r.rate > 0
                      ? (isPoints
                            ? '${r.rate.toStringAsFixed(r.rate % 1 == 0 ? 0 : 1)} pts'
                            : '${r.rate.toStringAsFixed(r.rate % 1 == 0 ? 0 : 1)}%')
                      : '0%';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isWinner
                          ? AppColors.green.withValues(alpha: 0.1)
                          : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isWinner
                            ? AppColors.green.withValues(alpha: 0.55)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        BankEmblem(
                          institution: r.card.institution,
                          fallbackName: r.card.name,
                          size: 38,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  if (isWinner)
                                    Container(
                                      margin: const EdgeInsets.only(right: 6),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.green,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'MEJOR',
                                        style: TextStyle(
                                          color: AppColors.onPrimary,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  Expanded(
                                    child: Text(
                                      r.card.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Corte día ${r.card.effectiveCutDay} • ~${r.financingDays} días para pagar',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          rateText,
                          style: TextStyle(
                            color: r.rate > 0
                                ? AppColors.green
                                : AppColors.textMuted,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              if (promoTips.isNotEmpty) ...[
                const SizedBox(height: 6),
                ...promoTips.map(
                  (tip) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            tip,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
