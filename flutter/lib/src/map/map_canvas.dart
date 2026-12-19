import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import 'hit_test.dart';
import 'map_painter.dart';
import 'sea_zones.dart';
import 'map_style.dart';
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

  /// Fired instead of [onProvinceTap] at world zoom: the nation whose ground was
  /// tapped, not the province.
  final ValueChanged<int>? onCountryTap;
  final List<int>? owners;
  final List<int>? controllers;
  final List<ArmyToken> armyTokens;
  final int highlightedArmy;
  final int marchTarget;
  final int constructionProvince;
  final List<SeaFleetToken> seaFleets;
  final int highlightedFleet;

  /// The sea province the player has open, so the map can lift it.
  final int selectedSea;

  /// Fired when the tap lands on water: the sea is a place too, and it needs a
  /// longitude and latitude rather than a province id.
  final void Function(double lon, double lat)? onSeaTap;

  /// Which script the map's names are written in. AoC's map labels are Latin, and
  /// that is the look he picked; the interface stays Arabic. This is the single
  /// switch between the two scripts.
  final bool latinNames;

  /// Every province its own shade, or one flat colour per country.
  final bool provinceShading;

  /// What the colours mean, and the per-province numbers behind the other modes.
  final MapMode mapMode;
  final Uint8List? supplyTiers;
  final Uint8List? populationTiers;

  const MapCanvas({
    super.key,
    required this.map,
    required this.palette,
    this.playerNation,
    this.onProvinceTap,
    this.onCountryTap,
    this.owners,
    this.controllers,
    this.armyTokens = const [],
    this.highlightedArmy = -1,
    this.marchTarget = -1,
    this.constructionProvince = -1,
    this.seaFleets = const <SeaFleetToken>[],
    this.highlightedFleet = -1,
    this.selectedSea = -1,
    this.onSeaTap,
    this.latinNames = true,
    this.provinceShading = false,
    this.mapMode = MapMode.political,
    this.supplyTiers,
    this.populationTiers,
  });

  @override
  State<MapCanvas> createState() => MapCanvasState();
}

class MapCanvasState extends State<MapCanvas> with SingleTickerProviderStateMixin {
  final MapViewport view = MapViewport();
  late MapHitTester _hitter;
  late ProvincePathCache _paths;
  late CountryOutlineCache _outlines;
  final MapLabelCache _labels = MapLabelCache();
  final MapBackdropCache _backdrop = MapBackdropCache();
  late MapStyle _style;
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

  // Pinch: the scale a gesture started from, and the map point that was under
  // the fingers when it started. details.scale is cumulative, so multiplying the
  // running scale by it compounds and the zoom runs away from the fingers.
  double _gestureScale = 1;
  bool _gesturing = false;
  Offset _gestureAnchorWorld = Offset.zero;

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
    } else if (oldWidget.latinNames != widget.latinNames ||
        oldWidget.provinceShading != widget.provinceShading) {
      _style = MapStyle.highContrast(widget.map,
          latin: widget.latinNames, provinceShading: widget.provinceShading);
      _labels.clear();
      _backdrop.dispose();
    }
  }

  void _initMap() {
    _hitter = MapHitTester(widget.map);
    _paths = ProvincePathCache(widget.map);
    _outlines = CountryOutlineCache(widget.map);
    // the design he picked: high contrast, a bold colour for every country that
    // touches another, and names that label rather than shout
    _style = MapStyle.highContrast(widget.map, latin: widget.latinNames);
    _labels.clear();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _backdrop.dispose();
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

  /// Zoom one step around the middle of the view, for the buttons on the map.
  void zoomBy(double factor) {
    final double target =
        (view.scale * factor).clamp(view.minScale, MapViewport.maxScale);
    if ((target - view.scale).abs() < 0.001) return;
    _flinging = false;
    _zooming = true;
    _zoomFocal = Offset(view.viewport.width / 2, view.viewport.height / 2);
    _zoomFrom = view.scale;
    _zoomTo = target;
    _zoomUs = 0;
    _startTicker();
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

  /// The nation whose ground holds this province: the controller when someone
  /// holds it, otherwise the owner.
  int nationOfProvince(int province) {
    if (province < 0 || province >= widget.map.provinces.length) return 0;
    if (widget.controllers != null) {
      final int controller = widget.controllers![province];
      if (controller > 0) return controller;
    }
    if (widget.owners != null) return widget.owners![province];
    return widget.map.provinces[province].nationId;
  }

  void _handleTapUp(TapUpDetails details) {
    final TapResult result = resolveTap(
      _hitter,
      view,
      details.localPosition.dx,
      details.localPosition.dy,
      widget.armyTokens,
    );
    if (result.province < 0) {
      // water: name the sea the tap landed in
      final Offset world = view.screenToWorld(details.localPosition);
      final double lon =
          widget.map.minLon + world.dx / MapViewport.mapWidth * (widget.map.maxLon - widget.map.minLon);
      final double lat =
          widget.map.maxLat - world.dy / MapViewport.mapHeight * (widget.map.maxLat - widget.map.minLat);
      setState(() => _selected = -1);
      widget.onSeaTap?.call(lon, lat);
      return;
    }
    if (view.scale < MapViewport.countryTapBelowScale && widget.onCountryTap != null) {
      final int nation = nationOfProvince(result.province);
      if (nation > 0) {
        setState(() => _selected = -1);
        widget.onCountryTap!(nation);
        return;
      }
    }
    setState(() => _selected = result.province);
    widget.onProvinceTap?.call(result.province);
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
          _gesturing = true;
          // a new gesture takes over from a fling or a zoom already in flight
          _flinging = false;
          _zooming = false;
          _gestureScale = view.scale;
          _gestureAnchorWorld = view.screenToWorld(details.localFocalPoint);
        },
        onScaleEnd: (ScaleEndDetails details) {
          _gesturing = false;
          _startFling(details);
        },
        onScaleUpdate: (ScaleUpdateDetails details) {
          setState(() {
            // details.scale is measured from the start of the gesture, so the new
            // zoom is the zoom it started at times that number: the map follows
            // the fingers one for one instead of accelerating away from them
            final double newScale = (_gestureScale * details.scale)
                .clamp(view.minScale, MapViewport.maxScale);
            final Offset focal = details.localFocalPoint;
            view.scale = newScale;
            view.x = focal.dx - _gestureAnchorWorld.dx * newScale;
            view.y = focal.dy - _gestureAnchorWorld.dy * newScale;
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
              highlightedArmy: widget.highlightedArmy,
              marchTarget: widget.marchTarget,
              constructionProvince: widget.constructionProvince,
              seaFleets: widget.seaFleets,
              seas: SeaZoneShapes.loaded,
              selectedSea: widget.selectedSea,
              gesturing: _gesturing,
              highlightedFleet: widget.highlightedFleet,
              pathOf: _paths.pathOf,
              backdropCache: _backdrop,
              devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0,
              isLand: (Offset world) => _hitter.pick(world.dx, world.dy, 0) >= 0,
              mapMode: widget.mapMode,
              supplyTiers: widget.supplyTiers,
              populationTiers: widget.populationTiers,
              outlines: _outlines,
              labels: _labels,
              style: _style,
            ),
          ),
        ),
      );
    });
  }
}
