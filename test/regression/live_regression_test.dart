import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fusion_charts_flutter/fusion_charts_flutter.dart';

FusionDataPoint _p(num x, [num y = 1]) =>
    FusionDataPoint(x.toDouble(), y.toDouble());

List<FusionDataPoint> _range(int from, int to, [int step = 1]) => [
  for (var i = from; i < to; i++) _p(i * step),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Batches above the rate threshold log a warning per point
  final originalDebugPrint = debugPrint;
  setUp(() => debugPrint = (_, {wrapWidth}) {});
  tearDown(() => debugPrint = originalDebugPrint);

  FusionLiveChartController create({
    RetentionPolicy retention = const RetentionPolicy.unlimited(),
    OutOfOrderBehavior outOfOrder = OutOfOrderBehavior.accept,
    DuplicateTimestampBehavior duplicates = DuplicateTimestampBehavior.replace,
  }) {
    final controller = FusionLiveChartController(
      retentionPolicy: retention,
      outOfOrderBehavior: outOfOrder,
      duplicateTimestampBehavior: duplicates,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  Iterable<double> xs(FusionLiveChartController c) =>
      c.getPoints('s').map((p) => p.x);

  group('buffer size', () {
    test('raising rollingCount at runtime keeps more points', () {
      final c = create(retention: const RetentionPolicy.rollingCount(10));
      c.addPoints('s', _range(0, 10));
      c.retentionPolicy = const RetentionPolicy.rollingCount(100);
      c.addPoints('s', _range(10, 200));

      expect(xs(c), _range(100, 200).map((p) => p.x));
    });

    test('rollingDuration keeps the whole window at high frequency', () {
      final c = create(
        retention: const RetentionPolicy.rollingDuration(Duration(minutes: 5)),
      );
      c.addPoints('s', _range(0, 15000, 10));

      expect(c.getPointCount('s'), 15000);
    });

    test('unlimited stops at its documented limit and reports evictions', () {
      final c = create();
      c.addPoints('s', _range(0, 100010));

      expect(c.getPointCount('s'), 100000);
      expect(c.getPointsEvicted('s'), 10);
      expect(c.getLatestPoint('s')!.x, 100009);
    });

    test('a list from getPoints stays connected while the buffer grows', () {
      final c = create()..addPoint('s', _p(0));
      final view = c.getPoints('s');
      c.addPoints('s', _range(1, 1000));

      expect(view.length, 1000);
      expect(view.last.x, 999);
    });
  });

  group('evictions', () {
    test('onViewedDataEvicted fires for rollingCount while paused', () {
      final c = create(retention: const RetentionPolicy.rollingCount(5));
      var evicted = 0;
      c.onViewedDataEvicted = (_, count) => evicted += count;
      c.addPoints('s', _range(0, 6));
      c.pause();
      c.addPoints('s', _range(6, 9));

      expect(evicted, 3);
      expect(c.getPointsEvicted('s'), 4);
    });

    test('getPointsEvicted counts points dropped by duration', () {
      final c = create(
        retention: const RetentionPolicy.rollingDuration(
          Duration(milliseconds: 5),
        ),
      );
      c.addPoints('s', _range(0, 20));

      expect(c.getPointCount('s'), 6);
      expect(c.getPointsEvicted('s'), 14);
    });
  });

  group('downsampled retention', () {
    for (final method in DownsampleMethod.values) {
      test('streamed points are reduced with ${method.name}', () {
        final c = create(
          retention: RetentionPolicy.downsampled(
            recentDuration: const Duration(seconds: 10),
            archiveResolution: const Duration(seconds: 10),
            downsampleMethod: method,
          ),
        );
        c.addPoints('s', _range(0, 10000, 100)); // 10 Hz for 1000 s

        // 101 recent + at most 100 waiting + about 2 per archived 10 s
        expect(c.getPointCount('s'), inInclusiveRange(150, 401));
        expect(xs(c), List.of(xs(c))..sort());
      });
    }

    test('maxArchivePoints limits the downsampled history', () {
      final c = create(
        retention: const RetentionPolicy.downsampled(
          recentDuration: Duration(seconds: 1),
          archiveResolution: Duration(seconds: 1),
          maxArchivePoints: 5,
        ),
      );
      c.addPoints('s', _range(0, 1000, 100));

      // 11 recent + 5 archived + fewer than 11 waiting
      expect(c.getPointCount('s'), lessThanOrEqualTo(27));
      expect(c.getOldestPoint('s')!.x, greaterThan(90000));
    });

    for (final resolution in [
      Duration.zero,
      const Duration(microseconds: 500),
    ]) {
      test('archiveResolution of $resolution does not throw', () {
        final c = create(
          retention: RetentionPolicy.downsampled(
            recentDuration: Duration.zero,
            archiveResolution: resolution,
          ),
        );
        c.addPoints('s', _range(0, 10));
        c.retentionPolicy = RetentionPolicy.downsampled(
          recentDuration: Duration.zero,
          archiveResolution: resolution,
          recentMaxPoints: 1,
        );

        expect(xs(c), _range(0, 10).map((p) => p.x));
      });
    }

    test('setInitialData replaces archived history', () {
      final c = create(
        retention: const RetentionPolicy.downsampled(
          recentDuration: Duration(seconds: 1),
          archiveResolution: Duration(seconds: 1),
        ),
      );
      c.addPoints('s', [_p(0), _p(5000), _p(10000)]);
      c.setInitialData('s', [_p(100), _p(200)]);

      expect(xs(c), [100, 200]);
    });
  });

  group('late and duplicate points', () {
    test('autoSort inserts late points in order', () {
      final c = create(outOfOrder: OutOfOrderBehavior.autoSort);
      c.addPoints('s', [_p(5), _p(9), _p(7), _p(1), _p(10), _p(6)]);

      expect(xs(c), [1, 5, 6, 7, 9, 10]);
    });

    test('autoSort applies duplicate handling to late points', () {
      final c = create(outOfOrder: OutOfOrderBehavior.autoSort);
      c.addPoints('s', [_p(1, 10), _p(2, 20), _p(1, 99)]);

      expect(c.getPoints('s').map((p) => (p.x, p.y)), [(1, 99), (2, 20)]);
    });

    test('autoSort keeps archived history sorted', () {
      final c = create(
        outOfOrder: OutOfOrderBehavior.autoSort,
        retention: const RetentionPolicy.downsampled(
          recentDuration: Duration(seconds: 1),
          archiveResolution: Duration(seconds: 1),
        ),
      );
      c.addPoints('s', [_p(0), _p(2000), _p(4000), _p(6000), _p(1000)]);

      expect(xs(c), [0, 1000, 2000, 4000, 6000]);
    });

    test('a late point is neither the latest nor the range end', () {
      final c = create()..addPoints('s', [_p(50), _p(100), _p(10)]);

      expect(c.getLatestPoint('s')!.x, 100);
      expect(c.getOldestPoint('s')!.x, 10);
      expect(c.getDataRange('s'), (10.0, 100.0));
    });

    test('average weighs every sample at a timestamp equally', () {
      final c = create(duplicates: DuplicateTimestampBehavior.average);
      c.addPoints('s', [_p(1, 10), _p(1, 20), _p(1, 60), _p(2, 5)]);

      expect(c.getPoints('s').map((p) => p.y), [30, 5]);
    });
  });

  group('lifecycle', () {
    test('binding is released when cancelOnError ends the stream', () async {
      final c = create();
      final source = StreamController<int>();
      addTearDown(source.close);
      Object? reported;
      c.bindStream<int>(
        's',
        source.stream,
        mapper: _p,
        onError: (error, _) => reported = error,
        cancelOnError: true,
      );
      source.addError('failure');
      await Future<void>.delayed(Duration.zero);

      expect(reported, 'failure');
      expect(c.hasStreamBinding('s'), isFalse);
    });

    test('pause and resume after dispose are ignored', () {
      final c = FusionLiveChartController();
      c.pause();
      c.dispose();

      expect(c.resume, returnsNormally);
      expect(c.pause, returnsNormally);
    });

    test('getIngestRate only counts the requested window', () async {
      final c = create()..addPoints('s', _range(0, 50));
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(
        c.getIngestRate('s', window: const Duration(milliseconds: 100)),
        0,
      );
      expect(c.getIngestRate('s'), greaterThan(0));
    });
  });
}
