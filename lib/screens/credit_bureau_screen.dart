import 'package:file_picker/file_picker.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../services/local_prefs_service.dart';
import '../services/native_bridge.dart';
import '../services/zenfi_parser.dart';
import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';

class CreditBureauScreen extends StatefulWidget {
  const CreditBureauScreen({super.key});

  @override
  State<CreditBureauScreen> createState() => _CreditBureauScreenState();
}

class _CreditBureauScreenState extends State<CreditBureauScreen> {
  bool _scanning = false;

  Color _scoreColor(int score) {
    if (score >= 700) return AppColors.green;
    if (score >= 650) return AppColors.primary;
    if (score >= 580) return AppColors.amber;
    return AppColors.red;
  }

  Future<void> _scanZenfiScreenshot() async {
    setState(() => _scanning = true);
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      final path = picked.isNotEmpty ? picked.first.path : null;
      if (path == null || !mounted) return;

      final ocrText = (await NativeBridge.recognizeTextFromImage(path)) ?? '';
      if (!mounted) return;

      if (ocrText.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo leer texto de la captura. Intenta con una imagen más nítida o regístralo manualmente.',
            ),
          ),
        );
        return;
      }

      final parsed = ZenfiParser.parseOcrText(ocrText);
      await _showScoreFormSheet(prefill: parsed);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al analizar captura: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _showScoreFormSheet({ZenfiScanResult? prefill}) async {
    final provider = context.read<FinanceProvider>();
    final savedMessage = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          _CreditScoreFormSheet(provider: provider, prefill: prefill),
    );
    if (savedMessage != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(savedMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final entries = provider.creditScores;
    final latest = provider.latestCreditScore;

    return Scaffold(
      appBar: AppBar(title: const Text('Buró de Crédito')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          // Score hero card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppColors.border),
            ),
            child: latest == null
                ? Column(
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        size: 42,
                        color: AppColors.primary,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Aún no has registrado tu Score',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sube una captura de Zenfi o ingrésalo manualmente para seguir tu evolución mes a mes sin consultar servidores externos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              'Último registro (${latest.source})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: _scoreColor(latest.score)
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                latest.ratingLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _scoreColor(latest.score),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${latest.score}',
                        style: TextStyle(
                          color: _scoreColor(latest.score),
                          fontSize: 48,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'de 850 puntos',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ((latest.score - 300) / 550).clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceElevated,
                          color: _scoreColor(latest.score),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _MetricPill(
                              label: 'Uso crédito',
                              value: latest.utilizationPct != null
                                  ? '${latest.utilizationPct!.toStringAsFixed(0)}%'
                                  : '—',
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MetricPill(
                              label: 'Puntualidad',
                              value: latest.onTimePct != null
                                  ? '${latest.onTimePct!.toStringAsFixed(0)}%'
                                  : '—',
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _MetricPill(
                              label: 'Consultas',
                              value: latest.inquiries != null
                                  ? '${latest.inquiries}'
                                  : '—',
                            ),
                          ),
                        ],
                      ),
                      if (latest.nextUpdateDate != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Próxima actualización sugerida: ${Formatters.shortDate(latest.nextUpdateDate!)}',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),

          const SizedBox(height: 14),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _scanning ? null : _scanZenfiScreenshot,
                  icon: _scanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.document_scanner_outlined, size: 18),
                  label: Text(_scanning ? 'Leyendo...' : 'Captura Zenfi'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: BorderSide(color: AppColors.primary),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _showScoreFormSheet(),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Manual'),
                ),
              ),
            ],
          ),

          // Historical chart
          if (entries.length >= 2) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Evolución de tu Score',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 140,
                    child: LineChart(
                      LineChartData(
                        minY: 300,
                        maxY: 850,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: List.generate(
                              entries.length,
                              (i) => FlSpot(
                                i.toDouble(),
                                entries[i].score.toDouble(),
                              ),
                            ),
                            isCurved: true,
                            color: AppColors.primary,
                            barWidth: 3,
                            dotData: const FlDotData(show: true),
                            belowBarData: BarAreaData(
                              show: true,
                              color: AppColors.primary.withValues(alpha: 0.14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // History list
          if (entries.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              'Historial guardado localmente',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            ...entries.reversed.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: AppColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _scoreColor(e.score)
                          .withValues(alpha: 0.16),
                      child: Text(
                        '${e.score}',
                        style: TextStyle(
                          color: _scoreColor(e.score),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    title: Text(
                      '${e.ratingLabel} • ${e.source}',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      '${Formatters.shortDate(e.date)}'
                      '${e.utilizationPct != null ? ' • Uso ${e.utilizationPct!.toStringAsFixed(0)}%' : ''}'
                      '${e.onTimePct != null ? ' • Punt. ${e.onTimePct!.toStringAsFixed(0)}%' : ''}',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.textMuted,
                        size: 20,
                      ),
                      onPressed: () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppColors.surface,
                            title: const Text('Eliminar registro'),
                            content: Text(
                              '¿Eliminar el registro de score ${e.score} pts (${Formatters.shortDate(e.date)})?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancelar'),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.red,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Eliminar'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true) {
                          await provider.deleteCreditScoreEntry(e.id);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '100% local: Financify nunca consulta tu Buró de Crédito en línea ni genera consultas que bajen tu puntaje. Cify usa este historial localmente para darte mejores consejos.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CreditScoreFormSheet extends StatefulWidget {
  final FinanceProvider provider;
  final ZenfiScanResult? prefill;

  const _CreditScoreFormSheet({required this.provider, this.prefill});

  @override
  State<_CreditScoreFormSheet> createState() => _CreditScoreFormSheetState();
}

class _CreditScoreFormSheetState extends State<_CreditScoreFormSheet> {
  late final TextEditingController _scoreCtrl;
  late final TextEditingController _utilCtrl;
  late final TextEditingController _onTimeCtrl;
  late final TextEditingController _inqCtrl;
  late final TextEditingController _updateDayCtrl;
  String _source = 'Zenfi';
  bool _scheduleReminder = true;

  @override
  void initState() {
    super.initState();
    final prefill = widget.prefill;
    _scoreCtrl = TextEditingController(text: prefill?.score?.toString() ?? '');
    _utilCtrl = TextEditingController(
      text: prefill?.utilizationPct != null
          ? prefill!.utilizationPct!.toStringAsFixed(1)
          : '',
    );
    _onTimeCtrl = TextEditingController(
      text: prefill?.onTimePct != null
          ? prefill!.onTimePct!.toStringAsFixed(1)
          : '',
    );
    _inqCtrl = TextEditingController(
      text: prefill?.inquiries?.toString() ?? '',
    );
    _updateDayCtrl = TextEditingController(
      text: prefill?.nextUpdateDate != null
          ? prefill!.nextUpdateDate!.day.toString()
          : widget.provider.notificationPrefs.zenfiUpdateDay.toString(),
    );
  }

  @override
  void dispose() {
    _scoreCtrl.dispose();
    _utilCtrl.dispose();
    _onTimeCtrl.dispose();
    _inqCtrl.dispose();
    _updateDayCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefill = widget.prefill;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              prefill != null
                  ? 'Confirmar lectura de Zenfi / Buró'
                  : 'Registrar Score de Buró',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (prefill != null) ...[
              const SizedBox(height: 4),
              Text(
                prefill.score != null
                    ? 'Detectamos tu score (${prefill.score} pts). Verifica los datos antes de guardar.'
                    : 'No detectamos el score exacto en la captura; ingrésalo aquí.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
            const SizedBox(height: 14),
            TextField(
              controller: _scoreCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Score de Buró (300 - 850)',
                hintText: 'Ej. 695',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _utilCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Uso de crédito (%)',
                      hintText: 'Ej. 28',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _onTimeCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Puntualidad (%)',
                      hintText: 'Ej. 100',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _inqCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Consultas recientes',
                      hintText: 'Ej. 2',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _updateDayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Día de actualización',
                      hintText: '1 - 28',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _source,
              decoration: const InputDecoration(labelText: 'Fuente'),
              items: const [
                DropdownMenuItem(
                  value: 'Zenfi',
                  child: Text(
                    'Zenfi',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'Buró Especial',
                  child: Text(
                    'Reporte de Crédito Especial (Buró)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: 'Manual',
                  child: Text(
                    'Manual',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _source = v);
              },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _scheduleReminder,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: AppColors.primary,
              title: Text(
                'Recordarme mensualmente actualizar mi Buró ese día',
                style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
              ),
              onChanged: (v) => setState(() => _scheduleReminder = v ?? true),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () async {
                final parsedScore = int.tryParse(_scoreCtrl.text.trim());
                if (parsedScore == null ||
                    parsedScore < 300 ||
                    parsedScore > 850) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Ingresa un score válido entre 300 y 850.'),
                    ),
                  );
                  return;
                }
                final updateDay =
                    (int.tryParse(_updateDayCtrl.text.trim()) ?? 1).clamp(
                      1,
                      28,
                    );
                DateTime? nextUpdate = prefill?.nextUpdateDate;
                if (nextUpdate == null) {
                  final now = DateTime.now();
                  nextUpdate = DateTime(now.year, now.month + 1, updateDay);
                }

                await widget.provider.addCreditScoreEntry(
                  CreditScoreEntry(
                    id: const Uuid().v4(),
                    date: DateTime.now(),
                    score: parsedScore,
                    utilizationPct: double.tryParse(_utilCtrl.text.trim()),
                    onTimePct: double.tryParse(_onTimeCtrl.text.trim()),
                    inquiries: int.tryParse(_inqCtrl.text.trim()),
                    nextUpdateDate: nextUpdate,
                    source: _source,
                  ),
                );

                if (_scheduleReminder) {
                  await widget.provider.updateNotificationPrefs(
                    widget.provider.notificationPrefs.copyWith(
                      zenfiReminderEnabled: true,
                      zenfiUpdateDay: nextUpdate.day.clamp(1, 28),
                    ),
                  );
                }

                final message = _scheduleReminder
                    ? 'Score guardado ($parsedScore pts) y recordatorio programado el día ${nextUpdate.day}.'
                    : 'Score guardado ($parsedScore pts).';
                if (context.mounted) Navigator.pop(context, message);
              },
              child: const Text('Guardar registro'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;

  const _MetricPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
