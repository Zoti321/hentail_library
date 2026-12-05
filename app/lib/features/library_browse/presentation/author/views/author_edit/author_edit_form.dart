import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_metadata/public/author_detail_edit.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

/// Author 显示名 + 链接列表的自适应表单主体。
class AuthorEditForm extends ConsumerStatefulWidget {
  const AuthorEditForm({super.key, required this.detail});

  final AuthorDetail detail;

  @override
  ConsumerState<AuthorEditForm> createState() => AuthorEditFormState();
}

class AuthorEditFormState extends ConsumerState<AuthorEditForm> {
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;
  late AuthorDetailEditForm _draft;
  String? _nameError;
  String? _urlError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draft = AuthorDetailEditForm.fromDetail(widget.detail);
    _nameController = TextEditingController(text: _draft.name);
    _urlController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<bool> save() async {
    if (_saving) {
      return false;
    }
    final AppLocalizations l10n = context.l10n;
    final AuthorDetailEditForm form = _draft.copyWith(
      name: _nameController.text,
    );
    final String pendingUrl = _urlController.text;
    setState(() {
      _nameError = null;
      _urlError = null;
      _saving = true;
    });

    try {
      final AuthorDetailEditApplyResult result = await ref
          .read(authorDetailCommandsProvider)
          .saveEdit(detail: widget.detail, form: form, pendingUrl: pendingUrl);
      if (!mounted) {
        return result is AuthorDetailEditApplySucceeded;
      }
      switch (result) {
        case AuthorDetailEditApplyInvalid(:final validation):
          setState(() {
            _nameError = validation.nameEmpty
                ? l10n.authorDetailNameEmpty
                : null;
            final AuthorLinkUrlIssue? issue = validation.pendingUrlIssue;
            _urlError = issue == null ? null : _urlIssueMessage(l10n, issue);
          });
          return false;
        case AuthorDetailEditApplyDuplicateName():
          setState(() => _nameError = l10n.authorDetailNameDuplicate);
          return false;
        case AuthorDetailEditApplySucceeded():
          Navigator.of(context).pop();
          return true;
      }
    } catch (error) {
      if (mounted) {
        showErrorSnackbar(context, error);
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _tryAddLink() {
    final AppLocalizations l10n = context.l10n;
    final AuthorLinkUrlParseResult parsed = AuthorLinkUrlSpecification.parse(
      _urlController.text,
    );
    switch (parsed) {
      case AuthorLinkUrlInvalid(:final AuthorLinkUrlIssue issue):
        setState(() => _urlError = _urlIssueMessage(l10n, issue));
      case AuthorLinkUrlOk(
        :final String url,
        :final AuthorLinkPlatform platform,
      ):
        setState(() {
          _draft = _draft.copyWith(
            links: <AuthorEditLinkDraft>[
              ..._draft.links,
              (id: null, platform: platform, url: url),
            ],
          );
          _urlController.clear();
          _urlError = null;
        });
    }
  }

  void _removeLink(int index) {
    setState(() {
      _draft = _draft.copyWith(
        links: <AuthorEditLinkDraft>[
          for (int i = 0; i < _draft.links.length; i++)
            if (i != index) _draft.links[i],
        ],
      );
    });
  }

  void _handleNameChanged(String _) {
    if (_nameError != null) {
      setState(() => _nameError = null);
    }
  }

  void _handleUrlChanged(String _) {
    if (_urlError != null) {
      setState(() => _urlError = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    final M3EThemeData theme = M3ETheme.of(context);
    final M3ESpacing spacing = theme.spacing;

    return ListView(
      padding: EdgeInsets.symmetric(horizontal: spacing.lg),
      children: <Widget>[
        OutlinedTextField(
          label: l10n.authorDetailDisplayNameLabel,
          controller: _nameController,
          errorText: _nameError,
          enabled: !_saving,
          textInputAction: TextInputAction.next,
          onChanged: _handleNameChanged,
        ),
        SizedBox(height: spacing.xl),
        Text(
          l10n.authorDetailLinksSection,
          style: theme.typeScale.titleSmall.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: spacing.sm),
        for (int i = 0; i < _draft.links.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(Symbols.link, size: 18),
            title: Text(
              _draft.links[i].url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: M3EIconButton(
              icon: Icon(Symbols.close, size: 18),
              variant: M3EIconButtonVariant.standard,
              size: M3EIconButtonSize.sm,
              tooltip: l10n.authorDetailDeleteLink,
              semanticLabel: l10n.authorDetailDeleteLink,
              onPressed: _saving ? null : () => _removeLink(i),
            ),
          ),
        SizedBox(height: spacing.sm),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: OutlinedTextField(
                label: l10n.authorDetailLinkPasteHint,
                controller: _urlController,
                errorText: _urlError,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _tryAddLink(),
                onChanged: _handleUrlChanged,
              ),
            ),
            SizedBox(width: spacing.sm),
            Padding(
              padding: EdgeInsets.only(top: spacing.xs),
              child: M3EButton.icon(
                style: M3EButtonStyle.tonal,
                size: M3EButtonSize.sm,
                onPressed: _saving ? null : _tryAddLink,
                icon: Icon(Symbols.add, size: 18),
                label: Text(l10n.authorDetailAddLink),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _urlIssueMessage(AppLocalizations l10n, AuthorLinkUrlIssue issue) {
  return switch (issue) {
    AuthorLinkUrlIssue.empty ||
    AuthorLinkUrlIssue.notHttp ||
    AuthorLinkUrlIssue.missingHost => l10n.authorDetailInvalidUrl,
    AuthorLinkUrlIssue.invalidCreativeProfile =>
      l10n.authorDetailInvalidProfileUrl,
  };
}
