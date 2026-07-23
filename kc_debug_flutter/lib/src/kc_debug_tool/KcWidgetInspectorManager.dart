import 'dart:developer';

import 'package:flutter/cupertino.dart';
import 'package:flutter/widgets.dart';

import 'kc_debug_widget_helper.dart';
import 'kc_flutter_inspector_service.dart';

class KcWidgetInspectorManager {

  static final KcWidgetInspectorManager instance = KcWidgetInspectorManager();

  /// 查找颜色, 从下往上查
  /// startElement: 从这个点往上查
  static List<KcFlutterInspectorNode> findColorWidget({required Element startElement, bool onlyTopPage = true, Color? color}) {
    return findWidget(startElement: startElement, onlyTopPage: onlyTopPage, findWidgetBlock: (Element element, Widget widget) {
      return KcDebugFindWidgetHelper.isColorWidget(element: element, widget: widget, previousElement: null, color: color, decodeStackChild: false);
    });
  }

  /// 查找图片, 从下往上查
  /// startElement: 从这个点往上查
  static List<KcFlutterInspectorNode> findImageWidget({required Element startElement, bool onlyTopPage = true}) {
    return findWidget(startElement: startElement, onlyTopPage: onlyTopPage, findWidgetBlock: (Element element, Widget widget) {
      return KcDebugFindWidgetHelper.isImageWidget(element: element, widget: widget, previousElement: null, decodeStackChild: false);
    });
  }

  /// 查找渐变色, 从下往上查
  /// startElement: 从这个点往上查
  static List<KcFlutterInspectorNode> findGradientWidget({required Element startElement, bool onlyTopPage = true}) {
    return findWidget(startElement: startElement, onlyTopPage: onlyTopPage, findWidgetBlock: (Element element, Widget widget) {
      return KcDebugFindWidgetHelper.hasGradientWidget(element: element, widget: widget, previousElement: null, decodeStackChild: false);
    });
  }

  /// 圆角, 从下往上查
  static List<KcFlutterInspectorNode> findBorderRadiusWidget({required Element startElement, bool onlyTopPage = true, BorderRadius? borderRadius}) {
    return findWidget(startElement: startElement, onlyTopPage: onlyTopPage, findWidgetBlock: (Element element, Widget widget) {
      return KcDebugFindWidgetHelper.isBorderRadiusWidget(element: element, widget: widget, borderRadius: borderRadius);
    });
  }

  /// 边框颜色, 从下往上查
  static List<KcFlutterInspectorNode> findBorderColorWidget({required Element startElement, bool onlyTopPage = true, Color? color}) {
    return findWidget(startElement: startElement, onlyTopPage: onlyTopPage, findWidgetBlock: (Element element, Widget widget) {
      return KcDebugFindWidgetHelper.isBorderColorWidget(element: element, widget: widget, color: color);
    });
  }

  static List<KcFlutterInspectorNode> findWidget({required Element startElement, required bool Function(Element element, Widget widget) findWidgetBlock, bool onlyTopPage = true}) {
    /// 遍历children
    forEachChildren(KcFlutterInspectorNode node, int? endIndex, List<KcFlutterInspectorNode> results) {
      for (int i = 0; i < node.children.length; i++) {
        // 只处理它前面的node
        if (endIndex != null && i >= endIndex) {
          break;
        }

        KcFlutterInspectorNode child = node.children[i];

        if (child.element != null && child.widget != null) {
          bool find = findWidgetBlock(child.element!, child.widget!);

          if (find) {
            results.add(child);
          }

          if (child.children.isNotEmpty) {
            // 这是另一个分叉, 都要遍历
            forEachChildren(child, null, results);
          }
        }
      }
    }

    KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: onlyTopPage);

    KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);

    if (startNode == null) {
      return [];
    }

    KcFlutterInspectorNode? previousNode;
    KcFlutterInspectorNode? currentNode = startNode;

    List<KcFlutterInspectorNode> results = [];

    while (currentNode != null) {
      if (currentNode.element != null && currentNode.widget != null) {
        bool find = findWidgetBlock(currentNode.element!, currentNode.widget!);

        if (find) {
          results.add(currentNode);
        }
      }

      // 处理stack
      if (currentNode.widget is Stack && currentNode.children.length > 1) {
        int index = currentNode.children.indexWhere((item) => item.element == previousNode?.element);

        forEachChildren(currentNode, index == -1 ? null : index, results);
      }

      previousNode = currentNode;
      currentNode = currentNode.parent;
    }

    List<String> stack = [];

    for (int i = 0; i < results.length; i++) {
      KcFlutterInspectorNode node = results[i];

      String nodeStr = node.dumpParentChain();

      debugPrint("\n==========================\n");
      debugPrint(nodeStr);

      stack.add(nodeStr);
    }

    String dumpStr = stack.join("\n\n==========================\n\n");

    /// 用于断点卡主
    debugger();

    return results;
  }
}