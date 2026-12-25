import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:ciro_chat_app/core/helpers/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../domain/entities/chat_session.dart';
import '../bloc/chat_cubit.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODEL
// ─────────────────────────────────────────────────────────────────────────────

class AttachmentOptionModel {
  final String label;
  final IconData icon;
  final Color iconColor;

  AttachmentOptionModel({
    required this.label,
    required this.icon,
    required this.iconColor,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// OPTIONS  —  11 items arranged in a 4-column grid
// ─────────────────────────────────────────────────────────────────────────────

final List<AttachmentOptionModel> _attachmentOptions = [
  // Row 1
  AttachmentOptionModel(
    label: 'Gallery',
    icon: Icons.image_outlined,
    iconColor: const Color(0xFF2B7FE8),
  ),
  AttachmentOptionModel(
    label: 'Camera',
    icon: Icons.camera_alt_outlined,
    iconColor: const Color(0xFF757575),
  ),
  AttachmentOptionModel(
    label: 'Location',
    icon: Icons.location_on_outlined,
    iconColor: const Color(0xFF00E676),
  ),
  AttachmentOptionModel(
    label: 'Contact',
    icon: Icons.person_outline,
    iconColor: const Color(0xFF757575),
  ),
  // Row 2
  AttachmentOptionModel(
    label: 'Document',
    icon: Icons.insert_drive_file_outlined,
    iconColor: const Color(0xFF8E24AA),
  ),
  AttachmentOptionModel(
    label: 'Audio',
    icon: Icons.headphones_outlined,
    iconColor: const Color(0xFFF9A825),
  ),
  AttachmentOptionModel(
    label: 'Event',
    icon: Icons.calendar_today_outlined,
    iconColor: const Color(0xFFE53935),
  ),
  AttachmentOptionModel(
    label: 'Video',
    icon: Icons.videocam_outlined,
    iconColor: const Color(0xFFD32F2F),
  ),
];

// ─────────────────────────────────────────────────────────────────────────────
// SHEET WIDGET
// ─────────────────────────────────────────────────────────────────────────────

class AttachmentSheetWidget extends StatelessWidget {
  final ChatRoomType roomType;

  const AttachmentSheetWidget({Key? key, this.roomType = ChatRoomType.PRIVATE})
    : super(key: key);

  // ── Handlers ────────────────────────────────────────────────────────────────

  /// Closes the sheet and returns what the handler needs after it is gone.
  /// The sheet's own context is unmounted once the pop finishes, so after an
  /// await its `mounted` is false and snackbars or dialogs on it fail. The
  /// navigator's context outlives the sheet.
  ({ChatCubit cubit, BuildContext host}) _closeSheet(BuildContext context) {
    final cubit = context.read<ChatCubit>();
    final navigator = Navigator.of(context);
    navigator.pop();
    return (cubit: cubit, host: navigator.context);
  }

  Future<void> _handleGallery(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);
    await cubit.sendImageMessage(host);
  }

  Future<void> _handleVideo(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);
    await cubit.sendVideoMessage(host);
  }

  Future<void> _handleDocument(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);
    await cubit.sendFileMessage(host);
  }

  Future<void> _handleContact(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);

    // Request contacts permission first.
    final status = await Permission.contacts.request();
    // Limited: the user chose some contacts on an iPhone.
    if (!status.isGranted && !status.isLimited) {
      if (host.mounted) {
        ScaffoldMessenger.of(host).showSnackBar(
          SnackBar(
            content: Text('permission_contacts'.tr()),
            action: SnackBarAction(
              label: 'calls_open_settings'.tr(),
              onPressed: openAppSettings,
            ),
          ),
        );
      }
      return;
    }

    // Fetch all contacts with phone numbers.
    List<Contact> contacts;
    try {
      contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.phone, ContactProperty.name},
      );
      contacts = contacts.where((c) => c.phones.isNotEmpty).toList();
    } catch (e) {
      debugPrint('[AttachmentSheet] contacts failed: $e');
      if (host.mounted) {
        ScaffoldMessenger.of(
          host,
        ).showSnackBar(SnackBar(content: Text('chat_contacts_failed'.tr())));
      }
      return;
    }

    if (contacts.isEmpty || !host.mounted) return;

    // Show a simple list picker dialog.
    final Contact? picked = await showDialog<Contact>(
      context: host,
      builder: (ctx) => AlertDialog(
        title: Text('chat_pick_contact'.tr()),
        contentPadding: const EdgeInsets.symmetric(vertical: 8),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: contacts.length,
            itemBuilder: (_, i) {
              final c = contacts[i];
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(c.displayName ?? ''),
                subtitle: Text(c.phones.first.number),
                onTap: () => Navigator.pop(ctx, c),
              );
            },
          ),
        ),
      ),
    );

    if (picked == null) return;
    await cubit.sendContactMessage(picked);
  }

  Future<void> _handleCamera(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);
    await cubit.sendCameraMessage(host);
  }

  Future<void> _handleLocation(BuildContext context) async {
    // Capture all context-dependent objects before any await to avoid
    // BuildContext-across-async-gap lint warnings.
    final chatCubit = context.read<ChatCubit>();
    final navigator = Navigator.of(context);

    // Phase 1: resolve permission while sheet is still in the tree so dialogs work.
    final permStatus = await Permission.location.request();
    if (!permStatus.isGranted) {
      if (permStatus.isPermanentlyDenied && context.mounted) {
        final open = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Location Permission Required'),
            content: const Text(
              'Location permission is permanently denied. Please enable it in app settings.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
        if (open == true) await openAppSettings();
      }
      navigator.pop();
      return;
    }

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Location Services Disabled'),
            content: const Text('Please enable GPS to share your location.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await Geolocator.openLocationSettings();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
      }
      navigator.pop();
      return;
    }

    // Phase 2: permission + GPS confirmed — close the sheet, then fetch position.
    navigator.pop();

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      String address = 'Unknown Location';
      try {
        final placemarks = await placemarkFromCoordinates(
          position.latitude,
          position.longitude,
        );
        if (placemarks.isNotEmpty) {
          final p = placemarks.first;
          final parts = <String>[
            if (p.street != null && p.street!.isNotEmpty) p.street!,
            if (p.locality != null && p.locality!.isNotEmpty) p.locality!,
            if (p.country != null && p.country!.isNotEmpty) p.country!,
          ];
          if (parts.isNotEmpty) address = parts.join(', ');
        }
      } catch (_) {}

      chatCubit.sendLocationMessage(
        position.latitude,
        position.longitude,
        address,
      );
    } catch (_) {}
  }

  Future<void> _handleAudio(BuildContext context) async {
    final (:cubit, :host) = _closeSheet(context);
    await cubit.sendAudioMessage(host);
  }

  Future<void> _handleEvent(BuildContext context) async {
    final c = context;
    Navigator.pop(c);

    final titleController = TextEditingController();
    final descController = TextEditingController();
    DateTime startDate = DateTime.now().add(const Duration(hours: 1));
    const darkBg = Color(0xFF111111);
    const darkCard = Color(0xFF1E1E1E);

    String _fmtDate(DateTime d) {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }

    String _fmtTime(DateTime d) {
      final h = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
      final m = d.minute.toString().padLeft(2, '0');
      final ampm = d.hour < 12 ? 'AM' : 'PM';
      return '$h:$m $ampm';
    }

    await showDialog(
      context: c,
      useSafeArea: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx2, setState) {
          Future<void> pickDateTime() async {
            final date = await showDatePicker(
              context: ctx,
              initialDate: startDate,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 730)),
              builder: (ctx, child) =>
                  Theme(data: ThemeData.dark(), child: child!),
            );
            if (date == null || !ctx.mounted) return;
            final time = await showTimePicker(
              context: ctx,
              initialTime: TimeOfDay.fromDateTime(startDate),
              builder: (ctx, child) =>
                  Theme(data: ThemeData.dark(), child: child!),
            );
            if (time == null) return;
            final merged = DateTime(
              date.year,
              date.month,
              date.day,
              time.hour,
              time.minute,
            );
            setState(() => startDate = merged);
          }

          Widget _dateTimeChip(String label) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF2A2A2A),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
          );

          return Dialog.fullscreen(
            child: Scaffold(
              backgroundColor: darkBg,
              appBar: AppBar(
                backgroundColor: darkBg,
                elevation: 0,
                leading: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ),
                leadingWidth: 80,
                title: const Text(
                  'Create event',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 17,
                  ),
                ),
                centerTitle: true,
                actions: [
                  TextButton(
                    onPressed: () {
                      final title = titleController.text.trim();
                      if (title.isNotEmpty) {
                        Navigator.pop(ctx);
                        ctx2.read<ChatCubit>().sendEventMessage(
                          title,
                          startDate,
                          descController.text.trim(),
                        );
                      }
                    },
                    child: const Text(
                      'Send',
                      style: TextStyle(
                        color: Colors.grey,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Name + description card
                    Container(
                      decoration: BoxDecoration(
                        color: darkCard,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: titleController,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Add event name',
                              hintStyle: TextStyle(color: Colors.grey[600]),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                          Divider(height: 1, color: Colors.grey[800]),
                          Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              TextField(
                                controller: descController,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                                maxLines: 4,
                                maxLength: 2048,
                                decoration: InputDecoration(
                                  hintText: 'Add description (optional)',
                                  hintStyle: TextStyle(color: Colors.grey[600]),
                                  border: InputBorder.none,
                                  counterStyle: TextStyle(
                                    color: Colors.grey[600],
                                    fontSize: 11,
                                  ),
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    14,
                                    12,
                                    14,
                                    28,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Start card
                    Container(
                      decoration: BoxDecoration(
                        color: darkCard,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          // Starts row
                          InkWell(
                            onTap: () => pickDateTime(),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  const Text(
                                    'Starts',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const Spacer(),
                                  _dateTimeChip(_fmtDate(startDate)),
                                  const SizedBox(width: 8),
                                  _dateTimeChip(_fmtTime(startDate)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: EdgeInsets.only(left: 16.resW, right: 16.resW, bottom: 16.resH),
        padding: EdgeInsets.only(
          top: 32.resH,
          left: 12.resW,
          right: 12.resW,
          bottom: 24.resH,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24.resR),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 15,
              spreadRadius: 2,
              offset: const Offset(0, 4),
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 4,
              offset: const Offset(0, -1),
            ),
          ],
        ),
        child: GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 24.resH,
          crossAxisSpacing: 0,
          childAspectRatio: 0.8,
          children: _attachmentOptions
              .map(
                (opt) => _AttachmentItem(
                  option: opt,
                  onTap: (context) => _routeTap(opt.label, context),
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _routeTap(String label, BuildContext context) {
    switch (label) {
      case 'Gallery':
        _handleGallery(context);
        break;
      case 'Camera':
        _handleCamera(context);
        break;
      case 'Video':
        _handleVideo(context);
        break;
      case 'Document':
        _handleDocument(context);
        break;
      case 'Contact':
        _handleContact(context);
        break;
      case 'Location':
        _handleLocation(context);
        break;
      case 'Audio':
        _handleAudio(context);
        break;
      case 'Event':
        _handleEvent(context);
        break;
      default:
        // Not yet implemented options — close the sheet.
        Navigator.pop(context);
        debugPrint('[AttachmentSheet] $label tapped — not yet implemented');
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// SINGLE ITEM
// ─────────────────────────────────────────────────────────────────────────────

class _AttachmentItem extends StatelessWidget {
  final AttachmentOptionModel option;
  final void Function(BuildContext context) onTap;

  const _AttachmentItem({required this.option, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onTap(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Icon circle ─────────────────────────────────────────────────────
          Container(
            width: 52.resW,
            height: 52.resW,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.grey[300]!, width: 1.5),
            ),
            child: Center(
              child: Icon(option.icon, color: option.iconColor, size: 26.resW),
            ),
          ),
          SizedBox(height: 8.resH),
          // ── Label ───────────────────────────────────────────────────────────
          Text(
            option.label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption.copyWith(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
