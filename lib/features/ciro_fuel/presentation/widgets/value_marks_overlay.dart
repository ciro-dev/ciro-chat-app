import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/value_mark.dart';
import 'fuel_style.dart';

/// The locked photo, filling its box, with a green box and a white label on
/// each value that was read (PU-032, research R39). Only [marks] that have a
/// label in [labels] are drawn; a value without a mark gets no label, never
/// one in a made-up place.
class ValueMarksOverlay extends StatefulWidget {
  const ValueMarksOverlay({
    super.key,
    required this.path,
    required this.marks,
    required this.labels,
  });

  /// The evidence JPEG, already upright.
  final String path;
  final List<ValueMark> marks;
  final Map<MarkedValue, String> labels;

  @override
  State<ValueMarksOverlay> createState() => _ValueMarksOverlayState();
}

class _ValueMarksOverlayState extends State<ValueMarksOverlay> {
  /// The photo's size in pixels, once decoded; until then (or when it can't
  /// be read) the marks are placed as if the photo filled the box.
  Size? _imageSize;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (!mounted) return;
    setState(
      () => _imageSize = Size(
        info.image.width.toDouble(),
        info.image.height.toDouble(),
      ),
    );
  }, onError: (_, _) {});

  FileImage get _provider => FileImage(File(widget.path));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(ValueMarksOverlay old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _imageSize = null;
      _resolve();
    }
  }

  void _resolve() {
    final stream = _provider.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  /// Where [m] sits in a [box] that shows the photo with `BoxFit.cover`.
  Rect _place(ValueMark m, Size box) {
    final image = _imageSize;
    if (image == null || image.isEmpty) {
      return Rect.fromLTWH(
        m.left * box.width,
        m.top * box.height,
        m.width * box.width,
        m.height * box.height,
      );
    }
    final fitted = applyBoxFit(BoxFit.cover, image, box);
    final src = Alignment.center.inscribe(fitted.source, Offset.zero & image);
    final dst = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & box,
    );
    final sx = dst.width / src.width;
    final sy = dst.height / src.height;
    return Rect.fromLTWH(
      dst.left + (m.left * image.width - src.left) * sx,
      dst.top + (m.top * image.height - src.top) * sy,
      m.width * image.width * sx,
      m.height * image.height * sy,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest;
        final view = Offset.zero & box;
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'fuel.capture.evidence'.tr(),
              image: true,
              child: Image(
                key: const ValueKey('evidence'),
                image: _provider,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: FuelColors.camera),
              ),
            ),
            for (final m in widget.marks)
              if (widget.labels[m.value] case final label?)
                if (_place(m, box).intersect(view) case final r
                    when r.width > 0 && r.height > 0) ...[
                  Positioned.fromRect(
                    rect: r,
                    child: const IgnorePointer(child: _MarkBox()),
                  ),
                  // The label above the box, kept inside the photo.
                  Positioned(
                    left: 6,
                    right: 6,
                    top: (r.top - 32).clamp(4.0, box.height - 30),
                    child: Align(
                      alignment: Alignment(
                        (r.center.dx / box.width * 2 - 1).clamp(-1.0, 1.0),
                        0,
                      ),
                      child: _MarkLabel(
                        key: ValueKey('mark-${m.value.name}'),
                        text: label,
                      ),
                    ),
                  ),
                ],
          ],
        );
      },
    );
  }
}

class _MarkBox extends StatelessWidget {
  const _MarkBox();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FuelColors.detect.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: FuelColors.detectBorder, width: 2),
    ),
  );
}

/// The prototype's white detection badge: a green check and the value.
class _MarkLabel extends StatelessWidget {
  const _MarkLabel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(FuelRadius.pill),
      boxShadow: const [
        BoxShadow(
          color: Color(0x29000000),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: const BoxDecoration(
            color: FuelColors.detect,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_rounded, color: Colors.white, size: 11),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: FuelFont.family,
              color: FuelColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}
