import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';
import 'account_detail_pager_screen.dart';

class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({super.key});

  Future<void> _showQuickDayEditor(
    BuildContext context, {
    required String title,
    required String label,
    required int initialDay,
    required int maxDay,
    required Future<void> Function(int newDay) onSave,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _QuickDayEditorDialog(
        title: title,
        label: label,
        initialDay: initialDay,
        maxDay: maxDay,
        onSave: onSave,
      ),
    );
  }

  Future<void> _handleAlertTap(
    BuildContext context,
    FinanceProvider provider,
    ScheduledAlertItem alert,
  ) async {
    if (alert.category == 'Corte' && alert.accountId != null) {
      final acc = provider.accountById(alert.accountId!);
      if (acc == null) return;
      await _showQuickDayEditor(
        context,
        title: 'Editar día de corte (${acc.name})',
        label: 'Día de corte del mes',
        initialDay: acc.effectiveCutDay,
        maxDay: 31,
        onSave: (d) async {
          await provider.saveAccount(acc.copyWith(statementCutDay: d));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Día de corte de ${acc.name} actualizado al día $d.',
                ),
              ),
            );
          }
        },
      );
      return;
    }

    if (alert.category == 'Pago' && alert.accountId != null) {
      final acc = provider.accountById(alert.accountId!);
      if (acc == null) return;
      await _showQuickDayEditor(
        context,
        title: 'Editar fecha límite (${acc.name})',
        label: 'Último día de pago del mes',
        initialDay: acc.paymentDueDay,
        maxDay: 31,
        onSave: (d) async {
          await provider.saveAccount(acc.copyWith(paymentDueDay: d));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Fecha límite de ${acc.name} actualizada al día $d.',
                ),
              ),
            );
          }
        },
      );
      return;
    }

    if (alert.category == 'Cashback' && alert.accountId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              AccountDetailPagerScreen(initialAccountId: alert.accountId!),
        ),
      );
      return;
    }

    if (alert.category == 'Suscripción' && alert.recurringId != null) {
      final match = provider.recurringItems
          .where((r) => r.id == alert.recurringId)
          .toList();
      if (match.isEmpty) return;
      final item = match.first;
      await _showQuickDayEditor(
        context,
        title: 'Editar día de cobro (${item.name})',
        label: 'Día de cobro del mes',
        initialDay: item.billingDay,
        maxDay: 31,
        onSave: (d) async {
          await provider.saveRecurringItem(item.copyWith(billingDay: d));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Día de cobro de ${item.name} actualizado al día $d.',
                ),
              ),
            );
          }
        },
      );
      return;
    }

    if (alert.category == 'Buró / Zenfi') {
      final prefs = provider.notificationPrefs;
      await _showQuickDayEditor(
        context,
        title: 'Editar día de actualización (Zenfi / Buró)',
        label: 'Día del mes',
        initialDay: prefs.zenfiUpdateDay,
        maxDay: 28,
        onSave: (d) async {
          await provider.updateNotificationPrefs(
            prefs.copyWith(zenfiUpdateDay: d),
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Recordatorio de Buró / Zenfi movido al día $d.'),
              ),
            );
          }
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final prefs = provider.notificationPrefs;
    final alerts = provider.upcomingScheduledAlerts;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Centro de Notificaciones'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              if (!provider.permissionsStatus.postNotificationsGranted) {
                await provider.requestLocalNotificationPermission();
              }
              final count = await provider.syncPaymentReminders();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      count > 0
                          ? 'Se sincronizaron $count alertas locales.'
                          : 'No hay alertas activas para programar todavía.',
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Sincronizar'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          Text(
            'Configurar qué alertas se envían',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    Icons.event_note_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text('Fecha de corte de tarjetas'),
                  subtitle: Text(
                    'Avisar ${prefs.cutDaysBefore} ${prefs.cutDaysBefore == 1 ? 'día' : 'días'} antes del corte',
                  ),
                  value: prefs.cutDayEnabled,
                  onChanged: (v) => provider.updateNotificationPrefs(
                    prefs.copyWith(cutDayEnabled: v),
                  ),
                ),
                if (prefs.cutDayEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Anticipación:',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          ...[1, 2, 3].map(
                            (d) => ChoiceChip(
                              label: Text('$d ${d == 1 ? 'día' : 'días'}'),
                              selected: prefs.cutDaysBefore == d,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) =>
                                  provider.updateNotificationPrefs(
                                    prefs.copyWith(cutDaysBefore: d),
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.payment_rounded,
                    color: AppColors.amber,
                  ),
                  title: const Text('Fecha límite de pago (TDC)'),
                  subtitle: Text(
                    'Avisar ${prefs.paymentDueDaysBefore} ${prefs.paymentDueDaysBefore == 1 ? 'día' : 'días'} antes del vencimiento',
                  ),
                  value: prefs.paymentDueEnabled,
                  onChanged: (v) => provider.updateNotificationPrefs(
                    prefs.copyWith(paymentDueEnabled: v),
                  ),
                ),
                if (prefs.paymentDueEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Anticipación:',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          ...[1, 2, 3, 5].map(
                            (d) => ChoiceChip(
                              label: Text('$d ${d == 1 ? 'día' : 'días'}'),
                              selected: prefs.paymentDueDaysBefore == d,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) =>
                                  provider.updateNotificationPrefs(
                                    prefs.copyWith(paymentDueDaysBefore: d),
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.subscriptions_outlined,
                    color: AppColors.cyan,
                  ),
                  title: const Text('Suscripciones y préstamos'),
                  subtitle: Text(
                    'Avisar ${prefs.subscriptionDaysBefore} ${prefs.subscriptionDaysBefore == 1 ? 'día' : 'días'} antes del cobro',
                  ),
                  value: prefs.subscriptionsEnabled,
                  onChanged: (v) => provider.updateNotificationPrefs(
                    prefs.copyWith(subscriptionsEnabled: v),
                  ),
                ),
                if (prefs.subscriptionsEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Anticipación:',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          ...[1, 2, 3].map(
                            (d) => ChoiceChip(
                              label: Text('$d ${d == 1 ? 'día' : 'días'}'),
                              selected: prefs.subscriptionDaysBefore == d,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) =>
                                  provider.updateNotificationPrefs(
                                    prefs.copyWith(subscriptionDaysBefore: d),
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.event_repeat_rounded,
                    color: AppColors.purpleStart,
                  ),
                  title: const Text('Categorías de cashback del mes'),
                  subtitle: const Text(
                    'Recordatorio mensual (día 1) para Plata Card, DiDi Card, etc.',
                  ),
                  value: prefs.cashbackReminderEnabled,
                  onChanged: (v) => provider.updateNotificationPrefs(
                    prefs.copyWith(cashbackReminderEnabled: v),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: Icon(
                    Icons.verified_user_outlined,
                    color: AppColors.green,
                  ),
                  title: const Text('Actualización mensual de Buró / Zenfi'),
                  subtitle: Text(
                    'Recordatorio cada mes el día ${prefs.zenfiUpdateDay}',
                  ),
                  value: prefs.zenfiReminderEnabled,
                  onChanged: (v) => provider.updateNotificationPrefs(
                    prefs.copyWith(zenfiReminderEnabled: v),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Próximas alertas (${alerts.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Toca para editar fecha',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: AppColors.textSecondary.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'No hay alertas pendientes. Activa los switches arriba o agrega tarjetas, suscripciones o tu día de Zenfi.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            )
          else
            ...alerts.map((a) {
              final icon = switch (a.category) {
                'Corte' => Icons.event_note_outlined,
                'Pago' => Icons.payment_rounded,
                'Buró / Zenfi' => Icons.verified_user_outlined,
                'Cashback' => Icons.event_repeat_rounded,
                _ => Icons.notifications_active_outlined,
              };
              final color = switch (a.category) {
                'Corte' => AppColors.primary,
                'Pago' => AppColors.amber,
                'Buró / Zenfi' => AppColors.green,
                'Cashback' => AppColors.purpleStart,
                _ => AppColors.cyan,
              };
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    onTap: () => _handleAlertTap(context, provider, a),
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.16),
                      child: Icon(icon, color: color, size: 18),
                    ),
                    title: Text(
                      a.title,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      Formatters.maskAmounts(a.subtitle, provider.hideBalances),
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          Formatters.shortDate(a.triggerDate),
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                            fontSize: 11.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.edit_outlined,
                          size: 15,
                          color: AppColors.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _QuickDayEditorDialog extends StatefulWidget {
  final String title;
  final String label;
  final int initialDay;
  final int maxDay;
  final Future<void> Function(int newDay) onSave;

  const _QuickDayEditorDialog({
    required this.title,
    required this.label,
    required this.initialDay,
    required this.maxDay,
    required this.onSave,
  });

  @override
  State<_QuickDayEditorDialog> createState() => _QuickDayEditorDialogState();
}

class _QuickDayEditorDialogState extends State<_QuickDayEditorDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialDay.toString());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        keyboardType: TextInputType.number,
        autofocus: true,
        decoration: InputDecoration(
          labelText: '${widget.label} (1 - ${widget.maxDay})',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () async {
            final parsed = int.tryParse(_ctrl.text.trim());
            if (parsed == null || parsed < 1 || parsed > widget.maxDay) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Ingresa un día válido entre 1 y ${widget.maxDay}.',
                  ),
                ),
              );
              return;
            }
            await widget.onSave(parsed);
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
