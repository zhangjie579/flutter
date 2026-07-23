<!--
This README describes the package. If you publish this package to pub.dev,
this README's contents appear on the landing page for your package.

For information about how to write a good package README, see the guide for
[writing package pages](https://dart.dev/guides/libraries/writing-package-pages).

For general information about developing packages, see the Dart guide for
[creating packages](https://dart.dev/guides/libraries/create-library-packages)
and the Flutter guide for
[developing packages and plugins](https://flutter.dev/developing-packages).
-->

TODO: Put a short description of the package here that helps potential users
know whether this package might be useful for them.

## 调试工具
widget inspector扩展功能

1、环境变量配置
// 是否只显示
"kc_only_show_top_page_widget": true,
// 是否只命中顶层页面的hitTest
"kc_only_hittest_top_page_widget": true,
// 顶层页面的parent widget name - 因为打开多个页面，在inspector功能会都显示出来，通过查看数组的上一级是哪个 widget name 来排除只显示最上层的
"kc_top_page_widget_parent_widget_name": "Directionality"


2、在 main.dart文件中

```dart
import 'package:kc_debug_flutter/kc_debug_flutter.dart';

KCDebugManager.registerInspectorMenuService();

KcDebugDumpWidgetTree.instance.dumpWidgetBlock = (widget) {
    return widget.toStringDeep();
};
```