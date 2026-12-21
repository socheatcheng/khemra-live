import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../theme/khemra_theme.dart';

/// Reusable Apache ECharts SVG WebView shell shared by both live `ai_live.ui`
/// chart events and persisted `GET /get-detail` `transcripts[].charts`.
class ChartWebView extends StatefulWidget {
  const ChartWebView({
    super.key,
    required this.option,
    this.height = 220,
    this.chartType = 'bar',
  });

  final Map<String, dynamic> option;
  final double height;
  final String chartType;

  static const String chartAssetPath = 'assets/charts/chart.html';

  /// Encodes an ECharts option map as a JS-safe JSON literal for `runJavaScript`.
  static String encodeOptionForJs(Map<String, dynamic> option) {
    return jsonEncode(option)
        .replaceAll('\u2028', r'\u2028')
        .replaceAll('\u2029', r'\u2029');
  }

  @override
  State<ChartWebView> createState() => _ChartWebViewState();
}

class _ChartWebViewState extends State<ChartWebView> {
  WebViewController? _controller;
  bool _pageReady = false;
  bool _hasError = false;
  late String _lastEncodedOption;

  bool get _isWebViewSupported => WebViewPlatform.instance != null;

  @override
  void initState() {
    super.initState();
    _lastEncodedOption = ChartWebView.encodeOptionForJs(widget.option);
    if (_isWebViewSupported) {
      _initWebView();
    }
  }

  void _initWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageReady = true;
            _renderCurrentOption();
            if (mounted) {
              setState(() {});
            }
          },
          onWebResourceError: (_) {
            if (mounted) {
              setState(() => _hasError = true);
            }
          },
        ),
      );

    _controller = controller;
    controller.loadFlutterAsset(ChartWebView.chartAssetPath);
  }

  @override
  void didUpdateWidget(covariant ChartWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextEncoded = ChartWebView.encodeOptionForJs(widget.option);
    if (nextEncoded != _lastEncodedOption) {
      _lastEncodedOption = nextEncoded;
      if (_pageReady) {
        _renderCurrentOption();
      }
    }
  }

  Future<void> _renderCurrentOption() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.runJavaScript(
        'window.renderChart($_lastEncodedOption);',
      );
    } catch (_) {
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isWebViewSupported || _controller == null) {
      return _ChartFallbackPreview(
        option: widget.option,
        chartType: widget.chartType,
        height: widget.height,
      );
    }

    if (_hasError) {
      return SizedBox(
        height: widget.height,
        child: const Center(
          child: Text(
            'Unable to render chart.',
            style: TextStyle(
              fontSize: 12.5,
              color: KhemraColors.textSecondary,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: WebViewWidget(controller: _controller!),
          ),
          if (!_pageReady)
            const Positioned.fill(
              child: ColoredBox(
                color: KhemraColors.surface,
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Deterministic preview rendered on platforms without a WebView backend
/// (e.g., headless `flutter test` or unsupported desktop targets).
class _ChartFallbackPreview extends StatelessWidget {
  const _ChartFallbackPreview({
    required this.option,
    required this.chartType,
    required this.height,
  });

  final Map<String, dynamic> option;
  final String chartType;
  final double height;

  List<String> _extractLabels() {
    final xAxis = option['xAxis'];
    if (xAxis is Map && xAxis['data'] is List) {
      return (xAxis['data'] as List).map((e) => e.toString()).toList();
    }
    if (xAxis is List && xAxis.isNotEmpty && xAxis.first is Map) {
      final firstData = (xAxis.first as Map)['data'];
      if (firstData is List) {
        return firstData.map((e) => e.toString()).toList();
      }
    }
    final series = option['series'];
    if (series is List && series.isNotEmpty && series.first is Map) {
      final data = (series.first as Map)['data'];
      if (data is List) {
        return data
            .whereType<Map>()
            .map((e) => e['name']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList();
      }
    }
    return const [];
  }

  List<String> _extractSeriesNames() {
    final series = option['series'];
    if (series is! List) return const [];
    return series
        .whereType<Map>()
        .map((s) => s['name']?.toString() ?? '')
        .where((s) => s.isNotEmpty)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final labels = _extractLabels();
    final seriesNames = _extractSeriesNames();

    return Container(
      height: height,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: KhemraColors.canvas,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.insert_chart_outlined_rounded,
            size: 28,
            color: KhemraColors.navyPrimary,
          ),
          const SizedBox(height: 6),
          Text(
            'ECharts (${chartType.toUpperCase()})',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: KhemraColors.navyPrimary,
            ),
          ),
          if (seriesNames.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              seriesNames.join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: KhemraColors.textSecondary,
                fontFamilyFallback: KhemraTheme.fontFallbacks,
              ),
            ),
          ],
          if (labels.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                for (final label in labels.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: KhemraColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: KhemraColors.border),
                    ),
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: KhemraColors.textPrimary,
                        fontFamilyFallback: KhemraTheme.fontFallbacks,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
