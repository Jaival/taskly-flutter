import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskly/features/tasks/presentation/task_detail_sheet.dart';

import '../../helpers/pump_app.dart';

void main() {
  late FakeFirebaseFirestore db;

  setUp(() => db = FakeFirebaseFirestore());

  Future<void> seedProject({String role = 'owner'}) async {
    await db.doc('projects/p1').set({
      'ownerId': role == 'owner' ? testUser.uid : 'bob',
      'name': 'Launch',
      'description': '',
      'priority': 'high',
      'status': 'inProgress',
      'memberIds': [testUser.uid, 'bob'],
      'roles': {
        testUser.uid: role,
        'bob': role == 'owner' ? 'editor' : 'owner',
      },
      'createdAt': Timestamp.now(),
      'updatedAt': Timestamp.now(),
    });
    await db.doc('users/bob').set({
      'displayName': 'Bob Byron',
      'email': 'bob@example.com',
    });
    await db.doc('projects/p1/tasks/t1').set({
      'ownerId': 'bob',
      'title': 'Write copy',
      'description': 'Draft landing page hero copy.',
      'priority': 'high',
      'status': 'inProgress',
      'assigneeId': testUser.uid,
      'checklist': [
        {'text': 'Outline', 'done': true},
        {'text': 'Review', 'done': false},
      ],
      'labels': [
        {'name': 'Copy', 'color': 'blue'},
      ],
      'order': 1,
      'createdAt': Timestamp.now(),
      'updatedAt': Timestamp.now(),
    });
  }

  testWidgets('editor can edit details and post comments in one inspector', (
    tester,
  ) async {
    await seedProject();
    await pumpApp(
      tester,
      user: testUser,
      firestore: db,
      location: '/projects/p1',
      size: const Size(1280, 900),
    );

    await tester.tap(find.text('Write copy'));
    await tester.pumpAndSettle();

    expect(find.byType(TaskDetailSheet), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
    expect(find.text('Details'), findsOneWidget);
    expect(find.text('Comments'), findsOneWidget);

    await tester.tap(find.text('Comments'));
    await tester.pumpAndSettle();

    expect(find.text('Comments and activity'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Looks great');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Looks great'), findsOneWidget);
  });

  testWidgets('viewer can tap a task to read details and post comments', (
    tester,
  ) async {
    await seedProject(role: 'viewer');
    await pumpApp(
      tester,
      user: testUser,
      firestore: db,
      location: '/projects/p1',
      size: const Size(400, 800),
    );

    await tester.tap(find.text('Write copy'));
    await tester.pumpAndSettle();

    final sheet = find.byType(TaskDetailSheet);
    expect(sheet, findsOneWidget);
    expect(find.text('Edit task'), findsNothing);
    expect(
      find.descendant(
        of: sheet,
        matching: find.text('Draft landing page hero copy.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Checklist · 1/2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Outline')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Review')),
      findsOneWidget,
    );

    await tester.tap(find.text('Comments'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Viewer feedback');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();

    expect(find.text('Viewer feedback'), findsOneWidget);
  });

  testWidgets('switching tabs preserves unsaved edits and comment drafts', (
    tester,
  ) async {
    await seedProject();
    await pumpApp(
      tester,
      user: testUser,
      firestore: db,
      location: '/projects/p1',
      size: const Size(1280, 900),
    );

    await tester.tap(find.text('Write copy'));
    await tester.pumpAndSettle();

    final titleField = find.widgetWithText(TextFormField, 'Title');
    await tester.enterText(titleField, 'Write launch copy');
    await tester.pumpAndSettle();

    // Switch to Comments, type a draft without sending, and switch back.
    await tester.tap(find.text('Comments'));
    await tester.pumpAndSettle();
    final commentField = find.widgetWithText(TextField, 'Add a comment');
    await tester.enterText(commentField, 'Draft comment');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(titleField).controller?.text,
      'Write launch copy',
    );

    // Return to Comments and confirm the draft is still there.
    await tester.tap(find.text('Comments'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(commentField).controller?.text,
      'Draft comment',
    );
  });

  testWidgets(
    'opening Comments from menu names the task and omits tabs on personal tasks',
    (tester) async {
      await seedProject();
      await db.doc('tasks/p_task').set({
        'ownerId': testUser.uid,
        'title': 'Buy coffee',
        'description': '',
        'priority': 'medium',
        'status': 'notStarted',
        'order': 1,
        'createdAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      });
      await pumpApp(
        tester,
        user: testUser,
        firestore: db,
        location: '/projects/p1',
        size: const Size(400, 800),
      );

      await tester.tap(find.byTooltip('Actions for "Write copy"'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comments'));
      await tester.pumpAndSettle();

      final sheet = find.byType(TaskDetailSheet);
      expect(
        find.descendant(of: sheet, matching: find.text('Write copy')),
        findsOneWidget,
      );
      expect(find.text('Comments and activity'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Personal tasks open without Details/Comments tabs.
      await pumpApp(
        tester,
        user: testUser,
        firestore: db,
        location: '/tasks',
        size: const Size(400, 800),
      );
      await tester.tap(find.text('Buy coffee'));
      await tester.pumpAndSettle();
      expect(find.byType(TaskDetailSheet), findsOneWidget);
      expect(find.byType(SegmentedButton<TaskDetailTab>), findsNothing);
      expect(find.text('Edit task'), findsOneWidget);
    },
  );
}
