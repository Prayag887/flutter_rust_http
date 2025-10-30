use mimalloc::MiMalloc;
use once_cell::sync::Lazy;
use futures_util::stream::StreamExt;
use std::sync::Arc;
use tokio::runtime::Runtime;

use flume::{unbounded, Sender, Receiver};
use std::thread;
use parking_lot::Mutex;
use crossbeam_queue::SegQueue;
use std::sync::atomic::{AtomicPtr, AtomicUsize, Ordering};

pub mod http_client;
pub mod models;
pub mod client_config;
pub mod header_utils;
pub mod method_utils;
pub mod shared_client;

pub use http_client::HttpClient;
pub use models::{HttpRequest, HttpResponse};

#[global_allocator]
static GLOBAL: MiMalloc = MiMalloc;

// ---------- Runtime / client singletons ----------
static RUNTIME: Lazy<Arc<Runtime>> = Lazy::new(|| {
    let cpu_count = num_cpus::get();
    let worker_threads = (cpu_count - 1).max(1);

    Arc::new(
        tokio::runtime::Builder::new_multi_thread()
            .worker_threads(worker_threads)
            .thread_stack_size(2 * 1024 * 1024)
            .thread_name("http-mobile-fast")
            .enable_all()
            .thread_keep_alive(std::time::Duration::from_secs(30))
            .global_queue_interval(31)
            .event_interval(61)
            .max_blocking_threads(16)
            .build()
            .expect("Failed to create mobile-fast runtime"),
    )
});

static CLIENT: Lazy<Arc<HttpClient>> = Lazy::new(|| Arc::new(HttpClient::shared()));

// ---------- Buffer pool for small responses ----------
static RESPONSE_BUFFER_POOL: Lazy<Arc<Mutex<Vec<Vec<u8>>>>> = Lazy::new(|| {
    let mut pool = Vec::with_capacity(32);
    for _ in 0..32 {
        pool.push(Vec::with_capacity(2048));
    }
    Arc::new(Mutex::new(pool))
});

#[repr(C)]
pub struct Buffer {
    pub ptr: *mut u8,
    pub len: usize,
}

#[repr(C)]
pub struct BufferCap {
    pub ptr: *mut u8,
    pub len: usize,
    pub cap: usize,
}

#[inline(always)]
fn get_buffer() -> Vec<u8> {
    let mut pool = RESPONSE_BUFFER_POOL.lock();
    pool.pop().unwrap_or_else(|| Vec::with_capacity(2048))
}

#[inline(always)]
fn return_buffer(mut buf: Vec<u8>) {
    buf.clear();
    if buf.capacity() <= 8192 {
        let mut pool = RESPONSE_BUFFER_POOL.lock();
        if pool.len() < 32 {
            pool.push(buf);
        }
    }
}

// ---------- Future-compatible job system ----------
enum Job {
    SingleOwned {
        request_bytes: Vec<u8>,
        completion_token: u64,
    },
    BatchOwned {
        requests_bytes: Vec<u8>,
        completion_token: u64,
    },
}

// ---------- Completion system ----------
// Safe wrapper for Send/Sync compliance
struct CompletionResult {
    token: u64,
    ptr: AtomicPtr<u8>,
    len: AtomicUsize,
}

impl CompletionResult {
    fn new(token: u64, ptr: *mut u8, len: usize) -> Self {
        Self {
            token,
            ptr: AtomicPtr::new(ptr),
            len: AtomicUsize::new(len),
        }
    }

    fn get_ptr(&self) -> *mut u8 {
        self.ptr.load(Ordering::Acquire)
    }

    fn get_len(&self) -> usize {
        self.len.load(Ordering::Acquire)
    }
}

// Safety: We control the lifecycle of these pointers
unsafe impl Send for CompletionResult {}
unsafe impl Sync for CompletionResult {}

// Thread-safe zero-copy queue for completions
static COMPLETION_QUEUE: Lazy<SegQueue<CompletionResult>> = Lazy::new(SegQueue::new);

// ---------- Worker / job system ----------
static JOB_SENDER: Lazy<Sender<Job>> = Lazy::new(|| {
    let (tx, rx) = unbounded::<Job>();
    spawn_worker(rx);
    tx
});

fn spawn_worker(rx: Receiver<Job>) {
    let runtime = Lazy::force(&RUNTIME).clone();
    let client = Lazy::force(&CLIENT).clone();

    thread::Builder::new()
        .name("http-ffi-worker".into())
        .stack_size(2 * 1024 * 1024)
        .spawn(move || {
            for job in rx {
                match job {
                    Job::SingleOwned { request_bytes, completion_token } => {
                        let runtime = runtime.clone();
                        let client = client.clone();

                        runtime.spawn(async move {
                            let result = process_single_request_owned(client, request_bytes).await;

                            // Push result directly to queue
                            match result {
                                Some(mut vec) => {
                                    let ptr = vec.as_mut_ptr();
                                    let len = vec.len();
                                    std::mem::forget(vec);
                                    COMPLETION_QUEUE.push(CompletionResult::new(
                                        completion_token,
                                        ptr,
                                        len,
                                    ));
                                }
                                None => {
                                    COMPLETION_QUEUE.push(CompletionResult::new(
                                        completion_token,
                                        std::ptr::null_mut(),
                                        0,
                                    ));
                                }
                            }
                        });
                    }
                    Job::BatchOwned { requests_bytes, completion_token } => {
                        let runtime = runtime.clone();
                        let client = client.clone();

                        runtime.spawn(async move {
                            let result = process_batch_requests_owned(client, requests_bytes).await;

                            // Push result directly to queue
                            match result {
                                Some(mut vec) => {
                                    let ptr = vec.as_mut_ptr();
                                    let len = vec.len();
                                    std::mem::forget(vec);
                                    COMPLETION_QUEUE.push(CompletionResult::new(
                                        completion_token,
                                        ptr,
                                        len,
                                    ));
                                }
                                None => {
                                    COMPLETION_QUEUE.push(CompletionResult::new(
                                        completion_token,
                                        std::ptr::null_mut(),
                                        0,
                                    ));
                                }
                            }
                        });
                    }
                }
            }
        })
        .expect("failed to spawn http-ffi-worker");
}

// ---------- Request processing ----------
async fn process_single_request_owned(client: Arc<HttpClient>, mut request_bytes: Vec<u8>) -> Option<Vec<u8>> {
    let parsed: Result<HttpRequest<'_>, _> = simd_json::from_slice(&mut request_bytes);
    match parsed {
        Ok(req) => match client.execute_request(req).await {
            Ok(resp) => simd_json::to_vec(&resp).ok(),
            Err(_) => None,
        },
        Err(_) => None,
    }
}

async fn process_batch_requests_owned(client: Arc<HttpClient>, mut requests_bytes: Vec<u8>) -> Option<Vec<u8>> {
    let parsed: Result<Vec<HttpRequest<'_>>, _> = simd_json::from_slice(&mut requests_bytes);
    match parsed {
        Ok(requests) => {
            if requests.is_empty() {
                return simd_json::to_vec(&Vec::<HttpResponse>::new()).ok();
            }

            let cpu_count = num_cpus::get();
            let concurrency = match requests.len() {
                1..=5 => requests.len(),
                6..=15 => (cpu_count * 2).min(12),
                16..=50 => (cpu_count * 4).min(24),
                51..=200 => (cpu_count * 6).min(48),
                _ => (cpu_count * 8).min(64),
            };

            let futures: Vec<_> = requests.into_iter()
                .map(|req| {
                    let client = client.clone();
                    async move { client.execute_request(req).await }
                })
                .collect();

            let responses = futures_util::stream::iter(futures)
                .buffer_unordered(concurrency)
                .collect::<Vec<_>>()
                .await;

            let ok_resps: Vec<HttpResponse> = responses.into_iter().filter_map(|r| r.ok()).collect();
            simd_json::to_vec(&ok_resps).ok()
        }
        Err(_) => None,
    }
}

// ---------- Exported FFI ----------
#[no_mangle]
pub extern "C" fn init_http_client() -> bool {
    Lazy::force(&RUNTIME);
    Lazy::force(&CLIENT);
    Lazy::force(&JOB_SENDER);
    true
}

// ---------- NEW: Poll completions from Dart side ----------
/// Poll for completed requests. Returns number of completions processed.
/// This MUST be called from a Dart isolate thread.
///
/// # Safety
/// - callback must be a valid function pointer
/// - max_completions should be reasonable (e.g., 1-100)
#[no_mangle]
pub extern "C" fn poll_completions(
    callback: extern "C" fn(token: u64, ptr: *const u8, len: usize),
    max_completions: usize,
) -> usize {
    let max = max_completions.min(1000); // Safety cap
    let mut count = 0;

    while count < max {
        if let Some(completion) = COMPLETION_QUEUE.pop() {
            let ptr = completion.get_ptr();
            let len = completion.get_len();
            callback(completion.token, ptr, len);
            count += 1;
        } else {
            break;
        }
    }

    count
}

/// Check if there are any pending completions without processing them.
/// Useful for conditional polling.
#[no_mangle]
pub extern "C" fn has_pending_completions() -> bool {
    !COMPLETION_QUEUE.is_empty()
}

/// Get the approximate number of pending completions.
#[no_mangle]
pub extern "C" fn pending_completions_count() -> usize {
    COMPLETION_QUEUE.len()
}

// ---------- Zero-copy helpers ----------
#[no_mangle]
pub extern "C" fn allocate_request_buffer(capacity: usize) -> BufferCap {
    let mut v = Vec::<u8>::with_capacity(capacity.max(1));
    let ptr = v.as_mut_ptr();
    let cap = v.capacity();
    std::mem::forget(v);
    BufferCap { ptr, len: 0, cap }
}

#[no_mangle]
pub extern "C" fn set_buffer_len(ptr: *mut u8, len: usize, cap: usize) {
    if ptr.is_null() || len > cap { return; }
    unsafe {
        let mut v = Vec::from_raw_parts(ptr, 0, cap);
        v.set_len(len);
        std::mem::forget(v);
    }
}

// ---------- Async execute FFI ----------
#[no_mangle]
pub extern "C" fn execute_request_binary_async(ptr: *mut u8, len: usize, cap: usize, completion_token: u64) -> bool {
    if ptr.is_null() || len == 0 || cap < len { return false; }
    let request_bytes = unsafe { Vec::from_raw_parts(ptr, len, cap) };
    JOB_SENDER.send(Job::SingleOwned { request_bytes, completion_token }).is_ok()
}

#[no_mangle]
pub extern "C" fn execute_requests_batch_binary_async(ptr: *mut u8, len: usize, cap: usize, completion_token: u64) -> bool {
    if ptr.is_null() || len == 0 || cap < len { return false; }
    let requests_bytes = unsafe { Vec::from_raw_parts(ptr, len, cap) };
    JOB_SENDER.send(Job::BatchOwned { requests_bytes, completion_token }).is_ok()
}

// ---------- Synchronous execute FFI ----------
#[no_mangle]
pub extern "C" fn execute_request_binary(request_ptr: *const u8, request_len: usize) -> Buffer {
    if request_ptr.is_null() || request_len == 0 { return Buffer { ptr: std::ptr::null_mut(), len: 0 }; }
    let slice = unsafe { std::slice::from_raw_parts(request_ptr, request_len) };
    let request_bytes = slice.to_vec();
    let runtime = Lazy::force(&RUNTIME).clone();
    let client = Lazy::force(&CLIENT).clone();
    match runtime.block_on(process_single_request_owned(client, request_bytes)) {
        Some(mut vec) => { let ptr = vec.as_mut_ptr(); let len = vec.len(); std::mem::forget(vec); Buffer { ptr, len } },
        None => Buffer { ptr: std::ptr::null_mut(), len: 0 },
    }
}

#[no_mangle]
pub extern "C" fn execute_requests_batch_binary(requests_ptr: *const u8, requests_len: usize) -> Buffer {
    if requests_ptr.is_null() || requests_len == 0 { return Buffer { ptr: std::ptr::null_mut(), len: 0 }; }
    let slice = unsafe { std::slice::from_raw_parts(requests_ptr, requests_len) };
    let requests_bytes = slice.to_vec();
    let runtime = Lazy::force(&RUNTIME).clone();
    let client = Lazy::force(&CLIENT).clone();
    match runtime.block_on(process_batch_requests_owned(client, requests_bytes)) {
        Some(mut vec) => { let ptr = vec.as_mut_ptr(); let len = vec.len(); std::mem::forget(vec); Buffer { ptr, len } },
        None => Buffer { ptr: std::ptr::null_mut(), len: 0 },
    }
}

// ---------- Memory management ----------
#[no_mangle]
pub extern "C" fn free_buffer_with_capacity(ptr: *mut u8, len: usize, cap: usize) {
    if !ptr.is_null() && cap >= len {
        unsafe { return_buffer(Vec::from_raw_parts(ptr, len, cap)); }
    }
}

#[no_mangle]
pub extern "C" fn free_buffer(ptr: *mut u8, len: usize) {
    if !ptr.is_null() && len > 0 {
        unsafe { return_buffer(Vec::from_raw_parts(ptr, len, len)); }
    }
}

#[no_mangle]
pub extern "C" fn shutdown_http_client() {
    // Clear completion queue
    while COMPLETION_QUEUE.pop().is_some() {}

    let mut pool = RESPONSE_BUFFER_POOL.lock();
    pool.clear();
    pool.shrink_to_fit();
}