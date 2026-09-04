
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import 'kc_debug_widget_helper.dart';

/*
遗留问题
1、groupName 不知道如何用的
 */

class KcFlutterInspectorNode {
  final String description;
  final String type;
  final String style;
  final bool hasChildren;
  final bool allowWrap;
  final String valueId;
  final bool summaryTree;
  final int locationId;
  final KcLocation creationLocation;

  final String widgetRuntimeType;

  final List<KcFlutterInspectorNode> children;

  final bool stateful;

  /// parent
  KcFlutterInspectorNode? parent;

  Element? element;

  Widget? widget;

  KcFlutterInspectorNode({
    required this.description,
    required this.type,
    required this.style,
    required this.hasChildren,
    required this.allowWrap,
    required this.valueId,
    required this.summaryTree,
    required this.locationId,
    required this.creationLocation,
    required this.widgetRuntimeType,
    required this.children,
    required this.stateful,
    this.parent
  }) {
    DiagnosticsNode? node = KcFlutterInspectorService.getDiagnosticsNode(valueId);

    if (node != null) {
      if (node.value is Element) {
        element = node.value as Element;
      } else if (node.value is RenderObject) {

        RenderObject renderObject = node.value as RenderObject;
        DebugCreator? debugCreator = renderObject.debugCreator as DebugCreator;

        element = debugCreator.element;
      }

      widget = element?.widget;

      if (element != null) {
        KcWidgetInspectorObjcManager.instance.add(element: element!, valueId: valueId);
      }
    }
  }

  factory KcFlutterInspectorNode.fromJson(Map<String, dynamic> json, { KcFlutterInspectorNode? parent }) {
    KcFlutterInspectorNode node = KcFlutterInspectorNode(
        description: json['description'] as String,
        type: json['type'] as String,
        style: json['style'] as String,
        hasChildren: json['hasChildren'] != null ? json['hasChildren'] as bool : false,
        allowWrap: json['allowWrap'] as bool,
        valueId: json['valueId'] as String,
        summaryTree: json['summaryTree'] != null ? json['summaryTree'] as bool : false,
        locationId: json['locationId'] as int,
        creationLocation: KcLocation.fromJson(json['creationLocation'] as Map<String, dynamic>),
        widgetRuntimeType: json['widgetRuntimeType'] as String,
        children: [],
        stateful: json['stateful'] as bool,
        parent: parent
    );

    if (json['children'] != null) {
      Iterable<KcFlutterInspectorNode> iterable = (json['children'] as List<dynamic>).map((e) => KcFlutterInspectorNode.fromJson(e as Map<String, dynamic>, parent: node));

      node.children.addAll(iterable);
    }

    return node;
  }

  /// groupName 不知道这个groupName怎么来的
  factory KcFlutterInspectorNode.fromInspector({ String groupName = "tree-1", bool onlyShowTopPage = true }) {
    final Map<String, dynamic> jsonMap = KcFlutterInspectorService.getRootWidgetSummaryTree(groupName: groupName);

    KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromJson(jsonMap);

    if (onlyShowTopPage) {
      rootNode = rootNode.topPage;
      rootNode.parent = null;
    }

    return rootNode;
  }

  /// 这个拿不到想要的数据
  // static KcFlutterInspectorModel? makeParentChainFromElement(Element element, { String groupName = "" }) {
  //   KcFlutterInspectorModel rootNode = KcFlutterInspectorModel.fromInspector(groupName: "");
  //
  //   String? valueId = KcFlutterInspectorObjcManager.instance.getValueId(element);
  //
  //   if (valueId == null) {
  //     return null;
  //   }
  //
  //   String jsonstr = WidgetInspectorService.instance.getParentChain(valueId, groupName);
  //
  //   final Map<String, dynamic> jsonMap = jsonDecode(jsonstr);
  //   final KcFlutterInspectorModel node = KcFlutterInspectorModel.fromJson(jsonMap);
  //
  //   return node;
  // }

  Map<String, dynamic> toJson() {
    return {
      'description': description,
      'type': type,
      'style': style,
      'hasChildren': hasChildren,
      'allowWrap': allowWrap,
      'valueId': valueId,
      'summaryTree': summaryTree,
      'locationId': locationId,
      'creationLocation': creationLocation.toJson(),
      'widgetRuntimeType': widgetRuntimeType,
      'children': children.map((e) => e.toJson()).toList(),
      'stateful': stateful,
    };
  }

  /// 顶层页面
  KcFlutterInspectorNode get topPage {
    KcFlutterInspectorNode? firstWidget(KcFlutterInspectorNode node, String widgetName) {
      String name = node.widget?.runtimeType.toString() ?? "";

      if (name == widgetName) {
        return node;
      }

      for (int i = 0; i < node.children.length; i++) {
        KcFlutterInspectorNode child = node.children[i];

        KcFlutterInspectorNode? result = firstWidget(child, widgetName);

        if (result != null) {
          return result;
        }
      }

      return null;
    }

    /// 当前项目页面结构是Directionality下面的children
    KcFlutterInspectorNode? item = firstWidget(this, "Directionality");

    return item?.children.last ?? this;
  }

  /// 查找节点
  KcFlutterInspectorNode? findNode({required Element element}) {
    if (element == this.element) {
      return this;
    }

    for (int i = 0; i < children.length; i++) {
      KcFlutterInspectorNode child = children[i];

      KcFlutterInspectorNode? result = child.findNode(element: element);

      if (result != null) {
        return result;
      }
    }

    return null;
  }

  /// 打印子树结构
  /// onlyShowTopPage: 是否只显示顶层页面
  /// showLocation: 是否显示创建位置
  /// colorWidgetPrefix: 颜色组件前缀, 会在dump的前面加上这些特殊标记
  /// imgWidgetPrefix: 图片组件前缀
  /// borderRadiusWidgetPrefix: 边框圆角组件前缀
  /// gradientWidgetPrefix: 渐变组件前缀
  /// borderColorWidgetPrefix: 边框颜色组件前缀
  /// sizeWidgetPrefix: 尺寸组件前缀
  String dumpSubTree({bool onlyShowTopPage = true, bool showLocation = false, String colorWidgetPrefix = "", String imgWidgetPrefix = "", String borderRadiusWidgetPrefix = "", String gradientWidgetPrefix = "", String borderColorWidgetPrefix = "", String sizeWidgetPrefix = ""}) {
    void foreach(KcFlutterInspectorNode node, StringBuffer buffer, int depth, { bool showLocation = false}) {
      if (depth > 0) {
        // buffer.write("|   " * depth);

        buffer.write("  " * depth);
      }

      bool isColor = false;
      bool isImg = false;
      bool isBorderRadius = false;
      bool isGradient = false;
      bool isBorderColor = false;
      bool isSize = false;

      if (node.element != null) {
        isColor = KcDebugFindWidgetHelper.isColorWidget(element: node.element!, widget: node.element!.widget, previousElement: null);

        isImg = KcDebugFindWidgetHelper.isImageWidget(element: node.element!, widget: node.element!.widget, previousElement: null);

        isBorderRadius = KcDebugFindWidgetHelper.isBorderRadiusWidget(element: node.element!, widget: node.element!.widget);

        isGradient = KcDebugFindWidgetHelper.hasGradientWidget(element: node.element!, widget: node.element!.widget, previousElement: null);

        isBorderColor = KcDebugFindWidgetHelper.isBorderColorWidget(element: node.element!, widget: node.element!.widget);

        isSize = KcDebugFindWidgetHelper.isSizeWidget(element: node.element!, widget: node.element!.widget);
      }

      if (isColor) {
        buffer.write(colorWidgetPrefix);
      }

      if (isImg) {
        buffer.write(imgWidgetPrefix);
      }

      if (isBorderRadius) {
        buffer.write(borderRadiusWidgetPrefix);
      }

      if (isGradient) {
        buffer.write(gradientWidgetPrefix);
      }

      if (isBorderColor) {
        buffer.write(borderColorWidgetPrefix);
      }

      if (isSize) {
        buffer.write(sizeWidgetPrefix);
      }

      String content = node.widget?.toString() ?? "";

      buffer.write(content);

      if (showLocation) {
        // 创建文件对象
        File file = File(node.creationLocation.file);

        // 获取文件名（带扩展名）
        String fileName = file.path.split(Platform.pathSeparator).last;

        buffer.write(" - [$fileName, ${node.creationLocation.line}, ${node.creationLocation.column}]");
      }

      buffer.write("\n");

      /// 递归遍历子节点
      if (node.children.isNotEmpty) {
        for (int i = 0; i < node.children.length; i++) {
          KcFlutterInspectorNode child = node.children[i];

          foreach(child, buffer, depth + 1, showLocation: showLocation);
        }
      }
    }

    StringBuffer buffer = StringBuffer();

    KcFlutterInspectorNode topPage = onlyShowTopPage ? this.topPage : this;

    foreach(topPage, buffer, 0, showLocation: showLocation);

    String str = buffer.toString();

    return str;
  }

  /// 获取父级链
  String dumpParentChain() {
    int maxDepth = 0;
    KcFlutterInspectorNode? currentNode = this;

    while (currentNode != null) {
      maxDepth += 1;

      currentNode = currentNode.parent;
    }

    currentNode = this;
    int depth = maxDepth;

    List<String> tree = [];

    while (currentNode != null) {
      StringBuffer buffer = StringBuffer();

      buffer.write("  " * depth);

      // 创建文件对象
      File file = File(currentNode.creationLocation.file);

      // 获取文件名（带扩展名）
      String fileName = file.path.split(Platform.pathSeparator).last;

      buffer.write("${currentNode.widget.toString()} - [$fileName, ${currentNode.creationLocation.line}, ${currentNode.creationLocation.column}]");

      String str = buffer.toString();

      tree.add(str);

      currentNode = currentNode.parent;
      depth -= 1;
    }

    String treeStr = tree.reversed.join("\n");

    return treeStr;
  }

  /// 获取element对应的node - 从上往下找
  KcFlutterInspectorNode? getNode(Element element) {
    KcFlutterInspectorNode? getStartNode(KcFlutterInspectorNode currentNode) {
      if (currentNode.element == element) {
        return currentNode;
      }

      for (int i = 0; i < currentNode.children.length; i++) {
        KcFlutterInspectorNode child = currentNode.children[i];

        KcFlutterInspectorNode? node = getStartNode(child);

        if (node != null) {
          return node;
        }
      }

      return null;
    }

    if (this.element == element) {
      return this;
    }

    return getStartNode(this);
  }

  /// 子树中widget类型数量 [widgetName, count]
  Map<String, int> get subTreeWidgetTypeCounts {
    void foreach(KcFlutterInspectorNode node, Map<String, int> dict) {
      String widgetName = node.widget.runtimeType.toString();

      if (dict.containsKey(widgetName)) {
        dict[widgetName] = dict[widgetName]! + 1;
      } else {
        dict[widgetName] = 1;
      }

      /// 递归遍历子节点
      for (KcFlutterInspectorNode child in node.children) {
        foreach(child, dict);
      }
    }

    Map<String, int> dict = {};

    foreach(this, dict);

    return dict;
  }

  /// 检查widget
  /// 这种方案的问题: 因为它只会列出用户写的 widget, 比如 Container 中设置了size, 这种不好检查, 而拿到全部的tree就好检查
  // void checkWidget() {
  //   bool hasFlexible = false;
  //
  //   void findTextNode(KcFlutterInspectorNode node, List<KcFlutterInspectorNode> textNodes) {
  //     for (KcFlutterInspectorNode child in node.children) {
  //       if (hasFlexible) {
  //         return;
  //       }
  //
  //       if (child.widget != null) {
  //         // String widgetName = child.widget.runtimeType.toString();
  //
  //         if (child.widget is Flex || child.widget is ScrollView || child.widget is Stack) {
  //           return;
  //         } else if (child.widget is Text || child.widget is RichText) { /// 检查 text
  //           KcFlutterInspectorNode? parent = child.parent;
  //           bool hasQuestion = true;
  //
  //           while (parent != null) {
  //             if (parent.widget == null) {
  //               break;
  //             }
  //             if (parent.widget is Flex || parent.widget is ScrollView || parent.widget is Stack) {
  //               break;
  //             } else if (parent.widget is SizedBox || parent.widget is Flexible) {
  //               hasQuestion = false;
  //               break;
  //             }
  //             parent = parent.parent;
  //           }
  //
  //           if (hasQuestion) {
  //             textNodes.add(child);
  //           }
  //
  //           return;
  //         } else if (child.widget is Flexible) {
  //           hasFlexible = true;
  //           return;
  //         }
  //       }
  //
  //       findTextNode(child, textNodes);
  //     }
  //   }
  //
  //   void checkWidgetWithQuestionNodes(KcFlutterInspectorNode currentNode, List<KcFlutterInspectorNode> questionNodes) {
  //     if (currentNode.widget != null) {
  //       String widgetName = currentNode.widget.runtimeType.toString();
  //
  //       if (currentNode.widget is Flex) { /// 检查越界
  //         Flex flex = currentNode.widget as Flex;
  //
  //         if (flex.mainAxisSize == MainAxisSize.max) { /// min就是实际大小
  //           hasFlexible = false;
  //           List<KcFlutterInspectorNode> textNodes = [];
  //           findTextNode(currentNode, textNodes);
  //
  //           // 有flexible就不用考虑text越界
  //           if (!hasFlexible && textNodes.isNotEmpty) {
  //             questionNodes.addAll(textNodes);
  //           }
  //         }
  //       }
  //     }
  //
  //     for (KcFlutterInspectorNode child in currentNode.children) {
  //       checkWidgetWithQuestionNodes(child, questionNodes);
  //     }
  //   }
  //
  //   List<KcFlutterInspectorNode> questionNodes = [];
  //
  //   checkWidgetWithQuestionNodes(this, questionNodes);
  //
  //   List<String> questionNodeList = questionNodes.map((item) => "${item.widget.toString()}-[${item.creationLocation.toString()}]").toList();
  //
  //   String questionNodesStr = questionNodeList.join("\n");
  //
  //   print("questionNodes: $questionNodesStr");
  // }

  /// 从当前node开始, 把所有子树都合并成list
  List<KcFlutterInspectorNode> get getTrees {
    List<KcFlutterInspectorNode> trees = [this];

    for (int j = 0; j < children.length; j++) {
      KcFlutterInspectorNode child = children[j];

      trees.addAll(child.getTrees);
    }

    return trees;
  }
}

class KcLocation {
  final String file;
  final int line;
  final int column;
  final String name;

  KcLocation({
    required this.file,
    required this.line,
    required this.column,
    required this.name,
  });

  factory KcLocation.fromJson(Map<String, dynamic> json) {
    return KcLocation(
      file: json['file'] as String,
      line: json['line'] as int,
      column: json['column'] as int,
      name: json['name'] as String,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is KcLocation &&
        other.file == file &&
        other.line == line &&
        other.column == column &&
        other.name == name;
  }

  @override
  int get hashCode => file.hashCode ^ line.hashCode ^ column.hashCode ^ name.hashCode;

  Map<String, dynamic> toJson() {
    return {
      'file': file,
      'line': line,
      'column': column,
      'name': name,
    };
  }

  @override
  String toString() {
    File file = File(this.file);

    // 获取文件名（带扩展名）
    String fileName = file.path.split(Platform.pathSeparator).last;

    return "[$fileName, ${line}, ${column}]";
  }
}

class KcFlutterInspectorService {

  static final KcFlutterInspectorService instance = KcFlutterInspectorService();

  /// 获取根节点的树
  static Map<String, dynamic> getRootWidgetSummaryTree({String groupName = "tree-1"}) {
    KcWidgetInspectorObjcManager.instance.clear();

    String json = WidgetInspectorService.instance.getRootWidgetSummaryTree(groupName);
    // String json_str = WidgetInspectorService.instance.getRootWidget("groupName");

    // 2. 将 JSON 字符串转换为 Dart 对象
    final Map<String, dynamic> jsonMap = jsonDecode(json);

    return jsonMap;
  }

  /// 获取属性
  static Map<String, dynamic> getProperties(String diagnosticsNodeId, String groupName) {
    String json = WidgetInspectorService.instance.getProperties(diagnosticsNodeId, groupName);

    final Map<String, dynamic> jsonMap = jsonDecode(json);

    return jsonMap;
  }

  /// 获取children
  static String getChildrenSummaryTree(String diagnosticsNodeId, String groupName) {
    String json = WidgetInspectorService.instance.getChildrenSummaryTree(
        diagnosticsNodeId, groupName);
    // final Map<String, dynamic> jsonMap = jsonDecode(json);

    return json;
  }

  /// 根据valueId获取DiagnosticsNode
  static DiagnosticsNode? getDiagnosticsNode(String valueId) {
    final Object? object = WidgetInspectorService.instance.toObject(valueId);
    return objectToDiagnosticsNode(object);
  }

  static DiagnosticsNode? objectToDiagnosticsNode(Object? object) {
    if (object is Diagnosticable) {
      return object.toDiagnosticsNode();
    }
    return null;
  }
}


/// inspector对象管理
class KcWidgetInspectorObjcManager {
  KcWeakMap<Object, String> weakMap = KcWeakMap();

  // Private constructor
  KcWidgetInspectorObjcManager._privateConstructor();

  static final KcWidgetInspectorObjcManager _instance =
  KcWidgetInspectorObjcManager._privateConstructor();

  static KcWidgetInspectorObjcManager get instance => _instance;

  List<WeakReference<Element>> elements = [];

  List<String> valueIds = [];

  void add({required Element element, required String valueId}) {
    String widgetName = element.widget.runtimeType.toString();

    if (widgetName.startsWith("_")) { // 过滤私有
      return;
    }

    // WeakReference<Element> weakReference = WeakReference(element);
    // elements.add(weakReference);
    // valueIds.add(valueId);

    weakMap[element] = valueId;
  }

  bool contains(Object object) {
    // for (int i = 0; i < elements.length; i++) {
    //   WeakReference<Element> weakReference = elements[i];
    //   Element? element = weakReference.target;
    //   if (element == object) {
    //     return true;
    //   }
    // }
    //
    // return false;
    return weakMap[object] != null;
  }

  String? getValueId(Object object) {
    // for (int i = 0; i < elements.length; i++) {
    //   WeakReference<Element> weakReference = elements[i];
    //   Element? element = weakReference.target;
    //   if (element == object) {
    //     return valueIds[i];
    //   }
    // }
    //
    // return null;
    return weakMap[object];
  }

  void clear() {
    // elements.clear();
    // valueIds.clear();
    weakMap.clear();
  }

}

class KcWeakMap<K, V> {
  Expando<Object> _objects = Expando<Object>();

  /// Strings, numbers, booleans.
  final Map<K, V> _primitives = <K, V>{};

  bool _isPrimitive(Object? key) {
    return key == null || key is String || key is num || key is bool;
  }

  /// Returns the value for the given [key] or null if [key] is not in the map
  /// or garbage collected.
  ///
  /// Does not support records to act as keys.
  V? operator [](K key){
    if (_isPrimitive(key)) {
      return _primitives[key];
    } else {
      return _objects[key!] as V?;
    }
  }

  /// Associates the [key] with the given [value].
  void operator []=(K key, V value){
    if (_isPrimitive(key)) {
      _primitives[key] = value;
    } else {
      _objects[key!] = value;
    }
  }

  /// Removes the value for the given [key] from the map.
  V? remove(K key) {
    if (_isPrimitive(key)) {
      return _primitives.remove(key);
    } else {
      final V? result = _objects[key!]  as V?;
      _objects[key] = null;
      return result;
    }
  }

  /// Removes all pairs from the map.
  void clear() {
    _objects = Expando<Object>();
    _primitives.clear();
  }
}