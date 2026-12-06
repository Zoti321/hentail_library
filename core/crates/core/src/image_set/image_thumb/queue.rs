use std::collections::{HashMap, HashSet, VecDeque};
use std::sync::Arc;
use std::sync::OnceLock;
use std::time::{Duration, Instant};

use tokio::sync::{broadcast, oneshot, Mutex, Notify};

use crate::error::HentaiError;
use crate::thumbnail::ThumbnailPriority;

use super::{
    find_image_set_image_by_id, find_image_set_image_thumb, image_set_image_thumb_needs_generation,
    store_image_set_image_thumb, ImageSetImageThumbDto,
};

const WORKER_COUNT: usize = 2;
const NEGATIVE_CACHE_RETRY: Duration = Duration::from_secs(600);
const CRITICAL_WAIT_TIMEOUT: Duration = Duration::from_secs(2);

/// Preview-thumb queue completion signal for Dart observers (ADR-0080).
#[derive(Debug, Clone)]
pub enum ImageSetImageThumbEvent {
    Ready {
        image_set_image_id: String,
        thumbnail: Option<Vec<u8>>,
    },
}

#[derive(Debug, Clone, Hash, PartialEq, Eq)]
struct ThumbJobKey {
    library_id: String,
    image_set_image_id: String,
}

#[derive(Debug, Default)]
struct QueueInner {
    critical: VecDeque<ThumbJobKey>,
    high: VecDeque<ThumbJobKey>,
    low: VecDeque<ThumbJobKey>,
    priorities: HashMap<ThumbJobKey, ThumbnailPriority>,
    in_flight: HashSet<ThumbJobKey>,
    negative_cache: HashMap<String, Instant>,
    waiters: HashMap<String, Vec<oneshot::Sender<()>>>,
}

impl QueueInner {
    fn deque_for(&mut self, priority: ThumbnailPriority) -> &mut VecDeque<ThumbJobKey> {
        match priority {
            ThumbnailPriority::Critical => &mut self.critical,
            ThumbnailPriority::High => &mut self.high,
            ThumbnailPriority::Low => &mut self.low,
        }
    }

    fn remove_from_deques(&mut self, key: &ThumbJobKey) {
        self.critical.retain(|k| k != key);
        self.high.retain(|k| k != key);
        self.low.retain(|k| k != key);
    }

    fn pop_next(&mut self) -> Option<(ThumbJobKey, ThumbnailPriority)> {
        for (deque, priority) in [
            (&mut self.critical, ThumbnailPriority::Critical),
            (&mut self.high, ThumbnailPriority::High),
            (&mut self.low, ThumbnailPriority::Low),
        ] {
            if let Some(key) = deque.pop_front() {
                self.priorities.remove(&key);
                self.in_flight.insert(key.clone());
                return Some((key, priority));
            }
        }
        None
    }

    fn has_pending(&self) -> bool {
        !self.critical.is_empty() || !self.high.is_empty() || !self.low.is_empty()
    }
}

struct ImageThumbQueue {
    inner: Mutex<QueueInner>,
    notify_workers: Notify,
    events: broadcast::Sender<ImageSetImageThumbEvent>,
}

impl ImageThumbQueue {
    fn new() -> Self {
        let (events, _) = broadcast::channel(256);
        Self {
            inner: Mutex::new(QueueInner::default()),
            notify_workers: Notify::new(),
            events,
        }
    }

    fn ensure_workers(self: &Arc<Self>) {
        static WORKERS_STARTED: OnceLock<()> = OnceLock::new();
        WORKERS_STARTED.get_or_init(|| {
            for _ in 0..WORKER_COUNT {
                let worker_queue = Arc::clone(self);
                tokio::spawn(async move {
                    worker_queue.worker_loop().await;
                });
            }
        });
    }

    fn subscribe(&self) -> broadcast::Receiver<ImageSetImageThumbEvent> {
        self.events.subscribe()
    }

    async fn worker_loop(self: Arc<Self>) {
        loop {
            let next = {
                let mut inner = self.inner.lock().await;
                inner.pop_next()
            };
            let Some((key, priority)) = next else {
                self.notify_workers.notified().await;
                continue;
            };
            self.process_one(key, priority).await;
        }
    }

    async fn process_one(self: &Arc<Self>, key: ThumbJobKey, priority: ThumbnailPriority) {
        let force_retry = priority == ThumbnailPriority::Critical;
        let outcome = self
            .generate_one(&key.library_id, &key.image_set_image_id, force_retry)
            .await;
        let ready_bytes = {
            let mut inner = self.inner.lock().await;
            inner.in_flight.remove(&key);
            if let Ok(Some(bytes)) = outcome {
                inner.negative_cache.remove(&key.image_set_image_id);
                Some(bytes)
            } else {
                inner
                    .negative_cache
                    .insert(key.image_set_image_id.clone(), Instant::now());
                None
            }
        };
        if let Some(thumbnail) = ready_bytes {
            let _ = self.events.send(ImageSetImageThumbEvent::Ready {
                image_set_image_id: key.image_set_image_id.clone(),
                thumbnail: Some(thumbnail),
            });
        }
        let waiters = {
            let mut inner = self.inner.lock().await;
            inner
                .waiters
                .remove(&key.image_set_image_id)
                .unwrap_or_default()
        };
        for waiter in waiters {
            let _ = waiter.send(());
        }
        let has_pending = {
            let inner = self.inner.lock().await;
            inner.has_pending()
        };
        if has_pending {
            self.notify_workers.notify_one();
        }
    }

    async fn generate_one(
        &self,
        library_id: &str,
        image_set_image_id: &str,
        force_retry: bool,
    ) -> Result<Option<Vec<u8>>, HentaiError> {
        let Some(image) = find_image_set_image_by_id(image_set_image_id).await? else {
            return Ok(None);
        };
        if !image_set_image_thumb_needs_generation(library_id, &image).await? {
            return Ok(find_image_set_image_thumb(image_set_image_id)
                .await?
                .map(|row| row.thumbnail));
        }
        if !force_retry {
            let inner = self.inner.lock().await;
            if let Some(failed_at) = inner.negative_cache.get(image_set_image_id) {
                if failed_at.elapsed() < NEGATIVE_CACHE_RETRY {
                    return Ok(None);
                }
            }
        }
        store_image_set_image_thumb(library_id, &image).await
    }

    async fn enqueue(&self, key: ThumbJobKey, priority: ThumbnailPriority) -> bool {
        let mut inner = self.inner.lock().await;
        if inner.in_flight.contains(&key) {
            return inner.has_pending() || !inner.in_flight.is_empty();
        }
        if let Some(existing) = inner.priorities.get(&key).copied() {
            if priority >= existing {
                return inner.has_pending();
            }
            inner.remove_from_deques(&key);
        }
        inner.priorities.insert(key.clone(), priority);
        inner.deque_for(priority).push_back(key);
        inner.has_pending()
    }

    async fn enqueue_batch_low(&self, jobs: Vec<(String, String)>) {
        let mut inner = self.inner.lock().await;
        for (library_id, image_set_image_id) in jobs {
            let key = ThumbJobKey {
                library_id,
                image_set_image_id,
            };
            if inner.priorities.contains_key(&key) || inner.in_flight.contains(&key) {
                continue;
            }
            inner.priorities.insert(key.clone(), ThumbnailPriority::Low);
            inner.low.push_back(key);
        }
        drop(inner);
        self.notify_workers.notify_waiters();
    }

    async fn register_waiter(&self, image_set_image_id: &str) -> oneshot::Receiver<()> {
        let (tx, rx) = oneshot::channel();
        let mut inner = self.inner.lock().await;
        inner
            .waiters
            .entry(image_set_image_id.to_string())
            .or_default()
            .push(tx);
        rx
    }
}

static IMAGE_THUMB_QUEUE: OnceLock<Arc<ImageThumbQueue>> = OnceLock::new();

fn image_thumb_queue() -> Arc<ImageThumbQueue> {
    let queue = IMAGE_THUMB_QUEUE.get_or_init(|| Arc::new(ImageThumbQueue::new()));
    queue.ensure_workers();
    Arc::clone(queue)
}

/// Ensures the image set image thumb.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn ensure_image_set_image_thumb(
    library_id: &str,
    image_set_image_id: &str,
    priority: ThumbnailPriority,
) -> Result<Option<ImageSetImageThumbDto>, HentaiError> {
    let queue = image_thumb_queue();
    if let Some(existing) = find_image_set_image_thumb(image_set_image_id).await? {
        let Some(image) = find_image_set_image_by_id(image_set_image_id).await? else {
            return Ok(Some(existing));
        };
        if !image_set_image_thumb_needs_generation(library_id, &image).await? {
            return Ok(Some(existing));
        }
    }

    let force_retry = priority == ThumbnailPriority::Critical;
    if !force_retry {
        let inner = queue.inner.lock().await;
        if let Some(failed_at) = inner.negative_cache.get(image_set_image_id) {
            if failed_at.elapsed() < NEGATIVE_CACHE_RETRY {
                return Ok(None);
            }
        }
    }

    let Some(image) = find_image_set_image_by_id(image_set_image_id).await? else {
        return Ok(None);
    };
    if !image_set_image_thumb_needs_generation(library_id, &image).await? {
        return find_image_set_image_thumb(image_set_image_id).await;
    }

    let key = ThumbJobKey {
        library_id: library_id.to_string(),
        image_set_image_id: image_set_image_id.to_string(),
    };
    let has_work = queue.enqueue(key, priority).await;
    if has_work {
        queue.notify_workers.notify_waiters();
    }

    if priority != ThumbnailPriority::Critical {
        // High: enqueue then briefly wait so visible grid cells can land without blocking forever.
        if priority == ThumbnailPriority::High {
            let rx = queue.register_waiter(image_set_image_id).await;
            tokio::select! {
                () = tokio::time::sleep(CRITICAL_WAIT_TIMEOUT) => {}
                _ = rx => {}
            }
            return find_image_set_image_thumb(image_set_image_id).await;
        }
        return Ok(None);
    }

    let rx = queue.register_waiter(image_set_image_id).await;
    tokio::select! {
        () = tokio::time::sleep(CRITICAL_WAIT_TIMEOUT) => {}
        _ = rx => {}
    }
    find_image_set_image_thumb(image_set_image_id).await
}

/// Enqueues the image set image thumbs low.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn enqueue_image_set_image_thumbs_low(
    jobs: Vec<(String, String)>,
) -> Result<(), HentaiError> {
    if jobs.is_empty() {
        return Ok(());
    }
    image_thumb_queue().enqueue_batch_low(jobs).await;
    Ok(())
}

/// Watches for changes to image set image thumb events.
///
/// # Errors
///
/// Returns an error if validation fails or the required database operation cannot be completed.
pub async fn watch_image_set_image_thumb_events(
    mut emit: impl FnMut(ImageSetImageThumbEvent) -> Result<(), HentaiError>,
) -> Result<(), HentaiError> {
    let queue = image_thumb_queue();
    let mut rx = queue.subscribe();
    loop {
        match rx.recv().await {
            Ok(event) => emit(event)?,
            Err(broadcast::error::RecvError::Lagged(_)) => {}
            Err(broadcast::error::RecvError::Closed) => break,
        }
    }
    Ok(())
}
