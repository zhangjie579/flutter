import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/cupertino.dart';

/// 通过这个类依赖注入，可以获取Widget树，找出到底是哪个widget出了问题
/// 导入: import 'kc_debug/kc_debug_dump.dart';
class KcDebugDumpWidgetTree {

  static KcDebugDumpWidgetTree instance = KcDebugDumpWidgetTree();

  String Function(Widget)? dumpWidgetBlock;

  // String Function(BuildContext context)? dumpWidgetTreeWithContextBlock;

  String Function(Element element)? dumpWidgetTreeWithElementBlock;

  // String Function(RenderObject renderObject)? dumpElementTreeWithRenderObjectBlock;

  String dumpWidgetTree(Widget widget) {
    return dumpWidgetBlock != null ? dumpWidgetBlock!(widget) : "未知...";
  }

  /// 通过[BuildContext] 获取 [Widget] 树
  // String dumpWidgetTreeWithContext(BuildContext context) {
  //   return dumpWidgetTreeWithContextBlock != null ? dumpWidgetTreeWithContextBlock!(context) : "未知...";
  // }

  /// 通过[Element] 获取 [Widget] 树
  String dumpWidgetTreeWithElement(Element element) {
    // return element.kc_debugParentChain(onlyDumpLocalCreationLocation: true) ?? "";
    return dumpWidgetTreeWithElementBlock != null ? dumpWidgetTreeWithElementBlock!(element) : "未知...";
  }

/// 通过[RenderObject] 获取 [Widget] 树
// String dumpElementTreeWithRenderObject(RenderObject renderObject) {
//   return dumpElementTreeWithRenderObjectBlock != null ? dumpElementTreeWithRenderObjectBlock!(renderObject) : "未知...";
// }

  /// 通过[Element] 获取 [Widget] 源码位置
  Map<String, dynamic>? sourceForElement(Element element) {
    final inspector = WidgetInspectorService.instance;
    if (!inspector.isWidgetCreationTracked()) return null;
    try {
      // Flutter exposes source locations through Inspector diagnostics in debug builds.
      // ignore: invalid_use_of_visible_for_testing_member
      final delegate = InspectorSerializationDelegate(service: inspector, subtreeDepth: 0);
      final json = element.toDiagnosticsNode().toJsonMap(delegate);
      final location = json['creationLocation'];
      if (location is! Map) return null;
      final file = location['file'];
      final line = location['line'];
      final column = location['column'];
      if (file is! String || line is! int || column is! int) return null;
      if (json['createdByLocalProject'] == null || json['createdByLocalProject'] == false) return null;
      final uri = Uri.tryParse(file);
      final path = uri?.scheme == 'file' ? uri!.toFilePath() : file;

      return {
        "widget": element.widget.runtimeType.toString(),
        "file": path,
        "line": line,
        "column": column
      };
    } catch (_) {
      return null;
    }
  }

  /// 找到第一个本地元素的源码位置
  Map<String, dynamic>? firstLocalSourceForElement(Element element) {
    Map<String, dynamic>? result = sourceForElement(element);

    if (result != null) {
      return result;
    }

    element.visitAncestorElements((ancestor) {
      result = sourceForElement(ancestor);
      return result != null ? false : true; // false 表示停止遍历
    });

    return result;
  }

}

extension KcDebugHelperElement on Element {
  /// 获取元素链
  /// 是否只dump本地创建的
  String? kc_debugParentChain({bool onlyDumpLocalCreationLocation = true}) {
    List<Element> elementChain = debugGetDiagnosticChain();

    List<Element> elements = [];
    List<String> locations = [];

    /// 过滤出本地的
    for (final element in elementChain) {
      if (onlyDumpLocalCreationLocation) {
        String? location = kc_debugLocalCreationLocation(element);
        if (location != null) {
          locations.add(location);
          elements.add(element);
        }
        // if (debugIsLocalCreationLocation(element)) {
        //   elements.add(element);
        // }
      }
    }

    int i = 0;

    StringBuffer buffer = StringBuffer();

    List<String> locationsReversed = locations.reversed.toList();
    bool hasLocation = !locations.isEmpty;

    for (final element in elements.reversed) {
      final Widget widget = element.widget;
      // debugPrint('元素链: ${widget.runtimeType}');

      buffer.write("  " * i);
      buffer.write(widget.toString());
      if (hasLocation) {
        buffer.write(locationsReversed[i]);
      }
      buffer.write("\n");

      i++;
    }

    String result = buffer.toString();

    debugger();

    return result;
  }

  /// 获取元素链
  String? get zp_debugParentChain {
    List<Element>? elementChain = this.debugGetDiagnosticChain();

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

  String kc_debugWidgetTree({bool onlyDumpLocalCreationLocation = true}) {
    return kc_debugParentChain(onlyDumpLocalCreationLocation: onlyDumpLocalCreationLocation) ?? "";
    // return KcDebugDumpWidgetTree.instance.dumpWidgetTreeWithElement(this);
  }

  /// 获取第1个本地元素的源码位置
  String get kc_firstLocalSourceInfo {
    return KcDebugDumpWidgetTree.instance.firstLocalSourceForElement(this)?.toString() ?? "";
  }
}

extension kcDebugDumpWidgetTreeExt on BuildContext {
  String kc_debugWidgetTree({bool onlyDumpLocalCreationLocation = true}) {
    if (this is Element == false) {
      return "未知...";
    }

    Element? element = this as Element?;

    if (element == null) {
      return "未知...";
    }

    return element.kc_debugWidgetTree(onlyDumpLocalCreationLocation: onlyDumpLocalCreationLocation);
  }

  /// 获取第1个本地元素的源码位置
  String get kc_firstLocalSourceInfo {
    if (this is Element) {
      return (this as Element).kc_firstLocalSourceInfo;
    } else {
      return "未知...";
    }
  }
}

extension kcDebugDumpWidgetTreeWidgetExt on Widget {
  String kc_debugWidgetTree({bool onlyDumpLocalCreationLocation = true}) {
    return this.toStringDeep();
  }
}

extension kcDebugDumpWidgetTreeRenderObjectExt on RenderObject {
  String kc_debugWidgetTree({bool onlyDumpLocalCreationLocation = true}) {
    if (debugCreator is DebugCreator == false) {
      return "未知...";
    }

    final DebugCreator creator = debugCreator as DebugCreator;
    final Element element = creator.element;

    return element.kc_debugWidgetTree(onlyDumpLocalCreationLocation: onlyDumpLocalCreationLocation);
    // return KcDebugDumpWidgetTree.instance.dumpWidgetTreeWithElement(element);
  }

  /// 获取第1个本地元素的源码位置
  String get kc_firstLocalSourceInfo {
    if (debugCreator is DebugCreator == false) {
      return "未知...";
    }

    final DebugCreator creator = debugCreator as DebugCreator;
    final Element element = creator.element;

    return element.kc_firstLocalSourceInfo;
  }
}