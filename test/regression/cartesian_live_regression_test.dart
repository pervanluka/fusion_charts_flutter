import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';

import 'cartesian_test_helpers.dart';

const _tenSeconds = Duration(seconds: 10);
const _untilInteraction = LiveViewportMode.autoScrollUntilInteraction(
  visibleDuration: _tenSeconds,
);

/// Lets the live controller deliver its coalesced frame updates.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Adds one point per second for the seconds [from] up to [to] (exclusive).
void _stream(
  FusionLiveChartController live,
  int from,
  int to, {
  double y = 50,
  double epoch = 0,
}) {
  for (var i = from; i < to; i++) {
    live.addPoint('a', FusionDataPoint(epoch + i * 1000, y));
  }
}

void main() {
  late FusionLiveChartController live;

  setUp(() => live = FusionLiveChartController());

  /// Unmounts the chart before the controller goes away.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox());
    live.dispose();
  }

  Widget lineChart(LiveViewportMode mode, {FusionChartConfiguration? config}) =>
      app(
        FusionLineChart(
          liveController: live,
          liveViewportMode: mode,
          config: config,
          series: [line([])],
        ),
      );

  testWidgets('viewport applies to data streamed before mounting', (
    tester,
  ) async {
    _stream(live, 0, 50);
    await tester.pumpWidget(
      lineChart(
        const LiveViewportMode.autoScroll(visibleDuration: _tenSeconds),
      ),
    );
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 39000);
    expect(coords.dataXMax, 49000);
  });

  testWidgets('viewport survives a parent rebuild', (tester) async {
    const mode = LiveViewportMode.autoScroll(visibleDuration: _tenSeconds);
    _stream(live, 0, 50);
    await tester.pumpWidget(lineChart(mode));
    await tester.pumpWidget(lineChart(mode));
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 39000);
  });

  testWidgets('a live controller can be added later', (tester) async {
    _stream(live, 0, 50);
    await tester.pumpWidget(
      app(
        FusionLineChart(
          series: [
            line([1, 2]),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      lineChart(
        const LiveViewportMode.autoScroll(visibleDuration: _tenSeconds),
      ),
    );
    _stream(live, 50, 60);
    await _settle(tester);
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 49000);
    expect(coords.dataXMax, 59000);
  });

  testWidgets('removing the live controller shows the static data', (
    tester,
  ) async {
    _stream(live, 0, 50);
    await tester.pumpWidget(lineChart(_untilInteraction));
    await tester.pumpWidget(
      app(
        FusionLineChart(
          series: [
            line([1, 2, 3]),
          ],
        ),
      ),
    );
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 0);
    expect(coords.dataXMax, 2);
  });

  testWidgets('Y axis follows the streamed values', (tester) async {
    _stream(live, 0, 5, y: 10);
    await tester.pumpWidget(lineChart(_untilInteraction));
    _stream(live, 5, 10, y: 500);
    await _settle(tester);
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataYMax, greaterThanOrEqualTo(500));
  });

  testWidgets('point viewport counts points per series', (tester) async {
    for (var i = 0; i < 40; i++) {
      live
        ..addPoint('a', FusionDataPoint(i.toDouble(), 50))
        ..addPoint('b', FusionDataPoint(i.toDouble(), 40));
    }
    await tester.pumpWidget(
      app(
        FusionLineChart(
          liveController: live,
          liveViewportMode: const LiveViewportMode.autoScrollPoints(
            visiblePoints: 10,
          ),
          series: [
            line([]),
            line([], name: 'b'),
          ],
        ),
      ),
    );
    final coords = linePainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 30);
    expect(coords.dataXMax, 39);
  });

  testWidgets('pausing holds the view and resuming scrolls again', (
    tester,
  ) async {
    _stream(live, 0, 50);
    await tester.pumpWidget(
      lineChart(
        const LiveViewportMode.autoScroll(visibleDuration: _tenSeconds),
      ),
    );
    live.pause();
    _stream(live, 50, 60);
    await _settle(tester);
    final paused = linePainter(tester).coordSystem;
    live.resume();
    await _settle(tester);
    final resumed = linePainter(tester).coordSystem;
    await finish(tester);

    expect(paused.dataXMax, 49000);
    expect(resumed.dataXMax, 59000);
  });

  testWidgets('zooming stops auto-scroll at current data until resume', (
    tester,
  ) async {
    const epoch = 1.7e12;
    await tester.pumpWidget(
      lineChart(
        _untilInteraction,
        config: const FusionChartConfiguration(
          enableZoom: true,
          zoomBehavior: FusionZoomConfiguration(
            animateZoom: false,
            requireModifierForWheelZoom: false,
          ),
        ),
      ),
    );
    _stream(live, 0, 50, epoch: epoch);
    await _settle(tester);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: globalOf(tester, FusionLineChart, const Offset(200, 120)),
        scrollDelta: const Offset(0, -100),
      ),
    );
    await tester.pump();
    final zoomed = linePainter(tester).coordSystem;
    _stream(live, 50, 60, epoch: epoch);
    await _settle(tester);
    final held = linePainter(tester).coordSystem;
    live
      ..pause()
      ..resume();
    await _settle(tester);
    final resumed = linePainter(tester).coordSystem;
    await finish(tester);

    expect(zoomed.dataXMin, greaterThan(epoch + 39000));
    expect(zoomed.dataXMax, lessThan(epoch + 49000));
    expect(held.dataXMax, zoomed.dataXMax);
    expect(resumed.dataXMax, epoch + 59000);
  });

  testWidgets('panning a live chart stays within the current data', (
    tester,
  ) async {
    await tester.pumpWidget(
      lineChart(
        _untilInteraction,
        config: const FusionChartConfiguration(enablePanning: true),
      ),
    );
    _stream(live, 0, 50);
    await _settle(tester);
    final gesture = await tester.startGesture(
      globalOf(tester, FusionLineChart, const Offset(200, 120)),
    );
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
    }
    final panned = linePainter(tester).coordSystem;
    await gesture.up();
    await finish(tester);

    expect(panned.dataXRange, closeTo(10000, 0.01));
    expect(panned.dataXMin, inExclusiveRange(30000, 39000));
  });

  testWidgets('duration viewport shows the latest bars', (tester) async {
    _stream(live, 0, 50, epoch: 1.7e12);
    await tester.pumpWidget(
      app(
        FusionBarChart(
          liveController: live,
          liveViewportMode: const LiveViewportMode.autoScroll(
            visibleDuration: _tenSeconds,
          ),
          series: [bar([])],
        ),
      ),
    );
    final coords = barPainter(tester).coordSystem;
    await finish(tester);

    expect(coords.dataXMin, 38.5);
    expect(coords.dataXMax, 49.5);
  });

  testWidgets('streamed bars have a tooltip', (tester) async {
    await tester.pumpWidget(
      app(FusionBarChart(liveController: live, series: [bar([])])),
    );
    _stream(live, 0, 3);
    await _settle(tester);
    final gesture = await tester.startGesture(
      globalOf(
        tester,
        FusionBarChart,
        barPainter(
          tester,
        ).coordSystem.dataToScreen(const FusionDataPoint(2, 20)),
      ),
    );
    await tester.pump();
    final tooltip = barPainter(tester).tooltipData;
    await gesture.up();
    await finish(tester);

    expect(tooltip?.point.x, 2000);
  });
}
