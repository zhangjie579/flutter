import 'dart:ffi';
import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';

import 'KcWidgetInspectorManager.dart';
import 'kc_flutter_inspector_service.dart';

/// 树
class KcTree<T> {

  final T value;

  final List<KcTree<T>> children;

  final KcTree<T>? parent;

  /// 额外的 信息
  Map<String, dynamic>? extraDict;

  KcTree(this.value, this.children, this.parent, {this.extraDict});
}

extension KcTreeElementExtension<T extends Element> on KcTree<T> {
  /// 打印 children tree
  /// onlyDumpLocalCreationLocation: 是否只打印本地创建的 widget
  String dump({bool onlyDumpLocalCreationLocation = true}) {
    return KcDump.dumpChildrenTree(children, onlyDumpLocalCreationLocation: onlyDumpLocalCreationLocation);
  }

  /// 打印 parent 链
  String dumpParentChain({bool onlyDumpLocalCreationLocation = true}) {
    List<T> parentChain = [];

    KcTree<T>? parent = this;

    while (parent != null) {
      bool isAdd = onlyDumpLocalCreationLocation ? parent.value.kc_debugIsLocalCreationLocation : true;

      if (isAdd) {
        parentChain.add(parent.value);
      }

      parent = parent.parent;
    }

    StringBuffer buffer = StringBuffer();

    for (int i = 0; i < parentChain.length; i++) {
      buffer.write("  " * i);
      buffer.write(parentChain[parentChain.length - 1 - i].widget.toString());
      buffer.write("\n");
    }

    String result = buffer.toString();

    return result;
  }

  /// 获取 widget
  Widget get widget {
    return value.widget;
  }

  /// 根据 element 查找 KcTree
  KcTree<T>? childWithElement({required Element element}) {
    if (value == element) {
      return this;
    }

    for (KcTree<T> child in children) {
      if (child.value == element) {
        return child;
      }

      KcTree<T>? result = child.childWithElement(element: element);

      if (result != null) {
        return result;
      }
    }

    return null;
  }

  /// 检查widget
  void checkWidget() {
    bool hasFlexible = false;

    void findTextNode(KcTree<T> node, List<KcTree<T>> textNodes) {
      // 1、先检查是否需要过滤，因为text可能在这些child的前面, 导致误判
      for (KcTree<T> child in node.children) {
        if (hasFlexible) {
          return;
        }

        if (child.widget is Flex || child.widget is ScrollView || child.widget is Stack) {
          return;
        } else if (child.widget is Flexible || child.widget is Spacer) {
          hasFlexible = true;
          return;
        }
      }

      if (hasFlexible) {
        return;
      }

      // 2、检查text
      for (KcTree<T> child in node.children) {
        if (child.widget is Text || child.widget is RichText) { /// 检查 text
          KcTree<T>? parent = child.parent;
          bool hasQuestion = true;

          /// 再从下往上去检查, 有一些parent是正常的case
          while (parent != null) {
            if (parent.widget is Flex || parent.widget is ScrollView || parent.widget is Stack) {
              break;
            } else if (parent.widget is SizedBox || parent.widget is Flexible) {
              hasQuestion = false;
              break;
            }

            parent = parent.parent;
          }

          if (hasQuestion) {
            textNodes.add(child);
          }

          return;
        }

        findTextNode(child, textNodes);
      }

      // for (KcTree<T> child in node.children) {
      //   if (hasFlexible) {
      //     return;
      //   }
      //
      //   // String widgetName = child.widget.runtimeType.toString();
      //
      //   if (child.widget is Flex || child.widget is ScrollView || child.widget is Stack) {
      //     return;
      //   } else if (child.widget is Text || child.widget is RichText) { /// 检查 text
      //     KcTree<T>? parent = child.parent;
      //     bool hasQuestion = true;
      //
      //     /// 再从下往上去检查, 有一些parent是正常的case
      //     while (parent != null) {
      //       if (parent.widget is Flex || parent.widget is ScrollView || parent.widget is Stack) {
      //         break;
      //       } else if (parent.widget is SizedBox || parent.widget is Flexible) {
      //         hasQuestion = false;
      //         break;
      //       }
      //
      //       parent = parent.parent;
      //     }
      //
      //     if (hasQuestion) {
      //       textNodes.add(child);
      //     }
      //
      //     return;
      //   } else if (child.widget is Flexible || child.widget is Spacer) {
      //     hasFlexible = true;
      //     return;
      //   }
      //
      //   findTextNode(child, textNodes);
      // }
    }

    /// 是否检查row
    bool isCheckRow(KcTree<T> currentNode) {
      Row row = currentNode.widget as Row;

      // 只考虑max
      if (row.mainAxisSize != MainAxisSize.max) {
        return false;
      }

      if (currentNode.parent == null) {
        return true;
      }

      // 在 Row 中直接嵌套一个 Row，内层 mainAxisSize: MainAxisSize.max 不会自动占满父 Row 剩余空间，它会按自己的内容来计算宽度
      if (currentNode.parent?.widget is Row) {
        return false;
      }

      KcTree<T>? parent = currentNode.parent;

      while (parent != null) {
        if (parent.widget is Flex || parent.widget is ScrollView || parent.widget is Column) {
          return true;
        } else if (parent.widget is Stack) { // 先找到 stack 的parent, row 嵌套 stack 中用的是实际size
          return false;
        }

        parent = parent.parent;
      }

      return true;
    }

    /// 节点的创建位置
    String nodeCreationLocationParentChain(KcFlutterInspectorNode node) {
      StringBuffer buffer = StringBuffer();

      KcFlutterInspectorNode? parent = node;

      while (parent != null) {
        buffer.write(parent.creationLocation.toString());

        parent = parent.parent;
      }
      return buffer.toString();
    }

    void checkWidgetWithQuestionNodes(KcTree<T> currentNode, List<KcTree<T>> questionNodes) {
      // String widgetName = currentNode.widget.runtimeType.toString();

      if (currentNode.widget is Row) { /// 检查越界, Column 不用管, 只需要管 Row
        Row flex = currentNode.widget as Row;

        if (isCheckRow(currentNode)) {
          hasFlexible = false;
          List<KcTree<T>> textNodes = [];
          findTextNode(currentNode, textNodes);

          // 有flexible就不用考虑text越界
          if (!hasFlexible && textNodes.isNotEmpty) {
            questionNodes.addAll(textNodes);
          }
        }
      }

      for (KcTree<T> child in currentNode.children) {
        checkWidgetWithQuestionNodes(child, questionNodes);
      }
    }

    List<KcTree<T>> questionNodes = [];

    checkWidgetWithQuestionNodes(this, questionNodes);

    KcFlutterInspectorNode treeNode = KcFlutterInspectorNode.fromInspector();

    List<KcFlutterInspectorNode> questionInspectorNodes = [];
    List<String> locations = [];
    for (KcTree<T> questionNode in questionNodes) {
      KcFlutterInspectorNode? node = treeNode.findNode(element: questionNode.value);
      if (node != null) {
        /// 用chain是因为最后一个node可能是写在封装的位置上
        String path = nodeCreationLocationParentChain(node);

        if (!locations.contains(path)) {
          questionInspectorNodes.add(node);
          locations.add(path);
        }
      }
    }

    /// 有文件行号信息
    List<String> questionInspectorNodesStr = questionInspectorNodes.map((node) => node.dumpParentChain()).toList();

    /// 这种方式没有widget创建在哪个文件行号的信息
    // List<String> questionNodeTreeDump = questionNodes.map((item) => item.dumpParentChain(onlyDumpLocalCreationLocation: true)).toList();

    String questionNodesStr = questionInspectorNodesStr.join("\n");

    print("questionNodes: $questionNodesStr");
  }
}

/// dump信息
class KcDump {

  /// 打印children tree, 从当前context开始的
  /// context: 从context开始查找child tree
  /// startDepth: 开始的深度，默认0
  static String dumpChildrenTreeWithContext({required BuildContext context, int startDepth = 0, bool onlyDumpLocalCreationLocation = true}) {
    Element element = context as Element;

    List<KcTree<Element>> trees = element.kc_debugElementTree.children;

    return dumpChildrenTree(trees, startDepth: startDepth, onlyDumpLocalCreationLocation: onlyDumpLocalCreationLocation);
  }

  /// 打印children tree, 从当前context开始的
  /// startDepth: 开始的深度，默认0
  static String dumpChildrenTree(List<KcTree<Element>> trees, {int startDepth = 0, bool onlyDumpLocalCreationLocation = true}) {
    toStringWithElement(StringBuffer buffer, Element element, int depth) {
      if (depth > 0) {
        // buffer.write("|   " * depth);

        buffer.write("  " * depth);
      }

      buffer.write(element.widget.toString());
      buffer.write("\n");
    }

    _dumpTree(List<KcTree<Element>> trees, StringBuffer buffer, int depth) {
      for (KcTree<Element> tree in trees) {
        if (onlyDumpLocalCreationLocation) {
          bool isLocalCreationLocation = tree.value.kc_debugIsLocalCreationLocation;

          if (isLocalCreationLocation) {
            toStringWithElement(buffer, tree.value, depth);
          }

          _dumpTree(tree.children, buffer, isLocalCreationLocation ? depth + 1 : depth);
        } else {
          toStringWithElement(buffer, tree.value, depth);

          _dumpTree(tree.children, buffer, depth + 1);
        }
      }
    }

    StringBuffer buffer = StringBuffer();

    _dumpTree(trees, buffer, startDepth);

    String result = buffer.toString();

    // debugPrint(result);

    return result;
  }

  /// 从context开始向上获取widget tree
  /// context: 开始往上找的node
  /// endWidgetName: 结束的根widget name
  static String dumpParentChainWidgetTreeWithContext({required BuildContext context, String? endWidgetName}) {
    List<Element>? elementChain = context.kc_debugElementChain;

    if (elementChain == null || elementChain.isEmpty) {
      return "";
    }

    return dumpParentChainWidgetTree(elementChain: elementChain, selectedIndexs: null, endWidgetName: endWidgetName);
  }

  /// 构建树结构
  /// elementChain: element parent 链
  /// indexs: 筛选中的indexs
  /// treeWidgetName: 结束的根widget name
  static String dumpParentChainWidgetTree({required List<Element> elementChain, List<int>? selectedIndexs, String? endWidgetName}) {
    toStringWithElement(StringBuffer buffer, Element element, int depth, {bool isSelected = false}) {
      if (depth > 0) {
        // buffer.write("|   " * depth);

        buffer.write("  " * depth);
      }

      if (isSelected) {
        buffer.write("😄-> ");
      }

      buffer.write(element.widget.toString());
      buffer.write("\n");
    }


    List<Element> elementLinks = [];

    // 截取
    if (endWidgetName != null) {
      int index = elementChain.indexWhere((item) => item.widget.runtimeType.toString() == endWidgetName);
      if (index != -1) {
        elementLinks = elementChain.sublist(0, index);
      } else {
        elementLinks = elementChain;
      }
    } else {
      elementLinks = elementChain;
    }

    StringBuffer buffer = StringBuffer();

    // 倒序
    elementLinks = elementLinks.reversed.toList();

    int endIndex = elementLinks.length - 1;

    for (int i = 0; i < elementLinks.length; i++) {
      Element element = elementLinks[i];
      Widget widget = element.widget;

      // 因为倒序了, so index也要取反
      if (selectedIndexs != null && selectedIndexs.isNotEmpty && selectedIndexs.contains(endIndex - i)) { // 特殊处理
        // 自己
        toStringWithElement(buffer, element, i, isSelected: true);

        // 添加child
        if (widget is Stack) { /// Stack
          /// 上一个点
          Element? prevChild = i + 1 < elementLinks.length ? elementLinks[i + 1] : null;
          List<KcTree<Element>> children = element.kc_debugGetChildrenTree(blackElements: prevChild != null ? [prevChild] : []);
          String str = KcDump.dumpChildrenTree(children, startDepth: i + 1);

          buffer.write(str);
        }
      } else { // 正常处理 - 不是筛选出来的
        toStringWithElement(buffer, element,  i);
      }
    }

    String str = buffer.toString();

    return str;
  }

  /// 打印children tree 到 json str, 从当前context开始的
  /// context: 从context开始查找child tree
  static String dumpChildrenTreeToJSONWithContext({required BuildContext context}) {
    Element element = context as Element;

    List<KcTree<Element>> trees = element.kc_debugElementTree.children;

    return dumpChildrenTreeToJSON(trees);
  }

  /// 打印children tree 到 json str, 从当前context开始的
  static String dumpChildrenTreeToJSON(List<KcTree<Element>> trees) {
    Map<String, dynamic> toJson(KcTree<Element> tree) {
      Map<String, dynamic> dict = {};

      dict["value"] = tree.value.widget.toString();
      List<Map<String, dynamic>>  children = tree.children.map((item) => toJson(item)).toList();
      if (children.isNotEmpty) {
        dict["child"] = children;
      }

      return dict;
    }

    List<Map<String, dynamic>> json = trees.map((item) => toJson(item)).toList();

    // String jsonStr = jsonEncode(json);
    JsonEncoder encoder = JsonEncoder.withIndent('  ');
    String jsonStr = encoder.convert(json);

    return jsonStr;
  }
}

extension KcDebugHelperTree on BuildContext {
  /// 获取元素链
  List<Element>? get kc_debugElementChain {
    if (this is Element == false) {
      return null;
    }

    Element? element = this as Element?;

    List<Element>? elementChain = element?.debugGetDiagnosticChain();

    return elementChain;

    // List<Element> elements = [];
    //
    // if (elementChain != null) {
    //   // 通过flutter inspector 过滤掉不要显示的元素
    //   KcFlutterInspectorNode model = KcFlutterInspectorNode.fromInspector();
    //
    //   for (Element element in elementChain) {
    //     bool contains = KcWidgetInspectorObjcManager.instance.contains(element);
    //     if (contains) {
    //       elements.add(element);
    //     }
    //   }
    // }
    //
    // return elements;
  }

  /// parent 链
  String? get kc_debugElementChainString {
    List<Element>? elementChain = kc_debugElementChain;

    if (elementChain == null) {
      return null;
    }

    String str = KcDump.dumpParentChainWidgetTree(elementChain: elementChain, endWidgetName: null);

    return str;
  }

  /// 获取widget 树
  List<Widget>? get kc_debugWidgetTree {
    if (this is Element == false) {
      return null;
    }

    Element? element = this as Element?;

    // element.visitAncestorElements(visitor)
    // element.visitChildElements(visitor)

    List<Element>? elementChain = element?.debugGetDiagnosticChain();

    List<Widget>? widgets = elementChain
        ?.map((element) => element.widget)
        .toList();

    return widgets;
  }

  /// 获取属性
  List<DiagnosticsNode>? kc_debugProperties() {
    if (this is Element == false) {
      return null;
    }

    Element? element = this as Element?;

    DiagnosticPropertiesBuilder builder = DiagnosticPropertiesBuilder();

    element?.debugFillProperties(builder);

    return builder.properties;
  }
}

extension KcDebugExtension on StatelessWidget {
  BuildContext? get kc_debugContext {
    if (this is BuildContext) {
      BuildContext context = this as BuildContext;
      return context;
    } else {
      return null;
    }
  }
}

extension KcDebugWidgetTree on Element {
  /// 获取树
  KcTree<Element> get kc_debugElementTree {
    KcTree<Element> makeTree(Element element, KcTree<Element>? parent) {
      List<KcTree<Element>> children = [];

      KcTree<Element> node = KcTree(element, children, parent);

      element.visitChildren((Element childElement) {
        KcTree<Element> childrenNode = makeTree(childElement, node);

        children.add(childrenNode);
      });

      return node;
    }

    return makeTree(this, null);
  }

  /// 只获取当前的子树
  List<Element> get kc_debugGetDiagnosticChildren {
    List<Element> children = [];

    visitChildren((Element childElement) {
      children.add(childElement);
    });

    return children;
  }

  /// 是否本地创建
  bool get kc_debugIsLocalCreationLocation {
    return debugIsLocalCreationLocation(this);
  }

  /// 获取子树
  /// blackElements: 黑名单的element, 这样就不会获取它及其它的子树
  List<KcTree<Element>> kc_debugGetChildrenTree({required List<Element> blackElements}) {
    List<KcTree<Element>> children = [];

    visitChildren((Element childElement) {
      if (!blackElements.contains(childElement)) {
        children.add(KcTree(childElement, childElement.kc_debugElementTree.children, null));
      }
    });

    return children;
  }

  /// 深度优先搜索查找 widget
  void kc_debugFindWidgetByDepthSearch<T extends Widget>(void Function(Element) block) {
    if (widget is T) {
      block(this);

      return;
    }

    visitChildren((Element childElement) {
      if (childElement.widget is T) { // widget.runtimeType == T
        block(childElement);
      } else {
        childElement.kc_debugFindWidgetByDepthSearch(block);
      }
    });
  }

  /// 深度查找 widget
  void kc_debugFindWidgetByDepthSearchWithBlock({required bool Function(Element) compareBlock, required void Function(Element) block}) {
    if (compareBlock(this)) {
      block(this);

      return;
    }

    visitChildren((Element childElement) {
      if (compareBlock(childElement)) {
        block(childElement);
      } else {
        childElement.kc_debugFindWidgetByDepthSearchWithBlock(compareBlock: compareBlock, block: block);
      }
    });
  }
}

extension KcDebugExtensionWidget on Widget {
  /// /// 是否本地创建
  bool get kc_debugIsLocalCreation {
    return debugIsWidgetLocalCreation(this);
  }
}

/// 查询widget的类型
class KcDebugFindWidgetHelper {

  /// 是否颜色widget
  /// previousElement: 因为stack的children只要查到previousElement之前就好了
  /// decodeStackChild: 是否递归stack的children
  static bool isColorWidget({required Element element, required Widget widget, required Element? previousElement, bool decodeStackChild = false, Color? color}) {
    /// 是否相等
    isEqualColor(Color? a) {
      return color == null || a == color;
    }

    /*
      普通布局 Container / ColoredBox
      仅背景色轻量需求 ColoredBox
      Material波纹 Material
      页面整体背景 Scaffold.backgroundColor
      渐变背景 BoxDecoration.gradient
      图片叠加色 DecorationImage.colorFilter
      自定义形状 CustomPainter
       */
    if (widget is ColoredBox && isEqualColor(widget.color)) { /// ColoredBox
      return true;
    } else if (widget is Container) { /// Container - 这只是包装器
      if (widget.color != null && isEqualColor(widget.color)) { // 颜色
        return true;
      } else if (widget.decoration != null && widget.decoration is BoxDecoration) { // 装饰器
        BoxDecoration decoration = widget.decoration as BoxDecoration;
        if (decoration.color != null && isEqualColor(decoration.color)) {
          return true;
        }
      }
    } else if (widget is DecoratedBox) { /// DecoratedBox 装饰器
      if (widget.decoration is BoxDecoration) {
        BoxDecoration decoration = widget.decoration as BoxDecoration;
        if (decoration.color != null && isEqualColor(decoration.color)) {
          return true;
        }
      }
    } else if (widget is Material && widget.color != null && isEqualColor(widget.color)) { /// Material
      return true;
    } else if (widget is Card && widget.color != null && isEqualColor(widget.color)) { /// Card
      return true;
    } else if (widget is Chip && widget.backgroundColor != null && isEqualColor(widget.backgroundColor)) { /// Chip
      return true;
    } else if (widget is Scaffold && widget.backgroundColor != null && isEqualColor(widget.backgroundColor)) { /// Scaffold
      return true;
    } else if (widget is Drawer && widget.backgroundColor != null && isEqualColor(widget.backgroundColor)) { /// Drawer
      return true;
    } else if (widget is ListTile) { /// ListTile
      if (widget.tileColor != null && isEqualColor(widget.tileColor)) {
        return true;
      } else if (widget.selectedTileColor != null && isEqualColor(widget.selectedTileColor)) {
        return true;
      }
    } else if (widget is Divider && widget.color != null && isEqualColor(widget.color)) { /// Divider
      return true;
    } else if (widget is Stack && decodeStackChild) { /// Stack
      List<Element> childrens = element.kc_debugGetDiagnosticChildren;

      bool isFound = findWidgetForEachChildrens(childrens: childrens, findWidgetBlock: (Element childElement, Widget childWidget) {
        return isColorWidget(element: childElement, widget: childWidget, previousElement: null, decodeStackChild: decodeStackChild, color: color);
      });

      if (isFound) {
        return true;
      }

      // 这里的问题: stack要遍历到child数组element之前的位置
      // element.kc_debugFindWidgetByDepthSearchWithBlock(compareBlock: (Element item) {
      //   Widget widget = item.widget;
      //
      //   if (widget is ColoredBox && isEqualColor(widget.color)) {
      //     return true;
      //   } else if (widget is DecoratedBox) {
      //     if (widget.decoration is BoxDecoration) {
      //       BoxDecoration decoration = widget.decoration as BoxDecoration;
      //
      //       if (decoration.color != null && isEqualColor(decoration.color)) {
      //         return true;
      //       }
      //     }
      //   }
      //
      //   return false;
      // }, block: (Element childElement) {
      //     if (!indexs.contains(index)) {
      //       indexs.add(index);
      //     }
      // });
    } else if (widget is DecoratedBoxTransition) { /// DecoratedBoxTransition

    }

    return false;
  }

  /// 是否图片widget
  /// previousElement: 因为stack的children只要查到previousElement之前就好了
  /// decodeStackChild: 是否递归stack的children
  static bool isImageWidget({required Element element, required Widget widget, required Element? previousElement, bool decodeStackChild = false}) {
    /*
        DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(
                image: NetworkImage('https://example.com/bg.jpg'),
                fit: BoxFit.cover,
              ),
            ),
            child: ...,
          );

          Container(decoration: BoxDecoration(image: DecorationImage(image: AssetImage('assets/bg.png'))))

          // 网络图加载时有占位图
          FadeInImage.assetNetwork(placeholder: 'assets/placeholder.png', image: 'https://example.com/a.png')

          CircleAvatar(backgroundImage: NetworkImage('https://example.com/avatar.png'))

          Stack(
            children: [
              Positioned.fill(
                child: Image.asset('assets/bg.png', fit: BoxFit.cover),
              ),
              // 其他内容层
            ],
          ),
       */
    if (widget is Image) { /// Image
      return true;
    } else if (widget is DecoratedBox) { /// DecoratedBox
      if (widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.image != null) {
          return true;
        }
      }
    } else if (widget is Container) { /// Container
      if (widget.decoration != null && widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.image != null) {
          return true;
        }
      }
    } else if (widget is FadeInImage) { /// FadeInImage
      return true;
    } else if (widget is Stack && decodeStackChild) { /// Stack
      // child套children太复杂了
      // List<KcTree<Element>> childrenTree = element.kc_debugChildrenTree;
      //
      // // bool isFound = _hasImageForEachChildrenTree(previousElement, childrenTree);
      //
      // bool isFound = _findWidgetForEachChildrenTree(currentElement: previousElement, trees: childrenTree, findWidgetBlock: (currentElement, currentWidget) {
      //   return _isImageWidget(element: currentElement, widget: currentWidget, previousElement: null, decodeStackChild: false);
      // });

      List<Element> childrens = element.kc_debugGetDiagnosticChildren;

      bool isFound = findWidgetForEachChildrens(childrens: childrens, findWidgetBlock: (currentElement, currentWidget) {
        return isImageWidget(element: currentElement, widget: currentWidget, previousElement: null, decodeStackChild: decodeStackChild);
      });

      if (isFound) {
        return true;
      }
    } else if (widget is CustomPaint) { // 可能是自己绘制
      return true;
    } else {
      final String widgetName = widget.runtimeType.toString().toLowerCase();

      // 模糊匹配
      if (widgetName.contains("image") || widgetName.contains("img")) {
        return true;
      }
    }

    return false;
  }

  /// 是否有边框
  static bool isBorderRadiusWidget({required Element element, required Widget widget, BorderRadius? borderRadius}) {
    isEqualBorderRadius(BorderRadius? a) {
      return borderRadius == null || a == borderRadius;
    }

    if (widget is DecoratedBox) { /// DecoratedBox, 不用解析Container, 因为它只是包装DecoratedBox
      if (widget.decoration is BoxDecoration) {
        BoxDecoration decoration = widget.decoration as BoxDecoration;

        if (decoration.borderRadius is BorderRadius && isEqualBorderRadius(decoration.borderRadius as BorderRadius?)) {
          return true;
        }
      }
    } else if (widget is ClipRRect) { /// ClipRRect
      if (widget.borderRadius is BorderRadius && isEqualBorderRadius(widget.borderRadius as BorderRadius?)) {
        return true;
      }
    } else if (widget is Material) { /// Material
      if (widget.borderRadius is BorderRadius && isEqualBorderRadius(widget.borderRadius as BorderRadius?)) {
        return true;
      }
    } else if (widget is InkWell) { /// InkWell
      if (widget.borderRadius is BorderRadius && isEqualBorderRadius(widget.borderRadius)) {
        return true;
      }
    } else if (widget is Card) { /// Card
      RoundedRectangleBorder? shape = widget.shape as RoundedRectangleBorder?;
      if (shape?.borderRadius is BorderRadius && isEqualBorderRadius(shape?.borderRadius as BorderRadius?)) {
        return true;
      }
    } else if (widget is PhysicalModel) { /// PhysicalModel
      if (widget.borderRadius is BorderRadius && isEqualBorderRadius(widget.borderRadius)) {
        return true;
      }
    }

    return false;
  }

  /// 渐变色
  /// previousElement: 因为stack的children只要查到previousElement之前就好了
  /// decodeStackChild: 是否递归stack的children
  static bool hasGradientWidget({required Element element, required Widget widget, required Element? previousElement, bool decodeStackChild = false}) {
    if (widget is DecoratedBox) { /// DecoratedBox
      if (widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.gradient != null) {
          return true;
        }
      }
    } else if (widget is Container) { /// Container
      if (widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.gradient != null) {
          return true;
        }
      }
    } else if (widget is ShaderMask) { /// ShaderMask
      return true;
    } else if (widget is Stack && decodeStackChild) {
      List<Element> childrens = element.kc_debugGetDiagnosticChildren;

      bool isFound = findWidgetForEachChildrens(
        currentElement: previousElement,
        childrens: childrens,
        findWidgetBlock: (Element childElement, Widget childWidget) {
          return hasGradientWidget(
            element: childElement,
            widget: childWidget,
            previousElement: null,
            decodeStackChild: decodeStackChild,
          );
        },
      );

      if (isFound) {
        return true;
      }
    }

    return false;
  }

  /// 边框颜色
  static bool isBorderColorWidget({required Element element, required Widget widget, Color? color}) {
    isEqualBorderColor(BoxBorder? border) {
      if (color == null) {
        return true;
      }
      // 没办法比较
      // Border _border = border as Border;

      // return _border.color == color;
      return true;
    }

    if (widget is Container) { /// Container
      if (widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.border != null && isEqualBorderColor(decoration?.border)) {
          return true;
        }
      }
    } else if (widget is DecoratedBox) { /// DecoratedBox
      if (widget.decoration is BoxDecoration) {
        BoxDecoration? decoration = widget.decoration as BoxDecoration?;

        if (decoration?.border != null && isEqualBorderColor(decoration?.border)) {
          return true;
        }
      }
    } else if (widget is Material && widget.shape != null) { /// Material
      return true;
      // if (widget.shape is RoundedRectangleBorder) {
      //   RoundedRectangleBorder? shape = widget.shape as RoundedRectangleBorder?;
      //
      //   double width = shape?.side.width ?? 0.0;
      //
      //   if (width > 0) {
      //     indexs.add(index);
      //   }
      // } else if (widget.shape is CircleBorder) {
      //   CircleBorder? shape = widget.shape as CircleBorder?;
      //
      //   double width = shape?.side.width ?? 0.0;
      //
      //   if (width > 0) {
      //     indexs.add(index);
      //   }
      // } else if (widget.shape is StadiumBorder) {
      //   StadiumBorder? shape = widget.shape as StadiumBorder?;
      //
      //   double width = shape?.side.width ?? 0.0;
      //
      //   if (width > 0) {
      //     indexs.add(index);
      //   }
      // } else if (widget.shape is BeveledRectangleBorder) {
      //   BeveledRectangleBorder? shape = widget.shape as BeveledRectangleBorder?;
      //
      //   double width = shape?.side.width ?? 0.0;
      //
      //   if (width > 0) {
      //     indexs.add(index);
      //   }
      // } else if (widget.shape is RoundedRectangleBorder) {
      //   RoundedRectangleBorder? shape = widget.shape as RoundedRectangleBorder?;
      //
      //   double width = shape?.side.width ?? 0.0;
      //
      //   if (width > 0) {
      //     indexs.add(index);
      //   }
      // }
    } else if (widget is Card && widget.shape != null) { /// Card
      return true;
    } else if (widget is Chip && widget.shape != null) { /// Chip
      return true;
    }

    return false;
  }

  /// 尺寸
  static bool isSizeWidget({required Element element, required Widget widget}) {
    if (widget is Container) {
      if (widget.constraints != null) {
        return true;
      }
    } else if (widget is ConstrainedBox) {
      return true;
    } else if (widget is LimitedBox) {
      return true;
    } else if (widget is SizedBox) {
      return true;
    }

    return false;
  }

  /// 递归遍历子树，判断是否找到widget
  /// currentElement: 当前node, 只遍历数组中它前面的
  static bool findWidgetForEachChildrens(
      {Element? currentElement,
        required List<Element> childrens,
        required bool Function(Element element, Widget widget) findWidgetBlock}) {
    for (Element child in childrens) {
      Widget widget = child.widget;

      // 只遍历数组中它前面的
      if (child == currentElement) {
        return false;
      }

      // 因为这里已经获取了所有的节点，所以这里不需要递归stack
      bool isFound = findWidgetBlock(child, widget);

      if (isFound) {
        return true;
      }

      /// 下一层
      List<Element> subChildrens = child.kc_debugGetDiagnosticChildren;

      // 递归stack
      if (subChildrens.isNotEmpty) {
        isFound = findWidgetForEachChildrens(
          currentElement: null,
          childrens: subChildrens,
          findWidgetBlock: findWidgetBlock,
        );

        if (isFound) {
          return true;
        }
      }
    }

    return false;
  }
}

/// 包这一层是为了拿到当前widget的context, 或者说是element
class KcDebugWidget extends StatelessWidget {

  final Widget child;

  final void Function(Element) onTap;

  const KcDebugWidget({super.key, required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      child: child,
      onTap: () {
        Element element = context as Element;

        // String widgetName = element.widget.toStringShort();

        // debugPrint("name: ${Container().runtimeType}");

        // debugDumpApp();
        // debugDumpFocusTree();
        // debugDumpLayerTree();
        // debugDumpRenderTree();

        // context.debugFindColorPropertyByChain(treeWidgetName: "MyHomePage");

        onTap(element);
      },
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.defaultDiagnosticsTreeStyle = DiagnosticsTreeStyle.whitespace;
  }

  @override
  DiagnosticsNode toDiagnosticsNode({String? name, DiagnosticsTreeStyle? style}) {
    return DiagnosticableTreeNode(
      name: name,
      value: this,
      style: style,
    );
  }
}