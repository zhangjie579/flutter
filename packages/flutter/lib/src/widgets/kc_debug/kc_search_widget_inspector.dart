import 'dart:developer';

import 'package:flutter/material.dart';
import 'kc_debug_menu_global_event_manager.dart';
// import 'kc_debug_tool/KcWidgetInspectorManager.dart';
// import 'kc_debug_tool/kc_flutter_inspector_service.dart';

class KcDebugText extends StatelessWidget {

  final String text;

  const KcDebugText({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(color: Colors.red, child: Text(text, style: TextStyle(fontSize: 16, color: Colors.black)));
  }
}


/// 搜索
class KcSearchWidget extends StatefulWidget {

  /// 获取当前选中的元素
  final Element? Function() selectElementBlock;

  const KcSearchWidget({super.key, required this.selectElementBlock});

  @override
  State<KcSearchWidget> createState() => _KcSearchWidgetState();
}

class _KcSearchWidgetState extends State<KcSearchWidget> {

  final GlobalKey<_KcSelectMenuWidgetState> key1 = GlobalKey<_KcSelectMenuWidgetState>();

  final GlobalKey<_KcSelectMenuWidgetState> key2 = GlobalKey<_KcSelectMenuWidgetState>();

  bool _isFocus = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _makeSearchWidget(),
        const SizedBox(height: 5),

        Row(
          children: [
            const SizedBox(width: 5),

            KcSelectMenuWidget(items: const ["dump", "dumpParentChain", "dumpParentChain所有元素"] + KcDebugMenuGlobalEventManager.instance.menuItems2, initialItemValue: "dump", onSelected: (String value) {
              final Element? startElement = widget.selectElementBlock();

              WidgetInspectorService.instance.kcInspectorModel.focusElement(null);

              if (startElement == null) {
                debugPrint("未选中元素");
                return;
              }

              KcDebugMenuGlobalEventManager.instance.onTapMenu?.call(startElement, value);

              // if (value == "dump") {
              //   KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);
              //
              //   KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);
              //
              //   String? str = startNode?.dumpSubTree(showLocation: true);
              //
              //   debugger();
              // } else if (value == "dumpParentChain") {
              //   KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);
              //
              //   KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);
              //
              //   String? str = startNode?.dumpParentChain();
              //
              //   debugger();
              // }
            }),

            _makeFocusWidget(),
          ],
        ),
      ],
    );
  }

  /// 聚焦
  Widget _makeFocusWidget() {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_isFocus) {
          WidgetInspectorService.instance.kcInspectorModel.focusElement(null);
        } else {
          final Element? startElement = widget.selectElementBlock();

          if (startElement != null) {
            WidgetInspectorService.instance.kcInspectorModel.focusElement(startElement);
          }
        }

        setState(() {
          _isFocus = !_isFocus;
        });
      },
      child: Container(
        padding: const EdgeInsets.only(left: 5, right: 5),
        margin: const EdgeInsets.only(left: 5),
        color: Colors.white,
        child: Text(_isFocus ? "取消聚焦" : "聚焦", style: TextStyle(fontSize: 16, color: Colors.black)),
      ),
    );
  }

  /// 搜索的widget
  Widget _makeSearchWidget() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(width: 5),
        KcSelectMenuWidget(key: key1, items: const ["color", "image", "gradient", "radius", "borderColor"] + KcDebugMenuGlobalEventManager.instance.menuItems1, initialItemValue: "color"),
        const SizedBox(width: 5),
        KcSelectMenuWidget(key: key2, items: const ["从下往上找", "从上往下找"], initialItemValue: "从下往上找"),
        const SizedBox(width: 5),
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            String? value1 = key1.currentState?.selected;
            String? value2 = key2.currentState?.selected;

            if (value1 == null || value2 == null) {
              debugPrint("菜单选择异常");
              return;
            }

            final Element? startElement = widget.selectElementBlock();

            if (startElement == null) {
              debugPrint("未选中元素");
              return;
            }

            KcDebugMenuGlobalEventManager.instance.onTapSearch?.call(startElement, value1, value2);

            // if (value2 == "从下往上找") {
            //   if (value1 == "color") {
            //     KcWidgetInspectorManager.findColorWidget(startElement: startElement);
            //   } else if (value1 == "image") {
            //     KcWidgetInspectorManager.findImageWidget(startElement: startElement);
            //   } else if (value1 == "gradient") {
            //     KcWidgetInspectorManager.findGradientWidget(startElement: startElement);
            //   } else if (value1 == "radius") {
            //     KcWidgetInspectorManager.findBorderRadiusWidget(startElement: startElement);
            //   } else if (value1 == "borderColor") {
            //     KcWidgetInspectorManager.findBorderColorWidget(startElement: startElement);
            //   }
            // } else if (value2 == "从上往下找") {
            //   KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);
            //
            //   KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);
            //
            //   /// 把这个str copy到vscode去查看
            //   String? treeStr;
            //
            //   if (value1 == "color") {
            //     treeStr = startNode?.dumpSubTree(showLocation: true, colorWidgetPrefix: "😄->");
            //   } else if (value1 == "image") {
            //     treeStr = startNode?.dumpSubTree(showLocation: true, imgWidgetPrefix: "😄->");
            //   } else if (value1 == "gradient") {
            //     treeStr = startNode?.dumpSubTree(showLocation: true, gradientWidgetPrefix: "😄->");
            //   } else if (value1 == "radius") {
            //     treeStr = startNode?.dumpSubTree(showLocation: true, borderRadiusWidgetPrefix: "😄->");
            //   } else if (value1 == "borderColor") {
            //     treeStr = startNode?.dumpSubTree(showLocation: true, borderColorWidgetPrefix: "😄->");
            //   }
            //
            //   debugger();
            // }

          },
          child: const Text("搜索", style: TextStyle(color: Colors.red, fontSize: 16)),
        ),
      ],
    );
  }
}



/// 选择菜单
class KcSelectMenuWidget extends StatefulWidget {

  final List<String> items;

  /// 初始值
  final String initialItemValue;

  /// 选中后的回调
  final void Function(String)? onSelected;

  const KcSelectMenuWidget({super.key, required this.items, required this.initialItemValue, this.onSelected});

  @override
  State<KcSelectMenuWidget> createState() => _KcSelectMenuWidgetState();
}

class _KcSelectMenuWidgetState extends State<KcSelectMenuWidget> {

  bool _showMenu = false;
  String _selected = "点击选择";

  @override
  void initState() {
    super.initState();

    _selected = widget.initialItemValue;
  }

  String get selected => _selected;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      // crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        /// 点击区域
        GestureDetector(
          onTap: () {
            setState(() {
              _showMenu = !_showMenu;
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.blue),
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _selected,
                  style: const TextStyle(fontSize: 16, color: Colors.black),
                ),
                const SizedBox(width: 10),
                Icon(_showMenu ? Icons.arrow_drop_up : Icons.arrow_drop_down),
              ],
            ),
          ),
        ),

        /// 间距
        const SizedBox(height: 6),

        /// ✅ 可展开/收起菜单（不用 overlay）
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (child, anim) =>
              SizeTransition(sizeFactor: anim, child: child),
          child: _showMenu
              ? _buildMenu()
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildMenu() {
    return Container(
      key: UniqueKey(), // 让 AnimatedSwitcher 正常切换
      // width: 120,
      // color: Colors.black,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: widget.items.map((e) {
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () {
              setState(() {
                _selected = e;
                _showMenu = false;

                widget.onSelected?.call(e);
              });
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              // alignment: Alignment.centerLeft,
              child: Text(e, style: const TextStyle(color: Colors.white)),
            ),
          );
        }).toList(),
      ),
    );
  }
}
