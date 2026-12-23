import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_motion.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/widgets/priority_chip.dart';
import '../../../core/widgets/status_chip.dart';
import '../domain/task.dart';
import 'due_date_label.dart';
import 'label_chip.dart';
import 'repeat_label.dart';
import 'task_activity_sheet.dart';
import 'task_form.dart';

/// Which pane of the task detail inspector is active.
enum TaskDetailTab { details, activity }

/// Opens the unified task detail & comments inspector for [task].
///
/// On wide screens it slides in as a right-hand Studio Pinboard drawer; on
/// phones it opens as a modal bottom sheet. Viewers can read all task details
/// and post comments; editors can edit details, checklist items, and comments
/// in one place.
Future<bool> showTaskDetail(
  BuildContext context, {
  required Task task,
  Map<String, String>? members,
  bool canEdit = true,
  TaskDetailTab initialTab = TaskDetailTab.details,
}) async {
  final isPhone = MediaQuery.sizeOf(context).width < Breakpoints.medium;
  final effectiveTab = task.isPersonal ? TaskDetailTab.details : initialTab;

  if (isPhone) {
    return await showModalBottomSheet<bool>(
          context: context,
          useRootNavigator: true,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          sheetAnimationStyle: AnimationStyle(
            duration: AppMotion.of(context, AppMotion.sheet),
            reverseDuration: AppMotion.of(context, AppMotion.normal),
            curve: AppMotion.easeDrawer,
            reverseCurve: AppMotion.easeOut.flipped,
          ),
          builder: (context) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.92,
              ),
              child: TaskDetailSheet(
                task: task,
                members: members,
                canEdit: canEdit,
                initialTab: effectiveTab,
              ),
            ),
          ),
        ) ??
        false;
  }

  final duration = AppMotion.of(context, AppMotion.sheet);
  return await showGeneralDialog<bool>(
        context: context,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(context)
            .modalBarrierDismissLabel,
        barrierColor: Colors.black38,
        transitionDuration: duration,
        pageBuilder: (context, animation, secondaryAnimation) {
          final theme = Theme.of(context);
          final width = math.min(520.0, MediaQuery.sizeOf(context).width * 0.9);
          return Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Material(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              shape: Border(
                left: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: SizedBox(
                width: width,
                height: double.infinity,
                child: SafeArea(
                  left: false,
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    child: TaskDetailSheet(
                      task: task,
                      members: members,
                      canEdit: canEdit,
                      initialTab: effectiveTab,
                      isDrawer: true,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          if (MediaQuery.disableAnimationsOf(context)) return child;
          final curved = CurvedAnimation(
            parent: animation,
            curve: AppMotion.easeDrawer,
            reverseCurve: AppMotion.easeOut.flipped,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          );
        },
      ) ??
      false;
}

class TaskDetailSheet extends ConsumerStatefulWidget {
  const TaskDetailSheet({
    super.key,
    required this.task,
    this.members,
    this.canEdit = true,
    this.initialTab = TaskDetailTab.details,
    this.isDrawer = false,
  });

  final Task task;
  final Map<String, String>? members;
  final bool canEdit;
  final TaskDetailTab initialTab;
  final bool isDrawer;

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  late TaskDetailTab _tab = widget.task.isPersonal
      ? TaskDetailTab.details
      : widget.initialTab;
  late bool _builtDetails = _tab == TaskDetailTab.details;
  late bool _builtActivity =
      !widget.task.isPersonal && _tab == TaskDetailTab.activity;

  void _selectTab(TaskDetailTab tab) {
    setState(() {
      _tab = tab;
      if (tab == TaskDetailTab.details) _builtDetails = true;
      if (tab == TaskDetailTab.activity && !widget.task.isPersonal) {
        _builtActivity = true;
      }
    });
  }

  Widget _pane({required bool active, required Widget child}) => Offstage(
    offstage: !active,
    child: TickerMode(
      enabled: active,
      child: ExcludeFocus(
        excluding: !active,
        child: ExcludeSemantics(excluding: !active, child: child),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = widget.task;
    final hasActivity = !task.isPersonal;

    // Keep visited panes alive offstage so switching between Details and
    // Comments preserves unsaved edits and comment drafts without starting
    // the activity listener until Comments is actually opened.
    final body = Stack(
      fit: widget.isDrawer ? StackFit.expand : StackFit.loose,
      children: [
        if (_builtDetails)
          _pane(
            active: _tab == TaskDetailTab.details,
            child: widget.canEdit
                ? TaskForm(
                    task: task,
                    members: widget.members,
                    showTitle: false,
                  )
                : _ReadOnlyTaskDetails(task: task, members: widget.members),
          ),
        if (_builtActivity)
          _pane(
            active: _tab == TaskDetailTab.activity,
            child: TaskActivitySheet(
              task: task,
              members: widget.members,
              canModerate: widget.canEdit,
              embedded: true,
            ),
          ),
      ],
    );

    return Column(
      mainAxisSize: widget.isDrawer ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg,
            widget.isDrawer ? AppSpacing.md : 0,
            AppSpacing.sm,
            AppSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: hasActivity
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: SegmentedButton<TaskDetailTab>(
                          segments: const [
                            ButtonSegment(
                              value: TaskDetailTab.details,
                              icon: Icon(Icons.tune_outlined, size: 18),
                              label: Text('Details'),
                            ),
                            ButtonSegment(
                              value: TaskDetailTab.activity,
                              icon: Icon(Icons.chat_bubble_outline, size: 18),
                              label: Text('Comments'),
                            ),
                          ],
                          selected: {_tab},
                          showSelectedIcon: false,
                          onSelectionChanged: (selected) =>
                              _selectTab(selected.single),
                        ),
                      )
                    : Text(
                        widget.canEdit ? 'Edit task' : task.title,
                        style: theme.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
              IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (widget.isDrawer) Expanded(child: body) else Flexible(child: body),
      ],
    );
  }
}

/// Read-only view of a task for project viewers who can't edit task fields.
class _ReadOnlyTaskDetails extends StatelessWidget {
  const _ReadOnlyTaskDetails({required this.task, this.members});

  final Task task;
  final Map<String, String>? members;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final assignee = members?[task.assigneeId];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(task.title, style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PriorityChip(task.priority),
              StatusChip(task.status),
              if (task.dueDate != null)
                DueDateLabel(task, today: DateTime.now()),
              if (task.repeats) RepeatLabel(task),
            ],
          ),
          if (assignee != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    'Assigned to $assignee',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Description', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(task.description, style: theme.textTheme.bodyMedium),
          ],
          if (task.labels.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Labels', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [for (final label in task.labels) LabelChip(label)],
            ),
          ],
          if (task.checklist.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Checklist · ${task.checklistDone}/${task.checklist.length}',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final item in task.checklist)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      item.done
                          ? Icons.check_box
                          : Icons.check_box_outline_blank,
                      size: 20,
                      color: item.done
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        item.text,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          decoration: item.done
                              ? TextDecoration.lineThrough
                              : null,
                          color: item.done
                              ? colors.onSurfaceVariant
                              : colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
