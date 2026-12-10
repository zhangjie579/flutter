import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sawa_flutter_module/debug/layout_anomaly/layout_anomaly_detector.dart';

/// Inserted into the existing Navigator Overlay, outside the business layout tree.
class LayoutAnomalyPanel extends StatefulWidget {
  const LayoutAnomalyPanel({super.key});

  @override
  State<LayoutAnomalyPanel> createState() => _LayoutAnomalyPanelState();
}

class _LayoutAnomalyPanelState extends State<LayoutAnomalyPanel> {
  static const double _collapsedWidth = 124;
  final GlobalKey _panelKey = GlobalKey();
  bool _open = false;
  bool _copied = false;
  bool _correctionScheduled = false;
  LayoutAnomaly? _selectedIssue;
  Offset? _position;

  Size _panelSize(double expandedWidth) {
    final render = _panelKey.currentContext?.findRenderObject();
    final height = render is RenderBox && render.hasSize ? render.size.height : 36.0;
    return Size(_open ? expandedWidth : _collapsedWidth, height);
  }

  Offset _clampPosition(Offset position, Size screen, EdgeInsets padding, Size panel) {
    final maxX = (screen.width - panel.width - 8).clamp(8.0, double.infinity);
    final minY = padding.top + 8;
    final maxY = (screen.height - padding.bottom - panel.height - 8).clamp(minY, double.infinity);
    return Offset(position.dx.clamp(8.0, maxX), position.dy.clamp(minY, maxY));
  }

  void _move(DragUpdateDetails details) {
    final screen = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final expandedWidth = (screen.width - 16).clamp(0.0, 380.0);
    final panel = _panelSize(expandedWidth);
    final current = _clampPosition(_position ?? Offset(screen.width - panel.width - 8, padding.top + 8), screen, padding, panel);
    setState(() => _position = _clampPosition(current + details.delta, screen, padding, panel));
  }

  void _setOpen(bool value) {
    setState(() => _open = value);
    _schedulePositionCorrection();
  }

  void _schedulePositionCorrection() {
    if (_correctionScheduled) return;
    _correctionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _correctionScheduled = false;
      if (!mounted || _position == null) return;
      final screen = MediaQuery.sizeOf(context);
      final padding = MediaQuery.paddingOf(context);
      final panel = _panelSize((screen.width - 16).clamp(0.0, 380.0));
      final corrected = _clampPosition(_position!, screen, padding, panel);
      if (corrected != _position) setState(() => _position = corrected);
    });
  }

  Future<void> _copy(LayoutAnomaly issue) async {
    await Clipboard.setData(ClipboardData(text: issue.toClipboardText()));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final detector = LayoutAnomalyDetector.instance;
    return AnimatedBuilder(
      animation: detector,
      builder: (context, _) {
        final issues = detector.issues;
        final selected = issues.isEmpty ? null : issues.contains(_selectedIssue) ? _selectedIssue : issues.first;
        final rect = _open && selected != null ? _highlightRect(context, selected) : null;
        final screen = MediaQuery.sizeOf(context);
        final padding = MediaQuery.paddingOf(context);
        final expandedWidth = (screen.width - 16).clamp(0.0, 380.0);
        final panel = _panelSize(expandedWidth);
        final position = _clampPosition(_position ?? Offset(screen.width - panel.width - 8, padding.top + 8), screen, padding, panel);
        if (_position != null) _schedulePositionCorrection();
        return Stack(
          children: [
            if (rect != null)
              Positioned.fromRect(
                rect: rect,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.deepOrange, width: 2),
                      color: Colors.deepOrange.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: position.dy,
              left: position.dx,
              child: Material(
                key: _panelKey,
                color: const Color(0xFF20242B),
                elevation: 8,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: _open ? expandedWidth : _collapsedWidth,
                  child: _open
                      ? ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: screen.height - padding.top - 16),
                          child: SingleChildScrollView(child: _expanded(issues, selected)),
                        )
                      : _collapsed(issues.length),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _collapsed(int count) {
    return GestureDetector(
      onPanUpdate: _move,
      child: InkWell(
        onTap: () => _setOpen(true),
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.drag_indicator, color: Colors.white70, size: 16),
              const SizedBox(width: 4),
              Expanded(child: Text('布局诊断 $count', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _expanded(List<LayoutAnomaly> issues, LayoutAnomaly? selected) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                key: const Key('layout_anomaly_drag_handle'),
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _move,
                child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.drag_handle, color: Colors.white70, size: 20)),
              ),
              const Expanded(child: Text('Widget 布局诊断', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
              TextButton(onPressed: LayoutAnomalyDetector.instance.scan, child: const Text('扫描')),
              IconButton(onPressed: () => _setOpen(false), icon: const Icon(Icons.close, color: Colors.white), iconSize: 18),
            ],
          ),
          if (issues.isEmpty)
            const Padding(padding: EdgeInsets.all(12), child: Text('暂无异常；可点击扫描检查当前渲染树。', style: TextStyle(color: Colors.white70))),
          if (issues.isNotEmpty) ...[
            SizedBox(
              height: (issues.length * 44.0).clamp(44.0, 132.0),
              child: ListView.builder(
                itemCount: issues.length,
                itemBuilder: (context, index) {
                  final issue = issues[index];
                  return ListTile(
                    dense: true,
                    selected: selected == issue,
                    selectedTileColor: Colors.white12,
                    title: Text(issue.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12)),
                    subtitle: Text(issue.page.isEmpty ? issue.widgetPath : issue.page, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 11)),
                    onTap: () => setState(() { _selectedIssue = issue; _copied = false; }),
                  );
                },
              ),
            ),
            const Divider(color: Colors.white24),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (selected!.suspected) const Text('疑似异常', style: TextStyle(color: Colors.amber, fontSize: 11)),
                    if (selected.target is RenderBox && !(selected.target as RenderBox).hasSize)
                      const Text('异常节点尚未完成布局，无法高亮；请查看下方约束链。', style: TextStyle(color: Colors.amber, fontSize: 11)),
                    _line('报错 Widget 源码', selected.source?.description ?? '未获取；请确认 Debug 构建已开启 Widget 创建位置追踪'),
                    if (selected.relatedSource != null && selected.relatedSource!.description != selected.source?.description)
                      _line('相关父 Widget', selected.relatedSource!.description),
                    if (selected.sourcePath.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      const Text('业务 Widget 构造链（接近异常 → 页面）', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 11)),
                      for (final location in selected.sourcePath) _line(location.widgetType, '${location.file}:${location.line}:${location.column}'),
                    ],
                    _line('Widget', selected.widgetPath),
                    _line('原因', selected.reason),
                    _line('建议', selected.suggestion),
                    const SizedBox(height: 6),
                    const Text('约束链（异常节点 → 父节点）', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 11)),
                    for (final step in selected.constraintChain)
                      _line(step.firstUnbounded ? '⚠ 链内首个无界 · ${step.widgetType}' : step.widgetType, '${step.renderType} · ${step.constraints}'),
                  ],
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(onPressed: () => _copy(selected), icon: const Icon(Icons.copy, size: 16), label: Text(_copied ? '已复制' : '复制诊断')),
                TextButton(onPressed: () { LayoutAnomalyDetector.instance.clear(); setState(() { _selectedIssue = null; _copied = false; }); }, child: const Text('清空记录')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _line(String label, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text('$label：$text', style: const TextStyle(color: Colors.white70, fontSize: 11)),
    );
  }

  Rect? _highlightRect(BuildContext context, LayoutAnomaly issue) {
    final target = issue.target;
    if (target is! RenderBox || !target.hasSize) return null;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (overlay is! RenderBox || !overlay.hasSize || !target.attached) return null;
    try {
      final rect = MatrixUtils.transformRect(target.getTransformTo(overlay), Offset.zero & target.size);
      if (!rect.isFinite || rect.isEmpty) return null;
      final visibleRect = rect.intersect(Offset.zero & overlay.size);
      return visibleRect.isEmpty ? null : visibleRect;
    } catch (_) {
      return null;
    }
  }
}
