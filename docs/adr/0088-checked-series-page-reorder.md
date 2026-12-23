# ADR-0088: Checked Series page reorder

## Status

Accepted, 2026-12-14. Supersedes the Series detail write entry in [ADR-0006](./0006-series-item-sort-order-lock.md). Its locking and pagination policies remain in force.

## Context

Series detail constructs a complete order by replacing one page of ordered Comic IDs. Another edit, Library sync or Comic trash operation can change that sequence between the read and the batch write. Checking the page slice alone leaves this interval unprotected.

## Decision

Series detail submits both the original complete ID sequence and the proposed permutation through the asynchronous `setSeriesItemsOrderChecked` entry. Catalog Core reads visible members and their current locks in the write transaction, ordered by sort order and then Comic ID. A differing sequence or unchanged proposal returns false without writing or publishing a revision. The application filters unchanged moves before submission, so a false result there means the page needs reconciliation. An invalid permutation or failed write is an error.

Core preserves compatible locked anchors, interpolates gaps and locks every submitted member as in ADR-0006. Where rounding collapses neighboring values it uses adjacent representable numbers. If the anchors leave insufficient finite values for a strictly increasing order, the transaction fails. A committed batch publishes one revision. The application publishes its catalog event after success, independently of the originating page's lifetime. A subsequent read failure permits a read retry only.

## Consequences

Each move carries two ID sequences through the bridge. The page still loads Comic details only for the requested slice. The legacy batch API continues to ignore duplicate and unknown IDs. Single-member numeric edits, the Library write lock exemption in ADR-0026, and the database schema are unchanged.
