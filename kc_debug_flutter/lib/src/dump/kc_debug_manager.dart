
import 'dart:developer';
import 'package:flutter/cupertino.dart';
import 'package:kc_debug_flutter/kc_debug_flutter.dart';
import 'kc_debug_tree.dart';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
const MethodChannel _pickViewVMDiagnosticChannel = MethodChannel(
  'com.badambiz.sawa/pickview_vm_diagnostic',
);

class KCDebugManager {

  static void registerInspectorMenuService() {
    KcDebugMenuGlobalEventManager manager = KcDebugMenuGlobalEventManager.instance;

    manager.menuItems1.addAll([
      "size",
    ]);

    manager.onTapMenu = (Element startElement, String value) {
      if (value == "dump") {
        KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);

        KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);

        String? str = startNode?.dumpSubTree(showLocation: true, onlyShowTopPage: false);

        debugger();
      } else if (value == "dumpParentChain") {
        KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);

        KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);

        String? str = startNode?.dumpParentChain();

        debugger();
      } else if (value == "dumpParentChain所有元素") {
        KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);

        KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);

        String? str = startNode?.element?.zp_debugParentChain;

        debugger();
      }
    };

    /// 点击搜索
    manager.onTapSearch = (Element startElement, String value1, String value2) {
      if (value2 == "从下往上找") {
        if (value1 == "color") {
          KcWidgetInspectorManager.findColorWidget(startElement: startElement);
        } else if (value1 == "image") {
          KcWidgetInspectorManager.findImageWidget(startElement: startElement);
        } else if (value1 == "gradient") {
          KcWidgetInspectorManager.findGradientWidget(startElement: startElement);
        } else if (value1 == "radius") {
          KcWidgetInspectorManager.findBorderRadiusWidget(startElement: startElement);
        } else if (value1 == "borderColor") {
          KcWidgetInspectorManager.findBorderColorWidget(startElement: startElement);
        } else if (value1 == "size") {
          KcWidgetInspectorManager.findWidget(startElement: startElement, onlyTopPage: true, findWidgetBlock: (Element element, Widget widget) {
            return KcDebugFindWidgetHelper.isSizeWidget(element: element, widget: widget);
          });
        }
      } else if (value2 == "从上往下找") {
        KcFlutterInspectorNode rootNode = KcFlutterInspectorNode.fromInspector(onlyShowTopPage: false);

        KcFlutterInspectorNode? startNode = rootNode.getNode(startElement);

        /// 把这个str copy到vscode去查看
        String? treeStr;

        if (value1 == "color") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, colorWidgetPrefix: "😄->");
        } else if (value1 == "image") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, imgWidgetPrefix: "😄->");
        } else if (value1 == "gradient") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, gradientWidgetPrefix: "😄->");
        } else if (value1 == "radius") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, borderRadiusWidgetPrefix: "😄->");
        } else if (value1 == "borderColor") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, borderColorWidgetPrefix: "😄->");
        } else if (value1 == "size") {
          treeStr = startNode?.dumpSubTree(onlyShowTopPage: false, showLocation: true, sizeWidgetPrefix: "😄->");
        }

        debugger();
      }
    };
  }

  /// 用于在Android Studio中调试iPhone
  static void pickViewVMDiagnosticChannelForAndroidStudioDebugIphone() {
    _pickViewVMDiagnosticChannel.setMethodCallHandler((call) async {
      if (call.method == 'log') {
        debugPrint('[PickViewVM] ${call.arguments}');
      }
    });
    debugPrint('[PickViewVM] Dart diagnostic bridge ready');

    // FlutterBoost starts Dart before the FlutterViewController is attached.
    // Wait until the first frame so DebugManager has installed the native
    // MethodChannel handler on that controller's binary messenger.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        final info = await developer.Service.getInfo();
        debugPrint(
          '[PickViewVM] Dart Service.getInfo serverUri=${info.serverUri}',
        );
        final serverUri = info.serverUri;
        if (serverUri == null) {
          return;
        }
        await _pickViewVMDiagnosticChannel
            .invokeMethod<void>('setReportedVmServiceUri', serverUri.toString())
            .timeout(const Duration(seconds: 3));
        debugPrint('[PickViewVM] VM Service URI reported to PickView');
      } catch (error) {
        debugPrint('[PickViewVM] VM Service URI report failed: $error');
      }
    });
  }

}