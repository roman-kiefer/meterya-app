import 'package:flutter/material.dart';

class AdaptiveFormDialog extends StatelessWidget {
  final String title;
  final String closeLabel;
  final VoidCallback? onClose;
  final Widget child;

  const AdaptiveFormDialog({
    super.key,
    required this.title,
    required this.closeLabel,
    required this.onClose,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 8, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              IconButton(
                tooltip: closeLabel,
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
    final labeledContent = Semantics(
      namesRoute: true,
      scopesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: content,
    );
    final fullscreen = MediaQuery.sizeOf(context).width < 600;
    // Keep the same dialog subtree so resizing preserves focus and scroll state.
    return Dialog(
      constraints: fullscreen
          ? const BoxConstraints.expand()
          : const BoxConstraints(maxWidth: 900),
      insetPadding: fullscreen ? EdgeInsets.zero : null,
      shape: fullscreen ? const RoundedRectangleBorder() : null,
      elevation: fullscreen ? 0 : null,
      backgroundColor: fullscreen
          ? DialogTheme.of(context).backgroundColor ??
                Theme.of(context).colorScheme.surface
          : null,
      clipBehavior: Clip.antiAlias,
      child: labeledContent,
    );
  }
}
