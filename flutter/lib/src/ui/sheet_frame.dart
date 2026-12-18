// Every sheet over the map goes through this. A sheet is as wide as it needs up
// to its own cap, as tall as its content up to the space it was given, and it
// scrolls inside that space with a visible bar - so no panel runs off the bottom
// of a phone in landscape, and a player can see there is more below the fold.
import 'package:flutter/material.dart';

class SheetFrame extends StatefulWidget {
  const SheetFrame({super.key, required this.width, required this.child});

  /// The widest the sheet may be. Narrower screens win.
  final double width;
  final Widget child;

  @override
  State<SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<SheetFrame> {
  final ScrollController scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxWidth =
            constraints.maxWidth.isFinite ? (widget.width < constraints.maxWidth ? widget.width : constraints.maxWidth) : widget.width;
        final double maxHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 640;
        return PrimaryScrollController(
          controller: scroll,
          child: Scrollbar(
            controller: scroll,
            thumbVisibility: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
              child: widget.child,
            ),
          ),
        );
      },
    );
  }
}
