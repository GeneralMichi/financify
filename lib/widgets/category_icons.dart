import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../theme/app_theme.dart';
import 'text_controller_scope.dart';

class CategoryVisual {
  final String name;
  final String iconKey;
  final int colorValue;
  final bool isCustom;

  const CategoryVisual({
    required this.name,
    required this.iconKey,
    required this.colorValue,
    this.isCustom = false,
  });

  Color get color => Color(colorValue);
  IconData get icon => CategoryCatalog.iconForKey(iconKey);

  Map<String, dynamic> toMap() => {
    'name': name,
    'iconKey': iconKey,
    'colorValue': colorValue,
  };

  factory CategoryVisual.fromMap(Map<String, dynamic> map) => CategoryVisual(
    name: (map['name'] as String?) ?? 'Otros',
    iconKey: (map['iconKey'] as String?) ?? 'category',
    colorValue: (map['colorValue'] as int?) ?? 0xFF6366F1,
    isCustom: true,
  );
}

/// Revolut-inspired colorful circular category icons + user-created custom categories.
class CategoryCatalog {
  static const Map<String, IconData> availableIcons = {
    'restaurant': Icons.restaurant_rounded,
    'basket': Icons.shopping_basket_rounded,
    'cafe': Icons.local_cafe_rounded,
    'bus': Icons.directions_bus_rounded,
    'flight': Icons.flight_rounded,
    'bag': Icons.shopping_bag_rounded,
    'gamepad': Icons.sports_esports_rounded,
    'health': Icons.medical_services_rounded,
    'sub': Icons.autorenew_rounded,
    'home': Icons.home_rounded,
    'work': Icons.work_outline_rounded,
    'transfer': Icons.swap_horiz_rounded,
    'card': Icons.credit_card_rounded,
    'wallet': Icons.account_balance_wallet_rounded,
    'savings': Icons.savings_rounded,
    'percent': Icons.percent_rounded,
    'cashback': Icons.replay_rounded,
    'sport': Icons.sports_basketball_rounded,
    'gift': Icons.card_giftcard_rounded,
    'pets': Icons.pets_rounded,
    'school': Icons.school_rounded,
    'car': Icons.directions_car_rounded,
    'bolt': Icons.bolt_rounded,
    'category': Icons.category_rounded,
  };

  static const List<int> availableColors = [
    0xFF14B8A6, // Teal
    0xFF22C55E, // Green
    0xFF6366F1, // Indigo
    0xFF8B5CF6, // Violet
    0xFF0EA5E9, // Sky
    0xFF3B82F6, // Blue
    0xFFF59E0B, // Amber
    0xFFEC4899, // Pink
    0xFFEF4444, // Red
    0xFF64748B, // Slate
  ];

  static const List<CategoryVisual> defaults = [
    CategoryVisual(
      name: 'Alimentos',
      iconKey: 'restaurant',
      colorValue: 0xFF14B8A6,
    ),
    CategoryVisual(name: 'Despensa', iconKey: 'basket', colorValue: 0xFF65A30D),
    CategoryVisual(name: 'Café', iconKey: 'cafe', colorValue: 0xFF7C3AED),
    CategoryVisual(name: 'Transporte', iconKey: 'bus', colorValue: 0xFF8B5CF6),
    CategoryVisual(name: 'Viajes', iconKey: 'flight', colorValue: 0xFF0EA5E9),
    CategoryVisual(name: 'Compras', iconKey: 'bag', colorValue: 0xFF6366F1),
    CategoryVisual(
      name: 'Entretenimiento',
      iconKey: 'gamepad',
      colorValue: 0xFF2563EB,
    ),
    CategoryVisual(name: 'Salud', iconKey: 'health', colorValue: 0xFF06B6D4),
    CategoryVisual(
      name: 'Suscripciones',
      iconKey: 'sub',
      colorValue: 0xFF10B981,
    ),
    CategoryVisual(name: 'Hogar', iconKey: 'home', colorValue: 0xFF64748B),
    CategoryVisual(name: 'Servicios', iconKey: 'bolt', colorValue: 0xFF4F46E5),
    CategoryVisual(
      name: 'Transferencia',
      iconKey: 'transfer',
      colorValue: 0xFF60A5FA,
    ),
    CategoryVisual(
      name: 'Pago de Tarjeta',
      iconKey: 'card',
      colorValue: 0xFF059669,
    ),
    CategoryVisual(
      name: 'Pago de Crédito',
      iconKey: 'card',
      colorValue: 0xFFD97706,
    ),
    CategoryVisual(name: 'Nómina', iconKey: 'wallet', colorValue: 0xFF475569),
    CategoryVisual(
      name: 'Ahorro / Inversión',
      iconKey: 'savings',
      colorValue: 0xFF16A34A,
    ),
    CategoryVisual(
      name: 'Rendimientos',
      iconKey: 'percent',
      colorValue: 0xFF84CC16,
    ),
    CategoryVisual(
      name: 'Cashback',
      iconKey: 'cashback',
      colorValue: 0xFF22C55E,
    ),
    CategoryVisual(name: 'Deporte', iconKey: 'sport', colorValue: 0xFF0284C7),
    CategoryVisual(name: 'Regalo', iconKey: 'gift', colorValue: 0xFFA855F7),
    CategoryVisual(name: 'Otros', iconKey: 'category', colorValue: 0xFF6B7280),
  ];

  static final List<CategoryVisual> _customCategories = [];

  static List<CategoryVisual> get all => [...defaults, ..._customCategories];

  static IconData iconForKey(String key) =>
      availableIcons[key] ?? Icons.category_rounded;

  static CategoryVisual resolve(String categoryName) {
    final lower = categoryName.toLowerCase().trim();
    for (final c in _customCategories) {
      if (c.name.toLowerCase() == lower) return c;
    }
    for (final d in defaults) {
      if (d.name.toLowerCase() == lower) return d;
    }
    if (lower.contains('salario') || lower.contains('nómina')) {
      return defaults.firstWhere((d) => d.name == 'Nómina');
    }
    if (lower.contains('restaur') || lower.contains('comida')) {
      return defaults.firstWhere((d) => d.name == 'Alimentos');
    }
    if (lower.contains('ahorro') || lower.contains('invers')) {
      return defaults.firstWhere((d) => d.name == 'Ahorro / Inversión');
    }
    return defaults.last;
  }

  static Future<void> loadCustomCategories() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/custom_categories.json');
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is List) {
          _customCategories
            ..clear()
            ..addAll(
              decoded.whereType<Map<String, dynamic>>().map(
                CategoryVisual.fromMap,
              ),
            );
        }
      }
    } catch (_) {}
  }

  static Future<void> addCustomCategory(CategoryVisual cat) async {
    _customCategories.removeWhere(
      (c) => c.name.toLowerCase() == cat.name.toLowerCase(),
    );
    _customCategories.add(cat);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/custom_categories.json');
      await file.writeAsString(
        jsonEncode(_customCategories.map((c) => c.toMap()).toList()),
      );
    } catch (_) {}
  }
}

/// Circular colored Revolut-style icon badge for any category.
class CategoryAvatar extends StatelessWidget {
  final String category;
  final double size;

  const CategoryAvatar({super.key, required this.category, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final visual = CategoryCatalog.resolve(category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: visual.color, shape: BoxShape.circle),
      child: Icon(visual.icon, color: Colors.white, size: size * 0.52),
    );
  }
}

/// Revolut-style 4-column visual category picker sheet + custom category creator.
class CategoryPickerSheet extends StatefulWidget {
  final String selectedCategory;

  const CategoryPickerSheet({super.key, required this.selectedCategory});

  static Future<String?> show(
    BuildContext context, {
    required String selectedCategory,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CategoryPickerSheet(selectedCategory: selectedCategory),
    );
  }

  @override
  State<CategoryPickerSheet> createState() => _CategoryPickerSheetState();
}

class _CategoryPickerSheetState extends State<CategoryPickerSheet> {
  Future<void> _showCreateCustomDialog() async {
    var selectedIcon = 'pets';
    var selectedColor = CategoryCatalog.availableColors.first;

    final created = await showDialog<CategoryVisual>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: const [''],
        builder: (ctx, controllers) {
          final nameCtrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              backgroundColor: AppColors.surface,
              title: const Text('Nueva categoría'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Color(selectedColor),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          CategoryCatalog.iconForKey(selectedIcon),
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Nombre (ej. Mascotas, Gym, Escuela)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Color',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CategoryCatalog.availableColors.map((cVal) {
                        final isSel = cVal == selectedColor;
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedColor = cVal),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Color(cVal),
                              shape: BoxShape.circle,
                              border: isSel
                                  ? Border.all(
                                      color: AppColors.textPrimary,
                                      width: 2.5,
                                    )
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Ícono',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CategoryCatalog.availableIcons.entries.map((e) {
                        final isSel = e.key == selectedIcon;
                        return GestureDetector(
                          onTap: () =>
                              setDialogState(() => selectedIcon = e.key),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isSel
                                  ? Color(selectedColor)
                                  : AppColors.surfaceElevated,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSel
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                            ),
                            child: Icon(
                              e.value,
                              color: isSel
                                  ? Colors.white
                                  : AppColors.textSecondary,
                              size: 18,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final clean = nameCtrl.text.trim();
                    if (clean.isEmpty) return;
                    Navigator.pop(
                      ctx,
                      CategoryVisual(
                        name: clean,
                        iconKey: selectedIcon,
                        colorValue: selectedColor,
                        isCustom: true,
                      ),
                    );
                  },
                  child: const Text('Crear'),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (created != null) {
      await CategoryCatalog.addCustomCategory(created);
      if (mounted) {
        Navigator.pop(context, created.name);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = CategoryCatalog.all;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Categoría',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton.icon(
                  onPressed: _showCreateCustomDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Nueva'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.62,
              ),
              child: GridView.builder(
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.82,
                ),
                itemCount: items.length,
                itemBuilder: (ctx, i) {
                  final cat = items[i];
                  final selected =
                      cat.name.toLowerCase() ==
                      widget.selectedCategory.toLowerCase();
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.pop(context, cat.name),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: cat.color,
                                shape: BoxShape.circle,
                                border: selected
                                    ? Border.all(
                                        color: AppColors.textPrimary,
                                        width: 2.5,
                                      )
                                    : null,
                              ),
                              child: Icon(
                                cat.icon,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            if (selected)
                              Positioned(
                                right: -2,
                                bottom: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: AppColors.green,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 12,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          cat.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: selected
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
