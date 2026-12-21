import 'package:camera/camera.dart' show CameraPreview, ResolutionPreset;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/smart_camera_lab_cubit.dart';
import '../../widgets/guide_box_overlay.dart';

/// Dev tool (only with `ENABLE_DEV_TOOLS`): live reading, fps, ML Kit latency
/// and UI-isolate cost, a `high` / `veryHigh` toggle and Export (T107).
/// Strings are English on purpose: it is not shipped to users.
class SmartCameraLabPage extends StatefulWidget {
  const SmartCameraLabPage({super.key});

  @override
  State<SmartCameraLabPage> createState() => _SmartCameraLabPageState();
}

class _SmartCameraLabPageState extends State<SmartCameraLabPage> {
  bool _started = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: const Text('Smart camera lab')),
      body: LayoutBuilder(
        builder: (context, c) {
          if (!_started && !c.biggest.isEmpty) {
            _started = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) context.read<SmartCameraLabCubit>().start(c.biggest);
            });
          }
          return BlocBuilder<SmartCameraLabCubit, LabState>(
            builder: (context, s) {
              final cubit = context.read<SmartCameraLabCubit>();
              final ctrl = cubit.camera.isOpen ? cubit.camera.controller : null;
              final dashboard = s.mode == LabMode.dashboard;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (ctrl != null && ctrl.value.previewSize != null)
                    ClipRect(
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: ctrl.value.previewSize!.height,
                          height: ctrl.value.previewSize!.width,
                          child: CameraPreview(ctrl),
                        ),
                      ),
                    ),
                  GuideBoxOverlay(
                    box: dashboard
                        ? GuideBox.dashboardWithGauge
                        : GuideBox.pump,
                    locked: s.lockedText != null,
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: _Stats(state: s),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 16,
                    child: SafeArea(
                      top: false,
                      child: _Controls(state: s, cubit: cubit, size: c.biggest),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.state});

  final LabState state;

  @override
  Widget build(BuildContext context) {
    String chip(ScanField f) =>
        '${f.name}: ${state.fields[f]?.name ?? 'notFound'}';
    final lines = <String>[
      '${state.fps.toStringAsFixed(1)} fps · processed ${state.processed} · '
          'dropped ${state.dropped}',
      'ML Kit p50 ${state.ocrMillisP50} ms · '
          'UI p90 ${state.uiMillisP90.toStringAsFixed(1)} ms '
          '${state.uiMillisP90 <= 8 ? '(ok ≤ 8)' : '(over budget)'}',
      state.fields.keys.map(chip).join('  '),
      if (state.lockedText != null) 'LOCKED  ${state.lockedText}',
      if (state.photoCheckText != null) 'PHOTO   ${state.photoCheckText}',
      if (state.exportedTo != null) 'exported → ${state.exportedTo}',
      if (state.tagId != null) 'tag → ${state.tagId}',
      if (state.error != null) 'error: ${state.error}',
    ];
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        lines.join('\n'),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontFamily: 'monospace',
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.state,
    required this.cubit,
    required this.size,
  });

  final LabState state;
  final SmartCameraLabCubit cubit;
  final Size size;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        SegmentedButton<LabMode>(
          segments: const [
            ButtonSegment(value: LabMode.dashboard, label: Text('Dashboard')),
            ButtonSegment(value: LabMode.pump, label: Text('Pump')),
          ],
          selected: {state.mode},
          onSelectionChanged: (v) => cubit.setMode(v.first),
        ),
        SegmentedButton<ResolutionPreset>(
          segments: const [
            ButtonSegment(value: ResolutionPreset.high, label: Text('high')),
            ButtonSegment(
              value: ResolutionPreset.veryHigh,
              label: Text('veryHigh'),
            ),
          ],
          selected: {state.preset},
          onSelectionChanged: (v) => cubit.setPreset(v.first),
        ),
        FilledButton(
          onPressed: () => cubit.start(size),
          child: const Text('Scan again'),
        ),
        FilterChip(
          key: const ValueKey('label-recaptured'),
          label: const Text('Photo of a screen'),
          selected: state.recaptured,
          onSelected: cubit.setRecaptured,
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
          onPressed: cubit.export,
          child: const Text('Export'),
        ),
        OutlinedButton(
          key: const ValueKey('read-tag'),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
          onPressed: state.readingTag ? null : cubit.readTag,
          child: Text(state.readingTag ? 'Hold the tag…' : 'Read tag'),
        ),
      ],
    );
  }
}
