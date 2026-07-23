
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'kc_debug_widget_helper.dart';

/// 查询widget结果
class KcDebugFindWidgetModel {

  /// 要查询的节点
  final Element element;

  final Widget widget;

  /// widget 名称
  final String widgetName;

  /// 要查询节点前后范围组成的list
  final List<Element> elementRange;

  /// 查询节点前后的节点，组成的tree
  final String widgetTree;

  @override
  String toString() {
    // DiagnosticPropertiesBuilder builder = DiagnosticPropertiesBuilder();
    //
    // widget.debugFillProperties(builder);
    //
    // List<DiagnosticsNode> properties = builder.properties;

    // widget有 _location 但是不能访问
    // DebugCreator;
    // Object? debugCreator = element.renderObject?.debugCreator;

    return "name: $widgetName, widgetTree: $widgetTree";
  }

  KcDebugFindWidgetModel({ required this.element, required this.elementRange }) :
        widget = element.widget,
        widgetName = element.widget.toString(),
        widgetTree = elementRange.map((item) => item.widget == element.widget ? "😄${item.widget.toStringShort()}" : item.widget.toStringShort()).join("->");

  /// 格式化结果
  static List<KcDebugFindWidgetModel> makeWidgetResultModels({required List<Element> elementChain, required List<int> indexs, String? treeWidgetName}) {
    List<int> list = [];

    List<KcDebugFindWidgetModel> models = [];

    int range = 6;

    for (int index = 0; index < indexs.length; index++) {
      int indexsIndex = indexs[index];

      if (list.contains(indexsIndex)) {
        continue;
      }

      list.add(indexsIndex);

      Element element = elementChain[indexsIndex];

      Widget widget = element.widget;

      // 结束了
      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }

      int start = indexsIndex - range >= 0 ? indexsIndex - range : 0;
      int end = indexsIndex + range < elementChain.length ? indexsIndex + range : elementChain.length - 1;

      List<Element> elements = elementChain.sublist(start, end);

      KcDebugFindWidgetModel model = KcDebugFindWidgetModel(element: element, elementRange: elements);

      models.add(model);
    }

    String logStr = models.map((item) => item.toString()).join("\n");

    print("\n============================\n $logStr \n=====================================\n");

    return models;
  }
}

/*
背景色
圆角
边框
渐变色
背景图

原理: 通过图层树从当前往上查找, 查到可能的widget，然后自己再根据flutter inspector去排查

1、根据查到的widget定位到flutter inspector - 这边会打印一个链，根据特殊的widget name来快速定位到那个实际要看的widget
  * 比如color: ColoredBox 这个可能会出现几十个，你通过这个去flutter inspector定位太复杂了, so才加上了那个widget tree
 */
extension KcDebugFindWidget on BuildContext {

  /// 通过图层树从当前往上查找
  List<int>? debugFindPropertyByChain(String propertyName, {Color? color, String? treeWidgetName}) {
    if (this is Element == false) {
      return null;
    }

    /*
    全局打印 Widget 树：debugDumpApp()
    全局打印 Render 树：debugDumpRenderTree()
    全局打印 Layer 树：debugDumpLayerTree()
    局部打印某个子树：toStringDeep() + visitChildren()

    debugDumpApp();
    debugDumpFocusTree();
    debugDumpLayerTree();
    debugDumpRenderTree();
     */

    // debugDumpFocusTree();

    // 展示的属性
    List<String> showPropertys = ["widget", "state"];

    Element? element = this as Element?;

    // element?.visitChildren((childElement) {
    //     print(childElement);
    // });

    List<Element>? elementChain = element?.debugGetDiagnosticChain();

    // List<Widget>? widgets = elementChain?.map((element) => element.widget).toList();

    List<int> indexs = [];

    if (propertyName == "color") {
      indexs = debugFindColorPropertyByChain(elementChain: elementChain, color: color) ?? [];
    }

    _dumpFindResultModels(elementChain!, indexs, treeWidgetName);

    print(indexs);

    return indexs;
  }

  /// 查找color
  /// treeWidgetName: 根widget的name, 表示到这就不往上查了
  List<int>? debugFindColorPropertyByChain({List<Element>? elementChain, Color? color, String? treeWidgetName}) {
    if (elementChain == null || elementChain.isEmpty) {
      elementChain = kc_debugElementChain;
    }

    if (elementChain == null || elementChain.isEmpty) {
      return null;
    }

    List<int> indexs = [];

    for (int index = 0; index < elementChain.length; index++) {
      Element element = elementChain[index];
      Widget widget = element.widget;

      Element? previousElement = index == 0 ? null : elementChain[index - 1];

      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }

      bool isFound = KcDebugFindWidgetHelper.isColorWidget(element: element, widget: widget, previousElement: previousElement, decodeStackChild: true, color: color);

      if (isFound) {
        indexs.add(index);
      }
    }

    _dumpFindResultModels(elementChain, indexs, treeWidgetName);

    return indexs;
  }

  /// 找圆角borderRadius
  List<int>? debugFindBorderRadiusPropertyByChain({List<Element>? elementChain, BorderRadius? borderRadius, String? treeWidgetName}) {
    if (elementChain == null || elementChain.isEmpty) {
      elementChain = kc_debugElementChain;
    }

    if (elementChain == null || elementChain.isEmpty) {
      return null;
    }

    List<int> indexs = [];

    /*
    1、使用 BoxDecoration + borderRadius
    2、ClipRRect
    3、Material + borderRadius
    4、InkWell
    5、Card
    6、PhysicalModel
     */

    for (int index = 0; index < elementChain.length; index++) {
      Element element = elementChain[index];
      Widget widget = element.widget;

      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }
      
      bool isBorderRadiusWidget = KcDebugFindWidgetHelper.isBorderRadiusWidget(element: element, widget: widget, borderRadius: borderRadius);
      
      if (isBorderRadiusWidget) {
        indexs.add(index);
      }
    }

    _dumpFindResultModels(elementChain, indexs, treeWidgetName);

    return indexs;
  }

  /// 查找背景图
  List<int>? debugFindbackgroundImageByChain({List<Element>? elementChain, String? treeWidgetName}) {
    if (elementChain == null || elementChain.isEmpty) {
      elementChain = kc_debugElementChain;
    }

    if (elementChain == null || elementChain.isEmpty) {
      return null;
    }

    List<int> indexs = [];

    for (int index = 0; index < elementChain.length; index++) {
      Element element = elementChain[index];
      Widget widget = element.widget;

      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }

      Element? previousElement = index > 0 ? elementChain[index - 1] : null;

      bool isImageWidget = KcDebugFindWidgetHelper.isImageWidget(element: element, widget: widget, previousElement: previousElement, decodeStackChild: true);

      if (isImageWidget) {
        indexs.add(index);
      }
    }

    _dumpFindResultModels(elementChain, indexs, treeWidgetName);

    return indexs;
  }

  /// 找边框颜色
  List<int>? debugFindBorderColorByChain({List<Element>? elementChain, Color? color, String? treeWidgetName}) {
    if (elementChain == null || elementChain.isEmpty) {
      elementChain = kc_debugElementChain;
    }

    if (elementChain == null || elementChain.isEmpty) {
      return null;
    }

    List<int> indexs = [];

    for (int index = 0; index < elementChain.length; index++) {
      Element element = elementChain[index];
      Widget widget = element.widget;

      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }

      bool isBorderColorWidget = KcDebugFindWidgetHelper.isBorderColorWidget(element: element, widget: widget, color: color);

      if (isBorderColorWidget) {
        indexs.add(index);
      }

    }

    _dumpFindResultModels(elementChain, indexs, treeWidgetName);

    return indexs;
  }

  /// 找渐变色
  List<int>? debugFindGradientByChain({List<Element>? elementChain, String? treeWidgetName}) {
    if (elementChain == null || elementChain.isEmpty) {
      elementChain = kc_debugElementChain;
    }

    if (elementChain == null || elementChain.isEmpty) {
      return null;
    }

    List<int> indexs = [];

    for (int index = 0; index < elementChain.length; index++) {
      Element element = elementChain[index];
      Widget widget = element.widget;

      Element? previousElement = index > 0 ? elementChain[index - 1] : null;

      if (treeWidgetName != null && widget.runtimeType.toString() == treeWidgetName) {
        break;
      }

      bool isFound = KcDebugFindWidgetHelper.hasGradientWidget(
        element: element,
        widget: widget,
        previousElement: previousElement,
        decodeStackChild: true,
      );

      if (isFound) {
        indexs.add(index);
      }
    }

    _dumpFindResultModels(elementChain, indexs, treeWidgetName);

    return indexs;
  }

  /// 打印发现的结果
  void _dumpFindResultModels(List<Element> elementChain, List<int> indexs, String? treeWidgetName) {
    List<KcDebugFindWidgetModel> models = KcDebugFindWidgetModel.makeWidgetResultModels(elementChain: elementChain, indexs: indexs, treeWidgetName: treeWidgetName);

    String str = KcDump.dumpParentChainWidgetTree(elementChain: elementChain, selectedIndexs: indexs, endWidgetName: treeWidgetName);

    print("");
  }
}

// class KcDebugHelpManager {
//   static DiagnosticsNode? findProperty(List<DiagnosticsNode> properties, String propertyName) {
//     if (propertyName == "color") {
//       return findColorProperty(properties);
//     } else {
//       try {
//         return properties.firstWhere((element) => element.name == propertyName);
//       } catch (e) {
//         return null;
//       }
//     }
//   }
//
//   /// 查找color
//   static DiagnosticsNode? findColorProperty(List<DiagnosticsNode> properties) {
//     DiagnosticsNode? node;
//
//     // color
//     try {
//       node = properties.firstWhere((element) => element.name == "color");
//     } catch (e) {
//
//     }
//
//     if (node != null) {
//       return node;
//     }
//
//     // bg
//     try {
//       // 通过装饰器设置的
//       node = properties.firstWhere((element) => element.name == "bg");
//     } catch (e) {
//       return null;
//     }
//
//     if (node != null) {
//       if (node.value is BoxDecoration) {
//         BoxDecoration? decoration = node.value as BoxDecoration?;
//         if (decoration?.color != null) {
//           return node;
//         }
//       }
//     }
//
//     return null;
//   }
// }