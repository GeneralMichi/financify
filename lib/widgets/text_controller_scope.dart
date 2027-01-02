import 'package:material_ui/material_ui.dart';

/// Owns one or more [TextEditingController] instances for the full lifetime of
/// a dialog or modal bottom sheet, disposing them safely in [State.dispose]
/// after the route's exit animation completes.
class TextControllerScope extends StatefulWidget {
  final List<String> initialTexts;
  final Widget Function(
    BuildContext context,
    List<TextEditingController> controllers,
  )
  builder;

  const TextControllerScope({
    super.key,
    required this.initialTexts,
    required this.builder,
  });

  @override
  State<TextControllerScope> createState() => _TextControllerScopeState();
}

class _TextControllerScopeState extends State<TextControllerScope> {
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = widget.initialTexts
        .map((text) => TextEditingController(text: text))
        .toList(growable: false);
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}
