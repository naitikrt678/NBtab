import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../layout/layout.dart';
import 'nb_tab_controller.dart';
import 'score_painter.dart';

/// Scrollable, pinch-zoomable viewer that paints an [NbTabController]'s layout.
class NbTabViewer extends StatefulWidget {
  final NbTabController controller;

  const NbTabViewer({super.key, required this.controller});

  @override
  State<NbTabViewer> createState() => _NbTabViewerState();
}

class _NbTabViewerState extends State<NbTabViewer> {
  final ScrollController _vertical = ScrollController();
  final ScrollController _horizontal = ScrollController();
  double _zoomStart = 1.0;

  @override
  void initState() {
    super.initState();
    _vertical.addListener(_onScroll);
    _horizontal.addListener(_onScroll);
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant NbTabViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _vertical
      ..removeListener(_onScroll)
      ..dispose();
    _horizontal
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _onScaleStart(ScaleStartDetails details) {
    _zoomStart = widget.controller.zoom;
  }

  void _onTapUp(TapUpDetails details) {
    final controller = widget.controller;
    final offsetX = _horizontal.hasClients ? _horizontal.offset : 0.0;
    final offsetY = _vertical.hasClients ? _vertical.offset : 0.0;
    final x = details.localPosition.dx + offsetX;
    final y = details.localPosition.dy + offsetY;

    final hit = controller.layout.hitTest(x, y);
    if (hit == null) return;

    final timeline = controller.timeline;
    final barStart = timeline.tickAtMasterBar(hit.masterBar.index);
    if (barStart == null) return;

    double tickOffset = 0.0;
    if (hit.beatLayout != null) {
      tickOffset = hit.beatLayout!.startTick.toDouble();
    } else {
      final bounds = hit.measureLayout.bounds;
      if (bounds.width > 0) {
        final fraction = ((x - bounds.left) / bounds.width).clamp(0.0, 1.0);
        final nextBarStart = timeline.tickAtMasterBar(hit.masterBar.index + 1) ??
            timeline.totalTicks;
        final barTicks = math.max(0, nextBarStart - barStart);
        tickOffset = fraction * barTicks;
      }
    }

    final targetTick =
        timeline.tickAtMasterBar(hit.masterBar.index, tickOffset) ?? barStart;
    controller.seekTick(targetTick);
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (details.pointerCount >= 2) {
      final next = (_zoomStart * details.scale * 100).round() / 100.0;
      widget.controller.zoom = next;
    }
    _pan(details.focalPointDelta);
  }

  void _pan(Offset delta) {
    _jump(_horizontal, -delta.dx);
    _jump(_vertical, -delta.dy);
  }

  void _jump(ScrollController controller, double delta) {
    if (!controller.hasClients || delta == 0) return;
    final pos = controller.position;
    final target = (pos.pixels + delta)
        .clamp(pos.minScrollExtent, pos.maxScrollExtent)
        .toDouble();
    if (target != pos.pixels) controller.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final controller = widget.controller;
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : controller.viewportWidth;
        final height = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : 400.0;

        if ((controller.viewportWidth - width).abs() > 0.5) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && (widget.controller.viewportWidth - width).abs() > 0.5) {
              widget.controller.viewportWidth = width;
            }
          });
        }

        final layout = controller.layout;
        final contentWidth = math.max(layout.totalSize.width, width);
        final contentHeight = math.max(layout.totalSize.height, height);
        final viewport = NbRect(
          _horizontal.hasClients ? _horizontal.offset : 0,
          _vertical.hasClients ? _vertical.offset : 0,
          width,
          height,
        );

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTapUp,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          child: SingleChildScrollView(
            controller: _vertical,
            physics: const NeverScrollableScrollPhysics(),
            child: SingleChildScrollView(
              controller: _horizontal,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: CustomPaint(
                size: Size(contentWidth, contentHeight),
                painter: ScorePainter(
                  layout: layout,
                  viewport: viewport,
                  theme: controller.theme,
                  cursor: controller.cursor,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
