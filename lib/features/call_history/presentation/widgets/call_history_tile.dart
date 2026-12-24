import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/url_utils.dart';
import '../../domain/entities/call_history_record.dart';
import 'call_time.dart';
import 'contact_avatar.dart';

/// One row of the Calls history list (FR-VoIP-04): leading avatar, contact
/// name + direction/time subtitle (red when missed), trailing call-type icon.
class CallHistoryTile extends StatelessWidget {
  final CallHistoryRecord record;
  final VoidCallback onTap;

  const CallHistoryTile({super.key, required this.record, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final missed = record.isMissed;
    final isOutgoing = record.direction == CallDirection.outgoing;

    // User request: name should be red ONLY if the other person called (incoming)
    final nameColor = (missed && !isOutgoing) ? Colors.red : Colors.black;
    // Similarly for the arrow to match the name
    final arrowColor = (missed && !isOutgoing)
        ? Colors.red
        : const Color(0xFF4CAF50);
    final arrowIcon = isOutgoing ? Icons.call_made : Icons.call_received;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: ContactAvatar(
        initials: record.initials,
        avatarUrl: record.avatarUrl,
        colorSeed: record.avatarColorSeed,
        radius: 26,
      ),
      title: Text(
        record.contactName,
        style: TextStyle(
          color: nameColor,
          fontWeight: FontWeight.w500,
          fontSize: 16,
        ),
      ),
      subtitle: Row(
        children: [
          Icon(arrowIcon, color: arrowColor, size: 16),
          const SizedBox(width: 4),
          Text(
            '${callDayLabel(record.startedAt)} '
            '${callTimeLabel(record.startedAt, context)}',
            style: const TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ],
      ),
      trailing: Icon(
        record.callType == CallType.video
            ? Icons.videocam_outlined
            : Icons.call_outlined,
        color: Colors.grey[700],
        size: 26,
      ),
      onTap: onTap,
    );
  }
}
