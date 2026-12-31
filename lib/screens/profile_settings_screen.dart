import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/native_bridge.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  Future<void> _simulateBankNotification(BuildContext context) async {
    final provider = context.read<FinanceProvider>();
    final titleCtrl = TextEditingController(text: 'Nu México');
    final bodyCtrl = TextEditingController(
      text: 'Compra aprobada por \$285.50 en Starbucks con tarjeta terminación 9042',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Probar lector de notificaciones'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Simula una notificación bancaria para probar el registro automático local.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Banco / Título'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration:
                  const InputDecoration(labelText: 'Texto de notificación'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final tx = await provider.ingestBankNotification(
                packageName: 'com.financify.simulator',
                title: titleCtrl.text,
                text: bodyCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      tx != null
                          ? 'Movimiento detectado: ${tx.title} (\$${tx.amount.toStringAsFixed(2)})'
                          : 'No se pudo detectar monto o banco en ese texto.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Procesar'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    bodyCtrl.dispose();
  }

  Future<void> _importBackupDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final provider = context.read<FinanceProvider>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Importar / Restaurar datos'),
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'Pega aquí el respaldo JSON generado por Financify...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await provider.importBackupJsonString(ctrl.text.trim());
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Respaldo restaurado localmente con éxito.'),
                    ),
                  );
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('El formato JSON no es válido.'),
                    ),
                  );
                }
              }
            },
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Perfil'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Profile header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: const Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.surfaceElevated,
                  child: Icon(
                    Icons.person_rounded,
                    size: 36,
                    color: AppColors.primary,
                  ),
                ),
                SizedBox(height: 12),
                Text(
                  'Usuario Local',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Privacidad activa • Sin servidores externos',
                  style: TextStyle(
                    color: AppColors.green,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),
          const Text(
            'Ajustes',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          // Bank notifications listener card
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.notifications_active_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text('Lectura de notificaciones bancarias'),
                  subtitle: Text(
                    NativeBridge.isAndroid
                        ? (provider.notificationPermissionGranted
                            ? 'Activa en este Android'
                            : 'Permiso pendiente en Ajustes de Android')
                        : 'En iOS usa registro manual o Atajos de Apple (iOS bloquea lectura externa).',
                  ),
                  trailing: NativeBridge.isAndroid
                      ? TextButton(
                          onPressed: () async {
                            await NativeBridge.openNotificationAccessSettings();
                            await provider.refreshNativeStatus();
                          },
                          child: const Text('Configurar'),
                        )
                      : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.science_outlined,
                    color: AppColors.cyan,
                  ),
                  title: const Text('Probar parser de notificaciones'),
                  subtitle: const Text(
                    'Simula un cargo de BBVA, Nu o Banamex en modo local',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _simulateBankNotification(context),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Hybrid AI card
          Card(
            child: SwitchListTile(
              secondary: const Icon(
                Icons.memory_rounded,
                color: AppColors.purpleStart,
              ),
              title: const Text('Asesor IA Híbrido en dispositivo'),
              subtitle: Text(provider.aiCapability.platformDetails),
              value: provider.preferOnDeviceLlm,
              onChanged: (v) => provider.setPreferOnDeviceLlm(v),
            ),
          ),

          const SizedBox(height: 18),
          const Text(
            'Respaldo local de datos',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            onPressed: () async {
              final path = await provider.exportBackupToLocalFile();
              final jsonStr = await provider.exportBackupJsonString();
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Respaldo guardado en el dispositivo y copiado al portapapeles:\n$path',
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.backup_outlined),
            label: const Text('Respaldar datos localmente (JSON)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _importBackupDialog(context),
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Importar / Restaurar datos'),
          ),
        ],
      ),
    );
  }
}
