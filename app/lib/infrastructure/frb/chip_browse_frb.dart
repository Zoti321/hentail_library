import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show Int64List;
import 'package:eromi/shared/domain/library/chip_browse.dart';
import 'package:eromi/src/rust/api/comic.dart' as rust;

rust.ChipBrowseDto? mapChipBrowse(ChipBrowse value) => !value.isActive
    ? null
    : rust.ChipBrowseDto(
        groupCatalogId: value.groupCatalogId,
        filters: [
          for (final condition in value.filters)
            rust.ChipFilterDto(
              catalogId: condition.catalogId,
              mode: switch (condition.mode) {
                ChipMode.any => rust.ChipMatchDto.any,
                ChipMode.all => rust.ChipMatchDto.all,
                ChipMode.exclude => rust.ChipMatchDto.exclude,
                ChipMode.unassigned => rust.ChipMatchDto.unassigned,
              },
              chipIds: Int64List.fromList(condition.ids.toList()),
            ),
        ],
      );
