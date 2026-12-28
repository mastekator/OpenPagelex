import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Moves the focus of a screen reader to the widget with [key] when it has been drawn.
void moveReaderFocus(GlobalKey key) =>
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => key.currentContext?.findRenderObject()?.sendSemanticsEvent(
        const FocusSemanticEvent(),
      ),
    );
