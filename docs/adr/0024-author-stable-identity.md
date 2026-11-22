# ADR-0024: Author 稳定身份与创作平台外链

## Status

Accepted; image-resolution, Author alias, and `platform_display_name` clauses partially superseded by ADR-0069. Stable Author id, Author link hostname inference, Creative platform set, and Verified author remain in force.

## Context

Author 原为名字主键的 Named metadata facet（`authors.name` + `comic_authors.author_name`），只能表示 Comic 署名字符串。产品要支持 Author 详情（外链、认证标识、后续平台形象解析与 alias），且用户心智是「改显示名不等于换人」：外链与缓存应挂在稳定身份上，而非随 rename 换键。

备选曾包括：继续名字主键并在 rename 时迁移子行；或 Author 与「Author profile」双实体。前者与「改名只改 name 字段」冲突；后者造成词汇与备份长期分叉。

## Decision

- **Author** 升级为稳定身份实体（见 `GLOSSARY.md`）：有稳定 id、可变且全局唯一的显示名（大小写敏感）；Comic 经 junction 附着 `author_id`。
- 现有名字字典行一次性迁移为 Author（生成 id，原 name 作显示名）；`comic_authors` 改为挂 id。
- **Author link** 由用户手填 URL；平台按主机名推断（`pixiv.net` → Pixiv，`x.com` / `twitter.com` → X，`patreon.com` → Patreon，`fanbox.cc` 及 `pixiv.net/fanbox` → FANBOX，`discord.gg` / `discord.com` → Discord，其余 → Other），不由用户选择——平台域名稳定，手选反而易错。**Creative platform** 闭集与优先级：Pixiv > X > Patreon > FANBOX > Discord；Other 可存但不参与 Verified author。
- **Verified author** = 至少一条 Creative platform 链接；非外部平台官方认证同步。
- > **部分被 ADR-0069 取代**：不再使用 `platform_display_name` / Author alias；Author image 改为用户上传，不再按平台序抓取或回退 Comic 封面。
- Author 不再塞回纯名字 `JunctionNamedFacet` 模型；Tag / Parody / Character 仍走名字字典。管理入口可与元数据其它 facet 并列。
- Library browse preference 的 Author 筛选按 Author id 持久化，UI 渲染当前显示名（见 `GLOSSARY.md`）。
- Metadata backup 导出/导入包含 Author link；按显示名 upsert Author 并幂等合并链接。

## Consequences

### Positive

- rename 只更新显示名，外链与未来形象缓存不丢键。
- 认证、外链、详情聚合有稳定锚点；与「无社交账号体系、仅手填链接」的产品边界兼容。

### Negative

- 迁移与 FRB/筛选/备份/表单全链路要切 id；Author 与 Tag 等名字 facet 管线不对称，认知与代码都要分清。
- 旧版以作者**名**存的 browse preference 需一次性迁到 id；无法匹配的项丢弃。
- 详情跨库聚合与 `/searched`（当前库）口径不一致，属有意取舍。

## References

- `GLOSSARY.md` — Author / Verified author / Creative platform / Author link / Named metadata facet / Library browse preference
- ADR-0007 — Metadata field lock（Comic 上 authors 锁附着集合，不锁显示名）
- ADR-0011 — Tag 不做 EhTag 命名空间（Author 外链亦非平台账号体系）
- ADR-0016 — Library browse preference 留在 SharedPreferences
- ADR-0069 — Author image user upload（取代本 ADR 形象 / alias 相关条款）
