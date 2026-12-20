import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_compress/flutter_compress.dart';
import 'package:video_player/video_player.dart';

import '../utils/video_compression.dart';

/// Shows the "Your video is too big." confirmation dialog and, if the user
/// chooses Compress, runs on-the-spot compression with live progress and a
/// playable preview of the compressed video.
///
/// Returns the compressed [File] if the user taps "Add to Memory", or `null`
/// if cancelled, rejected, or impossible to compress under 50 MB.
Future<File?> showVideoTooBigAndCompressFlow(
  BuildContext context,
  File sourceFile, {
  required int originalSizeBytes,
}) async {
  final shouldCompress = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        icon: Icon(
          Icons.video_file_outlined,
          color: colorScheme.primary,
          size: 32,
        ),
        title: const Text('Your video is too big.'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'AurAchieve has a video size limit of 50MB and your video exceeds it. '
              'Don’t worry though, we can compress it to get it under 50MB.',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Selected video: ${formatFileSize(originalSizeBytes)}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Compress'),
          ),
        ],
      );
    },
  );

  if (shouldCompress != true || !context.mounted) {
    return null;
  }

  return showDialog<File>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _VideoCompressionDialog(
      sourceFile: sourceFile,
      originalSizeBytes: originalSizeBytes,
    ),
  );
}

enum _DialogPhase {
  analyzing,
  compressing,
  preview,
  tooBig,
  failed,
}

class _VideoCompressionDialog extends StatefulWidget {
  const _VideoCompressionDialog({
    required this.sourceFile,
    required this.originalSizeBytes,
  });

  final File sourceFile;
  final int originalSizeBytes;

  @override
  State<_VideoCompressionDialog> createState() =>
      _VideoCompressionDialogState();
}

class _VideoCompressionDialogState extends State<_VideoCompressionDialog> {
  final CancellationToken _cancellationToken = CancellationToken();
  _DialogPhase _phase = _DialogPhase.analyzing;

  double _progress = 0.0;
  String _statusLabel = 'Checking your video...';
  int _attempt = 0;
  int _totalAttempts = 0;

  File? _compressedFile;
  VideoCompressResult? _compressResult;
  VideoCompressionStep? _usedStep;
  String? _errorMessage;

  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _previewAccepted = false;

  @override
  void initState() {
    super.initState();
    _startCompression();
  }

  Future<void> _startCompression() async {
    final service = VideoCompressionService.instance;

    try {
      final supported = await service.isSupported();
      if (!supported) {
        if (!mounted) return;
        setState(() {
          _phase = _DialogPhase.failed;
          _errorMessage =
              'Video compression is not supported on this device/platform.';
        });
        return;
      }

      final info = await service.getVideoInfo(widget.sourceFile.path);
      if (!mounted || _cancellationToken.isCancelled) return;

      final outcome = await service.compressToFit(
        widget.sourceFile.path,
        info: info,
        cancellationToken: _cancellationToken,
        onProgress: (label, progress, attempt, totalAttempts) {
          if (!mounted) return;
          setState(() {
            _phase = _DialogPhase.compressing;
            _statusLabel = label;
            _progress = progress;
            _attempt = attempt;
            _totalAttempts = totalAttempts;
          });
        },
      );

      if (!mounted) {
        if (outcome.file != null) {
          _safeDelete(outcome.file!);
        }
        return;
      }

      switch (outcome.status) {
        case VideoCompressionStatus.success:
          _compressedFile = outcome.file;
          _compressResult = outcome.result;
          _usedStep = outcome.usedStep;
          await _initPreview(outcome.file!);
          if (!mounted) return;
          setState(() => _phase = _DialogPhase.preview);
          break;
        case VideoCompressionStatus.tooBigToCompress:
          setState(() => _phase = _DialogPhase.tooBig);
          break;
        case VideoCompressionStatus.cancelled:
          Navigator.of(context).pop(null);
          break;
        case VideoCompressionStatus.failed:
          setState(() {
            _phase = _DialogPhase.failed;
            _errorMessage =
                outcome.errorMessage ?? 'Could not compress this video.';
          });
          break;
      }
    } catch (e) {
      if (!mounted) return;
      if (_cancellationToken.isCancelled) {
        Navigator.of(context).pop(null);
        return;
      }
      setState(() {
        _phase = _DialogPhase.failed;
        _errorMessage = 'Could not analyze or compress this video: $e';
      });
    }
  }

  Future<void> _initPreview(File file) async {
    try {
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      final aspect = controller.value.aspectRatio > 0
          ? controller.value.aspectRatio
          : 16 / 9;
      final chewie = ChewieController(
        videoPlayerController: controller,
        autoPlay: false,
        looping: false,
        aspectRatio: aspect,
      );
      if (!mounted) {
        chewie.dispose();
        controller.dispose();
        return;
      }
      _videoController = controller;
      _chewieController = chewie;
    } catch (e) {
      debugPrint('Failed to initialize compressed video preview: $e');
    }
  }

  Future<void> _cancelCompression() async {
    await _cancellationToken.cancel();
    if (mounted) {
      Navigator.of(context).pop(null);
    }
  }

  void _discardAndClose() {
    if (_compressedFile != null) {
      _safeDelete(_compressedFile!);
      _compressedFile = null;
    }
    Navigator.of(context).pop(null);
  }

  void _acceptAndClose() {
    _previewAccepted = true;
    Navigator.of(context).pop(_compressedFile);
  }

  void _safeDelete(File file) {
    try {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_phase == _DialogPhase.analyzing ||
        _phase == _DialogPhase.compressing) {
      _cancellationToken.cancel();
    }
    _chewieController?.dispose();
    _videoController?.dispose();
    if (!_previewAccepted && _compressedFile != null) {
      _safeDelete(_compressedFile!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    switch (_phase) {
      case _DialogPhase.analyzing:
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Preparing compression'),
            content: Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'Analyzing your video to find the highest quality way to fit under 50MB...',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: _cancelCompression,
                child: const Text('Cancel'),
              ),
            ],
          ),
        );

      case _DialogPhase.compressing:
        final percent = (_progress * 100).round().clamp(0, 100);
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Compressing video...'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _statusLabel,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$percent%',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ),
                if (_attempt > 1 && _totalAttempts > 1) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Adjusting compression to fit under 50MB (attempt $_attempt of $_totalAttempts)',
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Keep the app open while your video is being compressed.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: _cancelCompression,
                child: const Text('Cancel'),
              ),
            ],
          ),
        );

      case _DialogPhase.tooBig:
        return AlertDialog(
          icon: Icon(
            Icons.warning_amber_rounded,
            color: colorScheme.error,
            size: 32,
          ),
          title: const Text('Your video is way too big.'),
          content: const Text(
            'This video is way too big and it can’t even be compressed to get '
            'under 50MB while keeping acceptable quality. Please trim it or '
            'choose a smaller video.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('OK'),
            ),
          ],
        );

      case _DialogPhase.failed:
        return AlertDialog(
          icon: Icon(
            Icons.error_outline,
            color: colorScheme.error,
            size: 32,
          ),
          title: const Text('Couldn’t compress video'),
          content: Text(
            _errorMessage ??
                'Something went wrong while compressing your video.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('OK'),
            ),
          ],
        );

      case _DialogPhase.preview:
        final compressedSize =
            _compressResult?.compressedSizeBytes ?? _compressedFile?.lengthSync() ?? 0;
        final savedPercent = widget.originalSizeBytes > 0
            ? ((1 - (compressedSize / widget.originalSizeBytes)) * 100)
                .clamp(0, 99)
                .round()
            : 0;
        final codecLabel =
            (_compressResult?.codec.toLowerCase() == 'h265') ? 'HEVC' : 'H.264';
        final width = _compressResult?.width ?? _usedStep?.targetWidth ?? 0;
        final height = _compressResult?.height ?? _usedStep?.targetHeight ?? 0;
        final resolutionLabel =
            (width > 0 && height > 0) ? '${width}x$height' : '';

        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: const Text('Compressed video ready'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_chewieController != null &&
                        _videoController != null &&
                        _videoController!.value.isInitialized)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 260),
                          child: AspectRatio(
                            aspectRatio: _videoController!.value.aspectRatio > 0
                                ? _videoController!.value.aspectRatio
                                : 16 / 9,
                            child: Chewie(controller: _chewieController!),
                          ),
                        ),
                      )
                    else
                      Container(
                        height: 140,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.videocam_outlined,
                              size: 40,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Preview unavailable',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _InfoChip(
                          icon: Icons.compress,
                          label:
                              '${formatFileSize(widget.originalSizeBytes)} → ${formatFileSize(compressedSize)} ($savedPercent% smaller)',
                          colorScheme: colorScheme,
                        ),
                        _InfoChip(
                          icon: Icons.high_quality_outlined,
                          label: resolutionLabel.isNotEmpty
                              ? '$resolutionLabel • $codecLabel'
                              : codecLabel,
                          colorScheme: colorScheme,
                        ),
                        if (_usedStep?.preservesResolution == true)
                          _InfoChip(
                            icon: Icons.check_circle_outline,
                            label: 'Original resolution kept',
                            colorScheme: colorScheme,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Would you like to add this compressed video to your memory?',
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: _discardAndClose,
                child: const Text('Don’t Add'),
              ),
              FilledButton(
                onPressed: _acceptAndClose,
                child: const Text('Add to Memory'),
              ),
            ],
          ),
        );
    }
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({
    required this.icon,
    required this.label,
    required this.colorScheme,
  });

  final IconData icon;
  final String label;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colorScheme.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
