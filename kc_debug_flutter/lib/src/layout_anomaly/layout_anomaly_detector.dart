import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

class LayoutConstraintStep {
  const LayoutConstraintStep(this.renderType, this.widgetType, this.constraints, {this.firstUnbounded = false});

  final String renderType;
  final String widgetType;
  final String constraints;
  final bool firstUnbounded;
}

class LayoutSourceLocation {
  const LayoutSourceLocation(this.widgetType, this.file, this.line, this.column);

  final String widgetType;
  final String file;
  final int line;
  final int column;

  String get description => '$widgetType · $file:$line:$column';
}

class LayoutAnomaly {
  LayoutAnomaly({
    required this.title,
    required this.reason,
    required this.suggestion,
    required this.page,
    required this.widgetPath,
    required this.constraintChain,
    required this.target,
    this.source,
    this.relatedSource,
    this.sourcePath = const <LayoutSourceLocation>[],
    this.suspected = false,
    this.transient = false,
  }) : capturedAt = DateTime.now().toUtc();

  final String title;
  final String reason;
  final String suggestion;
  final String page;
  final String widgetPath;
  final List<LayoutConstraintStep> constraintChain;
  final RenderObject? target;
  final LayoutSourceLocation? source;
  final LayoutSourceLocation? relatedSource;
  final List<LayoutSourceLocation> sourcePath;
  final bool suspected;
  final bool transient;
  final DateTime capturedAt;

  Map<String, Object?> toEventData() {
    Map<String, Object?> location(LayoutSourceLocation value) => <String, Object?>{
      'widgetType': value.widgetType,
      'file': value.file,
      'line': value.line,
      'column': value.column,
    };
    return <String, Object?>{
      'schemaVersion': 1,
      'id': '${capturedAt.microsecondsSinceEpoch}-${identityHashCode(this)}',
      'capturedAt': capturedAt.toIso8601String(),
      'title': title,
      'reason': reason,
      'suggestion': suggestion,
      'page': page,
      'widgetPath': widgetPath,
      'source': source == null ? null : location(source!),
      'relatedSource': relatedSource == null ? null : location(relatedSource!),
      'sourcePath': sourcePath.map(location).toList(),
      'constraintChain': constraintChain.map((step) => <String, Object?>{
        'renderType': step.renderType,
        'widgetType': step.widgetType,
        'constraints': step.constraints,
        'firstUnbounded': step.firstUnbounded,
      }).toList(),
      'suspected': suspected,
      'transient': transient,
    };
  }

  String toClipboardText() {
    final lines = <String>[
      'Widget 布局诊断',
      '页面：${page.isEmpty ? '未知' : page}',
      '异常：$title',
      if (suspected) '级别：疑似异常',
      '报错 Widget：${source?.description ?? '未获取到业务源码位置'}',
      if (relatedSource != null) '相关父 Widget：${relatedSource!.description}',
      if (sourcePath.isNotEmpty) '业务 Widget 构造链（接近异常 → 页面）：',
      for (final location in sourcePath) '  ${location.description}',
      'Widget 路径：$widgetPath',
      '原因：$reason',
      '建议：$suggestion',
      '约束链（异常节点 → 父节点）：',
      for (final step in constraintChain)
        '  ${step.firstUnbounded ? '[链内首个无界] ' : ''}${step.widgetType} / ${step.renderType} / ${step.constraints}',
    ];
    return lines.join('\n');
  }
}

/// Debug-only observer. It never changes constraints or inserts business widgets.
class LayoutAnomalyDetector extends ChangeNotifier {
  LayoutAnomalyDetector._();

  static final LayoutAnomalyDetector instance = LayoutAnomalyDetector._();

  final List<LayoutAnomaly> _issues = <LayoutAnomaly>[];
  List<LayoutAnomaly> get issues => List<LayoutAnomaly>.unmodifiable(_issues);
  Map<String, Object?> get historyEventData => <String, Object?>{
    'schemaVersion': 1,
    'issues': _issues.map((issue) => issue.toEventData()).toList(),
  };

  bool _started = false;
  bool _callbackRegistered = false;
  Duration? _lastScanAt;
  bool _notificationPending = false;
  String Function()? pageNameProvider;
  bool Function(String file)? sourceFileFilter;

  String get _page {
    try {
      return pageNameProvider?.call() ?? '';
    } catch (_) {
      return '';
    }
  }

  void start() {
    if (!kDebugMode || _started) return;
    _started = true;
    if (_callbackRegistered) return;
    _callbackRegistered = true;
    SchedulerBinding.instance.addPersistentFrameCallback((timestamp) {
      if (!_started || (_lastScanAt != null && timestamp - _lastScanAt! < const Duration(seconds: 1))) return;
      _lastScanAt = timestamp;
      SchedulerBinding.instance.addPostFrameCallback((_) => scan());
    });
  }

  void stop() {
    _started = false;
    _lastScanAt = null;
  }

  void captureFlutterError(FlutterErrorDetails details) {
    if (!kDebugMode) return;
    final message = details.exceptionAsString();
    final isViewport = message.contains('viewport was given unbounded');
    final isOverflow = message.contains('overflowed by') && message.contains('pixels');
    final isConstraint = message.contains('constraints forces an infinite') ||
        message.contains('BoxConstraints forces an infinite') ||
        message.contains('given an infinite size during layout');
    if (!isViewport && !isOverflow && !isConstraint) return;

    RenderObject? target;
    try {
      for (final node in details.informationCollector?.call() ?? <DiagnosticsNode>[]) {
        if (node is DiagnosticsProperty && node.value is RenderObject) {
          target ??= node.value as RenderObject;
        } else if (node is DiagnosticsDebugCreator && node.value is DebugCreator) {
          target ??= (node.value as DebugCreator).element.renderObject;
        }
      }
    } catch (_) {
      // Diagnostic collection must not interrupt the application's error handler.
    }

    String suggestion = '检查约束链中第一个出现无界尺寸的父节点，并给需要扩展的子节点提供有限约束。';
    String reason = message.split('\n').first;
    RenderFlex? relatedFlex;
    if (isViewport) {
      final vertical = message.contains('Vertical');
      final flex = _nearestFlex(target, vertical ? Axis.vertical : Axis.horizontal);
      relatedFlex = flex;
      final box = flex == null ? null : _boxConstraints(flex);
      if (flex != null && box != null) {
        final bounded = vertical ? box.hasBoundedHeight : box.hasBoundedWidth;
        final flexChild = _childBelow(target, flex);
        final alreadyFlexible = flexChild?.parentData is FlexParentData &&
            ((flexChild!.parentData as FlexParentData).flex ?? 0) > 0;
        suggestion = !bounded
            ? '上层 Flex 自身也没有有限主轴约束。先限制上层尺寸或合并滚动容器；此处直接加 Expanded 可能继续报错。'
            : alreadyFlexible
                ? '此路径已经使用 Expanded/Flexible。检查更内层的滚动容器或导致约束重新变为无界的包装节点。'
                : '如果列表是 Column/Row 的非 flex 子节点，可用 Expanded 或 Flexible 分配有限空间；也可用 SizedBox 明确尺寸。';
        reason = bounded
            ? 'Viewport 收到了无界主轴约束；附近的 Flex 自身有界，需检查它到列表之间的约束传递。'
            : 'Viewport 收到了无界主轴约束，且附近的 Flex 自身也无界。';
      } else {
        suggestion = '检查是否嵌套了同方向滚动容器，或用 SizedBox 提供有限尺寸。';
      }
    } else if (isOverflow) {
      suggestion = '检查 Flex 子节点的总尺寸、间距和可用空间；按实际布局需要使用 Expanded、换行或滚动。';
    }

    final sourcePath = _businessSourcePath(target);
    _add(LayoutAnomaly(
      title: message.split('\n').first,
      reason: reason,
      suggestion: suggestion,
      page: _page,
      widgetPath: _widgetPath(target),
      constraintChain: _constraintChain(target, axis: isViewport ? (message.contains('Vertical') ? Axis.vertical : Axis.horizontal) : null),
      target: target,
      source: sourcePath.isEmpty ? null : sourcePath.first,
      relatedSource: _businessSource(relatedFlex),
      sourcePath: sourcePath,
    ));
  }

  /// Cheap sampled checks only; generic overlap and large scroll content are intentional too often.
  void scan() {
    if (!kDebugMode) return;
    int visited = 0;
    bool changed = false;
    final activeTargets = <RenderObject>{};
    for (final view in RendererBinding.instance.renderViews) {
      void visit(RenderObject node) {
        if (++visited > 2500 || !node.attached) return;
        final parent = node.parent;
        if (parent is RenderObject && !parent.paintsChild(node)) return;

        if (node is RenderParagraph && node.hasSize &&
            (node.size.width <= 0 || node.size.height <= 0) &&
            node.text.toPlainText().trim().isNotEmpty) {
          activeTargets.add(node);
          if (!_issues.any((issue) => issue.transient && issue.target == node)) {
            final sourcePath = _businessSourcePath(node);
            changed = _add(LayoutAnomaly(
              title: '非空文字尺寸为 0',
              reason: 'RenderParagraph 含有文字，但布局后的宽度或高度为 0。',
              suggestion: '检查父节点是否传入 0 尺寸约束，以及文字是否被有意隐藏。',
              page: _page,
              widgetPath: _widgetPath(node),
              constraintChain: _constraintChain(node),
              target: node,
              source: sourcePath.isEmpty ? null : sourcePath.first,
              sourcePath: sourcePath,
              suspected: true,
              transient: true,
            ), notify: false) || changed;
          }
        }
        node.visitChildren(visit);
      }

      visit(view);
    }
    final before = _issues.length;
    _issues.removeWhere((issue) => issue.transient && !activeTargets.contains(issue.target));
    if (changed || _issues.length != before) _changed();
  }

  void clear() {
    _issues.clear();
    _changed();
  }

  bool _add(LayoutAnomaly issue, {bool notify = true}) {
    final exact = _issues.indexWhere((item) =>
        item.page == issue.page && item.title == issue.title &&
        item.target == issue.target && item.widgetPath == issue.widgetPath);
    if (exact >= 0) return false;
    final stale = _issues.indexWhere((item) =>
        item.page == issue.page && item.title == issue.title &&
        item.widgetPath == issue.widgetPath && item.target?.attached != true);
    if (stale >= 0) _issues.removeAt(stale);
    if (_issues.length == 50) _issues.removeAt(0);
    _issues.insert(0, issue);
    try {
      developer.postEvent('LayoutAnomaly.Error', issue.toEventData());
    } catch (_) {
      // External diagnostics must not change the application's error path.
    }
    if (notify) _changed();
    return true;
  }

  void _changed() {
    if (_notificationPending) return;
    _notificationPending = true;
    scheduleMicrotask(() {
      _notificationPending = false;
      notifyListeners();
    });
  }

  RenderFlex? _nearestFlex(RenderObject? node, Axis axis) {
    for (RenderObject? current = node?.parent; current != null; current = current.parent) {
      if (current is RenderFlex && current.direction == axis) return current;
    }
    return null;
  }

  RenderObject? _childBelow(RenderObject? node, RenderObject ancestor) {
    for (RenderObject? current = node; current != null; current = current.parent) {
      if (current.parent == ancestor) return current;
    }
    return null;
  }

  LayoutSourceLocation? _businessSource(RenderObject? node) {
    final path = _businessSourcePath(node);
    return path.isEmpty ? null : path.first;
  }

  List<LayoutSourceLocation> _businessSourcePath(RenderObject? node) {
    final creator = node?.debugCreator;
    if (creator is! DebugCreator) return <LayoutSourceLocation>[];
    final path = <LayoutSourceLocation>[];
    try {
      void add(Element element) {
        final source = _sourceForElement(element);
        if (source == null) return;
        if (path.any((item) => item.file == source.file && item.line == source.line && item.column == source.column)) return;
        path.add(source);
      }

      add(creator.element);
      creator.element.visitAncestorElements((element) {
        if (path.length >= 12) return false;
        add(element);
        return true;
      });
      return path;
    } catch (_) {
      return path;
    }
  }

  LayoutSourceLocation? _sourceForElement(Element element) {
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
      if (!(sourceFileFilter?.call(file) ?? (json['createdByLocalProject'] == true))) return null;
      final uri = Uri.tryParse(file);
      final path = uri?.scheme == 'file' ? uri!.toFilePath() : file;
      return LayoutSourceLocation(element.widget.runtimeType.toString(), path, line, column);
    } catch (_) {
      return null;
    }
  }

  BoxConstraints? _boxConstraints(RenderObject node) {
    try {
      for (final property in node.toDiagnosticsNode().getProperties()) {
        if (property.name == 'constraints' && property is DiagnosticsProperty && property.value is BoxConstraints) {
          return property.value as BoxConstraints;
        }
      }
    } catch (_) {
      // A render object may not have received layout constraints yet.
    }
    return null;
  }

  List<LayoutConstraintStep> _constraintChain(RenderObject? node, {Axis? axis}) {
    final objects = <RenderObject>[];
    final boxes = <BoxConstraints?>[];
    for (RenderObject? current = node; current != null && objects.length < 30; current = current.parent) {
      objects.add(current);
      boxes.add(_boxConstraints(current));
    }
    int? firstUnboundedIndex;
    if (axis != null) {
      for (int i = boxes.length - 1; i >= 0; i--) {
        final box = boxes[i];
        if (box == null) continue;
        final bounded = axis == Axis.vertical ? box.hasBoundedHeight : box.hasBoundedWidth;
        if (!bounded) {
          firstUnboundedIndex = i;
          break;
        }
      }
    }
    final result = <LayoutConstraintStep>[];
    for (int i = 0; i < objects.length; i++) {
      final current = objects[i];
      String constraints = '非 Box 约束';
      final box = boxes[i];
      if (box != null) {
        constraints = '宽 ${_number(box.minWidth)}..${_number(box.maxWidth)}  高 ${_number(box.minHeight)}..${_number(box.maxHeight)}';
      }
      final creator = current.debugCreator;
      final widget = creator is DebugCreator ? creator.element.widget.runtimeType.toString() : '未知 Widget';
      result.add(LayoutConstraintStep(current.runtimeType.toString(), widget, constraints, firstUnbounded: i == firstUnboundedIndex));
    }
    return result;
  }

  String _widgetPath(RenderObject? node) {
    final creator = node?.debugCreator;
    if (creator is! DebugCreator) return node?.runtimeType.toString() ?? '未能定位 Widget';
    final types = <String>[creator.element.widget.runtimeType.toString()];
    creator.element.visitAncestorElements((element) {
      if (types.length >= 100) return false;
      types.add(element.widget.runtimeType.toString());
      return true;
    });
    final meaningful = types.reversed.where((type) {
      if (type.startsWith('NotificationListener<')) return false;
      return !<String>{
        'Listener', 'RawGestureDetector', 'Semantics', 'IgnorePointer',
        'Builder', 'InheritedTheme', 'Directionality', 'MediaQuery',
        '_ScrollSemantics', '_ScrollableScope', '_GestureSemantics',
      }.contains(type);
    }).toList();
    if (meaningful.isEmpty) return node?.runtimeType.toString() ?? '未能定位 Widget';
    return meaningful.length > 30 ? meaningful.sublist(meaningful.length - 30).join(' → ') : meaningful.join(' → ');
  }

  String _number(double value) => value.isInfinite ? '∞' : value.toStringAsFixed(1);
}
