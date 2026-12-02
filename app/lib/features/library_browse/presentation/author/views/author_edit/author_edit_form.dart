import 'package:flutter/material.dart';
import 'package:hentai_library/design-system/design_system.dart';
import 'package:hentai_library/features/comic_metadata/public/comic_metadata_entities.dart';
import 'package:hentai_library/features/library_browse/presentation/author/view_models/author_detail_notifier.dart';
import 'package:hentai_library/l10n/app_localizations.dart';
import 'package:hentai_library/shared/ui/l10n/app_localizations_x.dart';
import 'package:hentai_library/shared/ui/widgets/feedback/app_snackbar.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';

typedef AuthorEditLinkDraft = ({
  int? id,
  AuthorLinkPlatform platform,
  String url,
});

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
  late List<AuthorEditLinkDraft> _links;
  String? _nameError;
  String? _urlError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.detail.name);
    _urlController = TextEditingController();
    _links = <AuthorEditLinkDraft>[
      for (final AuthorLink link in widget.detail.links)
        (id: link.id, platform: link.platform, url: link.url),
    ];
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
    final String? name = AuthorLinkUrlSpecification.normalizeDisplayName(
      _nameController.text,
    );
    if (name == null) {
      setState(() {
        _nameError = l10n.authorDetailNameEmpty;
        _urlError = null;
      });
      return false;
    }

    final String pendingUrl = _urlController.text.trim();
    if (pendingUrl.isNotEmpty) {
      final AuthorLinkUrlParseResult parsed =
          AuthorLinkUrlSpecification.parse(pendingUrl);
      if (parsed case AuthorLinkUrlInvalid(:final AuthorLinkUrlIssue issue)) {
        setState(() {
          _nameError = null;
          _urlError = _urlIssueMessage(l10n, issue);
        });
        return false;
      }
      if (parsed case AuthorLinkUrlOk(
        :final String url,
        :final AuthorLinkPlatform platform,
      )) {
        _links = <AuthorEditLinkDraft>[
          ..._links,
          (id: null, platform: platform, url: url),
        ];
        _urlController.clear();
      }
    }

    final AuthorDetailCommands commands = ref.read(authorDetailCommandsProvider);
    if (name != widget.detail.name) {
      final int? existingId = await commands.idByName(name);
      if (!mounted) {
        return false;
      }
      if (existingId != null && existingId != widget.detail.id) {
        setState(() {
          _nameError = l10n.authorDetailNameDuplicate;
          _urlError = null;
        });
        return false;
      }
    }

    setState(() {
      _nameError = null;
      _urlError = null;
      _saving = true;
    });

    final List<int> originalIds = <int>[
      for (final AuthorLink link in widget.detail.links) link.id,
    ];
    final List<int> keptIds = <int>[
      for (final AuthorEditLinkDraft link in _links)
        if (link.id != null) link.id!,
    ];
    final List<({AuthorLinkPlatform platform, String url})> added =
        <({AuthorLinkPlatform platform, String url})>[
          for (final AuthorEditLinkDraft link in _links)
            if (link.id == null) (platform: link.platform, url: link.url),
        ];

    try {
      await commands.saveEdit(
        authorId: widget.detail.id,
        currentName: widget.detail.name,
        newName: name,
        originalLinkIds: originalIds,
        keptLinkIds: keptIds,
        addedLinks: added,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      return true;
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
          _links = <AuthorEditLinkDraft>[
            ..._links,
            (id: null, platform: platform, url: url),
          ];
          _urlController.clear();
          _urlError = null;
        });
    }
  }

  void _removeLink(int index) {
    setState(() {
      _links = <AuthorEditLinkDraft>[
        for (int i = 0; i < _links.length; i++)
          if (i != index) _links[i],
      ];
    });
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
          onChanged: (_) {
            if (_nameError != null) {
              setState(() => _nameError = null);
            }
          },
        ),
        SizedBox(height: spacing.xl),
        Text(
          l10n.authorDetailLinksSection,
          style: theme.typeScale.titleSmall.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        SizedBox(height: spacing.sm),
        for (int i = 0; i < _links.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(Symbols.link, size: 18),
            title: Text(
              _links[i].url,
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
                onChanged: (_) {
                  if (_urlError != null) {
                    setState(() => _urlError = null);
                  }
                },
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
