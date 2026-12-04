# ADR-0083: Home sync prompts use detected resources instead of elapsed time

## Status

Accepted (2026-12-03)

## Context

The Home dashboard can recommend syncing a library solely because its configured scan interval elapsed. This does not establish that the library contains anything new and can show a time-based prompt when there are no resources to scan. The Library resource probe from ADR-0021 already enumerates supported resources and compares them with the last successful sync snapshot.

## Decision

- Do not emit a Home `staleSync` alert based only on `scan_interval` or time since last sync. Continue to show sync failure and remote-unreachable alerts.
- Use the Home resource probe as the source of ordinary sync prompts. Show a prompt only for newly enumerated resources or resources whose saved mtime/size changed; removed resources do not trigger a prompt.
- When a snapshot is missing, use existing Comic catalog paths as a conservative known-resource baseline. This lets the probe report new paths in existing libraries without counting all previously cataloged files as new. Changes to already cataloged resources cannot be identified until a successful sync establishes a snapshot.
- Enable probe hints by default for new preference records. Preserve a user's saved preference and allow the setting to disable Home probes.
- Keep probing read-only and idle-scheduled while Home is visible. Probing never starts a scan or writes catalog data; the Home action starts a user-requested scan for that library.

## Consequences

### Positive

- A Home sync recommendation is grounded in detected library resources rather than an elapsed-time heuristic.
- Libraries without a probe snapshot can still surface untracked resource paths without presenting all existing catalog entries as new.

### Negative

- A full directory enumeration is still required; the probe saves parsing and catalog writes, not enumeration I/O.
- For libraries without a snapshot, changes to already cataloged resources remain unknown until a successful sync creates the mtime/size baseline.
- Users who explicitly disabled probe hints continue to receive no resource prompts.

## Relations

- Supersedes ADR-0020's time-based Home sync prompt.
- Refines ADR-0021's Home alert integration and relates to ADR-0082 Home probe preference ownership.
