import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskly/core/widgets/undo_delete.dart';

void main() {
  testWidgets(
    'deleteWithUndo does not throw if widget and provider dispose mid-delete',
    (tester) async {
      final deleteCompleter = Completer<void>();
      var deleteStarted = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => deleteWithUndo(
                    context,
                    ref,
                    key: 'tasks/t1',
                    message: 'Deleted task.',
                    failureMessage: 'Failed to delete.',
                    delete: () {
                      deleteStarted = true;
                      return deleteCompleter.future;
                    },
                  ),
                  child: const Text('Delete'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      // Let the undo snackbar time out and animate away so `delete()` starts.
      await tester.pump(const Duration(seconds: 7));
      await tester.pumpAndSettle();
      expect(deleteStarted, isTrue);

      // Dispose the entire ProviderScope + ScaffoldMessenger while `delete()`
      // is still in flight.
      await tester.pumpWidget(const SizedBox.shrink());

      // Failing `delete()` after disposal must not throw on messenger or ref.
      deleteCompleter.completeError(Exception('offline'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );
}
