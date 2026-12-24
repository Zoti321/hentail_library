# ADR-0094: Eromi artifact names with stable installation and data identity

## Status

Accepted

## Decision

Use eromi for the Dart application package and desktop executable, eromi_flutter for its first-party Rust/Flutter bridge package and libraries, and Eromi.app for the macOS bundle. New Windows installations default to Program Files/Eromi; upgrades reuse the registered installation directory, including custom locations. The Windows installer removes only the explicitly named legacy executable, bridge DLL and owned shortcuts. Third-party libraries keep their upstream names.

Keep the existing Inno AppId, Android applicationId, Apple bundle identifiers, Linux application ID and all App data profile namespaces. Windows CompanyName and ProductName remain stable because path_provider derives the existing default/dev data paths from them (ADR-0010); FileDescription and the executable name use Eromi. The repository and core domain crate identities are unchanged. Changing code package names or binary filenames does not justify creating a second installation identity or moving user data.

This replaces the earlier blanket policy of retaining old package and artifact names. Branding and distribution names can now evolve while installed users retain upgrade continuity, preferences, backups and catalogs. Native acceptance must launch the historical binary before upgrading and the Eromi binary afterward, and verify profile continuity.
