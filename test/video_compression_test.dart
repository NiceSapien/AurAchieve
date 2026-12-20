import 'package:flutter_compress/flutter_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:AurAchieve/api_service.dart';
import 'package:AurAchieve/utils/video_compression.dart';

void main() {
  group('AppConfig defaults', () {
    test('uses latest credentials from api.aurachieve.com', () {
      AppConfig.resetToDefault();
      expect(AppConfig.baseUrl, 'https://api.aurachieve.com');
      expect(
        AppConfig.defaultAppwriteEndpoint,
        'https://sgp.cloud.appwrite.io/v1',
      );
      expect(AppConfig.defaultAppwriteProjectId, '6b1f90e2001ab6647686');
      expect(AppConfig.defaultMemoryLanesBucketId, '69538a24001337545e6b');
      expect(AppConfig.defaultProfileBucketId, '69538a24001337545e6b');
    });
  });

  group('formatFileSize', () {
    test('formats bytes, KB, and MB cleanly', () {
      expect(formatFileSize(500), '500 B');
      expect(formatFileSize(1500), '1.5 KB');
      expect(formatFileSize(50 * 1000 * 1000), '50.0 MB');
      expect(formatFileSize(84200000), '84.2 MB');
    });
  });

  group('buildCompressionPlan', () {
    test('preserves resolution with high quality HEVC for short 1080p60 clip', () {
      const info = VideoInfo(
        path: '/tmp/clip.mp4',
        width: 1920,
        height: 1080,
        durationMs: 30000,
        sizeBytes: 90 * 1000 * 1000,
        bitrateKbps: 24000,
        frameRate: 60,
      );

      final plan = buildCompressionPlan(info);
      expect(plan, isNotEmpty);
      expect(plan.first.preservesResolution, isTrue);
      expect(plan.first.config.codec, VideoCodec.h265);
      expect(plan.first.config.maxWidth, isNull);
      expect(plan.first.config.maxHeight, isNull);
      expect(plan.first.config.container, VideoContainer.mp4);
    });

    test('downscales 1-minute 4K60 clip to 1080p HEVC when 4K bpp is too low', () {
      const info = VideoInfo(
        path: '/tmp/4k.mp4',
        width: 3840,
        height: 2160,
        durationMs: 60000,
        sizeBytes: 350 * 1000 * 1000,
        bitrateKbps: 46000,
        frameRate: 60,
      );

      final plan = buildCompressionPlan(info, isIos: true);
      expect(plan, isNotEmpty);
      expect(plan.first.preservesResolution, isFalse);
      expect(plan.first.targetWidth, 1920);
      expect(plan.first.targetHeight, 1072);
      expect(plan.first.config.frameRate, 30.0);
    });

    test('handles portrait videos using short-side bounds', () {
      const info = VideoInfo(
        path: '/tmp/portrait.mp4',
        width: 2160,
        height: 3840,
        durationMs: 60000,
        sizeBytes: 300 * 1000 * 1000,
        bitrateKbps: 40000,
        frameRate: 60,
      );

      final plan = buildCompressionPlan(info, isIos: true);
      expect(plan, isNotEmpty);
      expect(plan.first.targetWidth, 1072);
      expect(plan.first.targetHeight, 1920);
    });

    test('falls back to 480p for 10-minute 1080p30 video', () {
      const info = VideoInfo(
        path: '/tmp/long.mp4',
        width: 1920,
        height: 1080,
        durationMs: 600000,
        sizeBytes: 500 * 1000 * 1000,
        bitrateKbps: 6600,
        frameRate: 30,
      );

      final plan = buildCompressionPlan(info);
      expect(plan, isNotEmpty);
      expect(plan.first.targetWidth, lessThanOrEqualTo(854));
      expect(plan.first.targetHeight, lessThanOrEqualTo(480));
    });

    test('returns empty plan when video is way too long to compress acceptably', () {
      const info = VideoInfo(
        path: '/tmp/movie.mp4',
        width: 1920,
        height: 1080,
        durationMs: 45 * 60 * 1000,
        sizeBytes: 2500 * 1000 * 1000,
        bitrateKbps: 7400,
        frameRate: 30,
      );

      final plan = buildCompressionPlan(info);
      expect(plan, isEmpty);
    });

    test('returns empty plan for invalid duration', () {
      const info = VideoInfo(
        path: '/tmp/bad.mp4',
        width: 1920,
        height: 1080,
        durationMs: 0,
        sizeBytes: 80 * 1000 * 1000,
        bitrateKbps: 0,
      );

      expect(buildCompressionPlan(info), isEmpty);
    });
  });
}
