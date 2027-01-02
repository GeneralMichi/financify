import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/native_bridge.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/text_controller_scope.dart';
import 'notification_center_screen.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<FinanceProvider>().refreshNativeStatus();
      }
    });
  }

  Future<void> _simulateBankNotification(BuildContext context) async {
    final provider = context.read<FinanceProvider>();

    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: const [
          'Nu México',
          'Compra aprobada por \$285.50 en Starbucks con tarjeta terminación 1234',
        ],
        builder: (ctx, controllers) {
          final titleCtrl = controllers[0];
          final bodyCtrl = controllers[1];
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Probar lector de notificaciones'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Simula una notificación bancaria para probar el registro automático local.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Banco / Título',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Texto de notificación',
                  ),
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
                              : 'Agrega al menos una cuenta primero o verifica el texto de notificación.',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Procesar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showRecentNotificationsSheet(BuildContext context) async {
    final provider = context.read<FinanceProvider>();
    final recent = await NativeBridge.getRecentBankNotifications();
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollCtrl) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Notificaciones bancarias recientes',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        final added = await provider
                            .scanActiveBankNotifications();
                        if (sheetCtx.mounted) setSheetState(() {});
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                added > 0
                                    ? 'Se registraron $added movimiento(s) nuevos.'
                                    : 'No se encontraron compras nuevas en tu barra.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.radar_rounded, size: 17),
                      label: const Text('Escanear'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: recent.isEmpty
                      ? Center(
                          child: Text(
                            'Aún no hay notificaciones bancarias registradas en el historial local.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          itemCount: recent.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item = recent[idx];
                            final status = provider
                                .inspectBankNotificationStatus(
                                  packageName: item.packageName,
                                  title: item.title,
                                  text: item.text,
                                  receivedAt: item.receivedAt,
                                );
                            final hh = item.receivedAt.hour.toString().padLeft(
                              2,
                              '0',
                            );
                            final mm = item.receivedAt.minute
                                .toString()
                                .padLeft(2, '0');
                            final dd =
                                '${item.receivedAt.day}/${item.receivedAt.month} $hh:$mm';
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.title.isNotEmpty
                                              ? item.title
                                              : item.packageName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        dd,
                                        style: TextStyle(
                                          color: AppColors.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (item.text.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      item.text,
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: switch (status) {
                                      'registered' => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.green.withValues(
                                            alpha: 0.14,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: AppColors.green.withValues(
                                              alpha: 0.35,
                                            ),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.check_circle_rounded,
                                              size: 15,
                                              color: AppColors.green,
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              'Registrado',
                                              style: TextStyle(
                                                color: AppColors.green,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      'promo' => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.border.withValues(
                                            alpha: 0.45,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Text(
                                          'Promo / No es compra',
                                          style: TextStyle(
                                            color: AppColors.textMuted,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      'no_account' => Text(
                                        'Sin cuenta asociada',
                                        style: TextStyle(
                                          color: AppColors.amber,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      _ => TextButton.icon(
                                        onPressed: () async {
                                          final tx = await provider
                                              .ingestBankNotification(
                                                packageName: item.packageName,
                                                title: item.title,
                                                text: item.text,
                                                receivedAt: item.receivedAt,
                                              );
                                          if (sheetCtx.mounted) {
                                            setSheetState(() {});
                                          }
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  tx != null
                                                      ? 'Registrado: ${tx.title} (\$${tx.amount.toStringAsFixed(2)})'
                                                      : 'Ya estaba registrado.',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.add_circle_outline_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Registrar'),
                                      ),
                                    },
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
        ),
      ),
    );
  }

  Future<void> _importBackupDialog(BuildContext context) async {
    final provider = context.read<FinanceProvider>();

    await showDialog<void>(
      context: context,
      builder: (_) => TextControllerScope(
        initialTexts: const [''],
        builder: (ctx, controllers) {
          final ctrl = controllers[0];
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Importar / Restaurar datos'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: const ['json'],
                    );
                    if (picked.isNotEmpty && picked.first.path != null) {
                      final content = await File(picked.first.path!)
                          .readAsString();
                      ctrl.text = content;
                    }
                  },
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('Seleccionar archivo .json'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'O pega aquí el respaldo JSON generado por Financify...',
                  ),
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
                  try {
                    await provider.importBackupJsonString(ctrl.text.trim());
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Respaldo restaurado localmente con éxito.',
                          ),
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
          );
        },
      ),
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final provider = context.read<FinanceProvider>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Empezar de cero'),
        content: const Text(
          '¿Eliminar todas tus cuentas, movimientos e historial de chat locales? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Borrar todo', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await provider.clearAllData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Datos limpiados. Tu Financify está listo desde cero.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final perms = provider.permissionsStatus;

    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Profile header (editable PFP + display name)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                GestureDetector(
                  onTap: () async {
                    final picked = await FilePicker.pickFiles(
                      type: FileType.image,
                    );
                    if (picked.isNotEmpty && picked.first.path != null) {
                      await provider.updateUserAvatar(picked.first.path!);
                    }
                  },
                  onLongPress: provider.userAvatarPath != null
                      ? () => provider.updateUserAvatar(null)
                      : null,
                  child: Stack(
                    children: [
                      Builder(
                        builder: (_) {
                          final avatarPath = provider.userAvatarPath;
                          final hasValidAvatar =
                              avatarPath != null &&
                              File(avatarPath).existsSync();
                          return CircleAvatar(
                            radius: 38,
                            backgroundColor: AppColors.surfaceElevated,
                            backgroundImage: hasValidAvatar
                                ? FileImage(File(avatarPath))
                                : null,
                            onBackgroundImageError: hasValidAvatar
                                ? (_, _) {}
                                : null,
                            child: !hasValidAvatar
                                ? Icon(
                                    Icons.person_rounded,
                                    size: 38,
                                    color: AppColors.primary,
                                  )
                                : null,
                          );
                        },
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.surface,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            Icons.camera_alt_rounded,
                            size: 13,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    await showDialog<void>(
                      context: context,
                      builder: (_) => TextControllerScope(
                        initialTexts: [provider.userName],
                        builder: (ctx, controllers) {
                          final ctrl = controllers[0];
                          return AlertDialog(
                            backgroundColor: AppColors.surface,
                            title: const Text('Editar nombre'),
                            content: TextField(
                              controller: ctrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Tu nombre o apodo',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancelar'),
                              ),
                              ElevatedButton(
                                onPressed: () async {
                                  await provider.updateUserName(ctrl.text);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                child: const Text('Guardar'),
                              ),
                            ],
                          );
                        },
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            provider.userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: AppColors.primary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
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

          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(Icons.badge_outlined, color: AppColors.primary),
              title: Text(
                'Nombre titular en bancos',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              subtitle: Text(
                provider.bankHolderName.isEmpty
                    ? 'Sin configurar • Evita que traspasos a tu nombre cuenten como gasto'
                    : '${provider.bankHolderName} • Traspasos a tu nombre se marcan como propios',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              trailing: Icon(
                Icons.edit_outlined,
                size: 18,
                color: AppColors.textMuted,
              ),
              onTap: () async {
                await showDialog<void>(
                  context: context,
                  builder: (_) => TextControllerScope(
                    initialTexts: [provider.bankHolderName],
                    builder: (ctx, controllers) {
                      final ctrl = controllers[0];
                      return AlertDialog(
                        backgroundColor: AppColors.surface,
                        title: const Text('Nombre titular en bancos'),
                        content: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Escribe tu nombre completo tal como aparece en tus transferencias SPEI (ej. Juan Pérez García).',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: ctrl,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Nombre completo en bancos',
                                hintText: 'Ej. Juan Pérez García',
                              ),
                            ),
                          ],
                        ),
                        actions: [
                          if (provider.bankHolderName.isNotEmpty)
                            TextButton(
                              onPressed: () async {
                                await provider.setBankHolderName('');
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                              child: Text(
                                'Limpiar',
                                style: TextStyle(color: AppColors.red),
                              ),
                            ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancelar'),
                          ),
                          ElevatedButton(
                            onPressed: () async {
                              await provider.setBankHolderName(ctrl.text);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ctrl.text.trim().isEmpty
                                          ? 'Nombre bancario eliminado.'
                                          : 'Nombre bancario guardado y movimientos propios reclasificados.',
                                    ),
                                  ),
                                );
                              }
                            },
                            child: const Text('Guardar'),
                          ),
                        ],
                      );
                    },
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Verificación de Permisos',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: TextButton.icon(
                  onPressed: () async {
                    await provider.refreshNativeStatus();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Estado de permisos verificado.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text(
                    'Verificar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Live Permissions Diagnostic Card
          Card(
            child: Column(
              children: [
                _PermissionTile(
                  title: 'Notificaciones de recordatorio',
                  subtitle: perms.postNotificationsGranted
                      ? 'Permitido • Recibirás alertas 3 y 1 día antes de tus pagos.'
                      : 'Pendiente • Actívalo para recibir alertas de pago mínimo y vencimientos.',
                  ok: perms.postNotificationsGranted,
                  trailing: perms.postNotificationsGranted
                      ? TextButton(
                          onPressed: () async {
                            await provider.sendTestReminderNotification();
                          },
                          child: const Text('Probar'),
                        )
                      : ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () async {
                            final granted = await provider
                                .requestLocalNotificationPermission();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    granted
                                        ? 'Notificaciones activadas y recordatorios sincronizados.'
                                        : 'Permiso no concedido. Puedes activarlo en Ajustes del teléfono.',
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Activar'),
                        ),
                ),
                const Divider(height: 1),
                _PermissionTile(
                  title: 'Lector automático de bancos (Android)',
                  subtitle: !NativeBridge.isAndroid
                      ? 'Disponible solo en Android.'
                      : !perms.notificationListenerAvailable
                      ? 'Esta variante (instalación directa) usa estados de cuenta y registro manual.'
                      : (perms.notificationListenerGranted
                            ? (perms.notificationListenerConnected
                                  ? 'Activo y conectado • Captura compras incluso con la app cerrada.'
                                  : 'Permiso concedido, servicio pausado por Android • Toca Reconectar.')
                            : 'Disponible • Falta activar acceso a notificaciones en Ajustes.'),
                  ok:
                      perms.notificationListenerGranted &&
                      perms.notificationListenerConnected,
                  isOptional: !perms.notificationListenerAvailable,
                  trailing:
                      NativeBridge.isAndroid &&
                          perms.notificationListenerAvailable
                      ? (perms.notificationListenerGranted &&
                                !perms.notificationListenerConnected
                            ? ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () async {
                                  await NativeBridge.rebindNotificationListener();
                                  await Future<void>.delayed(
                                    const Duration(milliseconds: 500),
                                  );
                                  await provider.refreshNativeStatus();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Reconexión solicitada a Android. Si sigue pausado, apaga y vuelve a encender Financify en Acceso a notificaciones.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                child: const Text('Reconectar'),
                              )
                            : TextButton(
                                onPressed: () async {
                                  await NativeBridge.openNotificationAccessSettings();
                                  await provider.refreshNativeStatus();
                                },
                                child: const Text('Abrir'),
                              ))
                      : null,
                ),
                if (NativeBridge.isAndroid) ...[
                  const Divider(height: 1),
                  _PermissionTile(
                    title: 'Ignorar ahorro de batería (2do plano)',
                    subtitle: perms.ignoringBatteryOptimizations
                        ? 'Sin restricciones • Android no dormirá el lector de compras.'
                        : 'Recomendado • Evita que Android cierre Financify y pierda notificaciones bancarias.',
                    ok: perms.ignoringBatteryOptimizations,
                    trailing: perms.ignoringBatteryOptimizations
                        ? TextButton(
                            onPressed: () async {
                              await NativeBridge.openAppDetailsSettings();
                              await provider.refreshNativeStatus();
                            },
                            child: const Text('Ver'),
                          )
                        : ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            onPressed: () async {
                              await NativeBridge.requestIgnoreBatteryOptimizations();
                              await Future<void>.delayed(
                                const Duration(milliseconds: 600),
                              );
                              await provider.refreshNativeStatus();
                            },
                            child: const Text('Activar'),
                          ),
                  ),
                  const Divider(height: 1),
                  _PermissionTile(
                    title: 'Inicio automático y ajustes restringidos',
                    subtitle: 'En Xiaomi, Samsung, Honor, Motorola u Oppo: activa "Inicio automático", "Batería sin restricciones" y "Permitir ajustes restringidos".',
                    ok:
                        perms.ignoringBatteryOptimizations &&
                        perms.notificationListenerConnected,
                    isOptional: true,
                    trailing: TextButton(
                      onPressed: () async {
                        await NativeBridge.openAppDetailsSettings();
                        await provider.refreshNativeStatus();
                      },
                      child: const Text('Abrir app'),
                    ),
                  ),
                  const Divider(height: 1),
                  _PermissionTile(
                    title: 'Escanear notificaciones manualmente',
                    subtitle: 'Lee las compras bancarias activas en tu barra de notificaciones o revisa el historial recibido si alguna falló.',
                    ok: perms.notificationListenerConnected,
                    isOptional: true,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () =>
                              _showRecentNotificationsSheet(context),
                          child: const Text('Historial'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () async {
                            final added = await provider
                                .scanActiveBankNotifications();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added > 0
                                        ? 'Se registraron $added movimiento(s) desde tus notificaciones.'
                                        : 'No se encontraron compras nuevas en tu barra de notificaciones.',
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Escanear'),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 1),
                const _PermissionTile(
                  title: 'Base de datos local (SQLite)',
                  subtitle: 'Activa y funcionando 100% en tu dispositivo.',
                  ok: true,
                ),
                const Divider(height: 1),
                _PermissionTile(
                  title: 'Motor Financiero & Asesor IA',
                  subtitle: provider.aiCapability.platformDetails,
                  ok: true,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          Text(
            'Apariencia',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tema de la aplicación',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Cambia entre modo oscuro, modo claro o seguir el ajuste de tu teléfono.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_rounded, size: 17),
                        label: Text('Oscuro'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_rounded, size: 17),
                        label: Text('Claro'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_rounded, size: 17),
                        label: Text('Auto'),
                      ),
                    ],
                    selected: {provider.themeMode},
                    onSelectionChanged: (sel) {
                      provider.setThemeMode(sel.first);
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          Text(
            'Ajustes y Recordatorios',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.tune_rounded, color: AppColors.primary),
                  title: const Text('Centro de Notificaciones'),
                  subtitle: Text(
                    'Configura fechas de corte, pagos, suscripciones y Zenfi (${provider.upcomingScheduledAlerts.length} activas)',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NotificationCenterScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.notifications_active_outlined,
                    color: AppColors.green,
                  ),
                  title: const Text('Sincronizar recordatorios ahora'),
                  subtitle: const Text(
                    'Reprograma todas las alertas locales configuradas',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    if (!perms.postNotificationsGranted) {
                      await provider.requestLocalNotificationPermission();
                    }
                    final count = await provider.syncPaymentReminders();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            count > 0
                                ? 'Se programaron $count recordatorios de pago locales.'
                                : 'Agrega una tarjeta o crédito con saldo para programar recordatorios.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.science_outlined, color: AppColors.cyan),
                  title: const Text('Probar parser de notificaciones'),
                  subtitle: const Text(
                    'Simula un cargo de BBVA, Nu o Banamex en modo local',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _simulateBankNotification(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.cleaning_services_outlined,
                    color: AppColors.green,
                  ),
                  title: const Text('Limpiar y recalibrar historial'),
                  subtitle: const Text(
                    'Elimina duplicados, reclasifica transferencias internas y etiqueta tu nómina',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final res = await provider.cleanAndRecalibrateHistory();
                    if (context.mounted) {
                      final msg = res.totalChanges == 0
                          ? 'Tu historial ya está limpio y calibrado.'
                          : 'Historial calibrado: ${res.duplicatesRemoved} duplicado(s), ${res.internalTransfersFixed} mov. internos y ${res.payrollTagged} nómina(s).';
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(msg)));
                    }
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(
                    Icons.memory_rounded,
                    color: AppColors.purpleStart,
                  ),
                  title: const Text('Asesor IA Híbrido en dispositivo'),
                  subtitle: Text(provider.aiCapability.engineName),
                  value: provider.preferOnDeviceLlm,
                  onChanged: (v) => provider.setPreferOnDeviceLlm(v),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          Text(
            'Respaldo y datos locales',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 10),

          ElevatedButton.icon(
            onPressed: () async {
              final jsonStr = await provider.exportBackupJsonString();
              final now = DateTime.now();
              final stamp =
                  '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
              final bytes = Uint8List.fromList(utf8.encode(jsonStr));
              final savedPath = await FilePicker.saveFile(
                dialogTitle: 'Guardar respaldo de Financify',
                fileName: 'financify_respaldo_$stamp.json',
                bytes: bytes,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      savedPath != null
                          ? 'Archivo de respaldo guardado: financify_respaldo_$stamp.json'
                          : 'Guardado cancelado.',
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.save_alt_rounded),
            label: const Text('Guardar archivo de respaldo (.json)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _importBackupDialog(context),
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Importar / Restaurar datos'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.red,
              side: BorderSide(color: AppColors.red.withValues(alpha: 0.5)),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: () => _confirmClearAll(context),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Empezar de cero (Borrar todos los datos)'),
          ),
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool ok;
  final bool isOptional;
  final Widget? trailing;

  const _PermissionTile({
    required this.title,
    required this.subtitle,
    required this.ok,
    this.isOptional = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    final Color color;
    if (ok) {
      icon = Icons.check_circle_rounded;
      color = AppColors.green;
    } else if (isOptional) {
      icon = Icons.info_outline_rounded;
      color = AppColors.primary;
    } else {
      icon = Icons.warning_amber_rounded;
      color = AppColors.amber;
    }

    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
      trailing: trailing,
    );
  }
}
