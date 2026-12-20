import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_compress/flutter_compress.dart';

/// Maximum allowed video size in bytes (50 MB).
const int kMaxVideoSizeBytes = 50 * 1000 * 1000;

/// Leave a small buffer below 50 MB for Appwrite AES encryption overhead (IV + padding).
const int kMaxUploadVideoSizeBytes = kMaxVideoSizeBytes - 1024;

/// Target budget in bytes for compression so hardware encoders have headroom
/// to land comfortably under 50 MB even with slight VBR overshoot.
const int kTargetCompressedSizeBytes = 46 * 1000 * 1000;

/// Minimum acceptable video bitrate (bits per second) below which footage
/// becomes unwatchably blocky even at 480p HEVC.
const int kMinAcceptableVideoBps = 200 * 1000;

/// Human-readable file size formatter (decimal MB/KB to match the 50 MB cap).
String formatFileSize(int bytes) {
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000 * 1000) {
    return '${(bytes / 1000).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
}

/// A single candidate compression attempt ordered from best quality / original
/// resolution down to minimum acceptable quality.
class VideoCompressionStep {
  const VideoCompressionStep({
    required this.label,
    required this.config,
    required this.preservesResolution,
    required this.targetWidth,
    required this.targetHeight,
    required this.estimatedBpp,
  });

  final String label;
  final VideoCompressConfig config;
  final bool preservesResolution;
  final int targetWidth;
  final int targetHeight;
  final double estimatedBpp;
}

/// Status of a completed compression workflow.
enum VideoCompressionStatus {
  success,
  tooBigToCompress,
  cancelled,
  failed,
}

/// Result returned by [VideoCompressionService.compressToFit].
class VideoCompressionOutcome {
  const VideoCompressionOutcome({
    required this.status,
    this.file,
    this.result,
    this.usedStep,
    this.errorMessage,
  });

  final VideoCompressionStatus status;
  final File? file;
  final VideoCompressResult? result;
  final VideoCompressionStep? usedStep;
  final String? errorMessage;

  bool get isSuccess => status == VideoCompressionStatus.success;
}

/// Builds an ordered ladder of compression attempts that tries:
/// 1. Original resolution with visually lossless HEVC (H.265, auto-fallback H.264)
/// 2. Original resolution with balanced/acceptable HEVC quality
/// 3. Downscaled 1080p -> 720p -> 480p with acceptable HEVC quality
///
/// Returns an empty list if the video is so long/large that getting it under
/// 50 MB would drop below acceptable visual quality even at 480p.
List<VideoCompressionStep> buildCompressionPlan(
  VideoInfo info, {
  int targetBudgetBytes = kTargetCompressedSizeBytes,
  bool isIos = false,
}) {
  if (info.durationMs <= 0) return const [];

  final durationSec = info.durationMs / 1000.0;
  final srcW = info.width > 0 ? info.width : 1280;
  final srcH = info.height > 0 ? info.height : 720;
  final srcShortSide = math.min(srcW, srcH);
  final isLandscape = srcW >= srcH;
  final rawFps = info.frameRate ?? 30.0;
  final srcFps = rawFps.isFinite && rawFps > 0 ? rawFps.clamp(10.0, 120.0) : 30.0;
  final srcBitrateBps =
      info.bitrateKbps > 0 ? info.bitrateKbps * 1000 : (info.sizeBytes * 8 / durationSec).round();

  int computeVideoBps(int audioKbps) {
    final totalBudgetBps = (targetBudgetBytes * 8) / durationSec;
    // Account for container/muxer overhead (~4%).
    final netBps = (totalBudgetBps * 0.96) - (audioKbps * 1000);
    final capped = srcBitrateBps > 0
        ? math.min(netBps, srcBitrateBps * 0.92)
        : netBps;
    return capped.round();
  }

  double computeBpp(int videoBps, int w, int h, double fps) {
    final denom = w * h * fps;
    if (denom <= 0) return 0;
    return videoBps / denom;
  }

  (int, int) scaledDims(int maxShort, int maxLong) {
    final maxW = isLandscape ? maxLong : maxShort;
    final maxH = isLandscape ? maxShort : maxLong;
    double w = srcW.toDouble();
    double h = srcH.toDouble();
    if (w > maxW) {
      final s = maxW / w;
      w *= s;
      h *= s;
    }
    if (h > maxH) {
      final s = maxH / h;
      w *= s;
      h *= s;
    }
    final alignedW = math.max(16, (w.toInt() ~/ 16) * 16);
    final alignedH = math.max(16, (h.toInt() ~/ 16) * 16);
    return (alignedW, alignedH);
  }

  final steps = <VideoCompressionStep>[];

  // 1. Original resolution, high (near-lossless) quality HEVC.
  final highAudioKbps = 128;
  final highVideoBps = computeVideoBps(highAudioKbps);
  final highBpp = computeBpp(highVideoBps, srcW, srcH, srcFps);
  if (highVideoBps >= 350 * 1000 && highBpp >= 0.055) {
    steps.add(
      VideoCompressionStep(
        label: 'Original resolution • High quality (HEVC)',
        preservesResolution: true,
        targetWidth: srcW,
        targetHeight: srcH,
        estimatedBpp: highBpp,
        config: VideoCompressConfig(
          codec: VideoCodec.h265,
          videoBitrateKbps: math.max(350, highVideoBps ~/ 1000),
          audioBitrateKbps: highAudioKbps,
          keepOriginalIfLarger: false,
          container: VideoContainer.mp4,
          alignment: DimensionAlignment.auto16,
        ),
      ),
    );
  }

  // 2. Original resolution, balanced/acceptable quality HEVC.
  final balAudioKbps = 96;
  final balVideoBps = computeVideoBps(balAudioKbps);
  final balBpp = computeBpp(balVideoBps, srcW, srcH, srcFps);
  if (balVideoBps >= 250 * 1000 &&
      balBpp >= 0.032 &&
      (steps.isEmpty || balVideoBps < (steps.last.config.videoBitrateKbps! * 1000 * 0.90))) {
    steps.add(
      VideoCompressionStep(
        label: 'Original resolution • Acceptable quality (HEVC)',
        preservesResolution: true,
        targetWidth: srcW,
        targetHeight: srcH,
        estimatedBpp: balBpp,
        config: VideoCompressConfig(
          codec: VideoCodec.h265,
          videoBitrateKbps: math.max(250, balVideoBps ~/ 1000),
          audioBitrateKbps: balAudioKbps,
          keepOriginalIfLarger: false,
          container: VideoContainer.mp4,
          alignment: DimensionAlignment.auto16,
        ),
      ),
    );
  }

  // 3. Downscale ladder (1080p -> 720p -> 480p), only including resolutions
  // strictly smaller than the source.
  final downscaleTiers = <({int shortSide, int longSide, int audioKbps, double minBpp, int minBps, String name})>[
    (
      shortSide: 1080,
      longSide: 1920,
      audioKbps: 96,
      minBpp: 0.030,
      minBps: 250 * 1000,
      name: '1080p',
    ),
    (
      shortSide: 720,
      longSide: 1280,
      audioKbps: 96,
      minBpp: 0.030,
      minBps: 250 * 1000,
      name: '720p',
    ),
    (
      shortSide: 480,
      longSide: 854,
      audioKbps: 64,
      minBpp: 0.028,
      minBps: kMinAcceptableVideoBps,
      name: '480p',
    ),
  ];

  for (final tier in downscaleTiers) {
    if (srcShortSide <= tier.shortSide) continue;
    final (w, h) = scaledDims(tier.shortSide, tier.longSide);
    final videoBps = computeVideoBps(tier.audioKbps);
    // Only iOS supports frame-rate decimation inside flutter_compress.
    final effectiveFps = isIos ? math.min(srcFps, 30.0) : srcFps;
    final bpp = computeBpp(videoBps, w, h, effectiveFps);
    if (videoBps >= tier.minBps && bpp >= tier.minBpp) {
      final maxW = isLandscape ? tier.longSide : tier.shortSide;
      final maxH = isLandscape ? tier.shortSide : tier.longSide;
      steps.add(
        VideoCompressionStep(
          label: '${tier.name} • Acceptable quality (HEVC)',
          preservesResolution: false,
          targetWidth: w,
          targetHeight: h,
          estimatedBpp: bpp,
          config: VideoCompressConfig(
            codec: VideoCodec.h265,
            videoBitrateKbps: math.max(tier.minBps ~/ 1000, videoBps ~/ 1000),
            audioBitrateKbps: tier.audioKbps,
            maxWidth: maxW,
            maxHeight: maxH,
            frameRate: isIos && srcFps > 30.0 ? 30.0 : null,
            keepOriginalIfLarger: false,
            container: VideoContainer.mp4,
            alignment: DimensionAlignment.auto16,
          ),
        ),
      );
    }
  }

  return steps;
}

class VideoCompressionService {
  VideoCompressionService._();
  static final VideoCompressionService instance = VideoCompressionService._();

  final FlutterCompress _compressor = FlutterCompress.instance;

  Future<bool> isSupported() async {
    try {
      return await _compressor.isSupported();
    } catch (_) {
      return false;
    }
  }

  Future<VideoInfo> getVideoInfo(String path) => _compressor.getVideoInfo(path);

  /// Attempts to compress [sourcePath] to under 50 MB using the most efficient
  /// format (HEVC with automatic H.264 fallback) while trying to preserve
  /// original resolution and quality first.
  Future<VideoCompressionOutcome> compressToFit(
    String sourcePath, {
    required VideoInfo info,
    required CancellationToken cancellationToken,
    void Function(String statusLabel, double overallProgress, int attempt, int totalAttempts)?
        onProgress,
  }) async {
    final isIos = !kIsWeb && Platform.isIOS;
    var plan = buildCompressionPlan(info, isIos: isIos);
    if (plan.isEmpty) {
      return const VideoCompressionOutcome(
        status: VideoCompressionStatus.tooBigToCompress,
      );
    }

    // Track if a previous step slightly overshot the 50 MB cap so we can tighten
    // the bitrate budget proportionally on the next step.
    double bitrateScale = 1.0;

    for (var i = 0; i < plan.length; i++) {
      if (cancellationToken.isCancelled) {
        return const VideoCompressionOutcome(
          status: VideoCompressionStatus.cancelled,
        );
      }

      final baseStep = plan[i];
      final baseKbps = baseStep.config.videoBitrateKbps ?? 1000;
      final adjustedKbps = (baseKbps * bitrateScale).round();

      if (adjustedKbps < kMinAcceptableVideoBps ~/ 1000) {
        // Cannot lower bitrate any further while keeping acceptable quality.
        continue;
      }

      final step = VideoCompressionStep(
        label: baseStep.label,
        preservesResolution: baseStep.preservesResolution,
        targetWidth: baseStep.targetWidth,
        targetHeight: baseStep.targetHeight,
        estimatedBpp: baseStep.estimatedBpp * bitrateScale,
        config: VideoCompressConfig(
          codec: baseStep.config.codec,
          videoBitrateKbps: adjustedKbps,
          audioBitrateKbps: baseStep.config.audioBitrateKbps,
          maxWidth: baseStep.config.maxWidth,
          maxHeight: baseStep.config.maxHeight,
          frameRate: baseStep.config.frameRate,
          keepOriginalIfLarger: false,
          container: VideoContainer.mp4,
          alignment: DimensionAlignment.auto16,
        ),
      );

      onProgress?.call(step.label, 0.0, i + 1, plan.length);

      try {
        final result = await _compressor.compress(
          sourcePath,
          step.config,
          cancellationToken: cancellationToken,
          onProgress: (p) {
            onProgress?.call(
              step.label,
              p.progress.clamp(0.0, 1.0),
              i + 1,
              plan.length,
            );
          },
        );

        final outputFile = File(result.outputPath);
        final actualSize = await outputFile.length();

        if (actualSize <= kMaxUploadVideoSizeBytes) {
          return VideoCompressionOutcome(
            status: VideoCompressionStatus.success,
            file: outputFile,
            result: result,
            usedStep: step,
          );
        }

        // Overshot 50 MB — remove oversized output and tighten next attempt.
        try {
          await outputFile.delete();
        } catch (_) {}

        final overshootRatio = kTargetCompressedSizeBytes / actualSize;
        bitrateScale = math.min(bitrateScale, overshootRatio * 0.90);
      } on CompressCancelled {
        return const VideoCompressionOutcome(
          status: VideoCompressionStatus.cancelled,
        );
      } catch (e) {
        if (cancellationToken.isCancelled) {
          return const VideoCompressionOutcome(
            status: VideoCompressionStatus.cancelled,
          );
        }
        debugPrint('Compression step "${step.label}" failed: $e');
        if (i == plan.length - 1) {
          return VideoCompressionOutcome(
            status: VideoCompressionStatus.failed,
            errorMessage: e.toString(),
          );
        }
      }
    }

    return const VideoCompressionOutcome(
      status: VideoCompressionStatus.tooBigToCompress,
    );
  }
}
