import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/finance_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/formatters.dart';
import '../widgets/text_controller_scope.dart';

class AiAdvisorScreen extends StatefulWidget {
  const AiAdvisorScreen({super.key});

  @override
  State<AiAdvisorScreen> createState() => _AiAdvisorScreenState();
}

class _AiAdvisorScreenState extends State<AiAdvisorScreen> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  List<String> _pendingImagePaths = [];
  String? _pendingDocumentPath;
  String? _pendingAttachmentName;
  bool _userScrolledUp = false;
  int _lastMsgCount = 0;
  bool _wasThinking = false;

  static const List<String> _quickPrompts = [
    'Tengo \$5,000 extra, ¿a qué tarjeta conviene abonarlos?',
    '¿Cómo está mi salario y flujo libre del mes?',
    'Compara Avalancha vs Bola de Nieve con \$3,000/mes',
    '¿Cuánto he gastado este mes por categoría?',
    'Proyección de mis Cetes y ahorros a 6 meses',
  ];

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_handleScroll);
  }

  void _handleScroll() {
    if (!_scrollCtrl.hasClients) return;
    final pos = _scrollCtrl.position;
    _userScrolledUp = (pos.maxScrollExtent - pos.pixels) > 120;
  }

  void _scrollToBottomIfAllowed({bool force = false}) {
    if (!force && _userScrolledUp) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_handleScroll);
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _clearAttachment() {
    setState(() {
      _pendingImagePaths = [];
      _pendingDocumentPath = null;
      _pendingAttachmentName = null;
    });
  }

  Future<void> _showAttachmentPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Adjuntar para analizar 100% local',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.surfaceElevated,
                  child: Icon(
                    Icons.photo_library_outlined,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text('Adjuntar imágenes (hasta 5 fotos)'),
                subtitle: Text(
                  'Capturas de préstamos/créditos, tickets, promos de MSI o bancos',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picked = await FilePicker.pickFiles(
                    type: FileType.image,
                  );
                  final paths = picked
                      .map((f) => f.path)
                      .whereType<String>()
                      .toList();
                  if (paths.isNotEmpty && mounted) {
                    final combined = <String>[
                      ..._pendingImagePaths,
                      ...paths.where((p) => !_pendingImagePaths.contains(p)),
                    ].take(5).toList();
                    setState(() {
                      _pendingImagePaths = combined;
                      _pendingDocumentPath = null;
                      _pendingAttachmentName = null;
                    });
                  }
                },
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.surfaceElevated,
                  child: Icon(
                    Icons.description_outlined,
                    color: AppColors.green,
                  ),
                ),
                title: const Text('Adjuntar documento (PDF / TXT)'),
                subtitle: Text(
                  'Contrato de TDC, carátula de préstamo, CAT o estado de cuenta',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(ctx);
                  final picked = await FilePicker.pickFiles(
                    type: FileType.custom,
                    allowedExtensions: ['pdf', 'txt', 'csv'],
                  );
                  if (picked.isNotEmpty &&
                      picked.first.path != null &&
                      mounted) {
                    setState(() {
                      _pendingDocumentPath = picked.first.path;
                      _pendingImagePaths = [];
                      _pendingAttachmentName = picked.first.name;
                    });
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _send(String text) async {
    final imgs = List<String>.from(_pendingImagePaths);
    final doc = _pendingDocumentPath;
    final name = _pendingAttachmentName;
    if (text.trim().isEmpty && imgs.isEmpty && doc == null) return;

    _inputCtrl.clear();
    _clearAttachment();
    _userScrolledUp = false;
    _scrollToBottomIfAllowed(force: true);

    await context.read<FinanceProvider>().sendAdvisorQuestion(
      text,
      imagePaths: imgs,
      documentPath: doc,
      attachmentName: name,
    );
    _scrollToBottomIfAllowed();
  }

  Future<void> _showChatHistorySheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Consumer<FinanceProvider>(
        builder: (ctx, provider, _) {
          final sessions = provider.savedChatSessions;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Historial de chats con Cify',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${sessions.length} ${sessions.length == 1 ? 'chat' : 'chats'} • Espacio usado: ${Formatters.formatBytes(provider.totalChatStorageBytes)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          await provider.startNewChatSession();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.add_comment_outlined, size: 17),
                        label: const Text('Nuevo chat'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (sessions.isEmpty)
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        'Aún no tienes conversaciones guardadas.\nToca «Nuevo chat» para archivar esta conversación y empezar otra.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(ctx).size.height * 0.52,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: sessions.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final s = sessions[i];
                          final dateStr = Formatters.shortDate(s.updatedAt);
                          final sizeStr = Formatters.formatBytes(
                            provider.estimateChatSessionBytes(s),
                          );
                          return Material(
                            color: AppColors.surfaceElevated,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: AppColors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: AppColors.surface,
                                child: Icon(
                                  Icons.auto_awesome_rounded,
                                  color: AppColors.primary,
                                  size: 18,
                                ),
                              ),
                              title: Text(
                                s.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '$dateStr • ${s.messages.length} msgs • $sizeStr',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              trailing: PopupMenuButton<String>(
                                color: AppColors.surface,
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  color: AppColors.textSecondary,
                                  size: 20,
                                ),
                                onSelected: (action) async {
                                  if (action == 'rename') {
                                    final nextName = await showDialog<String>(
                                      context: ctx,
                                      builder: (_) => TextControllerScope(
                                        initialTexts: [s.title],
                                        builder: (dCtx, controllers) {
                                          final ctrl = controllers[0];
                                          return AlertDialog(
                                            backgroundColor: AppColors.surface,
                                            title: const Text('Renombrar chat'),
                                            content: TextField(
                                              controller: ctrl,
                                              decoration: const InputDecoration(
                                                labelText:
                                                    'Nombre de la conversación',
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(dCtx),
                                                child: const Text('Cancelar'),
                                              ),
                                              ElevatedButton(
                                                onPressed: () => Navigator.pop(
                                                  dCtx,
                                                  ctrl.text.trim(),
                                                ),
                                                child: const Text('Guardar'),
                                              ),
                                            ],
                                          );
                                        },
                                      ),
                                    );
                                    if (nextName != null &&
                                        nextName.isNotEmpty) {
                                      await provider.renameChatSession(
                                        s.id,
                                        nextName,
                                      );
                                    }
                                  } else if (action == 'delete') {
                                    await provider.deleteChatSession(s.id);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Renombrar'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      'Eliminar este chat',
                                      style: TextStyle(color: AppColors.red),
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () async {
                                await provider.loadChatSession(s);
                                if (ctx.mounted) Navigator.pop(ctx);
                              },
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FinanceProvider>();
    final messages = provider.chatMessages;

    if (messages.length != _lastMsgCount ||
        provider.isAdvisorThinking != _wasThinking) {
      _lastMsgCount = messages.length;
      _wasThinking = provider.isAdvisorThinking;
      _scrollToBottomIfAllowed();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cify · Asesor IA'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Historial de chats',
            onPressed: () => _showChatHistorySheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: 'Guardar chat y empezar uno nuevo',
            onPressed: () async {
              await provider.startNewChatSession();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Conversación guardada en el historial. ¡Nuevo chat listo!',
                    ),
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Limpiar conversación actual',
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  backgroundColor: AppColors.surface,
                  title: const Text('Limpiar conversación'),
                  content: const Text(
                    '¿Deseas borrar los mensajes de la conversación actual con Cify?',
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
                      child: const Text('Limpiar'),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                provider.clearChat();
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Quick suggestion chips
          SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(_quickPrompts.length, (index) {
                final prompt = _quickPrompts[index];
                return Padding(
                  padding: EdgeInsets.only(
                    right: index < _quickPrompts.length - 1 ? 8 : 0,
                  ),
                  child: ActionChip(
                    backgroundColor: AppColors.surfaceElevated,
                    side: BorderSide(color: AppColors.border),
                    label: Text(
                      prompt,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    onPressed: () => _send(prompt),
                  ),
                );
              }),
            ),
          ),

          const SizedBox(height: 8),

          // Chat list
          Expanded(
            child: ListView.builder(
              controller: _scrollCtrl,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              itemCount: messages.length + (provider.isAdvisorThinking ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == messages.length && provider.isAdvisorThinking) {
                  return const _ThinkingBubble();
                }
                final msg = messages[index];
                return TweenAnimationBuilder<double>(
                  key: ValueKey(msg.id),
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: Align(
                    alignment: msg.isUser
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.85,
                      ),
                      decoration: BoxDecoration(
                        color: msg.isUser
                            ? AppColors.primary
                            : AppColors.surface,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18),
                          topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(msg.isUser ? 18 : 6),
                          bottomRight: Radius.circular(msg.isUser ? 6 : 18),
                        ),
                        border: msg.isUser
                            ? null
                            : Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!msg.isUser) ...[
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Cify',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    Clipboard.setData(
                                      ClipboardData(text: msg.text),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Respuesta copiada'),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.copy_rounded,
                                      size: 14,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                          ],
                          SelectionArea(
                            child: msg.isUser
                                ? _UserBubbleContent(text: msg.text)
                                : _RichAdvisorText(text: msg.text),
                          ),
                          if (msg.isUser) ...[
                            const SizedBox(height: 4),
                            Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  final cleanCopy = msg.text
                                      .split('\n')
                                      .where((l) {
                                        final t = l.trim();
                                        return !(t.startsWith('[IMG:') &&
                                                t.endsWith(']')) &&
                                            !(t.startsWith('[DOC:') &&
                                                t.endsWith(']'));
                                      })
                                      .join('\n')
                                      .trim();
                                  Clipboard.setData(
                                    ClipboardData(
                                      text: cleanCopy.isNotEmpty
                                          ? cleanCopy
                                          : msg.text,
                                    ),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Mensaje copiado'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.copy_rounded,
                                    size: 13,
                                    color: AppColors.onPrimary.withValues(
                                      alpha: 0.78,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Input Bar + optional Attachment Preview
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_pendingImagePaths.isNotEmpty)
                    SizedBox(
                      height: 62,
                      child: ListView.separated(
                        padding: const EdgeInsets.only(bottom: 8, left: 4),
                        scrollDirection: Axis.horizontal,
                        itemCount: _pendingImagePaths.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final imgPath = _pendingImagePaths[idx];
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: File(imgPath).existsSync()
                                    ? Image.file(
                                        File(imgPath),
                                        width: 54,
                                        height: 54,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => Container(
                                          width: 54,
                                          height: 54,
                                          color: AppColors.surfaceElevated,
                                          child: Icon(
                                            Icons.broken_image_outlined,
                                            size: 20,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        width: 54,
                                        height: 54,
                                        color: AppColors.surfaceElevated,
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          size: 20,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                              ),
                              Positioned(
                                top: -4,
                                right: -4,
                                child: GestureDetector(
                                  onTap: () => setState(() {
                                    _pendingImagePaths.removeAt(idx);
                                  }),
                                  child: Container(
                                    width: 20,
                                    height: 20,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF0B0E14),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    )
                  else if (_pendingAttachmentName != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8, left: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 18,
                            color: AppColors.green,
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 210),
                            child: Text(
                              _pendingAttachmentName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          InkWell(
                            onTap: _clearAttachment,
                            child: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.attach_file_rounded,
                          color: AppColors.primary,
                        ),
                        tooltip: 'Adjuntar imagen o PDF',
                        onPressed: provider.isAdvisorThinking
                            ? null
                            : _showAttachmentPicker,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _send,
                          decoration: InputDecoration(
                            hintText: _pendingAttachmentName != null
                                ? '¿Qué quieres preguntar sobre este archivo?'
                                : 'Pregúntale a tu asesor o adjunta un PDF/foto...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                        ),
                        icon: const Icon(Icons.send_rounded),
                        onPressed: provider.isAdvisorThinking
                            ? null
                            : () => _send(_inputCtrl.text),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders Gemini Nano / local advisor markdown cleanly without raw `*` or `**`.
class _RichAdvisorText extends StatelessWidget {
  final String text;
  const _RichAdvisorText({required this.text});

  List<InlineSpan> _parseInline(String line, TextStyle base) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*');
    var cursor = 0;

    for (final match in tokenRegex.allMatches(line)) {
      if (match.start > cursor) {
        spans.add(
          TextSpan(text: line.substring(cursor, match.start), style: base),
        );
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: base.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: base.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }

    if (cursor < line.length) {
      spans.add(
        TextSpan(
          text: line.substring(cursor).replaceAll('**', ''),
          style: base,
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = TextStyle(
      color: AppColors.textPrimary,
      fontSize: 14,
      height: 1.45,
      fontWeight: FontWeight.w400,
    );
    final rawLines = text.split('\n');
    final widgets = <Widget>[];

    for (var i = 0; i < rawLines.length; i++) {
      var line = rawLines[i].trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Clean markdown headings ("### Title" -> bold title)
      final headingMatch = RegExp(r'^#{1,4}\s+(.+)$').firstMatch(line.trim());
      if (headingMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Text(
              headingMatch.group(1)!.replaceAll('**', ''),
              style: baseStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                fontSize: 14.5,
              ),
            ),
          ),
        );
        continue;
      }

      // Clean bullet points ("* ", "- ", "• ")
      final bulletMatch = RegExp(r'^\s*(?:\*|-|•)\s+(.+)$').firstMatch(line);
      if (bulletMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: 1, right: 8),
                  child: Text(
                    '•',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: _parseInline(bulletMatch.group(1)!, baseStyle),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text.rich(TextSpan(children: _parseInline(line, baseStyle))),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }
}

/// Minimal animated 3-dot thinking bubble (model-agnostic).
class _ThinkingBubble extends StatefulWidget {
  const _ThinkingBubble();

  @override
  State<_ThinkingBubble> createState() => _ThinkingBubbleState();
}

class _ThinkingBubbleState extends State<_ThinkingBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(6),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: AppColors.border),
        ),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (_, _) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (i) {
                final phase = (_controller.value - i * 0.2) % 1.0;
                final bounce = phase < 0.5 ? phase * 2.0 : (1.0 - phase) * 2.0;
                return Transform.translate(
                  offset: Offset(0, -3.5 * bounce),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: (0.4 + 0.6 * bounce).clamp(0.35, 1.0),
                      ),
                      shape: BoxShape.circle,
                    ),
                  ),
                );
              }),
            );
          },
        ),
      ),
    );
  }
}

/// Renders user chat bubble content with real small image thumbnails (no emoji)
/// and clean Material chips for attached documents.
class _UserBubbleContent extends StatelessWidget {
  final String text;

  const _UserBubbleContent({required this.text});

  @override
  Widget build(BuildContext context) {
    final imagePaths = <String>[];
    final docNames = <String>[];
    final bodyLines = <String>[];

    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('[IMG:') && trimmed.endsWith(']')) {
        imagePaths.add(trimmed.substring(5, trimmed.length - 1));
      } else if (trimmed.startsWith('[DOC:') && trimmed.endsWith(']')) {
        docNames.add(trimmed.substring(5, trimmed.length - 1));
      } else {
        bodyLines.add(line);
      }
    }

    final bodyText = bodyLines.join('\n').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (imagePaths.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: imagePaths.map((p) {
              final f = File(p);
              return ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: f.existsSync()
                    ? Image.file(
                        f,
                        width: 58,
                        height: 58,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 58,
                          height: 58,
                          color: AppColors.onPrimary.withValues(alpha: 0.2),
                          child: Icon(
                            Icons.image_outlined,
                            size: 22,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      )
                    : Container(
                        width: 58,
                        height: 58,
                        color: AppColors.onPrimary.withValues(alpha: 0.2),
                        child: Icon(
                          Icons.image_outlined,
                          size: 22,
                          color: AppColors.onPrimary,
                        ),
                      ),
              );
            }).toList(),
          ),
          if (bodyText.isNotEmpty) const SizedBox(height: 8),
        ],
        if (docNames.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: docNames
                .map(
                  (name) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.onPrimary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 14,
                          color: AppColors.onPrimary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.onPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
          if (bodyText.isNotEmpty) const SizedBox(height: 8),
        ],
        if (bodyText.isNotEmpty)
          Text(
            bodyText,
            style: TextStyle(
              color: AppColors.onPrimary,
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}
