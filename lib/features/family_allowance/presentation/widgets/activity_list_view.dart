import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/activity_item.dart';
import 'activity_tile.dart';
import 'allowance_error_text.dart';
import 'last_updated_label.dart';

/// The full activity list with pull-to-refresh and infinite scroll
/// (child US4, parent US7). Rows come from the cache, so it works offline and
/// then shows when the data was last updated (FR-074).
class ActivityListView extends StatefulWidget {
  final List<ActivityItem> items;
  final bool hasMore;
  final bool loadingMore;
  final bool isOffline;
  final DateTime? syncedAt;
  final String? errorCode;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;

  const ActivityListView({
    super.key,
    required this.items,
    required this.hasMore,
    required this.loadingMore,
    required this.onRefresh,
    required this.onLoadMore,
    this.isOffline = false,
    this.syncedAt,
    this.errorCode,
  });

  @override
  State<ActivityListView> createState() => _ActivityListViewState();
}

class _ActivityListViewState extends State<ActivityListView> {
  final ScrollController _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!widget.hasMore || widget.loadingMore || !_controller.hasClients)
      return;
    if (_controller.position.extentAfter < 300) widget.onLoadMore();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        children: [
          if (widget.isOffline && widget.syncedAt != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
              child: LastUpdatedLabel(syncedAt: widget.syncedAt),
            )
          else if (widget.errorCode != null && items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
              child: AllowanceErrorText(widget.errorCode),
            ),
          if (items.isEmpty && widget.errorCode == null)
            Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppConstants.spacingXl,
              ),
              child: Center(
                child: Text(
                  'allowance.activity.empty'.tr(),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
          for (final item in items)
            ActivityTile(key: ValueKey(item.id), item: item),
          if (widget.loadingMore)
            const Padding(
              padding: EdgeInsets.all(AppConstants.spacingMd),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}
