import 'package:flutter/material.dart';

class KcDebugMenuGlobalEventManager {
  static KcDebugMenuGlobalEventManager? _instance;
  static KcDebugMenuGlobalEventManager get instance {
    _instance ??= KcDebugMenuGlobalEventManager();
    return _instance!;
  }

  /// 菜单1
  List<String> menuItems1 = [];

  /// 菜单2
  List<String> menuItems2 = [];

  /// 点击菜单
  void Function(Element startElement, String menuType)? onTapMenu;

  /// 点击搜索
  void Function(Element startElement, String menu1, String menu2)? onTapSearch;

}