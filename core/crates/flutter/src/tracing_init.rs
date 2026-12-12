use std::sync::{Once, OnceLock};

use tracing_subscriber::{fmt, prelude::*, reload, EnvFilter};

use crate::log_file::SharedLogFileWriter;

static TRACING_INIT: Once = Once::new();
static FILTER_HANDLE: OnceLock<reload::Handle<EnvFilter, tracing_subscriber::Registry>> =
    OnceLock::new();

fn default_filter_string(verbose: bool) -> &'static str {
    if verbose {
        return "hentai_core=debug,hentai_flutter=debug";
    }
    if cfg!(debug_assertions) {
        "hentai_core=debug,hentai_flutter=debug"
    } else {
        "hentai_core=info,hentai_flutter=info"
    }
}

fn filter_directive(verbose: bool, rust_log: Option<&str>) -> String {
    rust_log
        .filter(|value| EnvFilter::try_new(value).is_ok())
        .map_or_else(|| default_filter_string(verbose).to_owned(), str::to_owned)
}

fn build_env_filter(verbose: bool) -> EnvFilter {
    let rust_log = std::env::var("RUST_LOG").ok();
    EnvFilter::new(filter_directive(verbose, rust_log.as_deref()))
}

pub fn init_tracing_subscriber() {
    TRACING_INIT.call_once(|| {
        let env_filter = build_env_filter(false);
        let (filter_layer, reload_handle) = reload::Layer::new(env_filter);
        let _ = FILTER_HANDLE.set(reload_handle);

        let stderr_layer = fmt::layer().with_writer(std::io::stderr).with_target(true);

        let file_layer = fmt::layer()
            .with_writer(SharedLogFileWriter::from_slot)
            .with_ansi(false)
            .with_target(true);

        // `setup_default_user_utils` / hot restart may already install a global
        // subscriber; never panic the Flutter isolate during RustLib.init.
        let result = tracing_subscriber::registry()
            .with(filter_layer)
            .with(stderr_layer)
            .with(file_layer)
            .try_init();
        match result {
            Ok(()) => tracing::info!("Rust tracing subscriber initialized"),
            Err(err) => {
                eprintln!("Rust tracing subscriber already set, skip re-init: {err}");
            }
        }
    });
}

pub fn configure_log_directory(app_data_dir: &str) -> Result<(), String> {
    let log_path = crate::log_file::open_log_file(app_data_dir).map_err(|err| err.to_string())?;
    tracing::info!(path = %log_path.display(), "Rust log file configured");
    Ok(())
}

pub fn set_diagnostic_level(verbose: bool) {
    let Some(handle) = FILTER_HANDLE.get() else {
        return;
    };
    let filter = build_env_filter(verbose);
    let _ = handle.modify(|current| *current = filter);
    tracing::info!(verbose, "Rust diagnostic log level updated");
}

#[cfg(test)]
mod tests {
    use super::{default_filter_string, filter_directive};

    #[test]
    fn explicit_rust_log_remains_in_effect_when_diagnostic_mode_changes() {
        let rust_log = Some("hentai_core=trace");

        assert_eq!(filter_directive(false, rust_log), "hentai_core=trace");
        assert_eq!(filter_directive(true, rust_log), "hentai_core=trace");
    }

    #[test]
    fn diagnostic_mode_selects_defaults_when_rust_log_is_missing_or_invalid() {
        assert_eq!(filter_directive(false, None), default_filter_string(false));
        assert_eq!(filter_directive(true, None), default_filter_string(true));
        assert_eq!(
            filter_directive(true, Some("not a valid directive=value=value")),
            default_filter_string(true)
        );
    }
}
