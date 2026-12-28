import 'package:flutter/material.dart';

class CustomModal extends StatelessWidget {
  final String? title;
  final Widget? titleWidget;
  final Widget? content;
  final List<Widget>? actions;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;
  final bool scrollable;

  const CustomModal({super.key, this.title, this.titleWidget, this.content, this.actions, this.width, this.height, this.padding = const EdgeInsets.all(24.0), this.scrollable = true});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mediaSize = MediaQuery.of(context).size;
    final isMobile = mediaSize.width < 600;
    final double hPad = isMobile ? 16.0 : 24.0;
    final double vPad = isMobile ? 16.0 : 24.0;

    return Dialog(
      insetPadding: isMobile
          ? const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0)
          : const EdgeInsets.symmetric(horizontal: 40.0, vertical: 24.0),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      elevation: 8,
      insetAnimationDuration: Duration.zero, // Elimina la animación costosa de layout al abrir el teclado
      backgroundColor: Colors.transparent, // El fondo lo maneja el Container con decoración
      child: Material(
        type: MaterialType.card,
        color: theme.dialogBackgroundColor,
        borderRadius: BorderRadius.circular(12.0),
        clipBehavior: Clip.hardEdge, // hardEdge es mucho más eficiente que antiAlias durante redibujados
        child: Container(
          width: width ?? 400,
          constraints: BoxConstraints(
            maxWidth: mediaSize.width - 32,
            maxHeight: mediaSize.height - 40,
          ),
          height: height,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Título fijo arriba
            if (titleWidget != null)
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, 8),
                child: titleWidget!,
              )
            else if (title != null)
              Padding(
                padding: EdgeInsets.fromLTRB(hPad, vPad, hPad, 8),
                child: Text(
                  title!,
                  style: isMobile
                      ? theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)
                      : theme.textTheme.titleLarge,
                ),
              ),
            
            // Contenido (Scrollable o no)
            if (content != null)
              Flexible(
                child: scrollable
                    ? SingleChildScrollView(
                        padding: EdgeInsets.only(left: hPad, right: hPad, top: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            content!,
                            if (isMobile && actions != null && actions!.isNotEmpty)
                              Padding(
                                padding: EdgeInsets.only(top: 16.0, bottom: vPad),
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 10.0,
                                  runSpacing: 10.0,
                                  children: actions!,
                                ),
                              ),
                          ],
                        ),
                      )
                    : Padding(
                        padding: EdgeInsets.only(left: hPad, right: hPad, top: 12),
                        child: content!,
                      ),
              ),

            // Acciones fijas abajo (en Escritorio o si no es scrollable)
            if ((!isMobile || !scrollable) && actions != null && actions!.isNotEmpty)
              Padding(
                padding: EdgeInsets.all(vPad),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 10.0,
                  runSpacing: 10.0,
                  children: actions!,
                ),
              ),
          ],
        ),
      ),
    ));
  }
}
