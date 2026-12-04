import 'package:hentai_library/features/comic_metadata/domain/author.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_detail_edit_form.dart';
import 'package:hentai_library/features/comic_metadata/domain/author_repository.dart';

sealed class AuthorDetailEditApplyResult {
  const AuthorDetailEditApplyResult();
}

final class AuthorDetailEditApplyInvalid extends AuthorDetailEditApplyResult {
  const AuthorDetailEditApplyInvalid(this.validation);

  final AuthorDetailEditPrepareInvalid validation;
}

final class AuthorDetailEditApplyDuplicateName
    extends AuthorDetailEditApplyResult {
  const AuthorDetailEditApplyDuplicateName();
}

final class AuthorDetailEditApplySucceeded extends AuthorDetailEditApplyResult {
  const AuthorDetailEditApplySucceeded({this.persisted = false});

  final bool persisted;
}

/// Prepares the owner draft and persists its diff in one repository transaction.
class ApplyAuthorDetailEditUseCase {
  const ApplyAuthorDetailEditUseCase({required this.repository});

  final AuthorRepository repository;

  Future<AuthorDetailEditApplyResult> call({
    required AuthorDetail original,
    required AuthorDetailEditForm form,
    String pendingUrl = '',
  }) async {
    final AuthorDetailEditForm ready;
    final prepared = form.prepare(pendingUrl: pendingUrl);
    switch (prepared) {
      case AuthorDetailEditPrepareInvalid():
        return AuthorDetailEditApplyInvalid(prepared);
      case AuthorDetailEditPrepareReady(form: final preparedForm):
        ready = preparedForm;
    }
    switch (original.editDiffAgainst(ready)) {
      case AuthorDetailEditUnchanged():
        return const AuthorDetailEditApplySucceeded();
      case AuthorDetailEditChanges(
        :final newName,
        :final deleteLinkIds,
        :final addedLinks,
      ):
        if (newName != null) {
          final List<Author> authors = await repository.listAll();
          if (authors.any(
            (author) =>
                author.name == newName &&
                author.id != null &&
                author.id != original.id,
          )) {
            return const AuthorDetailEditApplyDuplicateName();
          }
        }
        // The preflight is for feedback; Rust enforces uniqueness at commit.
        await repository.applyDetailEdit(
          authorId: original.id,
          newName: newName,
          deleteLinkIds: deleteLinkIds,
          newLinks: addedLinks,
        );
        return const AuthorDetailEditApplySucceeded(persisted: true);
    }
  }
}
