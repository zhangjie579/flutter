
import 'dart:developer';

import 'package:flutter/cupertino.dart';

extension ZPDebugHelperBuildContext on BuildContext {
  /// 获取元素链
  String? get zp_debugParentChain {
    if (this is Element == false) {
      return null;
    }

    Element? element = this as Element?;

    List<Element>? elementChain = element?.debugGetDiagnosticChain();

    if (elementChain == null) {
      return null;
    }

    int i = 0;

    StringBuffer buffer = StringBuffer();

    for (final element in elementChain.reversed) {
      final Widget widget = element.widget;
      // debugPrint('元素链: ${widget.runtimeType}');

      buffer.write("  " * i);
      buffer.write(widget.toString());
      buffer.write("\n");

      i++;
    }

    String result = buffer.toString();

    return result;
  }
}

extension ZPDebugHelperRenderObject on RenderObject {
  /// 获取元素链
  String? get zp_debugParentChain {
    if (debugCreator is DebugCreator == false) {
      return null;
    }

    final DebugCreator creator = debugCreator as DebugCreator;
    final Element element = creator.element;

    return element.zp_debugParentChain;
  }
}