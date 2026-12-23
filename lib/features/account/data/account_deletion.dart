import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/connection.dart';
import '../../../core/data/firestore_provider.dart';
import '../../auth/data/auth_repository.dart';
import '../../profile/data/user_profile_repository.dart';
import '../../projects/data/project_repository.dart';
import '../../sharing/data/invite_repository.dart';
import '../../tasks/data/task_repository.dart';

/// Deletes the signed-in user's account and everything that is theirs.
///
/// There's no server code to do this (no Cloud Functions), so the app does
/// it as the user, with what the security rules already allow them:
/// leaving projects, and deleting their own projects, tasks, pending
/// received invites and profile.
class AccountDeletion {
  AccountDeletion({
    required this.auth,
    required this.projects,
    required this.tasks,
    required this.profiles,
    required this.invites,
  });

  final AuthRepository auth;
  final ProjectRepository projects;
  final TaskRepository tasks;
  final UserProfileRepository profiles;
  final InviteRepository invites;

  /// Pass the [password], or null for someone who signs in with Google, who
  /// is asked to do that again instead.
  ///
  /// Throws an `AuthFailure` if that check fails, before deleting anything.
  /// If the connection drops part-way, the account is still there, and
  /// deleting it again finishes the job.
  Future<void> deleteAccount({required String? password}) async {
    final user = auth.currentUser;
    if (user == null) return;
    final uid = user.uid;

    // First: Firebase only deletes an account soon after a sign-in. Finding
    // that out after the data was gone would leave an empty account behind.
    if (password == null) {
      await auth.reauthenticateWithGoogle();
    } else {
      await auth.reauthenticate(password);
    }

    for (final project in await projects.watchProjects(uid).first) {
      if (project.ownerId == uid) {
        // Their tasks and invites go with them.
        await projects.deleteProject(project);
      } else {
        await projects.removeMember(project.id, uid: uid);
      }
    }
    await tasks.deletePersonalTasks(uid);
    if (user.emailVerified && user.email != null) {
      await invites.deleteReceivedInvites(user.email!);
    }
    await profiles.deleteProfile(uid);

    // Last: without the account, the rules would refuse everything above.
    await auth.deleteAccount();
  }
}

/// Uses `Connection.sentOrFail` so an offline drop aborts deletion cleanly
/// instead of hanging or queuing writes before `auth.deleteAccount()` revokes
/// access.
final accountDeletionProvider = Provider<AccountDeletion>((ref) {
  final db = ref.watch(firestoreProvider);
  final saved = ref.watch(connectionProvider).sentOrFail;
  return AccountDeletion(
    auth: ref.watch(authRepositoryProvider),
    projects: ProjectRepository(db, saved: saved),
    tasks: TaskRepository(db, saved: saved),
    profiles: UserProfileRepository(db, saved: saved),
    invites: InviteRepository(db, saved: saved),
  );
});
