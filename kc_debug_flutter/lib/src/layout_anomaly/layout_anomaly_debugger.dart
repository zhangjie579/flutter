import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sawa_flutter_module/debug/layout_anomaly/layout_anomaly_detector.dart';
import 'package:sawa_flutter_module/debug/layout_anomaly/layout_anomaly_panel.dart';

/// One-call debug bootstrap. It observes the existing error callback and Overlay.
class LayoutAnomalyDebugger {
  LayoutAnomalyDebugger._();

  static final LayoutAnomalyDebugger instance = LayoutAnomalyDebugger._();

  bool _started = false;
  FlutterExceptionHandler? _previousErrorHandler;
  FlutterExceptionHandler? _errorHandler;
  OverlayEntry? _panelEntry;
  bool _panelCallbackRegistered = false;
  bool _historyExtensionRegistered = false;

  void start({String Function()? pageNameProvider, bool Function(String file)? sourceFileFilter}) {
    if (!kDebugMode || _started) return;
    _started = true;
    final detector = LayoutAnomalyDetector.instance;
    detector.pageNameProvider = pageNameProvider;
    detector.sourceFileFilter = sourceFileFilter;
    detector.start();
    if (!_historyExtensionRegistered) {
      try {
        developer.registerExtension('ext.layoutAnomaly.getIssues', (_, __) async {
          return developer.ServiceExtensionResponse.result(jsonEncode(detector.historyEventData));
        });
        _historyExtensionRegistered = true;
      } catch (_) {
        // The diagnostic UI must still work if the VM service is unavailable.
      }
    }

    _previousErrorHandler = FlutterError.onError;
    _errorHandler = (details) {
      try {
        detector.captureFlutterError(details);
      } catch (_) {
        // Diagnostics must not interrupt the application's existing error path.
      }
      _previousErrorHandler?.call(details);
    };
    FlutterError.onError = _errorHandler;
    if (!_panelCallbackRegistered) {
      _panelCallbackRegistered = true;
      WidgetsBinding.instance.addPersistentFrameCallback((_) {
        if (!_started || _panelEntry != null) return;
        WidgetsBinding.instance.addPostFrameCallback((_) => _attachPanel());
      });
    }
  }

  void stop() {
    if (!_started) return;
    _started = false;
    if (identical(FlutterError.onError, _errorHandler)) {
      FlutterError.onError = _previousErrorHandler;
    }
    _previousErrorHandler = null;
    _errorHandler = null;
    _panelEntry?.remove();
    _panelEntry?.dispose();
    _panelEntry = null;
    LayoutAnomalyDetector.instance.stop();
  }

  void _attachPanel() {
    if (!_started || _panelEntry != null) return;
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return;
    OverlayState? overlay;

    void visit(Element element) {
      if (overlay != null) return;
      if (element is StatefulElement && element.state is OverlayState) {
        overlay = element.state as OverlayState;
        return;
      }
      element.visitChildren(visit);
    }

    visit(root);
    if (overlay == null) return;
    _panelEntry = OverlayEntry(builder: (_) => const LayoutAnomalyPanel());
    overlay!.insert(_panelEntry!);
  }
}
