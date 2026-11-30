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
    return MediaQuery.sizeOf(context).width < 600
        ? Dialog.fullscreen(child: labeledContent)
        : Dialog(
            constraints: const BoxConstraints(maxWidth: 900),
            clipBehavior: Clip.antiAlias,
            child: labeledContent,
          );
  }
}
