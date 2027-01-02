import 'package:material_ui/material_ui.dart';

import '../data/mexican_bank_catalog.dart';
import '../theme/app_theme.dart';
import 'text_controller_scope.dart';

/// Searchable category picker backed by [CashbackCategoryCatalog] so users can
/// select standardized categories without typos (with an optional custom entry).
class CashbackCategoryPickerSheet {
  static Future<CashbackCategorySpec?> show(BuildContext context) async {
    return showModalBottomSheet<CashbackCategorySpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TextControllerScope(
        initialTexts: const [''],
        builder: (ctx, controllers) {
          final searchCtrl = controllers[0];
          return StatefulBuilder(
            builder: (ctx, setSheetState) {
              final q = searchCtrl.text.trim();
              final filtered = CashbackCategoryCatalog.search(q);
              final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Seleccionar categoría de cashback',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: searchCtrl,
                        autofocus: false,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          hintText:
                              'Buscar (ej. Telefonía, Farmacias, Costco...)',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: AppColors.textMuted,
                          ),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: filtered.length + (q.length >= 2 ? 1 : 0),
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, idx) {
                            if (idx == filtered.length) {
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.add_circle_outline_rounded,
                                  color: AppColors.primary,
                                  size: 20,
                                ),
                                title: Text(
                                  'Usar "$q" (personalizada)',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                onTap: () => Navigator.pop(
                                  ctx,
                                  CashbackCategorySpec(
                                    label: q,
                                    group: 'Personalizada',
                                    keywords: [q.toLowerCase()],
                                  ),
                                ),
                              );
                            }
                            final spec = filtered[idx];
                            return ListTile(
                              dense: true,
                              title: Text(
                                spec.label,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                              ),
                              subtitle: Text(
                                spec.group,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              trailing: Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: AppColors.textMuted,
                              ),
                              onTap: () => Navigator.pop(ctx, spec),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
