import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import 'hit_test.dart';
import 'map_painter.dart';
import 'map_view.dart';
import 'palette.dart';
import 'province_map.dart';

/// Interactive map: pinch to zoom (up to 120x), pan, tap to select a
/// province. The selection highlight is drawn before the card callback runs,
/// and the callback receives the same province id that was highlighted.
class MapCanvas extends StatefulWidget {
  final ProvinceMap map;
  final MapPalette palette;
  final int? playerNation;
  final ValueChanged<int>? onProvinceTap;
  final List<int>? owners;
  final List<int>? controllers;
  final List<ArmyToken> armyTokens;

  const MapCanvas({
    super.key,
    required this.map,
    required this.palette,
    this.playerNation,
    this.onProvinceTap,
    this.owners,
    this.controllers,
    this.armyTokens = const [],
  });

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas> with SingleTickerProviderStateMixin {
  final MapViewport view = MapViewport();
  late MapHitTester _hitter;
  late ProvincePathCache _paths;
  int _selected = -1;
  bool _viewInitialised = false;

  // Gesture animation: a fling that keeps the map moving after the finger lifts,
  // and a double tap that zooms to a point instead of jumping.
  Ticker? _ticker;
  int _lastUs = 0;
  double _vx = 0, _vy = 0;
  bool _flinging = false;
  Offset _zoomFocal = Offset.zero;
  double _zoomFrom = 1, _zoomTo = 1;
  int _zoomUs = 0;
  bool _zooming = false;
  Offset _lastDoubleTap = Offset.zero;

  static const double _flingFriction = 4.5;
  static const double _flingStop = 40; // logical pixels per second
  static const int _zoomDurationUs = 240000;

  @override
  void initState() {
    super.initState();
    _initMap();
  }

  @override
  void didUpdateWidget(covariant MapCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.map != widget.map) {
      _initMap();
    }
  }

  void _initMap() {
    _hitter = MapHitTester(widget.map);
    _paths = ProvincePathCache(widget.map);
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  void _startTicker() {
    _ticker ??= createTicker(_onTick);
    if (!_ticker!.isActive) {
      _lastUs = 0;
      _ticker!.start();
    }
  }

  void _onTick(Duration elapsed) {
    final int now = elapsed.inMicroseconds;
    final double dt = _lastUs == 0 ? 0.016 : ((now - _lastUs) / 1000000.0).clamp(0.0, 0.05);
    _lastUs = now;

    if (_zooming) {
      _zoomUs += (dt * 1000000).round();
      final double t = (_zoomUs / _zoomDurationUs).clamp(0.0, 1.0);
      final double eased = 1 - math.pow(1 - t, 3).toDouble();
      final double scale = _zoomFrom + (_zoomTo - _zoomFrom) * eased;
      final Offset world = Offset(
        (_zoomFocal.dx - view.x) / view.scale,
        (_zoomFocal.dy - view.y) / view.scale,
      );
      setState(() {
        view.scale = scale;
        view.x = _zoomFocal.dx - world.dx * scale;
        view.y = _zoomFocal.dy - world.dy * scale;
        view.clampToViewport();
      });
      if (t >= 1) {
        _zooming = false;
        if (!_flinging) _ticker?.stop();
      }
      return;
    }

    if (_flinging) {
      final double decay = math.exp(-_flingFriction * dt);
      final double dx = _vx * dt;
      final double dy = _vy * dt;
      setState(() {
        view.x += dx;
        view.y += dy;
        final double beforeX = view.x, beforeY = view.y;
        view.clampToViewport();
        // hitting the edge of the map ends the slide instead of grinding along it
        if (beforeX != view.x || beforeY != view.y) _flinging = false;
      });
      _vx *= decay;
      _vy *= decay;
      if (_vx.abs() < _flingStop && _vy.abs() < _flingStop) _flinging = false;
      if (!_flinging && !_zooming) _ticker?.stop();
    }
  }

  void _startFling(ScaleEndDetails details) {
    final Velocity velocity = details.velocity;
    _vx = velocity.pixelsPerSecond.dx;
    _vy = velocity.pixelsPerSecond.dy;
    _flinging = (_vx.abs() > 120 || _vy.abs() > 120) && !_zooming;
    if (_flinging) _startTicker();
  }

  void _handleDoubleTap() {
    final Offset focal = _lastDoubleTap;
    final double target = view.scale >= MapViewport.maxScale * 0.5
        ? view.fitScale
        : (view.scale * MapViewport.step).clamp(view.minScale, MapViewport.maxScale);
    if ((target - view.scale).abs() < 0.001) return;
    _flinging = false;
    _zooming = true;
    _zoomFocal = focal;
    _zoomFrom = view.scale;
    _zoomTo = target;
    _zoomUs = 0;
    _startTicker();
  }

  int get selectedProvince => _selected;

  void selectProvince(int id) {
    _selected = id;
    if (widget.onProvinceTap != null && id >= 0) widget.onProvinceTap!(id);
  }

  void _handleTapUp(TapUpDetails details) {
    final TapResult result = resolveTap(
      _hitter,
      view,
      details.localPosition.dx,
      details.localPosition.dy,
      widget.armyTokens,
    );
    if (result.province >= 0) {
      setState(() => _selected = result.province);
      widget.onProvinceTap?.call(result.province);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (BuildContext context, BoxConstraints constraints) {
      final Size size = Size(constraints.maxWidth, constraints.maxHeight);
      if (size != view.viewport) {
        view.viewport = size;
        if (!_viewInitialised && size.width > 0 && size.height > 0) {
          _viewInitialised = true;
          view.scale = view.openingScale;
          view.centreOn(view.project(31.235, 30.045, widget.map));
        }
        view.clampToViewport();
      }
      return GestureDetector(
        onTapUp: _handleTapUp,
        onDoubleTapDown: (TapDownDetails details) => _lastDoubleTap = details.localPosition,
        onDoubleTap: _handleDoubleTap,
        onScaleStart: (ScaleStartDetails details) {
          // a new gesture takes over from a fling or a zoom already in flight
          _flinging = false;
          _zooming = false;
        },
        onScaleEnd: _startFling,
        onScaleUpdate: (ScaleUpdateDetails details) {
          setState(() {
            final double newScale = (view.scale * details.scale).clamp(view.minScale, MapViewport.maxScale);
            final Offset focal = details.localFocalPoint;
            final Offset world = Offset(
              (focal.dx - view.x) / view.scale,
              (focal.dy - view.y) / view.scale,
            );
            view.scale = newScale;
            view.x = focal.dx - world.dx * newScale;
            view.y = focal.dy - world.dy * newScale;
            view.clampToViewport();
          });
        },
        child: ClipRect(
          child: CustomPaint(
            size: size,
            painter: MapPainter(
              map: widget.map,
              palette: widget.palette,
              view: view,
              rasterBase: null,
              selectedProvince: _selected,
              owners: widget.owners,
              controllers: widget.controllers,
              armyTokens: widget.armyTokens,
              pathOf: _paths.pathOf,
            ),
          ),
        ),
      );
    });
  }
}
