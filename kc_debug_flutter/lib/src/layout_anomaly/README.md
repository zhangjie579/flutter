# Widget 布局异常诊断（仅 Debug）

这个目录包含一个独立的 Flutter 布局诊断工具。它观察框架错误和已经完成布局的 Render Tree，在现有 `Overlay` 中显示诊断面板。业务 Widget 不需要继承基类、添加包装组件或调用检测 API。

## 目录

| 文件 | 职责 |
| --- | --- |
| `layout_anomaly_debugger.dart` | 启动入口、错误回调转发、面板挂载与停止 |
| `layout_anomaly_detector.dart` | 错误识别、业务源码位置、约束链、抽样扫描、复制文本与记录管理 |
| `layout_anomaly_panel.dart` | 异常列表、源码位置、建议、约束链、复制、节点高亮和手动扫描 |

## 接入

在应用已有的 Flutter 错误处理器完成初始化**之后**，启动调试器：

```dart
import 'package:sawa_flutter_module/debug/layout_anomaly/layout_anomaly_debugger.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ExistingErrorHandler.instance.init();
  LayoutAnomalyDebugger.instance.start(pageNameProvider: () => currentPageName);
  runApp(const App());
}
```

本项目的调用位于 `lib/main.dart`，紧跟 `ErrorHandler.instance.init()`。`pageNameProvider` 可省略；省略后报告中的页面名为空。`start()` 在 `kDebugMode` 之外立即返回，不会在 Profile 或 Release 构建中安装监听或面板。

不需要修改 `lib/crash_collect/error_handler.dart`。若项目还有其他代码会赋值 `FlutterError.onError`，应在这些赋值完成后调用 `start()`；后续再次覆盖 `FlutterError.onError` 会移除本工具的监听。测试中可调用 `LayoutAnomalyDebugger.instance.stop()`；它只在当前回调仍属于本工具时恢复原回调，并移除面板。

## 工作原理

### 1. 观察布局错误

`LayoutAnomalyDebugger` 保存已有的 `FlutterError.onError`，安装一个包装回调。收到框架错误时，它先尝试分析，再把**原始 `FlutterErrorDetails` 对象**传给原回调一次。诊断过程抛出的异常会被隔离，不影响原有上报。它不覆盖 `PlatformDispatcher.onError`，也不把主动扫描的疑似问题作为框架异常上报。

新增的诊断结果会通过 `dart:developer.postEvent` 发送到 VM Service 的 `Extension` 事件流，事件名为 `LayoutAnomaly.Error`，`schemaVersion` 为 1。事件包含页面、异常、原因、修复建议、业务 Widget 构造位置与约束链；主动扫描产生的疑似异常也会发送，并以 `suspected` 标识。没有外部监听器时不会发送事件；发送失败不会影响原错误处理器。Mac 端 `dev_bridge` 的「Flutter 布局检查器」可订阅实时事件，并通过 `ext.layoutAnomaly.getIssues` 读取当前诊断记录。更新 Flutter 端后需要热重启 App，服务扩展才会注册。

当前识别无界 `Viewport`、`RenderFlex overflow` 和部分无限尺寸约束错误。布局失败时节点可能还没有 `size`，所以错误路径优先使用 `FlutterErrorDetails.informationCollector` 中的 `RenderObject` 和 `DebugCreator`，而不是等待帧结束后查找尺寸。

### 2. 定位 Widget 和约束变化

`DebugCreator` 将出错的 `RenderObject` 关联到创建它的 `Element`。工具沿 Element 祖先链生成 Widget 路径，也沿 RenderObject 父链读取约束快照。Flutter 的 `RenderObject.constraints` 是受保护字段，因此这里从调试诊断属性读取，不依赖私有 Framework API。

**源码文件与行号**：在 Debug 构建开启 Widget 创建位置追踪时，工具通过 Flutter Inspector 的诊断序列化取得 Widget 构造位置的 `file`、`line` 和 `column`。它从出错 Element 往上寻找本地项目源码中的第一个 Widget，作为“报错 Widget 源码”；同时保存最多 12 个 Widget 的构造位置，按接近异常到页面的顺序显示。默认使用 Inspector 提供的 `createdByLocalProject` 标记判断本地源码，不依赖项目目录名或 Dart 包名。

多包工程如果需要限定源码范围，可在启动时传入 `sourceFileFilter`。回调接收 Inspector 返回的原始文件 URI，返回 `true` 的文件会进入构造链。例如只看两个业务包：

```dart
LayoutAnomalyDebugger.instance.start(
  sourceFileFilter: (file) => file.startsWith('package:my_app/') || file.startsWith('package:my_feature/'),
);
```

具体调用是 `element.toDiagnosticsNode().toJsonMap(InspectorSerializationDelegate(service: WidgetInspectorService.instance, subtreeDepth: 0))`，再读取 JSON 的 `creationLocation`。Flutter 当前没有面向应用代码的稳定 `Element.sourceFile/sourceLine` getter；`InspectorSerializationDelegate` 带有 `@visibleForTesting` 注解，因此源码位置提取集中在 `_sourceForElement`，升级 Flutter SDK 时需要用对应测试确认兼容性。

这里记录的是**Widget 构造处**，不是 RenderObject 的 Framework 堆栈行。对无界 Viewport，面板还尝试显示同方向 Flex 的业务构造位置，标为“相关父 Widget”。这两个位置是排查入口；如果更上层的约束才是原因，应结合下方业务构造链和约束链继续查找。关闭 `--track-widget-creation`、使用非 Debug 构建、或 Widget 没有可用创建位置时，面板会明确显示“未获取”，不会编造行号。Flutter Debug 运行默认开启这项追踪；参见 [Flutter Inspector 文档](https://docs.flutter.dev/tools/devtools/inspector#track-widget-creation)。

对无界 Viewport，工具按滚动轴寻找同方向的 `RenderFlex`，检查它收到的主轴约束，以及通向 Viewport 的 Flex 子节点是否已有 `Expanded/Flexible`。建议会随证据变化：上层 Flex 本身无界时，不直接建议加 `Expanded`；路径中已有 flex 时，继续排查更内层滚动容器或约束变化。

面板标注“链内首个无界”节点。这表示**当前截取的约束链**中，从父到子看到的第一个无界约束，不保证一定是业务代码的最终根因。布局失败的节点若没有有效尺寸，面板只展示路径与约束，不绘制误导性的高亮框。

### 3. 抽样扫描

工具只在有 Flutter 帧产生时扫描，最多每秒一次；每次最多访问 2500 个 RenderObject。当前高置信度较低的隐性规则是“非空 `RenderParagraph` 布局后宽或高为 0”，结果标为**疑似异常**。扫描会跳过未绘制的子树；当这个问题消失或节点移除时，对应的疑似记录会在下一次扫描后清除。框架布局错误保留为历史记录，可在面板中手动清空。

静止页面可能暂时没有新帧，这时可打开面板点击“扫描”。最多保留 50 条记录；同一路径的不同在场节点分别记录，失效节点的旧记录可被新节点替换。

### 4. 挂载和高亮

启动后工具在帧末从根 Element 树寻找现有 `OverlayState`，将面板作为 `OverlayEntry` 插入；若 Overlay 晚于工具启动，它会在后续帧重试。它不修改页面的布局树或约束。选择异常时，只有目标是已布局且仍挂载的 `RenderBox`，才使用 `getTransformTo` 将其边界换算到 Overlay 坐标并绘制高亮。

收起时可直接拖动“布局诊断”徽标；展开后拖动标题左侧的手柄。面板位置会限制在屏幕可见区域，并在展开、收起及内容高度变化时重新校正，避免遮挡页面控件或被屏幕边缘裁切。拖动只绑定在徽标和手柄上，不占用异常列表的滚动手势。

## 手动验证

Debug 构建中进入 **纯 Flutter 测试入口 → demo列表 → Widget 布局诊断演示**：

1. 点击“触发 ListView 高度无界”。页面约 2 秒后恢复；面板应保留 `Vertical viewport was given unbounded height`，Widget 路径包含 `_UnboundedListExample`，约束链显示无界高度。
2. 点击“触发 RenderFlex overflow”。面板应显示溢出错误，并可高亮对应的 `RenderFlex`。
3. 点击“显示非空但宽度为 0 的文字”。等待自动扫描，或打开面板点击“扫描”；面板应显示“非空文字尺寸为 0”并标为疑似。点击“恢复正常布局”后再次扫描，该疑似记录应消失。
4. 选中一条异常，检查“报错 Widget 源码”和“业务 Widget 构造链”中的文件、行、列。点击“复制诊断”，剪贴板应包含页面、异常、源码位置、业务构造链、原因、建议和约束链；按钮会变为“已复制”。
5. 拖动收起的徽标，展开面板后再拖动标题左侧手柄；位置应随拖动变化，且不会移出屏幕。

演示页位于 `lib/testPages/layout_anomaly_demo_page.dart`，通过 `DemoListPage` 的 `DebugWidgetBuilderRoute` 打开，不需要修改自动生成的路由文件。它故意产生布局错误，仅用于 Debug 验证。

## 已知边界

- 仅观察 `FlutterError.onError` 收到的框架错误及上述抽样规则；不会自动判断所有越界、重叠、遮挡或“与设计尺寸不符”。这些情况可能是有意布局，需要额外规则或屏幕尺寸基线。
- `DebugCreator` 和创建位置只适合 Debug 环境。源码位置依赖 `--track-widget-creation`，且 Flutter Inspector 的诊断序列化结构可能随 SDK 更新；升级 Flutter 后应运行源码定位测试。
- Inspector 的本地项目判断取决于其当前识别的源码根目录；多包工程中如需精确限定业务包，可传入 `sourceFileFilter`。
- 对 `CustomPaint`、Platform View 或未完成布局的节点，几何高亮可能不可用。
- 自动扫描依赖帧产生；页面静止时使用面板的“扫描”按钮。

## 测试

```sh
flutter test --no-pub test/debug/layout_anomaly/layout_anomaly_detector_test.dart test/testPages/layout_anomaly_demo_page_test.dart
```

测试覆盖原错误处理器转发、Overlay 延迟出现、Widget 归因、约束建议、同路径节点去重，以及演示页的三种场景。遵循仓库约定，不对 Dart 文件运行自动格式化。
