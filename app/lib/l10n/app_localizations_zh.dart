// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get chipSourceSettings => '刮削来源字段映射';

  @override
  String get chipSourceName => '来源标识';

  @override
  String get chipSourceField => '来源字段';

  @override
  String get chipSourceIgnore => '忽略';

  @override
  String get chipSourceTarget => '目标分类';

  @override
  String get chipSourcePolicy => '写入策略';

  @override
  String get chipSourceDeny => '禁止写入';

  @override
  String get chipSourceFill => '仅填空';

  @override
  String get chipSourceAppend => '追加缺失项';

  @override
  String get chipSourceReplace => '审核后替换此来源的未锁定内容';

  @override
  String get chipSourceCreate => '批准关联时允许建词';

  @override
  String get chipSourceHint => '未映射的自定义分类默认忽略，已锁定的字段不会被改写。';

  @override
  String get chipFilterAny => '任一';

  @override
  String get chipFilterAll => '全部';

  @override
  String get chipFilterExclude => '排除';

  @override
  String get chipFilterUnassigned => '未分类';

  @override
  String get chipFilterSearch => '搜索标签或别名';

  @override
  String get chipFilterGroup => '按此分类分组';

  @override
  String get chipFilterClear => '清除此分类筛选';

  @override
  String get chipEditUndo => '撤销';

  @override
  String get chipEditRedo => '重做';

  @override
  String get chipEditPreview => '预览修改';

  @override
  String get chipEditAddAll => '全部添加';

  @override
  String get chipEditAlready => '全部已有';

  @override
  String chipEditFill(int count) {
    return '补齐 $count 本';
  }

  @override
  String chipEditTotal(int changed, int same) {
    return '修改 $changed 本 · 不变 $same 本';
  }

  @override
  String get chipEditRevert => '恢复原状';

  @override
  String get chipEditReplace => '全部替换';

  @override
  String get chipEditClear => '全部清空';

  @override
  String get chipEditLockNotice => '实际改动的字段将自动锁定。';

  @override
  String get chipEditUnset => '未设置';

  @override
  String get chipEditSearch => '搜索名称或别名';

  @override
  String get chipEditPaste => '输入或粘贴名称，以逗号或换行分隔';

  @override
  String get chipEditNew => '新建分类';

  @override
  String get chipEditManage => '管理分类';

  @override
  String get chipEditOne => '此分类只能选择一个标签。';

  @override
  String get chipEditLock => '锁定分类';

  @override
  String get chipEditUnlock => '解锁分类';

  @override
  String get chipEditUnavailable => '无法载入所选漫画，请检查是否属于同一资源库。';

  @override
  String get chipEditSet => '统一设置';

  @override
  String get chipEditAlias => '使用已有标签';

  @override
  String get chipEditCreate => '创建独立标签';

  @override
  String get chipUnused => '仅未使用';

  @override
  String get chipUsage => '使用次数';

  @override
  String get chipCatalogs => '分类管理';

  @override
  String get chipNewCatalog => '新建分类';

  @override
  String get chipAllCatalogs => '全部分类';

  @override
  String get chipSingle => '单选';

  @override
  String get chipVisible => '编辑时显示';

  @override
  String get chipIcon => '图标（表情符号）';

  @override
  String get chipColor => '颜色（#RRGGBB）';

  @override
  String get chipMove => '移动';

  @override
  String get chipMoveUp => '上移';

  @override
  String get chipMoveDown => '下移';

  @override
  String get chipPickTarget => '选择目标';

  @override
  String get chipPreview => '确认变更';

  @override
  String get chipKeep => '选择要保留的标签';

  @override
  String get chipPickDescription => '选择要保留的描述';

  @override
  String get chipComics => '漫画';

  @override
  String get chipArtworks => '图片集作品';

  @override
  String get chipDeleteNotice => '将删除选中的标签及其全部关联，保留资源及文件。';

  @override
  String get chipNoResults => '没有符合条件的标签';

  @override
  String get chipSearch => '搜索标签或别名';

  @override
  String get chipSelect => '选择标签';

  @override
  String get chipEditCategory => '编辑分类';

  @override
  String get chipMergeCatalog => '合并分类';

  @override
  String get chipDeleteCatalog => '删除分类和所有标签';

  @override
  String get chipTarget => '保留这个标签';

  @override
  String get chipChooseCategory => '选择分类';

  @override
  String get chipEdit => '编辑标签';

  @override
  String get chipAppearance => '外观';

  @override
  String get chipAllTags => '全部标签';

  @override
  String get catalogProfile => '本地资料';

  @override
  String get catalogOriginal => '原名';

  @override
  String get catalogChinese => '中文名';

  @override
  String get catalogVolume => '卷号（如 第 2 卷）';

  @override
  String get catalogAliases => '别名（每行一个）';

  @override
  String get catalogAuthors => '署名（每行填写 姓名 | 职责）';

  @override
  String get catalogTags => '标签（每行一个）';

  @override
  String get catalogCreateTags => '允许创建缺失的标签';

  @override
  String get catalogDescription => '简介';

  @override
  String get catalogPublished => '发行日期（YYYY-MM-DD）';

  @override
  String get catalogCover => '选择封面';

  @override
  String get catalogRestore => '恢复原封面';

  @override
  String get catalogPreference => '优先显示';

  @override
  String get catalogDisplay => '显示名称';

  @override
  String get catalogError => '无法保存，请检查内容或重新打开资料。';

  @override
  String get catalogInvalid => '无法读取图片';

  @override
  String get catalogLoad => '无法读取本地资料';

  @override
  String get catalogLock => '锁定';

  @override
  String get libraryTitle => '漫画库';

  @override
  String get sidebarAddLibraryTooltip => '新建漫画库';

  @override
  String get sidebarAddLocalLibrary => '添加本地库';

  @override
  String get sidebarAddImageSetLibrary => '添加图集库';

  @override
  String get dialogCreateImageSetLibraryTitle => '添加图集库';

  @override
  String get libraryImageSetAddedToast => '已添加图集库';

  @override
  String get imageSetLibraryKindLabel => '图集库';

  @override
  String get imageSetLibrarySync => '同步图集';

  @override
  String get imageSetLibrarySyncing => '正在同步图集…';

  @override
  String imageSetLibrarySyncSuccess(int added, int removed) {
    return '同步完成：新增 $added，移除 $removed';
  }

  @override
  String imageSetLibrarySyncWarning(String message) {
    return '同步完成，但有内容需要关注：$message';
  }

  @override
  String imageSetLibrarySyncFailed(String message) {
    return '图集同步失败：$message';
  }

  @override
  String get imageSetLibrarySyncCancelled => '已取消图集同步';

  @override
  String get imageSetListEmpty => '暂无图集。同步后将显示库中发现的图集。';

  @override
  String imageSetListLoadFailed(String message) {
    return '读取图集失败：$message';
  }

  @override
  String get imageSetRootName => '未分类';

  @override
  String get imageSetDetailEmpty => '该图集没有图片';

  @override
  String get imageSetDetailMetaEmpty => '暂无';

  @override
  String imageSetDetailImageCount(int count) {
    return '$count 张';
  }

  @override
  String get imageSetDetailManageEnter => '管理工作区';

  @override
  String get imageSetDetailManageExit => '完成';

  @override
  String get imageSetDetailManageSelectAll => '全选';

  @override
  String get imageSetDetailManageClearSelection => '清除';

  @override
  String imageSetDetailManageSelectedCount(int count) {
    return '已选 $count 张';
  }

  @override
  String get imageSetDetailContextSelect => '选择';

  @override
  String get imageSetMetadataEditEnter => '编辑元数据';

  @override
  String get imageSetMetadataEditTitle => '编辑图集元数据';

  @override
  String get imageSetMetadataEditNameLabel => '显示名称';

  @override
  String get imageSetMetadataEditNameLockLabel => '锁定显示名称';

  @override
  String get imageSetMetadataEditNameLockHint =>
      '锁定后，同步将保留此名称，而不会使用文件夹或压缩包文件名。';

  @override
  String get comicCollectionLibraryTitle => '合集';

  @override
  String get comicCollectionVirtualShelfTitle => '跨库合集书架';

  @override
  String get comicCollectionVirtualShelfReadOnlyBanner =>
      '跨漫画库只读汇总。要在某库内编辑，请从该库溢出菜单进入「合集」。';

  @override
  String get comicCollectionVirtualShelfEmpty => '尚无合集。请在漫画库的溢出菜单中创建。';

  @override
  String get comicCollectionCreateTitle => '新建合集';

  @override
  String get comicCollectionCreateAction => '创建';

  @override
  String get comicCollectionRenameTitle => '重命名合集';

  @override
  String get comicCollectionNameLabel => '名称';

  @override
  String get comicCollectionDeleteTitle => '删除合集';

  @override
  String comicCollectionDeleteBody(String name) {
    return '确定删除合集「$name」？仅移除目录中的成员关联。';
  }

  @override
  String get comicCollectionLibraryEmpty => '本库尚无合集。';

  @override
  String get comicCollectionMembersEmpty => '此合集尚无漫画。';

  @override
  String comicCollectionMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 本漫画',
    );
    return '$_temp0';
  }

  @override
  String get comicCollectionPickTitle => '加入合集';

  @override
  String get comicCollectionRemoveMember => '移出合集';

  @override
  String get comicCollectionAddToCollection => '加入合集';

  @override
  String get comicCollectionOverflowEntry => '合集';

  @override
  String get comicCollectionHomeEntryTitle => '跨库合集书架';

  @override
  String get comicCollectionHomeEntryCaption => '只读浏览各库合集';

  @override
  String get comicCollectionReadOnlyHint => '只读';

  @override
  String get imageSetFilterSortTitle => '图集筛选与排序';

  @override
  String get imageSetFilterApply => '应用';

  @override
  String get imageSetFilterReset => '重置';

  @override
  String get imageSetFilterRequireImages => '仅显示有图片的图集';

  @override
  String get imageSetFilterCarrierShape => '载体形态';

  @override
  String get imageSetFilterCarrierAny => '全部';

  @override
  String get imageSetFilterCarrierDirectory => '目录图集';

  @override
  String get imageSetFilterCarrierArchive => '根压缩包';

  @override
  String get imageSetLibraryGateResourceMutationTitle => '允许资源变更';

  @override
  String get imageSetLibraryGateResourceMutationHint =>
      '开启后，可在图集详情中复制图片入库，并从磁盘删除文件。';

  @override
  String get imageSetLibraryGateManagedLayoutTitle => '托管布局';

  @override
  String get imageSetLibraryGateManagedLayoutHint =>
      '与资源变更同时开启时，可执行不可逆的接管，按工作区顺序将嵌套载体展平到图集文件夹。';

  @override
  String get imageSetLibraryGatesLoadFailed => '无法加载图集库选项。';

  @override
  String get imageSetLibraryGatesSaveFailed => '无法保存图集库选项。';

  @override
  String get imageSetMutationRootArchiveUnsupported => '根目录压缩包图集不支持资源变更。';

  @override
  String get imageSetMutationCopyImages => '复制图片入库';

  @override
  String get imageSetMutationCopyPickTitle => '选择要复制到本图集的图片';

  @override
  String get imageSetMutationDeleteOnDiskAction => '从磁盘删除';

  @override
  String get imageSetMutationDeleteOnDiskTitle => '从磁盘删除图片？';

  @override
  String imageSetMutationDeleteOnDiskBody(int count) {
    return '从磁盘永久删除 $count 张图片并更新目录？此操作会永久删除文件。';
  }

  @override
  String get imageSetMutationDeleteOnDiskConfirm => '删除';

  @override
  String get imageSetMutationTakeoverAction => '接管托管布局';

  @override
  String get imageSetMutationTakeoverTitle => '接管托管布局？';

  @override
  String get imageSetMutationTakeoverBody =>
      '按工作区顺序将嵌套载体展平到本文件夹，可能重命名磁盘文件。此操作不可撤销。';

  @override
  String get imageSetMutationTakeoverConfirm => '接管';

  @override
  String get imageSetFilterSortField => '排序';

  @override
  String get imageSetFilterSortName => '显示名称';

  @override
  String get imageSetFilterSortImageCount => '图片数';

  @override
  String get imageSetFilterSortCreatedAt => '入库时间';

  @override
  String get imageSetFilterSortRelativePath => '相对路径';

  @override
  String get imageSetFilterSortDescending => '降序';

  @override
  String get imageSetFilterGroupByAuthor => '按作者分组';

  @override
  String get imageSetFilterAuthors => '作者（逗号分隔）';

  @override
  String get imageSetFilterTags => '标签（逗号分隔）';

  @override
  String get imageSetFilterParodies => '原作（逗号分隔）';

  @override
  String get imageSetFilterCharacters => '角色（逗号分隔）';

  @override
  String get imageSetFilterUnassigned => '未绑定';

  @override
  String get imageSetFilterAuthorsUnassigned => '未绑定作者';

  @override
  String get imageSetFilterTagsUnassigned => '未绑定标签';

  @override
  String get imageSetFilterParodiesUnassigned => '未绑定原作';

  @override
  String get imageSetFilterCharactersUnassigned => '未绑定角色';

  @override
  String imageSetGroupAuthorLabel(String name) {
    return '作者：$name';
  }

  @override
  String get imageSetGroupUnassignedAuthor => '未绑定作者';

  @override
  String get sidebarAddRemoteLibrary => '添加远程库';

  @override
  String get sidebarReorderLibraries => '重新排序';

  @override
  String get sidebarExitReorder => '退出排序';

  @override
  String get sidebarPinnedSection => '已固定';

  @override
  String get sidebarUnpinnedSection => '未固定';

  @override
  String get sidebarMoreLibraries => '更多';

  @override
  String get sidebarScanAllLibraries => '扫描所有库';

  @override
  String get sidebarDeepScanAllLibraries => '深度扫描所有库';

  @override
  String get sidebarScanLibrary => '扫描库';

  @override
  String get sidebarDeepScanLibrary => '深度扫描库';

  @override
  String get cancelRefreshMetadata => '取消刷新元数据';

  @override
  String refreshMetadataBatchDone(int succeeded, int failed) {
    return '元数据刷新完成：成功 $succeeded，失败 $failed';
  }

  @override
  String refreshMetadataBatchCancelled(int succeeded, int failed) {
    return '已取消元数据刷新（已刷新 $succeeded，失败 $failed）';
  }

  @override
  String get sidebarEditLibrary => '编辑';

  @override
  String get sidebarEditLibraryConnection => '编辑连接';

  @override
  String get sidebarDeleteLibrary => '删除';

  @override
  String get dialogCreateLocalLibraryTitle => '添加本地库';

  @override
  String get libraryCreateLayoutWizardTitle => '建库布局说明';

  @override
  String get libraryCreateLayoutWizardIntro =>
      '创建时选定 Catalog kind，之后不可更改。先确认磁盘目录规则，再填写库名称与 Library root。';

  @override
  String get libraryCreateLayoutWizardContinue => '继续填写';

  @override
  String get libraryCreateLayoutWizardSelectedBadge => '本次创建';

  @override
  String get libraryCreateLayoutWizardComicTitle => 'Comic library';

  @override
  String get libraryCreateLayoutWizardComicBulletCatalog =>
      '目录条目是 Comic 与 Folder series。';

  @override
  String get libraryCreateLayoutWizardComicBulletFormats =>
      '按已启用的 Resource format category（文件夹、压缩包、PDF、EPUB 等）发现 Resource。';

  @override
  String get libraryCreateLayoutWizardComicBulletSeries =>
      'Folder series 取自 Comic 的直接父目录（含 Library root）。';

  @override
  String get libraryCreateLayoutWizardComicExample =>
      'Library root/\n  SeriesA/\n    vol01.cbz\n  standalone.pdf';

  @override
  String get libraryCreateLayoutWizardImageSetTitle => 'Image set library';

  @override
  String get libraryCreateLayoutWizardImageSetBulletSets =>
      'Library root 下每个一级子目录都是一个 Image set（含空目录）。';

  @override
  String get libraryCreateLayoutWizardImageSetBulletImages =>
      '只有该目录根下的散装图片会计入 Image set image。';

  @override
  String get libraryCreateLayoutWizardImageSetBulletUnclassified =>
      '库根散装图与图片压缩包登记为 Unclassified resource，不进入目录。';

  @override
  String get libraryCreateLayoutWizardImageSetBulletNested =>
      'Image set 内的嵌套目录图片，以及压缩包成员，都不是 Image set image。';

  @override
  String get libraryCreateLayoutWizardImageSetExample =>
      'Library root/\n  SetA/\n    a.jpg\n    nested/b.jpg   ← Unclassified\n  loose.jpg         ← Unclassified\n  pack.zip          ← Unclassified';

  @override
  String get libraryCreateLayoutWizardExampleLabel => '示例';

  @override
  String get libraryCreateLayoutWizardImmutableHint =>
      'Unclassified resource 不是第二种 Catalog kind（管理界面后续提供）。Comic library 与 Image set library 的 Library root 不可互相嵌套。';

  @override
  String get dialogCreateRemoteLibraryTitle => '添加远程库';

  @override
  String get dialogEditLibraryTitle => '编辑库';

  @override
  String get dialogEditLibraryTabGeneral => '常规';

  @override
  String get dialogEditLibraryTabWebDav => 'WebDAV';

  @override
  String get dialogEditLibraryTabScanner => '扫描';

  @override
  String get formLibraryNameLabel => '名称';

  @override
  String get formLibraryRootLabel => '根位置';

  @override
  String get formLibraryRootBrowse => '浏览';

  @override
  String get formLibraryRootUnreadable => '无法读取该目录。请授予存储权限后重试，或选择应用可读的路径。';

  @override
  String get formLibraryRootChangeConfirmTitle => '确认更改根位置？';

  @override
  String get formLibraryRootChangeConfirmBody =>
      '保存后，若新根当前可读，将按相对路径立即执行 Path migration，尽量保留漫画与系列的用户元数据、字段锁和阅读进度；若新根当前不可读，则仅保存新根。未在新根下匹配到相对路径的条目会保留旧身份，等待下次库同步处理。此操作不会自动触发同步。';

  @override
  String get formLibraryScanOnStartupLabel => '启动时扫描';

  @override
  String get formLibraryScanOnStartupOn => '开启';

  @override
  String get formLibraryScanOnStartupOff => '关闭';

  @override
  String get formLibraryScanIntervalLabel => '扫描间隔';

  @override
  String get scanIntervalDisabled => '关闭';

  @override
  String get scanIntervalHourly => '每小时';

  @override
  String get scanIntervalEvery6Hours => '每 6 小时';

  @override
  String get scanIntervalEvery12Hours => '每 12 小时';

  @override
  String get scanIntervalDaily => '每天';

  @override
  String get scanIntervalWeekly => '每周';

  @override
  String get libraryEmptyTitle => '暂无漫画';

  @override
  String get libraryEmptyHint => '请先在「选中路径」中添加路径并扫描';

  @override
  String get librarySeriesEmptyTitle => '暂无系列';

  @override
  String get librarySeriesEmptyHint => '系列由扫描结果自动生成，添加路径并扫描后即可出现';

  @override
  String get libraryComicsLoadFailed => '漫画列表加载失败';

  @override
  String get librarySeriesLoadFailed => '系列列表加载失败';

  @override
  String get librarySearchFailed => '搜索失败，已保留搜索条件';

  @override
  String get libraryShowingPrevious => '更新失败，正在显示上次结果';

  @override
  String get librarySyncThisLibrary => '同步此库';

  @override
  String get libraryViewComics => '查看漫画';

  @override
  String get libraryClearSearchTerm => '清空搜索词';

  @override
  String librarySearchInstead(String query) {
    return '搜索「$query」';
  }

  @override
  String get libraryNoVisibleComics => '当前暂无可显示的漫画';

  @override
  String get libraryNoVisibleSeries => '当前暂无可显示的系列';

  @override
  String get librarySyncInProgress => '正在同步此库';

  @override
  String get libraryNoMatchTitle => '没有匹配结果';

  @override
  String get libraryNoMatchFilterHintComics => '当前筛选条件下没有漫画';

  @override
  String get libraryNoMatchFilterHintSeries => '当前筛选条件下没有系列';

  @override
  String get libraryClearFilters => '清除筛选';

  @override
  String comicCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 本',
      zero: '0 本',
    );
    return '$_temp0';
  }

  @override
  String get settingsLanguageLabel => '语言';

  @override
  String get localePreferenceSystem => '跟随系统';

  @override
  String get localePreferenceZhCn => '中文';

  @override
  String get localePreferenceEn => 'English';

  @override
  String get settingsFontLabel => '字体';

  @override
  String get fontPreferenceMiSans => 'MI_Sans_Regular';

  @override
  String get fontPreferenceNotoSans => 'Noto Sans';

  @override
  String get settingsThemeLabel => '主题';

  @override
  String get themePreferenceSystem => '跟随系统';

  @override
  String get themePreferenceLight => '浅色';

  @override
  String get themePreferenceDark => '深色';

  @override
  String get settingsDynamicColorLabel => '动态配色';

  @override
  String get settingsDynamicColorDescription => '使用系统壁纸颜色；开启后无法选手动配色';

  @override
  String get settingsColorSchemeLabel => '配色';

  @override
  String get settingsDefaultLibraryDisplayTargetLabel => '默认库浏览';

  @override
  String get settingsDefaultLibraryDisplayTargetDescription => '进入漫画库时先打开漫画或系列';

  @override
  String get colorSchemePreferenceBrand => '紫罗兰色';

  @override
  String get colorSchemePreferenceTeal => '青瓷色';

  @override
  String get colorSchemePreferenceCyan => '天青色';

  @override
  String get colorSchemePreferenceBlue => '矢车菊色';

  @override
  String get colorSchemePreferenceIndigo => '靛蓝色';

  @override
  String get colorSchemePreferenceDeepPurple => '葡萄色';

  @override
  String get colorSchemePreferenceViolet => '紫罗兰色';

  @override
  String get colorSchemePreferencePink => '蔷薇色';

  @override
  String get colorSchemePreferenceSakura => '樱花色';

  @override
  String get colorSchemePreferenceYellow => '琥珀色';

  @override
  String get colorSchemePreferenceOrange => '金盏花色';

  @override
  String get colorSchemePreferenceDeepOrange => '朱砂色';

  @override
  String get colorSchemePreferenceGreen => '苔绿色';

  @override
  String get navHome => '首页';

  @override
  String get navMetadata => '管理';

  @override
  String get navHistory => '历史';

  @override
  String get navSettings => '设置';

  @override
  String get pageTitleReader => '阅读';

  @override
  String get pageTitleComicDetail => '漫画详情';

  @override
  String get pageTitleSeriesDetail => '系列详情';

  @override
  String get pageTitleNotFound => '页面不存在';

  @override
  String get shellOpenNavMenu => '打开导航菜单';

  @override
  String get shellLoadFailed => '加载失败';

  @override
  String get shellLoading => '加载中…';

  @override
  String get shellBack => '返回';

  @override
  String get shellBackToSettings => '返回设置';

  @override
  String get shellRetry => '重试';

  @override
  String get shellRetrying => '重试中…';

  @override
  String get shellProcessing => '处理中…';

  @override
  String get homeTitle => '首页';

  @override
  String get homeShortcutsSectionTitle => '快捷入口';

  @override
  String get homeHistoryCardCaption => '查看阅读记录';

  @override
  String get homeTrashCardCaption => '可恢复或永久删除';

  @override
  String get homeScanLibrary => '扫描漫画库';

  @override
  String get homeGreetingLateNight => '凌晨好';

  @override
  String get homeGreetingEarlyMorning => '早上好';

  @override
  String get homeGreetingMorning => '上午好';

  @override
  String get homeGreetingNoon => '中午好';

  @override
  String get homeGreetingAfternoon => '下午好';

  @override
  String get homeGreetingEvening => '晚上好';

  @override
  String get homeGreetingLate => '夜深了';

  @override
  String homeGreetingReader(String greeting) {
    return '$greeting，读者';
  }

  @override
  String get homeEmptyTitle => '开始建立你的漫画库';

  @override
  String get homeEmptyHint => '添加本地或远程 Library 后即可在侧栏对该库执行 Library sync。';

  @override
  String get homeRecentlyAdded => '最近入库';

  @override
  String get homeViewAllHistory => '查看全部';

  @override
  String get homeStatsUnavailable => '统计暂不可用';

  @override
  String get homeStatsPrevious => '上次统计';

  @override
  String get homeAlertsUnavailable => '库提醒暂不可用';

  @override
  String get homeAlertsLoading => '正在读取库提醒…';

  @override
  String get homeAlertHide => '隐藏此提醒';

  @override
  String get homeAlertHideHint => '内容变化后会再次提示';

  @override
  String homeAlertHideFailed(String libraryName) {
    return '未能隐藏「$libraryName」的提醒';
  }

  @override
  String get homeAlertDetails => '查看详情';

  @override
  String get homeAlertCollapse => '收起详情';

  @override
  String get homeAlertTimeout => '连接超时，请检查网络后重试。';

  @override
  String get homeAlertAccess => '访问被拒绝，请检查库的访问权限。';

  @override
  String get homeAlertUnknown => '同步未完成，请检查库路径和连接设置。';

  @override
  String homeAlertRemoteUnreachable(String libraryName) {
    return '$libraryName 无法连接，建议检查网络或凭证';
  }

  @override
  String homeAlertSyncFailed(String libraryName) {
    return '$libraryName 同步失败，建议重试';
  }

  @override
  String homeAlertStaleSync(String libraryName, int days) {
    return '$libraryName 距上次同步已 $days 天，建议同步';
  }

  @override
  String homeAlertPendingResources(
    String libraryName,
    int count,
    int added,
    int changed,
  ) {
    return '$libraryName：发现 $count 个待扫描资源（新增 $added 个、变更 $changed 个）。扫描此库可更新目录。';
  }

  @override
  String get homeStatSeries => '系列';

  @override
  String get homeStatTags => '标签';

  @override
  String get homeStatAuthors => '作者';

  @override
  String get homeActivityStatsTitle => '阅读统计';

  @override
  String get homeReadingDurationZero => '0 分钟';

  @override
  String homeReadingDurationMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String homeReadingDurationHoursMinutes(int hours, int minutes) {
    return '$hours 小时 $minutes 分';
  }

  @override
  String homeReadingDurationHours(int hours) {
    return '$hours 小时';
  }

  @override
  String homeComicTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 本',
    );
    return '共 $_temp0';
  }

  @override
  String homeSeriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个系列',
    );
    return '$_temp0';
  }

  @override
  String homeTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个标签',
    );
    return '$_temp0';
  }

  @override
  String homeAuthorCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位',
    );
    return '$_temp0';
  }

  @override
  String get homeNoAuthors => '暂无作者';

  @override
  String get homeContinueReading => '继续阅读';

  @override
  String get homeNoReadingHistory => '暂无阅读记录';

  @override
  String get homeGoToLibrary => '去漫画库';

  @override
  String get historyTitle => '阅读历史';

  @override
  String get historyClearAction => '清空阅读历史';

  @override
  String get historyClearedToast => '已清空阅读历史';

  @override
  String historyRecordSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条记录 • 最长保留 1 年',
    );
    return '$_temp0';
  }

  @override
  String get historySectionToday => '今天';

  @override
  String get historySectionYesterday => '昨天';

  @override
  String get historySectionThisWeek => '本周';

  @override
  String get historySectionThisMonth => '本月';

  @override
  String get historySectionEarlier => '更早';

  @override
  String historySectionItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 条',
    );
    return '$_temp0';
  }

  @override
  String get historySearchHint => '搜索历史记录...';

  @override
  String get historyEmpty => '暂无阅读历史';

  @override
  String get historyNoMatch => '没有匹配的历史记录';

  @override
  String get historyDeletedToast => '已删除记录';

  @override
  String get libraryLocalAddedToast => '已添加本地库';

  @override
  String get libraryRemovedToast => '已移除库';

  @override
  String get remoteLibraryAddButton => '添加远程库';

  @override
  String get remoteLibraryAddedToast => '已添加远程库';

  @override
  String get remoteLibraryUpdatedToast => '已更新远程库';

  @override
  String get remoteLibraryAddTitle => '添加远程库';

  @override
  String get remoteLibraryEditTitle => '编辑远程库';

  @override
  String get remoteLibraryFormHint =>
      '填写 WebDAV 根地址与 Basic 凭证。密码保存在系统安全存储，不会写入本地数据库。';

  @override
  String get remoteLibraryUrlLabel => 'WebDAV 根 URL';

  @override
  String get remoteLibraryUrlHint => '例如 nas.local/webdav 或 https://…';

  @override
  String get remoteLibraryUrlRequired => '请填写 WebDAV 根 URL';

  @override
  String get remoteLibraryHttpRequiresAllow => '使用 HTTP 时请先开启「允许 HTTP」';

  @override
  String get remoteLibraryUsernameLabel => '用户名';

  @override
  String get remoteLibraryPasswordLabel => '密码';

  @override
  String get remoteLibraryPasswordEditLabel => '密码（留空则不修改）';

  @override
  String get remoteLibraryPasswordKeepHint => '留空表示保持原密码';

  @override
  String get remoteLibraryPasswordRequired => '请填写密码';

  @override
  String get remoteLibraryAllowHttpLabel => '允许 HTTP';

  @override
  String get remoteLibraryAllowHttpOn => '已允许明文 HTTP（仅建议局域网）';

  @override
  String get remoteLibraryAllowHttpOff => '仅 HTTPS（默认）';

  @override
  String get remoteLibraryEditAction => '编辑远程库';

  @override
  String get commonAdd => '添加';

  @override
  String get notFoundTitle => '页面不存在';

  @override
  String get notFoundHint => '你访问的链接可能已失效，或页面已被移除。';

  @override
  String get notFoundGoHome => '返回首页';

  @override
  String get notFoundGoLibrary => '去漫画库';

  @override
  String get settingsMasterGroupApp => '应用';

  @override
  String get settingsMasterGroupOther => '其他';

  @override
  String get settingsMasterGroupLibraryAdmin => '漫画库管理';

  @override
  String get settingsGroupAppearance => '外观';

  @override
  String get settingsGroupInterface => '界面';

  @override
  String get settingsGroupReading => '阅读';

  @override
  String get settingsGroupLibraryBrowse => '库浏览';

  @override
  String get settingsGroupAbout => '关于';

  @override
  String get settingsGroupUpdates => '更新';

  @override
  String get settingsGroupStorageAndLogs => '存储与日志';

  @override
  String get settingsGroupMetadataBackup => '元数据备份';

  @override
  String get settingsSectionReading => '阅读';

  @override
  String get settingsSectionLibraryBrowse => '库与浏览';

  @override
  String get settingsSectionDiagnostics => '诊断';

  @override
  String get settingsSectionUpdates => '更新';

  @override
  String get settingsMetadataBackupAutoGroupTitle => '自动备份';

  @override
  String get settingsMetadataBackupManualGroupTitle => '手动备份';

  @override
  String get settingsMetadataBackupAutoToggleLabel => '自动备份元数据';

  @override
  String get settingsMetadataBackupAutoToggleDescription =>
      '在应用数据目录轮转保留 gzip 备份（默认开启）';

  @override
  String get settingsMetadataBackupStoragePathLabel => '备份目录';

  @override
  String get settingsMetadataBackupStoragePathLoading => '正在读取路径…';

  @override
  String get settingsMetadataBackupLastBackupLabel => '上次备份';

  @override
  String get settingsMetadataBackupLastBackupEmpty => '尚无自动备份';

  @override
  String get settingsMetadataBackupNowLabel => '立即备份';

  @override
  String get settingsMetadataBackupNowDescription => '立即写入 gzip 备份到应用轮转目录';

  @override
  String get settingsMetadataBackupNowSuccess => '已更新自动备份目录';

  @override
  String settingsMetadataBackupLastBackupAt(String timestamp) {
    return '上次备份：$timestamp';
  }

  @override
  String get settingsMetadataBackupOpenFolderLabel => '打开备份文件夹';

  @override
  String get settingsMetadataBackupOpenFolderDescription => '在文件管理器中打开自动备份目录';

  @override
  String get settingsMetadataBackupImportLabel => '导入元数据';

  @override
  String get settingsMetadataBackupImportDescription => '从备份文件恢复 Comic 用户元数据';

  @override
  String get settingsMetadataBackupImportPickDialogTitle => '选择元数据备份文件';

  @override
  String get settingsMetadataBackupImportInvalidFile =>
      '请选择 .hlmeta.json 或 .hlmeta.json.gz 文件';

  @override
  String get settingsMetadataBackupImportConfirmTitle => '导入元数据备份？';

  @override
  String get settingsMetadataBackupImportConfirmWarning =>
      '匹配的 Comic 将被覆盖，且全部 Metadata field lock 将上锁；未匹配项会跳过。';

  @override
  String get settingsMetadataBackupImportConfirmAction => '导入';

  @override
  String get settingsMetadataBackupImportManifestSchema => 'Schema 版本';

  @override
  String get settingsMetadataBackupImportManifestExportedAt => '导出时间';

  @override
  String get settingsMetadataBackupImportManifestComicCount => 'Comic 数量';

  @override
  String get settingsMetadataBackupImportManifestAppVersion => '应用版本';

  @override
  String get settingsMetadataBackupImportRunningTitle => '正在导入元数据';

  @override
  String get settingsMetadataBackupImportRunningBody => '正在将备份应用到匹配的 Comic…';

  @override
  String get settingsMetadataBackupImportResultTitle => '导入完成';

  @override
  String get settingsMetadataBackupImportResultApplied => '已恢复';

  @override
  String get settingsMetadataBackupImportResultSkippedNotFound => '跳过（未匹配）';

  @override
  String get settingsMetadataBackupImportResultSkippedAmbiguous => '跳过（歧义）';

  @override
  String get settingsMetadataBackupImportResultErrors => '错误';

  @override
  String get settingsMetadataBackupImportPreviewRunningTitle => '正在预演匹配…';

  @override
  String get settingsMetadataBackupImportPreviewRunningBody =>
      '正在分析备份与库内 Comic 的匹配关系…';

  @override
  String get settingsMetadataBackupImportConfirmManifestSection => '备份文件';

  @override
  String get settingsMetadataBackupImportConfirmPreviewSection => '匹配预演';

  @override
  String get settingsMetadataBackupImportPreviewWouldApply => '将恢复';

  @override
  String get settingsMetadataBackupImportPreviewSkippedNotFound => '未找到';

  @override
  String get settingsMetadataBackupImportPreviewSkippedAmbiguous => '歧义';

  @override
  String get settingsMetadataBackupImportPreviewOrphanFacets => '将新增字典项';

  @override
  String get settingsMetadataBackupImportConfirmDetailsTitle => '详情';

  @override
  String settingsMetadataBackupImportConfirmActionWithCount(int count) {
    return '导入 $count';
  }

  @override
  String get settingsMetadataBackupImportConfirmActionDisabled => '无法导入';

  @override
  String get settingsMetadataBackupImportPreviewMatchTierPath => '路径匹配';

  @override
  String get settingsMetadataBackupImportPreviewMatchTierLibraryRelative =>
      '库相对路径匹配';

  @override
  String get settingsMetadataBackupExportLabel => '导出元数据';

  @override
  String get settingsMetadataBackupExportDescription =>
      '将 Comic 用户元数据导出为 JSON，便于外置保存';

  @override
  String get settingsMetadataBackupExportDialogTitle => '导出元数据';

  @override
  String get settingsMetadataBackupExportGzipLabel => '使用 gzip 压缩';

  @override
  String get settingsMetadataBackupExportOrphanFacetsLabel => '包含孤立标签与字典项';

  @override
  String get settingsMetadataBackupExportCurrentLibraryLabel => '仅当前 Library';

  @override
  String get settingsMetadataBackupExportConfirm => '继续';

  @override
  String get settingsMetadataBackupExportSaveDialogTitle => '保存元数据备份';

  @override
  String settingsMetadataBackupExportSuccess(String fileName) {
    return '元数据已导出至 $fileName';
  }

  @override
  String get settingsDiagnosticModeLabel => '详细诊断';

  @override
  String get settingsDiagnosticModeDescriptionEnabled =>
      '已开启：记录更详细的 Dart 与 Rust 日志';

  @override
  String get settingsDiagnosticModeDescriptionDisabled => '临时提高日志详细程度，便于排查问题';

  @override
  String get settingsDiagnosticModeEnabledBadge => '已开启';

  @override
  String get settingsExportLogsLabel => '导出日志';

  @override
  String get settingsExportLogsDescription => '打包应用与核心日志，便于反馈问题';

  @override
  String get settingsAutoScanLabel => '自动扫描';

  @override
  String get settingsSupportedFormatsDescription =>
      '取消勾选的格式会在下次库同步时从当前本地库中移除；未同步前已入库的漫画仍可阅读。';

  @override
  String get settingsSupportedFormatsGroupTitle => '格式分组';

  @override
  String get settingsFormatGroupFolder => '漫画文件夹';

  @override
  String get settingsFormatGroupPdf => 'PDF';

  @override
  String get settingsFormatGroupEpub => 'EPUB';

  @override
  String get settingsFormatGroupArchive => '漫画压缩包';

  @override
  String get settingsDisableAllFormatsConfirmTitle => '关闭全部格式？';

  @override
  String get settingsDisableAllFormatsConfirmContent =>
      '保存后，下次库同步将清空当前本地库中的全部 Comic。确定继续？';

  @override
  String get currentLibraryLabel => '当前库';

  @override
  String get setCurrentLibrary => '设为当前库';

  @override
  String get settingsAutoUpdateLabel => '自动更新';

  @override
  String settingsCurrentVersion(String version) {
    return '当前版本 v$version';
  }

  @override
  String get settingsCurrentVersionLoading => '当前版本 …';

  @override
  String get settingsCheckForUpdatesLabel => '检查更新';

  @override
  String get settingsUpdateCheckFailed => '检查更新失败，请稍后重试';

  @override
  String get settingsUpdateUpToDate => '当前已是最新版本';

  @override
  String get libraryTabComics => '漫画';

  @override
  String get libraryTabSeries => '系列';

  @override
  String librarySeriesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个系列',
    );
    return '$_temp0';
  }

  @override
  String get librarySearchHint => '搜索…';

  @override
  String get librarySearchKeywordEmpty => '关键词不能为空';

  @override
  String get libraryFilterSortTooltip => '筛选、分组与排序';

  @override
  String libraryFilterCount(int count) {
    return '筛选 $count 项';
  }

  @override
  String libraryMoreConditions(int count) {
    return '另有 $count 项';
  }

  @override
  String get libraryClearFiltersKeepKeyword => '清除筛选，保留搜索词';

  @override
  String get libraryFilterSaveFailed => '筛选设置保存失败，请重试';

  @override
  String get libraryRandomSeriesExpired => '库内容已更新，刷新以重新随机排列系列';

  @override
  String get libraryClearAgeWarning => '同时解除年龄限制';

  @override
  String libraryIncludeSelection(String value) {
    return '包含 $value';
  }

  @override
  String libraryExcludeSelection(String value) {
    return '排除 $value';
  }

  @override
  String libraryRemoveSelection(String value) {
    return '移除$value';
  }

  @override
  String libraryFilterDictionaryEmpty(String group) {
    return '暂无$group';
  }

  @override
  String libraryFilterDictionaryFailed(String group) {
    return '$group加载失败';
  }

  @override
  String libraryReloadDictionary(String group) {
    return '重新加载$group';
  }

  @override
  String get librarySortAscending => '升序';

  @override
  String get librarySortDescending => '降序';

  @override
  String get libraryFilterSortSemantic => '打开筛选、分组与排序';

  @override
  String get libraryPageSizeTooltip => '每页数量';

  @override
  String get libraryPageSizeSemantic => '设置每页数量';

  @override
  String get libraryScanCancelledToast => '已取消扫描';

  @override
  String get libraryScanningDeep => '正在深度扫描…';

  @override
  String get libraryScanning => '正在扫描…';

  @override
  String get librarySyncQueued => '排队等待同步';

  @override
  String get librarySyncBlocked => '其他库正在同步，请稍后再试';

  @override
  String get libraryCancelSyncRun => '取消全部同步';

  @override
  String get libraryCancelScan => '取消扫描';

  @override
  String get libraryMoreActions => '更多操作';

  @override
  String get libraryMoreActionsSemantic => '打开更多操作';

  @override
  String get libraryRefresh => '刷新';

  @override
  String get libraryScan => '扫描';

  @override
  String get libraryDeepScan => '深度扫描';

  @override
  String get syncPlanReviewTitle => '确认同步内容';

  @override
  String get syncPlanReviewIntro =>
      '同步会更新漫画库。位置变更的漫画会保留阅读记录和元数据；移除仅影响库内记录，不会删除原文件。';

  @override
  String get syncPlanReviewLoading => '正在生成同步计划…';

  @override
  String get syncPlanBackground => '在后台继续';

  @override
  String get syncPlanCancel => '取消生成';

  @override
  String get syncPlanReady => '同步计划已就绪，点击查看';

  @override
  String get syncPlanDiscard => '放弃同步计划';

  @override
  String get syncPlanEmpty => '没有需要同步的变化';

  @override
  String get syncPlanStale => '同步计划已失效，请重新扫描。';

  @override
  String get syncPlanReopen => '可在首页的漫画库列表查看同步计划。';

  @override
  String get syncPlanReviewAdds => '将新增';

  @override
  String get syncPlanReviewRemoves => '将移除';

  @override
  String get syncPlanReviewEligibleMigrations => '已匹配位置变更';

  @override
  String get syncPlanReviewConfirmedMigrations => '已确认位置变更';

  @override
  String get syncPlanReviewPendingAmbiguous => '待确认配对';

  @override
  String get syncPlanReviewAmbiguousGateHint => '请确认每组待确认的漫画配对，再开始同步。';

  @override
  String get syncPlanReviewAmbiguousSection => '请确认这些漫画是否为同一部';

  @override
  String syncPlanReviewAmbiguousDigest(String digest) {
    return '相同内容（$digest）';
  }

  @override
  String get syncPlanReviewFromPath => '原位置';

  @override
  String get syncPlanReviewToPath => '新位置';

  @override
  String get syncPlanReviewStatusPending => '待确认';

  @override
  String get syncPlanReviewStatusConfirmed => '已确认';

  @override
  String get syncPlanReviewStatusRejected => '已拒绝';

  @override
  String get syncPlanReviewConfirmAction => '是同一部，保留记录';

  @override
  String get syncPlanReviewRejectAction => '不是，分别处理';

  @override
  String get syncPlanReviewRejectTitle => '按两部不同的漫画处理？';

  @override
  String get syncPlanReviewRejectBody =>
      '同步后，原位置的漫画会被移除，新位置的漫画会作为新漫画加入；阅读记录和元数据不会转移。';

  @override
  String get syncPlanReviewRejectConfirm => '分别处理';

  @override
  String get syncPlanReviewDetailsTitle => '查看变更明细';

  @override
  String get syncPlanReviewConfirmSync => '确认同步';

  @override
  String get syncPlanReviewConfirmSyncDisabled => '请先确认待处理配对';

  @override
  String get libraryScrollToTop => '回到顶部';

  @override
  String get libraryFilterSection => '筛选';

  @override
  String get libraryGroupSection => '分组';

  @override
  String get librarySortSection => '排序';

  @override
  String get libraryAgeRestrictionFilter => '年龄限制';

  @override
  String get libraryMediaTypeFilter => '媒体类型';

  @override
  String get librarySerializationStatusFilter => '连载状态';

  @override
  String get libraryLanguageFilter => '语言';

  @override
  String get libraryParodyFilter => '原作';

  @override
  String get libraryCharacterFilter => '角色';

  @override
  String get libraryTagFilter => '标签';

  @override
  String get libraryAuthorFilter => '作者';

  @override
  String get libraryOrganizeFilter => '整理';

  @override
  String get libraryNeedsMetadataOnlyFilter => '仅显示待补元数据';

  @override
  String get libraryMetadataFilterClear => '清除';

  @override
  String get libraryMetadataFilterSearchHint => '搜索…';

  @override
  String get libraryMetadataFilterEmpty => '无匹配项';

  @override
  String get libraryMetadataFilterIncludeAny => '满足任一';

  @override
  String get libraryMetadataFilterIncludeAll => '满足全部';

  @override
  String get libraryResetAllFilters => '恢复默认筛选、分组和排序';

  @override
  String get libraryComingSoon => '即将推出';

  @override
  String get libraryComicSortTitle => '标题';

  @override
  String get libraryComicSortCreatedAt => '添加时间';

  @override
  String get libraryComicSortLastUpdatedAt => '更新时间';

  @override
  String get libraryComicSortPublishedAt => '发布日期';

  @override
  String get libraryComicSortReadAt => '阅读时间';

  @override
  String get libraryComicSortFileSize => '文件大小';

  @override
  String get libraryComicSortPageCount => '页数';

  @override
  String get libraryExpandBySeries => '按系列展开';

  @override
  String get libraryGroupBySeries => '按系列分组';

  @override
  String get libraryGroupNone => '不分组';

  @override
  String get libraryGroupBySerializationStatus => '按连载状态分组';

  @override
  String get settingsPreferLibraryRootSeriesLabel => '置顶库根系列';

  @override
  String get settingsPreferLibraryRootSeriesDescription =>
      '在系列列表中，将库根系列固定显示在最前';

  @override
  String get settingsLibraryResourceProbeHintsLabel => '库资源探测提示';

  @override
  String get settingsLibraryResourceProbeHintsDescription =>
      '开启后会在首页空闲时检查库目录中的新增或变更资源，并显示资源数量；不会自动扫描入库。';

  @override
  String get librarySeriesSortName => '名称';

  @override
  String get librarySeriesSortComicCount => '漫画数量';

  @override
  String get librarySeriesSortRandom => '随机';

  @override
  String get libraryPreferLibraryRootSeries => '优先显示库根系列';

  @override
  String get filterAgeUnrestricted => '不限';

  @override
  String get filterAgeAllAges => '全年龄';

  @override
  String get filterAgeR18Only => 'R18';

  @override
  String get filterMediaTypePdf => 'PDF';

  @override
  String get filterMediaTypeEpub => 'EPUB';

  @override
  String get filterMediaTypeArchive => '压缩包';

  @override
  String get libraryScanComplete => '扫描完成';

  @override
  String get libraryDeepScanComplete => '深度扫描完成';

  @override
  String get libraryScanCompleteNoRoots => '扫描完成：未配置扫描路径';

  @override
  String get libraryDeepScanCompleteNoRoots => '深度扫描完成：未配置扫描路径';

  @override
  String libraryScanCompleteCleared(int count) {
    return '扫描完成：已移除 $count 项';
  }

  @override
  String libraryDeepScanCompleteCleared(int count) {
    return '深度扫描完成：已移除 $count 项';
  }

  @override
  String libraryScanCompleteStats(int added, int removed, int migrated) {
    return '扫描完成：新增 $added，移除 $removed，迁移 $migrated';
  }

  @override
  String libraryDeepScanCompleteStats(int added, int removed, int migrated) {
    return '深度扫描完成：新增 $added，移除 $removed，迁移 $migrated';
  }

  @override
  String libraryStartupScanCompleteStats(int added, int removed, int migrated) {
    return '应用启动时扫描完成：新增 $added，移除 $removed，迁移 $migrated';
  }

  @override
  String get searchEnterKeyword => '请输入关键词后按回车搜索';

  @override
  String searchLoadFailed(String error) {
    return '加载失败：$error';
  }

  @override
  String get searchBackToLibrary => '返回漫画库';

  @override
  String get searchScrollLeft => '向左滚动';

  @override
  String get searchScrollRight => '向右滚动';

  @override
  String comicDetailPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 页',
    );
    return '$_temp0';
  }

  @override
  String get comicDetailAuthors => '作者';

  @override
  String get comicDetailTags => '标签';

  @override
  String get comicDetailParodies => '原作';

  @override
  String get comicDetailCharacters => '角色';

  @override
  String get comicDetailResourceInfo => '资源信息';

  @override
  String get comicDetailResourceFormat => '资源格式';

  @override
  String get comicDetailResourceSize => '资源大小';

  @override
  String get comicDetailResourcePath => '资源路径';

  @override
  String get comicDetailAddedAt => '添加时间';

  @override
  String get comicDetailUpdatedAt => '更新时间';

  @override
  String get comicDetailRead => '阅读';

  @override
  String get comicDetailReadIncognito => '无痕阅读';

  @override
  String get comicDetailEditMetadata => '编辑';

  @override
  String get refreshMetadata => '刷新元数据';

  @override
  String get refreshMetadataComicSuccess => '已刷新元数据';

  @override
  String get refreshMetadataComicFailed => '刷新元数据失败';

  @override
  String get refreshMetadataBusy => '库同步或元数据刷新进行中';

  @override
  String get comicDetailShowInExplorer => '在资源管理器中打开';

  @override
  String get comicDetailShowInExplorerFailed => '无法在文件资源管理器中打开该项目';

  @override
  String get comicDetailDelete => '删除';

  @override
  String get comicDetailDeleteTitle => '删除漫画？';

  @override
  String comicDetailDeleteLocalConfirm(String title) {
    return '将从库中移除「$title」，并永久删除其在磁盘上的资源（文件或图片文件夹）。此操作不可撤销。';
  }

  @override
  String comicDetailDeleteRemoteConfirm(String title) {
    return '将从库中移除「$title」。不会删除远程资源。';
  }

  @override
  String get comicDetailDeleteLocalAcknowledge => '我了解磁盘上的资源将被永久删除';

  @override
  String get comicDetailCancel => '取消';

  @override
  String get comicDetailNotFound => '漫画不存在或已移除';

  @override
  String get comicDetailLoadFailedRetry => '加载失败，请重试';

  @override
  String get comicDetailGoToLibrary => '前往漫画库';

  @override
  String get comicDetailSeriesPrev => '上一本';

  @override
  String get comicDetailSeriesPrevSemantic => '系列上一本';

  @override
  String get comicDetailSeriesCatalog => '系列目录';

  @override
  String get comicDetailSeriesNext => '下一本';

  @override
  String get comicDetailSeriesNextSemantic => '系列下一本';

  @override
  String get seriesDetailEdit => '编辑系列';

  @override
  String get formSeriesItemSortOrderLabel => '排序序号';

  @override
  String get formSeriesItemSortOrderHint => '例如 1 或 1.5';

  @override
  String get formSeriesItemSortOrderInvalid => '请输入有效数字';

  @override
  String get seriesDetailNoComics => '系列内暂无漫画';

  @override
  String get seriesReorderEnter => '调整本页顺序';

  @override
  String get seriesReorderExit => '退出排序';

  @override
  String get seriesReorderSaving => '正在保存顺序…';

  @override
  String get seriesReorderConflict => '系列内容已变化，请核对最新顺序后重试';

  @override
  String get seriesReorderRefreshFailed => '顺序已保存，刷新失败';

  @override
  String get seriesReorderEarlier => '前移';

  @override
  String get seriesReorderLater => '后移';

  @override
  String seriesReorderSaved(Object position) {
    return '顺序已保存，本页第 $position 位';
  }

  @override
  String get seriesReorderLoadFailed => '无法加载系列漫画';

  @override
  String get seriesReorderActive => '调整顺序';

  @override
  String get seriesReorderPersistFailed => '保存漫画顺序失败';

  @override
  String get seriesDetailComicsLoadFailed => '漫画列表加载失败';

  @override
  String seriesDetailLoadFailed(String error) {
    return '加载失败：$error';
  }

  @override
  String get seriesDetailUnknown => '未知系列';

  @override
  String seriesDetailNotFound(String name) {
    return '未找到系列「$name」';
  }

  @override
  String seriesDetailVolumeCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 本',
    );
    return '$_temp0';
  }

  @override
  String seriesDetailVolumeProgress(int current, int total) {
    return '$current / 共 $total 本';
  }

  @override
  String seriesDetailPaginationPage(int page, int totalPages) {
    return '第 $page / $totalPages 页';
  }

  @override
  String get seriesDetailPaginationFirst => '首页';

  @override
  String get seriesDetailPaginationPrevious => '上一页';

  @override
  String get seriesDetailPaginationNext => '下一页';

  @override
  String get seriesDetailPaginationLast => '末页';

  @override
  String get serializationStatusOngoing => '连载中';

  @override
  String get serializationStatusEnded => '已完结';

  @override
  String get serializationStatusHiatus => '休刊';

  @override
  String get serializationStatusUnknown => '未知';

  @override
  String get readerSettingsTitle => '阅读设置';

  @override
  String get readerSettingsGeneral => '常规';

  @override
  String get readerSettingsReadingMode => '阅读模式';

  @override
  String get readerAutoScroll => '自动滚动';

  @override
  String get readerSecondsPerScreen => '秒/屏';

  @override
  String get readerStartAutoScroll => '开始自动滚动';

  @override
  String get readerPauseAutoScroll => '暂停自动滚动';

  @override
  String get readerSettingsAutoPlay => '自动翻页';

  @override
  String get readerSettingsAutoPlayMode => '翻页范围';

  @override
  String get readerSettingsPlayInterval => '翻页间隔';

  @override
  String get readerSettingsSecondsSuffix => '秒';

  @override
  String get autoPlayModeComicOnce => '本话一次';

  @override
  String get autoPlayModeComicLoop => '本话循环';

  @override
  String get autoPlayModeSeriesOnce => '系列一次';

  @override
  String get autoPlayModeSeriesLoop => '系列循环';

  @override
  String get readerSettingsPagedOptions => '翻页模式';

  @override
  String get readerSettingsWebtoonOptions => '条漫模式';

  @override
  String get readerSettingsZoomMode => '缩放模式';

  @override
  String get readerSettingsPageLayout => '页面布局';

  @override
  String get readerSettingsPageDirection => '翻页方向';

  @override
  String get readerSettingsSideMargin => '侧边留白';

  @override
  String get readerSettingsPageGap => '页间空隙';

  @override
  String readerSettingsMarginPercent(int percent) {
    return '$percent%';
  }

  @override
  String get readingModeCategoryPaged => '翻页';

  @override
  String get readingModeCategoryWebtoon => '条漫';

  @override
  String get readingModePaged => '翻页';

  @override
  String get readingModeWebtoon => '条漫';

  @override
  String get readingModeDualPage => '双页';

  @override
  String get readingModePagedSingle => '单页';

  @override
  String get readingModePagedDual => '双页';

  @override
  String get readerZoomFitScreen => '适应屏幕';

  @override
  String get readerZoomFitWidth => '适应宽度';

  @override
  String get readerZoomFitHeight => '适应高度';

  @override
  String get readerZoomSmartFill => '智能填充';

  @override
  String get readerZoomOriginalSize => '原始大小';

  @override
  String get pageReadingDirectionLtr => '从左到右';

  @override
  String get pageReadingDirectionRtl => '从右到左';

  @override
  String get readerSetComicCover => '将当前页设为漫画封面';

  @override
  String get readerSetSeriesCover => '将当前页设为系列封面';

  @override
  String get readerCopyPageImage => '复制图片';

  @override
  String get readerMore => '更多';

  @override
  String get readerMoreSemantic => '更多阅读选项';

  @override
  String get readerStateNotReady => '阅读状态未就绪';

  @override
  String get readerCopyPageImageSuccess => '已复制图片';

  @override
  String get readerComicCoverSet => '已设为漫画封面';

  @override
  String readerComicCoverSetFailed(String error) {
    return '设置漫画封面失败：$error';
  }

  @override
  String get readerSeriesCoverSet => '已设为系列封面';

  @override
  String readerSeriesCoverSetFailed(String error) {
    return '设置系列封面失败：$error';
  }

  @override
  String get readerBackSemantic => '返回上一页';

  @override
  String get readerExitFullscreen => '退出全屏';

  @override
  String get readerEnterFullscreen => '全屏';

  @override
  String get readerExitFullscreenSemantic => '退出全屏';

  @override
  String get readerEnterFullscreenSemantic => '进入全屏';

  @override
  String get readerOpenSettingsSemantic => '打开阅读设置';

  @override
  String get readerSeriesCatalog => '系列目录';

  @override
  String get readerPrevPage => '上一页';

  @override
  String get readerNextPage => '下一页';

  @override
  String get readerDisableAutoPlay => '关闭自动翻页';

  @override
  String get readerEnableAutoPlay => '开启自动翻页';

  @override
  String get readerInvalidParams => '阅读参数错误：缺少 comic_id';

  @override
  String get readerSeriesAdvancePrompt => '再次翻页将进入下一卷';

  @override
  String get readerSeriesRetreatPrompt => '再次翻页将进入上一卷';

  @override
  String get readerNoImages => '暂无图片';

  @override
  String get readerOpenResourceNotFound => '找不到漫画资源。文件可能已被移动或删除，或路径已失效。';

  @override
  String get readerOpenRemoteUnreachable => '无法连接远程书库。请检查网络与服务器地址。';

  @override
  String get readerOpenRemoteAuthFailed => '远程书库认证失败。请检查用户名与密码。';

  @override
  String get readerOpenTimedOut => '打开超时。资源所在位置可能不可达或响应过慢。';

  @override
  String get readerOpenInvalidContent => '漫画内容无效或没有可阅读的页面。';

  @override
  String get readerOpenLoadFailed => '打开阅读失败。';

  @override
  String get readerOpenBackToDetail => '返回详情';

  @override
  String get readerViewportPagesFailed => '无法加载页面列表。';

  @override
  String readerPageLoading(int page) {
    return '正在加载第 $page 页';
  }

  @override
  String readerPageLoadFailed(int page) {
    return '第 $page 页加载失败';
  }

  @override
  String get readerRetryPage => '重试此页';

  @override
  String get metadataTabAuthors => '作者';

  @override
  String get metadataTabTags => '标签';

  @override
  String get metadataTabParodies => '原作';

  @override
  String get metadataTabCharacters => '角色';

  @override
  String get metadataAddAuthor => '添加作者';

  @override
  String get metadataAddTag => '添加标签';

  @override
  String get metadataAddParody => '添加原作';

  @override
  String get metadataAddCharacter => '添加角色';

  @override
  String get metadataAdd => '添加';

  @override
  String get metadataRename => '重命名';

  @override
  String get metadataMerge => '合并';

  @override
  String get metadataMergeConfirmTitle => '确认合并';

  @override
  String metadataMergeConfirmBody(int sourceCount, String target) {
    return '将 $sourceCount 个标签合并到「$target」？来源标签的漫画附着会转移到目标，来源标签将被删除。';
  }

  @override
  String get metadataMergeConfirmDontAskAgain => '以后不再提示';

  @override
  String get metadataMergeCompletedToast => '合并完成';

  @override
  String metadataMergeSelectionLabel(int count) {
    return '合并 $count 项';
  }

  @override
  String get metadataDelete => '删除';

  @override
  String get metadataMoreActions => '更多操作';

  @override
  String get metadataAllAuthors => '全部作者';

  @override
  String get metadataAllTags => '全部标签';

  @override
  String get metadataAllParodies => '全部原作';

  @override
  String get metadataAllCharacters => '全部角色';

  @override
  String metadataTotalCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '共 $count 条',
    );
    return '$_temp0';
  }

  @override
  String metadataAuthorCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位作者',
    );
    return '$_temp0';
  }

  @override
  String metadataTagCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个标签',
    );
    return '$_temp0';
  }

  @override
  String metadataParodyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 部原作',
    );
    return '$_temp0';
  }

  @override
  String metadataCharacterCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 位角色',
    );
    return '$_temp0';
  }

  @override
  String get navRailExpand => '展开导航';

  @override
  String get navRailCollapse => '收起导航';

  @override
  String paginationPageSemantic(int page) {
    return '第 $page 页';
  }

  @override
  String get metadataRenameAuthor => '重命名作者';

  @override
  String get metadataRenameTag => '重命名标签';

  @override
  String get metadataRenameParody => '重命名原作';

  @override
  String get metadataRenameCharacter => '重命名角色';

  @override
  String get metadataNewName => '新名称';

  @override
  String get metadataRenameAuthorHint => '输入新的作者名称…';

  @override
  String get metadataRenameTagHint => '输入新的标签名称…';

  @override
  String get metadataRenameParodyHint => '输入新的原作名称…';

  @override
  String get metadataRenameCharacterHint => '输入新的角色名称…';

  @override
  String get metadataNameLabel => '名称';

  @override
  String get metadataAddAuthorHint => '输入作者名称…';

  @override
  String get metadataAddTagHint => '输入标签名称…';

  @override
  String get metadataAddParodyHint => '输入原作名称…';

  @override
  String get metadataAddCharacterHint => '输入角色名称…';

  @override
  String get metadataAuthorDeletedToast => '已删除作者';

  @override
  String get metadataTagDeletedToast => '已删除标签';

  @override
  String get metadataParodyDeletedToast => '已删除原作';

  @override
  String get metadataCharacterDeletedToast => '已删除角色';

  @override
  String get metadataAuthorsEmptyTitle => '暂无作者';

  @override
  String get metadataAuthorsEmptyHint => '你可以从这里添加、重命名或删除作者。';

  @override
  String get metadataTagsEmptyTitle => '暂无标签';

  @override
  String get metadataTagsEmptyHint => '你可以从这里添加、重命名或删除标签。';

  @override
  String get metadataParodiesEmptyTitle => '暂无原作';

  @override
  String get metadataParodiesEmptyHint => '你可以从这里添加、重命名或删除原作。';

  @override
  String get metadataCharactersEmptyTitle => '暂无角色';

  @override
  String get metadataCharactersEmptyHint => '你可以从这里添加、重命名或删除角色。';

  @override
  String get metadataAuthorsNoMatchTitle => '未找到匹配的作者';

  @override
  String get metadataTagsNoMatchTitle => '未找到匹配的标签';

  @override
  String get metadataParodiesNoMatchTitle => '未找到匹配的原作';

  @override
  String get metadataCharactersNoMatchTitle => '未找到匹配的角色';

  @override
  String get metadataSearchNoMatchHint => '试试其他关键词，或清空搜索';

  @override
  String get metadataAttachedComicsCaption => '附着漫画数';

  @override
  String get metadataLoadingMore => '正在加载更多…';

  @override
  String get metadataLoadMore => '加载更多';

  @override
  String get metadataListEnd => '已显示全部';

  @override
  String get metadataDeleteAllTags => '删除所有';

  @override
  String get metadataTagsDeletedAllToast => '已删除全部标签';

  @override
  String get metadataImportTagDictionaryMenuLabel => '导入标签字典';

  @override
  String get metadataImportTagDictionaryPickDialogTitle => '选择标签字典 JSON';

  @override
  String get metadataImportTagDictionaryInvalidFile => '请选择有效的 JSON 标签字典文件';

  @override
  String get metadataImportTagDictionaryDialogTitle => '导入标签字典';

  @override
  String get metadataImportTagDictionaryDialogBody => '正在下载标签字典并写入全局 Tag…';

  @override
  String get metadataImportTagDictionaryDialogBodyLocal => '正在写入全局 Tag…';

  @override
  String metadataImportTagDictionarySummary(
    int added,
    int skippedExisting,
    int skippedFiltered,
  ) {
    return '新增 $added 条，已存在跳过 $skippedExisting 条，过滤/空名/去重跳过 $skippedFiltered 条';
  }

  @override
  String get commonCancel => '取消';

  @override
  String get commonToggleOn => '开启';

  @override
  String get commonToggleOff => '关闭';

  @override
  String get commonSave => '保存';

  @override
  String get commonSaveChanges => '保存更改';

  @override
  String get commonClose => '关闭';

  @override
  String get commonRefresh => '刷新';

  @override
  String get commonConfirm => '确认';

  @override
  String get commonDelete => '删除';

  @override
  String get commonRemove => '移除';

  @override
  String get commonClear => '清空';

  @override
  String get commonRetry => '重试';

  @override
  String get commonOk => '确定';

  @override
  String get commonLoadFailed => '加载失败';

  @override
  String get commonBack => '返回';

  @override
  String get commonSavedToast => '已保存';

  @override
  String get commonSaveFailedToast => '保存失败';

  @override
  String get dialogEditSeriesTitle => '编辑系列';

  @override
  String get dialogEditMetadataTitle => '编辑元数据';

  @override
  String get dialogEditMetadataTabGeneral => '常规';

  @override
  String get dialogEditMetadataTabAuthorsTags => '作者&标签';

  @override
  String get dialogEditMetadataTabFieldLocks => '字段锁';

  @override
  String get dialogEditMetadataTabContent => '内容';

  @override
  String get smartFacetMatchToggleLabel => '智能匹配';

  @override
  String get smartFacetMatchHintTooltip => '由智能匹配推荐';

  @override
  String get formSeriesNameLabel => '系列名称';

  @override
  String get formSeriesSerializationStatusLabel => '连载状态';

  @override
  String get formSeriesTotalCountLabel => '漫画总数';

  @override
  String get formSeriesTotalCountHint => '留空表示不设置';

  @override
  String get formComicTitleLabel => '漫画标题';

  @override
  String get formComicTitleHint => '修改漫画标题';

  @override
  String get formComicDescriptionLabel => '概要';

  @override
  String get formComicDescriptionHint => '添加漫画简介…';

  @override
  String get formPublishedDateLabel => '发布日期';

  @override
  String get formLanguagesLabel => '语言';

  @override
  String get comicLanguageChinese => '中文';

  @override
  String get comicLanguageJapanese => '日语';

  @override
  String get comicLanguageEnglish => '英语';

  @override
  String get comicLanguageKorean => '韩语';

  @override
  String get comicLanguageSpanish => '西班牙语';

  @override
  String get comicLanguageOther => '其他';

  @override
  String get formAgeRestrictionLabel => '年龄限制';

  @override
  String get formDatePickerHint => '选择发布日期';

  @override
  String get formDatePickerHelp => '选择发布日期';

  @override
  String get formDateFieldLabel => '日期';

  @override
  String get formDateFieldHint => '年/月/日';

  @override
  String get formDateInvalidFormat => '日期格式无效';

  @override
  String get formDateOutOfRange => '日期超出可选范围';

  @override
  String get formDateClearTooltip => '清空日期';

  @override
  String get formAuthorSelectPlaceholder => '选择或输入作者…';

  @override
  String get formAuthorListLoadFailed => '作者列表加载失败';

  @override
  String get formAuthorEmptyCatalog => '暂无作者';

  @override
  String get formAuthorEmptyRemaining => '没有更多可选';

  @override
  String get formParodySelectPlaceholder => '选择或输入原作…';

  @override
  String get formParodyListLoadFailed => '原作列表加载失败';

  @override
  String get formParodyEmptyCatalog => '暂无原作';

  @override
  String get formParodyEmptyRemaining => '没有更多可选';

  @override
  String get formCharacterSelectPlaceholder => '选择或输入角色…';

  @override
  String get formCharacterListLoadFailed => '角色列表加载失败';

  @override
  String get formCharacterEmptyCatalog => '暂无角色';

  @override
  String get formCharacterEmptyRemaining => '没有更多可选';

  @override
  String get formTagSelectPlaceholder => '选择或输入标签…';

  @override
  String get formTagListLoadFailed => '标签列表加载失败';

  @override
  String get formTagEmptyCatalog => '暂无标签';

  @override
  String get formTagEmptyRemaining => '没有更多可选';

  @override
  String get scanDialogTitle => '扫描漫画库';

  @override
  String get scanBackgroundAction => '后台扫描';

  @override
  String get scanPreparing => '准备中…';

  @override
  String get scanGeneratingThumbnails => '正在生成缩略图…';

  @override
  String scanProgressSimple(int done, int total) {
    return '$done / $total';
  }

  @override
  String scanProgressWithFailed(int done, int total, int failed) {
    return '$done / $total · 失败 $failed';
  }

  @override
  String get scanSyncing => '同步中…';

  @override
  String get scanWritingDb => '正在写入数据库…';

  @override
  String get scanClearingLibrary => '正在清空漫画库…';

  @override
  String get scanScanningFiles => '正在扫描文件…';

  @override
  String scanAcceptedFilesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已接受 $count 个文件',
    );
    return '$_temp0';
  }

  @override
  String get scanComplete => '同步完成';

  @override
  String get scanFailed => '同步失败';

  @override
  String get scanCancelled => '已取消扫描';

  @override
  String scanBackgroundThumbnails(int done, int total, String failedSuffix) {
    return '后台生成缩略图 $done / $total$failedSuffix';
  }

  @override
  String scanThumbnailFailedSuffix(int count) {
    return ' · 缩略图失败 $count';
  }

  @override
  String get scanDoneNoRoots => '未配置有效路径，库中无漫画，同步已完成。';

  @override
  String get scanDoneCleared => '已清空现有漫画数据。';

  @override
  String scanDoneStats(int removed, int added, int kept, String thumbSuffix) {
    return '同步完成 · 移除 $removed · 新增 $added · 保留 $kept$thumbSuffix';
  }

  @override
  String updateNewVersionTitle(String version) {
    return '发现新版本 v$version';
  }

  @override
  String updatePublishedOn(String date) {
    return '发布于 $date';
  }

  @override
  String get updateRemindLater => '稍后';

  @override
  String get updateViewDetails => '查看详情';

  @override
  String get updateNow => '更新';

  @override
  String get updateManualDownloadToast => '请手动下载适合您系统的安装包';

  @override
  String get updateDownloadingTitle => '正在下载更新';

  @override
  String get updateDownloadFailed => '下载失败，请重试';

  @override
  String get confirmDeleteTagsTitle => '确认删除';

  @override
  String confirmDeleteTagsContent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将删除 $count 个标签，并同时从所有漫画中移除这些标签。此操作不可撤销。',
    );
    return '$_temp0';
  }

  @override
  String get confirmDeleteNamedFacetTitle => '确认删除';

  @override
  String confirmDeleteNamedFacetContent(String name, int count) {
    return '将删除「$name」，并解除与 $count 本漫画的附着。此操作不可撤销。';
  }

  @override
  String homeLibraryDeleteConfirmTitle(String name) {
    return '删除「$name」？';
  }

  @override
  String get homeLibraryDeleteConfirmBody => '将从应用中移除此库。漫画文件会保留在原位置。';

  @override
  String get homeLibraryDeleteConfirmAcknowledge => '我了解不会删除漫画文件';

  @override
  String get homeLibraryManagementSectionTitle => '我的漫画库';

  @override
  String homeLibraryManagementCountSubtitle(int count) {
    return '共 $count 个库';
  }

  @override
  String get homeLibraryLastSyncLabel => '上次同步';

  @override
  String get homeLibraryScanInProgressHint => '扫描进行中…';

  @override
  String get homeLibraryMetadataRefreshInProgressHint => '元数据刷新中…';

  @override
  String homeLibrarySyncWarningHint(int staleDays) {
    return '已超过 $staleDays 天未同步';
  }

  @override
  String get homeLibrarySyncRecommendedHint => '建议同步';

  @override
  String get homeLibraryUnreachableHint => '无法连接远程库';

  @override
  String get confirmClearHistoryTitle => '确认清空';

  @override
  String get confirmClearHistoryContent => '将清空全部阅读历史记录。此操作不可撤销。';

  @override
  String get breadcrumbReturnLibrary => '返回漫画库';

  @override
  String breadcrumbReturnLibraryWithTrail(String trail) {
    return '返回漫画库，当前：$trail';
  }

  @override
  String get diagnosticModeBannerMessage => '诊断模式已开启 · 正在记录更详细日志';

  @override
  String get diagnosticModeDisable => '关闭';

  @override
  String get sidebarCollapse => '收起侧边栏';

  @override
  String get sidebarExpand => '展开侧边栏';

  @override
  String get filterAdvancedTitle => '高级筛选';

  @override
  String filterResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个结果',
    );
    return '$_temp0';
  }

  @override
  String get sortAndViewTitle => '排序与视图';

  @override
  String get contentRatingUnknown => '未知';

  @override
  String get contentRatingSafe => '全年龄';

  @override
  String get contentRatingR18 => 'NSFW';

  @override
  String get relativeTimeJustNow => '刚刚';

  @override
  String relativeTimeMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 分钟前',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 小时前',
    );
    return '$_temp0';
  }

  @override
  String relativeTimeDaysAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 天前',
    );
    return '$_temp0';
  }

  @override
  String readingProgressPage(int page) {
    return '第 $page 页';
  }

  @override
  String readingProgressPageOfTotal(int current, int total) {
    return '$current/$total';
  }

  @override
  String get historyGoToComicDetail => '跳转到详情页';

  @override
  String get historyDeleteRecord => '删除';

  @override
  String bootstrapStartupFailed(String error) {
    return '启动失败：$error';
  }

  @override
  String get catalogSelectionEnter => '选择漫画';

  @override
  String get catalogSelectionExit => '取消';

  @override
  String get catalogSelectionSelectPage => '全选本页';

  @override
  String get catalogSelectionClear => '清除选择';

  @override
  String get catalogSelectionEditMetadata => '编辑元数据';

  @override
  String catalogSelectionSelectedCount(int count) {
    return '已选 $count 本';
  }

  @override
  String bulkEditMetadataTitle(int count) {
    return '批量编辑 · $count 本';
  }

  @override
  String get bulkEditMetadataConfirmTitle => '确认批量保存？';

  @override
  String bulkEditMetadataConfirmBody(int comicCount, int fieldCount) {
    return '将对 $comicCount 本漫画应用 $fieldCount 个启用字段。';
  }

  @override
  String get bulkEditMetadataFieldTags => '标签';

  @override
  String get bulkEditMetadataFieldAuthors => '作者';

  @override
  String get bulkEditMetadataFieldLanguages => '语言';

  @override
  String get bulkEditMetadataFieldParodies => '原作';

  @override
  String get bulkEditMetadataFieldCharacters => '角色';

  @override
  String get bulkEditMetadataFieldContentRating => '内容分级';

  @override
  String get bulkEditMetadataFieldDescription => '概要';

  @override
  String get bulkEditMetadataFieldPublishedAt => '发布日期';

  @override
  String get bulkEditMetadataOpClear => '清除';

  @override
  String get seriesDetailEditMembersMetadata => '批量编辑元数据';

  @override
  String get bulkEditMetadataOpAdd => '添加';

  @override
  String get bulkEditMetadataOpRemove => '移除';

  @override
  String get bulkEditMetadataOpReplace => '替换';

  @override
  String get bulkEditMetadataMixedValues => '多种值';

  @override
  String get bulkEditMetadataOperationLabel => '操作';

  @override
  String get bulkEditMetadataCancelBatch => '取消批量编辑';

  @override
  String bulkEditMetadataBusy(int count) {
    return '正在批量编辑 $count 本漫画…';
  }

  @override
  String bulkEditMetadataBatchDone(int succeeded, int failed, int unchanged) {
    return '批量编辑完成：已更新 $succeeded，失败 $failed，无变化 $unchanged';
  }

  @override
  String bulkEditMetadataBatchCancelled(
    int succeeded,
    int failed,
    int unchanged,
  ) {
    return '已取消批量编辑（已更新 $succeeded，失败 $failed，无变化 $unchanged）';
  }

  @override
  String get bulkEditMetadataSelectFieldHint => '在左侧选择要编辑的字段';

  @override
  String bulkEditMetadataFieldSummaryCount(String opLabel, int count) {
    return '$opLabel · $count 项';
  }

  @override
  String get bulkEditMetadataFieldSummaryReplace => '替换';

  @override
  String get bulkEditMetadataFieldSummaryClear => '清除';

  @override
  String get navTrash => '回收站';

  @override
  String get readerOpenComicTrashed => '该漫画已删除，恢复后才能阅读。';

  @override
  String comicTrashConfirmContent(String title) {
    return '「$title」将移入「回收站」，可随时在那里恢复。';
  }

  @override
  String get comicTrashedToast => '已移入「回收站」';

  @override
  String trashPageSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '共 $count 本 • 可恢复或永久删除',
    );
    return '$_temp0';
  }

  @override
  String get trashEmptyTitle => '回收站是空的';

  @override
  String get trashEmptyDescription => '删除的漫画会先放进回收站，可恢复或永久删除。';

  @override
  String get trashRestore => '恢复';

  @override
  String get trashPurge => '永久删除';

  @override
  String get trashPurgeAll => '全部删除';

  @override
  String get trashRestoreAll => '全部恢复';

  @override
  String get trashRestoreSelected => '恢复选中';

  @override
  String get trashPurgeSelected => '删除选中';

  @override
  String trashSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已选 $count 本',
    );
    return '$_temp0';
  }

  @override
  String trashDeletedAt(String time) {
    return '删除于 $time';
  }

  @override
  String get trashBadgeLocal => '本地';

  @override
  String get trashBadgeRemote => '远程';

  @override
  String trashRestoredToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已恢复 $count 本漫画',
    );
    return '$_temp0';
  }

  @override
  String trashPurgeSucceededToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已永久删除 $count 本漫画',
    );
    return '$_temp0';
  }

  @override
  String trashPurgePartialToast(int succeeded, int failed) {
    return '已永久删除 $succeeded 本，$failed 本失败（仍保留在「回收站」中）';
  }

  @override
  String trashPurgeFailedToast(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 本永久删除失败，仍保留在「回收站」中',
    );
    return '$_temp0';
  }

  @override
  String get comicPurgeTitle => '永久删除漫画？';

  @override
  String comicPurgeLocalBatchConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将从库中移除 $count 本漫画，并永久删除其在磁盘上的资源（文件或图片文件夹）。此操作不可撤销。',
    );
    return '$_temp0';
  }

  @override
  String comicPurgeRemoteBatchConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '将从库中移除 $count 本远程漫画。仅从库中移除，不会删除远程资源。',
    );
    return '$_temp0';
  }

  @override
  String comicPurgeMixedConfirm(int localCount, int remoteCount) {
    return '$localCount 本本地漫画将永久删除磁盘文件；$remoteCount 本远程漫画仅从库中移除，不会删除远程资源。此操作不可撤销。';
  }

  @override
  String get comicPurgeRemoteAcknowledge => '我了解将从库中永久移除，此操作不可撤销';

  @override
  String get comicPurgeImpactSection => '影响预览';

  @override
  String get comicPurgeImpactLocalCount => '本地漫画';

  @override
  String get comicPurgeImpactRemoteCount => '远程漫画';

  @override
  String get comicPurgeImpactDiskSize => '磁盘资源总量';

  @override
  String comicPurgeImpactDiskSizeWithUnknown(String size, int unknownCount) {
    return '$size（$unknownCount 个大小未知）';
  }

  @override
  String comicPurgeImpactDiskSizePartial(String size) {
    return '$size（仅基于已加载项）';
  }

  @override
  String comicPurgeImpactDiskSizePartialWithUnknown(
    String size,
    int unknownCount,
  ) {
    return '$size（仅基于已加载项；$unknownCount 个大小未知）';
  }

  @override
  String get comicPurgeImpactPaths => '受影响路径';

  @override
  String comicPurgeImpactPathsMore(int count) {
    return '另有 $count 项未列出';
  }

  @override
  String get authorDetailTitle => '作者';

  @override
  String get authorDetailVerified => '认证作者';

  @override
  String get authorDetailAddLink => '添加链接';

  @override
  String get authorDetailLinkPasteHint => '链接';

  @override
  String get authorDetailOpeningFilePicker => '正在打开文件选择器…';

  @override
  String get authorDetailUploadingImage => '正在上传图片…';

  @override
  String get authorDetailPlatformPixiv => 'Pixiv';

  @override
  String get authorDetailPlatformX => 'X';

  @override
  String get authorDetailPlatformPatreon => 'Patreon';

  @override
  String get authorDetailPlatformFanbox => 'FANBOX';

  @override
  String get authorDetailPlatformDiscord => 'Discord';

  @override
  String get authorDetailPlatformOther => '其他';

  @override
  String get authorDetailDeleteLink => '删除链接';

  @override
  String authorDetailDeleteLinkConfirm(String label) {
    return '删除链接「$label」？';
  }

  @override
  String authorDetailLinkTooltip(String url) {
    return '$url';
  }

  @override
  String authorDetailComicsSection(int count) {
    return '漫画 · $count';
  }

  @override
  String get authorDetailComicsEmpty => '暂无漫画';

  @override
  String get authorDetailViewInSearch => '在搜索中查看';

  @override
  String get authorDetailRename => '重命名';

  @override
  String get authorDetailEditTitle => '编辑作者';

  @override
  String get authorDetailDisplayNameLabel => '名称';

  @override
  String get authorDetailNameEmpty => '显示名不能为空';

  @override
  String get authorDetailNameDuplicate => '该显示名已被其他作者使用';

  @override
  String get authorDetailLinksSection => '链接';

  @override
  String get authorDetailImageReadFailed => '无法读取所选图片';

  @override
  String get authorDetailInvalidUrl => '请输入以 http:// 或 https:// 开头且含主机名的链接';

  @override
  String get authorDetailInvalidProfileUrl => '创作平台链接须为主页资料页地址';

  @override
  String get authorDetailOpenLinkFailed => '无法打开链接';

  @override
  String get mediaTitle => '媒体';

  @override
  String get mediaSubtitle => '查看存储空间与维护状态。';

  @override
  String get mediaCountHelp => '统计口径';

  @override
  String get mediaCountExplainer =>
      '馆藏条目为可见的漫画或图集；资源按唯一身份去重。文件数不展开压缩包，图像页数包含资源中的图像页。统计不含漫画回收站。资源大小仅合计已知值，未知大小不按零计算，也不代表精确磁盘占用。';

  @override
  String get mediaCheckHelp => '关于资源检查';

  @override
  String get mediaAnalysisRefreshFailed => '资源概况更新失败，当前显示上次获取的统计。';

  @override
  String get mediaAnalysisSection => '资源概览';

  @override
  String get mediaCatalogEntryCount => '馆藏条目';

  @override
  String get mediaObservationExplainer =>
      '只有点击“检查”才会更新资源检查结果。漫画库同步不会刷新此结果；检查只记录资源状态，不会修改馆藏或删除文件。';

  @override
  String get mediaUnclassifiedSection => 'Unclassified resource';

  @override
  String get mediaUnclassifiedTitle => '未分类资源';

  @override
  String mediaUnclassifiedCaption(String rootCount, String underSetCount) {
    return '库根 $rootCount · Image set 下 $underSetCount（不计入 Catalog entry count）';
  }

  @override
  String get mediaUnclassifiedNoImageSetLibraries =>
      '当前没有 Local Image set library。';

  @override
  String get mediaImageSetTrashSection => 'Image set trash';

  @override
  String get mediaImageSetTrashTitle => '图集回收站';

  @override
  String get mediaImageSetTrashCaption =>
      '已 trash 的 Image set 数量；清理/purge 不由 Media 执行。';

  @override
  String get mediaResourceCount => '资源';

  @override
  String get mediaFileCount => '文件';

  @override
  String get mediaImagePageCount => '图像页';

  @override
  String get mediaResourceTotalSize => '已知资源总大小';

  @override
  String get mediaStorageUnavailable => '卷容量未获取';

  @override
  String get mediaStorageUnavailableCaption => '无法读取以下库所在卷的容量，已有资源统计仍可查看。';

  @override
  String get mediaStorageCapacityUnavailable => '卷容量暂不可用，已有资源统计仍可查看。';

  @override
  String get mediaStorageRetry => '重试读取卷容量';

  @override
  String get mediaStorageRemoteLibraries => '远程库';

  @override
  String get mediaStorageRemoteCaption => '仅显示资源统计，不包含远程磁盘容量。';

  @override
  String get mediaStorageLibrarySizes => '各库资源已知大小';

  @override
  String mediaStorageTotal(String size) {
    return '总容量 $size';
  }

  @override
  String mediaStorageUsed(String size) {
    return '已用 $size';
  }

  @override
  String mediaStorageAvailable(String size) {
    return '可用 $size';
  }

  @override
  String mediaStorageKnownSize(String size) {
    return '已知 $size';
  }

  @override
  String get mediaStorageSection => '存储空间';

  @override
  String get mediaStorageCaption => '资源大小按已知值统计，并非精确磁盘占用；卷空间来自系统容量查询。';

  @override
  String get mediaStorageEmpty => '暂无媒体库可展示存储信息。';

  @override
  String mediaStorageVolumeSummary(String used, String total) {
    return '$used / $total';
  }

  @override
  String mediaStorageLibraryTooltip(String name, String size, String percent) {
    return '$name：$size（$percent%）';
  }

  @override
  String mediaStorageOtherTooltip(String size, String percent) {
    return '卷上其它占用：$size（$percent%）';
  }

  @override
  String mediaStorageFreeTooltip(String size, String percent) {
    return '可用：$size（$percent%）';
  }

  @override
  String mediaRemoteResourceSize(String size) {
    return '远程库资源大小：$size';
  }

  @override
  String mediaResourceSizeUnknown(int count) {
    return '$count 个大小未知';
  }

  @override
  String mediaLastChecked(String time) {
    return '上次检查：$time';
  }

  @override
  String get mediaLastCheckedNever => '尚未检查';

  @override
  String get mediaObservationCached => '显示上次检查结果，非实时扫描。';

  @override
  String get mediaCheckAction => '检查';

  @override
  String get mediaReconciliationSection => '资源检查';

  @override
  String get mediaFindingUnchecked => '未检查';

  @override
  String get mediaFindingMissing => '资源缺失';

  @override
  String get mediaFindingChanged => '资源有变化';

  @override
  String get mediaFindingInaccessible => '不可访问';

  @override
  String get mediaChecking => '正在检查…';

  @override
  String get mediaCheckFailed => '检查失败，请重试。';

  @override
  String get writebackTitle => '自动将元数据写入原文件';

  @override
  String get writebackDescription =>
      '将应用内元数据写入原始漫画资源。开启后自动处理已有漫画；压缩包可能重写，其他软件可以读取这些信息。失败会自动重试。';

  @override
  String get writebackConfirmTitle => '允许修改原始资源？';

  @override
  String get writebackEnable => '开启自动写入';

  @override
  String get writebackDisabled => '已关闭';

  @override
  String get writebackPending => '待处理';

  @override
  String get writebackProcessing => '处理中';

  @override
  String get writebackCompleted => '已完成';

  @override
  String get writebackFailed => '失败';

  @override
  String get writebackUnsupported => '当前版本不支持';

  @override
  String get writebackFailure => '文件元数据写入设置保存失败';

  @override
  String get mediaResourceTotal => '漫画资源';

  @override
  String mediaLocalScope(int count) {
    return '来自 $count 个本地库';
  }

  @override
  String get mediaWritten => '已写入原文件';

  @override
  String get mediaWrittenCaption => '当前元数据已保存到原始资源';

  @override
  String get mediaNotEnabled => '未开启自动写入';

  @override
  String get mediaNotEnabledCaption => '所属库尚未开启自动写入的资源';

  @override
  String get mediaWritingOverview => '原文件元数据写入';

  @override
  String get mediaWritingIntro => '这里汇总自动写入状态，不会实时逐字段比较原文件内容。';

  @override
  String get mediaWritingScopeDescription => '下方列出可参与自动写入的本地库。';

  @override
  String get mediaWritingCompletedPercentLabel => '可写入资源已完成';

  @override
  String mediaWritingCompletedOf(String completed, String writable) {
    return '$completed / $writable';
  }

  @override
  String mediaWritingRemaining(String count) {
    return '还有 $count 个资源待完成';
  }

  @override
  String get mediaWritingNoWritableResources => '当前没有可写入资源';

  @override
  String get mediaWritingNoLocalLibraries => '当前没有本地库可汇总写入状态。';

  @override
  String get mediaWritingNoResources => '当前本地库中没有需要写入的资源。';

  @override
  String get mediaWritingAllDisabled => '所有本地库都未开启自动写入。';

  @override
  String get mediaWritingAllUnsupported => '已开启写入的资源都不支持自动写入。';

  @override
  String get mediaWritingProcessing => '处理中';

  @override
  String get mediaWritingProcessingCaption => '等待或正在写入';

  @override
  String get mediaWritingNeedsAttention => '需要关注';

  @override
  String get mediaWritingCompletedCaption => '最近一次自动写入已成功';

  @override
  String mediaEnabledScope(int enabled, int total) {
    return '已在 $enabled / $total 个本地库开启';
  }

  @override
  String get mediaPendingCaption => '等待自动写入';

  @override
  String get mediaProcessingCaption => '正在将元数据写入原始资源';

  @override
  String get mediaFailedCaption => '应用运行期间会自动重试';

  @override
  String get mediaUnsupportedCaption => '当前版本无法写入的资源';

  @override
  String get mediaLibrarySettings => '选择本地库';

  @override
  String get mediaAutomaticInfo =>
      '自动写入默认关闭；开启后，应用内元数据会写入本地漫画原文件。任务和失败重试在应用运行期间自动执行。';

  @override
  String get mediaNoLocalLibraries => '添加本地库后，可在这里启用自动写入。';

  @override
  String get mediaRefreshFailed => '概况更新失败，当前显示上次获取的统计。';

  @override
  String get ingestTitle => '导入压缩包';

  @override
  String get ingestPickArchive => '压缩包';

  @override
  String get ingestPickTarget => '目标图集';

  @override
  String get ingestNoArchives => '没有可导入的压缩包';

  @override
  String artworkPageCount(int count) {
    return '$count 页';
  }

  @override
  String get artworkEmptyAllTrashed => '此图集的作品都在回收站中';

  @override
  String get artworkEmptyAllTrashedHint => '请在图集的回收站区域恢复';

  @override
  String get artworkEmptyNoArtworks => '图片尚未整理为作品';

  @override
  String get artworkEmptyNoArtworksHint => '运行库同步以整理作品';

  @override
  String imageSetFacetMore(int count) {
    return '更多（$count）';
  }

  @override
  String get imageSetFacetLess => '收起';

  @override
  String get imageSetReadAll => '阅读全部';

  @override
  String get artworkReadThis => '阅读此作品';

  @override
  String get artworkTrash => '移入回收站';

  @override
  String artworkTrashConfirmContent(String title) {
    return '「$title」将移入回收站，可在本图集的回收站区域恢复。';
  }

  @override
  String get artworkTrashedToast => '作品已移入回收站';

  @override
  String get artworkEdit => '编辑作品';

  @override
  String get artworkSelectEnter => '多选';

  @override
  String get artworkSelectExit => '退出多选';

  @override
  String artworkSelectedCount(int count) {
    return '已选 $count 个';
  }

  @override
  String artworkSelectTrashConfirmContent(int count) {
    return '将 $count 个作品移入回收站？可在本图集的回收站区域恢复。';
  }

  @override
  String artworkSelectTrashedToast(int count) {
    return '已将 $count 个作品移入回收站';
  }

  @override
  String get artworkMerge => '合并';

  @override
  String get artworkMergeNeedTwo => '至少选择 2 个作品才能合并';

  @override
  String get artworkMergeConfirmTitle => '合并作品？';

  @override
  String artworkMergeConfirmContent(int count) {
    return '将 $count 个作品合并为第一个选中的作品：其余作品的页面与标签并入该作品，其余作品将被移除。';
  }

  @override
  String get artworkMergedToast => '作品已合并';

  @override
  String get imageSetTrashSectionTitle => '回收站';

  @override
  String get imageSetTrashArtworkTrashed => '作品在回收站中';

  @override
  String imageSetTrashPagesCount(int count) {
    return '回收站中 $count 页';
  }

  @override
  String get imageSetTrashRestore => '恢复';

  @override
  String get imageSetTrashPurge => '彻底删除';

  @override
  String get imageSetTrashPurgeConfirmTitle => '彻底删除？';

  @override
  String imageSetTrashPurgeConfirmContent(int count) {
    return '将永久删除 $count 页及其磁盘文件，此操作不可撤销。';
  }

  @override
  String get imageSetTrashPurgeDisabled =>
      '资源变更已关闭，无法彻底删除（会删除磁盘文件）。请在库设置中开启「允许资源变更」。';

  @override
  String get imageSetTrashRestoredToast => '已恢复';

  @override
  String get imageSetTrashPurgedToast => '已永久删除';

  @override
  String get imageSetTrashEmpty => '回收站是空的';

  @override
  String get artworkSplitToNew => '拆分为新作品';

  @override
  String get artworkMoveToArtwork => '移到其他作品';

  @override
  String get artworkSplitNeedKeepPage => '至少保留一页在本作品中';

  @override
  String get artworkSplitTitle => '拆分为新作品？';

  @override
  String artworkSplitHint(int count) {
    return '将 $count 页拆分为新作品。新作品会复制本作品的 Tag / Parody / Character，之后两边可独立修改。';
  }

  @override
  String get artworkSplitConfirm => '拆分';

  @override
  String get artworkSplitDone => '已拆分为新作品';

  @override
  String get artworkMoveTitle => '移到其他作品';

  @override
  String get artworkMoveNoTargets => '图集内没有其他作品';

  @override
  String get artworkMoveConfirmTitle => '移动页面？';

  @override
  String artworkMoveConfirmContent(int count, String title) {
    return '将 $count 页移到「$title」。';
  }

  @override
  String get artworkMoveEmptiesSource =>
      '本作品将没有页面并被移除，其 Tag / Parody / Character 会并入目标作品。';

  @override
  String get artworkMoveConfirm => '移动';

  @override
  String get artworkMoveDone => '页面已移动';

  @override
  String get artworkDetailTitleLabel => '作品标题';

  @override
  String get artworkDetailTitleEmpty => '标题不能为空';

  @override
  String get artworkDetailLinksTitle => '外链';

  @override
  String get artworkDetailLinksEmpty => '暂无外链';

  @override
  String get artworkDetailLinkHint => 'https://…';

  @override
  String get artworkDetailLinkInvalid => '链接格式无效，需以 http:// 或 https:// 开头';

  @override
  String get artworkDetailLinkLimit => '外链最多 50 条';

  @override
  String get artworkDetailMoveUp => '上移';

  @override
  String get artworkDetailMoveDown => '下移';

  @override
  String get artworkDetailRemoveLink => '移除';

  @override
  String get artworkDetailPagesTitle => '页面';

  @override
  String get artworkDetailImageSet => '所属图集';

  @override
  String get artworkDetailFacetsTitle => '标签与分类';

  @override
  String get artworkDetailNotFound => '作品不存在或已移入回收站';

  @override
  String get artworkDetailSaved => '已保存';

  @override
  String get artworkDetailSave => '保存';

  @override
  String get artworkDetailEditMetadata => '编辑元数据';

  @override
  String get artworkMetadataEditTitle => '编辑作品元数据';

  @override
  String get artworkDetailManagePages => '管理页面';

  @override
  String get artworkManagePagesTitle => '管理页面';

  @override
  String get ingestOpenSessionsTitle => '未完成的导入';

  @override
  String get ingestOpenSessionsEmpty => '没有未完成的导入';

  @override
  String get ingestResume => '恢复';

  @override
  String get ingestCancel => '取消导入';

  @override
  String get ingestCancelling => '正在取消…将在当前文件完成后停止';

  @override
  String ingestCancelledNotice(int count) {
    return '已取消，已导入 $count 个，会话仍为进行中';
  }

  @override
  String get ingestOutcomeCancelled => '未导入，已取消';

  @override
  String get ingestMutationRequired => '请先在库设置中开启「允许资源变更」再导入压缩包';

  @override
  String get ingestTargetTrashed => '目标图集已在回收站中，请先恢复后再导入（进行中的会话会暂停）';

  @override
  String get ingestStart => '开始导入';

  @override
  String get ingestRun => '运行';

  @override
  String get ingestRunning => '正在导入…';

  @override
  String get ingestComplete => '标记完成';

  @override
  String get ingestRetireSource => '删除源压缩包';

  @override
  String get ingestRetireConfirmTitle => '删除源压缩包？';

  @override
  String ingestRetireConfirmBody(String path) {
    return '将从磁盘删除 $path。此操作不可恢复。';
  }

  @override
  String get ingestCompletedBadge => '已标记完成';

  @override
  String get ingestRetiredBadge => '源压缩包已删除';

  @override
  String get ingestReportEmpty => '运行结果会显示在这里';

  @override
  String get ingestOutcomeExtracted => '已导入';

  @override
  String get ingestOutcomeAlreadyPresent => '已存在';

  @override
  String get ingestOutcomeSkippedCollision => '同名冲突，已跳过';

  @override
  String get ingestOutcomeSkippedNonImage => '非图片，已跳过';

  @override
  String get ingestOutcomeBlockedByTrash => '被回收站页面占用';

  @override
  String get publicationRecognitionUnresolvedExplanation =>
      '日期证据不完整、存在歧义、无效，或无法安全保存为完整日期。';

  @override
  String get publicationRecognitionReviewedDate => '审阅确定的日期';

  @override
  String get publicationRecognitionTitle => '识别发布日期';

  @override
  String get publicationRecognitionUnsupported => '仅支持本地漫画库，远程资源不会被读取。';

  @override
  String get publicationRecognitionWholeLibrary => '范围：此库当前的全部漫画';

  @override
  String publicationRecognitionSelected(int count) {
    return '范围：已选 $count 本漫画';
  }

  @override
  String get publicationRecognitionModelNeeded => '离线识别模型尚未就绪，页面图片始终保留在本机。';

  @override
  String get publicationRecognitionPrepare => '准备模型 / 重试';

  @override
  String get publicationRecognitionReady => '离线模型已就绪';

  @override
  String get publicationRecognitionPages => '每本漫画末尾页数';

  @override
  String get publicationRecognitionPositive => '请输入正整数';

  @override
  String get publicationRecognitionStart => '开始识别';

  @override
  String get publicationRecognitionRequireConfirmation => '确认后再保存日期';

  @override
  String get publicationRecognitionSkipExplanation =>
      '关闭后，仅为本次任务自动填入明确且未锁定的空日期；已有或锁定日期仍需逐项确认。';

  @override
  String get publicationRecognitionReports => '已保存的报告';

  @override
  String publicationRecognitionReportNumber(int number, String state) {
    return '报告 $number · $state';
  }

  @override
  String get publicationRecognitionRetry => '重试失败 / 未完成 / 已更改项';

  @override
  String get publicationRecognitionSelectSafe => '选择安全的空日期项';

  @override
  String get publicationRecognitionAcceptSelected => '保存所选日期';

  @override
  String get publicationRecognitionEmpty => '无日期';

  @override
  String get publicationRecognitionLocked => '已锁定';

  @override
  String get publicationRecognitionIncomplete => '不完整或无效日期';

  @override
  String publicationRecognitionPage(int number) {
    return '第 $number 页';
  }

  @override
  String get publicationRecognitionEvidence => '查看来源证据';

  @override
  String get publicationRecognitionReview => '待确认';

  @override
  String get publicationRecognitionReject => '拒绝建议';

  @override
  String publicationRecognitionAttempt(int number, String outcome) {
    return '第 $number 次识别 · $outcome';
  }

  @override
  String get publicationRecognitionExisting => '原有日期';

  @override
  String get publicationRecognitionCandidate => '选择完整候选日期';

  @override
  String get publicationRecognitionCorrect => '或更正完整日期';

  @override
  String get publicationRecognitionOverwrite => '明确替换此项已有或锁定日期';

  @override
  String get publicationRecognitionSourceUnavailable => '来源不可用或已更改，无法安全重开证据。';

  @override
  String get publicationRecognitionNoRegions => '识别引擎未提供文字区域。';

  @override
  String get publicationRecognitionRunning => '识别中';

  @override
  String get publicationRecognitionPending => '尚未开始';

  @override
  String get publicationRecognitionCancelled => '已取消，已完成的结果保留';

  @override
  String get publicationRecognitionInterrupted => '已中断，请手动重试';

  @override
  String get publicationRecognitionComplete => '已完成';

  @override
  String get publicationRecognitionApplied => '已保存';

  @override
  String get publicationRecognitionConsistent => '一致';

  @override
  String get publicationRecognitionConflict => '日期冲突';

  @override
  String get publicationRecognitionUnresolved => '待判断';

  @override
  String get publicationRecognitionNotFound => '未发现日期';

  @override
  String get publicationRecognitionFailed => '失败';

  @override
  String get publicationRecognitionStale => '识别后已更改，请重新审阅';

  @override
  String get publicationRecognitionRejected => '已拒绝';

  @override
  String get publicationRecognitionUnfinished => '未完成';

  @override
  String get publicationRecognitionDateFound => '已识别日期，待确认';

  @override
  String get publicationRecognitionWarnings => '证据警告';

  @override
  String get publicationRecognitionAutoBlocked => '不可自动填充';

  @override
  String get publicationRecognitionScanComplete => '已检查指定页范围';

  @override
  String get publicationRecognitionScanPartial => '部分页面未能完成检查';

  @override
  String get publicationRecognitionScanFailed => '页面识别未能完成';

  @override
  String get publicationRecognitionFirstUnclear => '首发语义需要确认';

  @override
  String get publicationRecognitionQualityBlock => '证据包含不确定文字';

  @override
  String get publicationRecognitionSourceBlock => '部分来源页面不可用或读取失败';

  @override
  String get publicationRecognitionExistingBlock => '已有日期需逐项授权';

  @override
  String get publicationRecognitionLockedBlock => '日期字段已锁定';

  @override
  String get publicationRecognitionUnfinishedBlock => '指定范围尚未完成';

  @override
  String get publicationRecognitionExecution => '页面检查';

  @override
  String publicationRecognitionProgress(int done, int total) {
    return '已完成漫画：$done / $total';
  }

  @override
  String publicationRecognitionDownloading(String received, String total) {
    return '正在下载模型：$received / $total MiB';
  }

  @override
  String publicationRecognitionProcessedPages(int count) {
    return '本次已处理页数：$count';
  }

  @override
  String get publicationRecognitionAssist => '从版权页识别';

  @override
  String get publicationRecognitionDraftOnly => '选择日期仅填入当前草稿，保存元数据后才会生效。';

  @override
  String get publicationRecognitionUseDate => '使用此日期';

  @override
  String get publicationRecognitionFirstCandidate => '初版日期证据';

  @override
  String get publicationRecognitionExcludedCandidate => '其他日期，不作为初版证据';

  @override
  String get publicationRecognitionUncertainCandidate => '日期尚不确定，请核对原页';

  @override
  String get publicationRecognitionOptions => '识别选项';

  @override
  String get publicationRecognitionDraftAdded => '日期已填入草稿';

  @override
  String publicationRecognitionInlineSummary(String count) {
    return '末尾 $count 页 · 保存元数据后生效';
  }

  @override
  String get publicationRecognitionRecognizeAgain => '重新识别';

  @override
  String get comicReadingStatus => '阅读状态';

  @override
  String get comicReadingStatusWantToRead => '想读';

  @override
  String get comicReadingStatusReading => '在读';

  @override
  String get comicReadingStatusRead => '读过';

  @override
  String get comicReadingStatusOnHold => '搁置';

  @override
  String get comicReadingStatusDropped => '抛弃';

  @override
  String get comicReadingStatusClear => '清除状态';

  @override
  String get homeReadingToday => '今日阅读';

  @override
  String get homeReadingLifetime => '累计阅读';

  @override
  String get homeReadingDurationUnderMinute => '不到 1 分钟';

  @override
  String get homeReadingUpgradeNotice => '今日从升级后开始统计';

  @override
  String get imageCopy => '复制图片';

  @override
  String get imageCopySuccess => '图片已复制';

  @override
  String get imageCopyFailed => '无法复制图片，请重试';

  @override
  String get imageClipboardUnsupported => '当前平台不支持图片剪贴板';

  @override
  String get readerSetThisPageComicCover => '将此页设为漫画封面';

  @override
  String get readerSetThisPageSeriesCover => '将此页设为系列封面';

  @override
  String get homeOverviewTitle => '全库概况';

  @override
  String get homeStatComics => '漫画';
}
