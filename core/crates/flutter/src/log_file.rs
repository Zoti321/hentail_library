use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};

const MAX_FILE_SIZE_BYTES: u64 = 5 * 1024 * 1024;
const MAX_BACKUP_FILES: usize = 3;
const LOG_FILE_NAME: &str = "rust_log.txt";

pub(crate) struct LogFileState {
    path: PathBuf,
    file: Option<File>,
}

static LOG_FILE: OnceLock<Arc<Mutex<Option<LogFileState>>>> = OnceLock::new();

pub fn log_file_slot() -> &'static Arc<Mutex<Option<LogFileState>>> {
    LOG_FILE.get_or_init(|| Arc::new(Mutex::new(None)))
}

pub fn close_log_file() {
    if let Ok(mut guard) = log_file_slot().lock() {
        if let Some(mut state) = guard.take() {
            if let Some(mut file) = state.file.take() {
                let _ = file.flush();
            }
        }
    }
}

pub fn open_log_file(app_data_dir: &str) -> io::Result<PathBuf> {
    let logs_dir = PathBuf::from(app_data_dir.trim()).join("logs");
    fs::create_dir_all(&logs_dir)?;
    let log_path = logs_dir.join(LOG_FILE_NAME);
    rotate_if_needed(&log_path)?;
    prune_old_backups(&logs_dir)?;
    let file = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&log_path)?;
    *log_file_slot()
        .lock()
        .map_err(|e| io::Error::other(e.to_string()))? = Some(LogFileState {
        path: log_path.clone(),
        file: Some(file),
    });
    Ok(log_path)
}

fn rotate_if_needed(log_path: &Path) -> io::Result<()> {
    if !log_path.exists() {
        return Ok(());
    }
    if log_path.metadata()?.len() <= MAX_FILE_SIZE_BYTES {
        return Ok(());
    }
    rotate_log_path(log_path)
}

fn rotate_log_path(log_path: &Path) -> io::Result<()> {
    if !log_path.exists() {
        return Ok(());
    }
    let timestamp = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_millis());
    let mut backup_path = log_path.with_file_name(format!("rust_log_{timestamp}.bak"));
    let mut suffix = 1_u64;
    while backup_path.exists() {
        backup_path = log_path.with_file_name(format!("rust_log_{timestamp}_{suffix}.bak"));
        suffix = suffix.saturating_add(1);
    }
    fs::rename(log_path, backup_path)?;
    Ok(())
}

fn rotate_open_log(state: &mut LogFileState) -> io::Result<()> {
    if let Some(file) = state.file.as_mut() {
        file.flush()?;
    }
    drop(state.file.take());

    let rotate_result = rotate_log_path(&state.path);
    let reopened = OpenOptions::new()
        .create(true)
        .append(true)
        .open(&state.path)?;
    state.file = Some(reopened);
    rotate_result?;

    if let Some(logs_dir) = state.path.parent() {
        prune_old_backups(logs_dir)?;
    }
    Ok(())
}

fn prune_old_backups(logs_dir: &Path) -> io::Result<()> {
    let mut backups = Vec::new();
    for entry in fs::read_dir(logs_dir)? {
        let entry = entry?;
        let path = entry.path();
        if path.is_file()
            && path
                .file_name()
                .and_then(|name| name.to_str())
                .is_some_and(|name| name.starts_with("rust_log_"))
            && path.extension().is_some_and(|ext| ext == "bak")
        {
            backups.push(path);
        }
    }
    if backups.len() <= MAX_BACKUP_FILES {
        return Ok(());
    }
    backups.sort_by_key(|path| {
        fs::metadata(path)
            .and_then(|meta| meta.modified())
            .unwrap_or(std::time::SystemTime::UNIX_EPOCH)
    });
    for path in backups.iter().take(backups.len() - MAX_BACKUP_FILES) {
        let _ = fs::remove_file(path);
    }
    Ok(())
}

#[derive(Clone)]
pub struct SharedLogFileWriter(Arc<Mutex<Option<LogFileState>>>);

impl SharedLogFileWriter {
    pub fn from_slot() -> Self {
        Self(log_file_slot().clone())
    }
}

impl Write for SharedLogFileWriter {
    fn write(&mut self, buf: &[u8]) -> io::Result<usize> {
        let mut guard = self.0.lock().map_err(|e| io::Error::other(e.to_string()))?;
        match guard.as_mut() {
            Some(state) => {
                let write_len = u64::try_from(buf.len())
                    .map_err(|error| io::Error::other(error.to_string()))?;
                let current_len = state
                    .file
                    .as_ref()
                    .map(File::metadata)
                    .transpose()?
                    .map_or(0, |metadata| metadata.len());
                if current_len > 0 && current_len.saturating_add(write_len) > MAX_FILE_SIZE_BYTES {
                    rotate_open_log(state)?;
                }
                match state.file.as_mut() {
                    Some(file) => file.write(buf),
                    None => Ok(buf.len()),
                }
            }
            None => Ok(buf.len()),
        }
    }

    fn flush(&mut self) -> io::Result<()> {
        let mut guard = self.0.lock().map_err(|e| io::Error::other(e.to_string()))?;
        if let Some(state) = guard.as_mut() {
            if let Some(file) = state.file.as_mut() {
                file.flush()?;
            }
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rotate_when_file_exceeds_limit() {
        let dir = tempfile::tempdir().expect("tempdir");
        let log_path = dir.path().join(LOG_FILE_NAME);
        let mut file = File::create(&log_path).expect("create");
        let payload = vec![b'x'; hentai_core::util::u64_to_usize(MAX_FILE_SIZE_BYTES + 1)];
        file.write_all(&payload).expect("write");
        drop(file);

        rotate_if_needed(&log_path).expect("rotate");
        assert!(!log_path.exists());
        let backup_count = fs::read_dir(dir.path())
            .expect("read_dir")
            .filter_map(Result::ok)
            .filter(|entry| entry.path().extension().is_some_and(|ext| ext == "bak"))
            .count();
        assert_eq!(backup_count, 1);
    }

    #[test]
    fn writer_rotates_before_an_active_write_exceeds_limit() {
        let dir = tempfile::tempdir().expect("tempdir");
        let log_path = dir.path().join(LOG_FILE_NAME);
        let mut initial_file = File::create(&log_path).expect("create");
        let payload = vec![b'x'; hentai_core::util::u64_to_usize(MAX_FILE_SIZE_BYTES)];
        initial_file.write_all(&payload).expect("write initial log");
        drop(initial_file);

        let file = OpenOptions::new()
            .append(true)
            .open(&log_path)
            .expect("open active log");
        let slot = Arc::new(Mutex::new(Some(LogFileState {
            path: log_path.clone(),
            file: Some(file),
        })));
        let mut writer = SharedLogFileWriter(slot);

        writer
            .write_all(b"next record\n")
            .expect("write next record");

        let current = fs::read(&log_path).expect("read current log");
        assert_eq!(current, b"next record\n");
        let backups = fs::read_dir(dir.path())
            .expect("read log directory")
            .filter_map(Result::ok)
            .filter(|entry| entry.path().extension().is_some_and(|ext| ext == "bak"))
            .collect::<Vec<_>>();
        assert_eq!(backups.len(), 1);
        assert_eq!(
            fs::metadata(backups[0].path())
                .expect("backup metadata")
                .len(),
            MAX_FILE_SIZE_BYTES
        );
    }
}
