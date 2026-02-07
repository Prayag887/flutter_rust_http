mod frb_generated; /* AUTO INJECTED BY flutter_rust_bridge. */

use std::sync::Arc;
use std::path::PathBuf;
use std::num::NonZeroUsize;
use parking_lot::RwLock;
use sha2::{Sha256, Digest};
use fast_image_resize::images::Image;

// ============================================================================
// CORE TYPES
// ============================================================================

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum ImageFormat {
    Jpeg,
    Png,
    Webp,
    Gif,
    Unknown,
}

#[derive(Clone, Copy, Debug)]
pub enum DecodeQuality {
    Fast,      // Box filter, fast decode
    Balanced,  // Bilinear
    High,      // Lanczos3
}

#[derive(Clone, Copy, Debug)]
pub enum BoxFit {
    Cover,     // Fill and crop
    Contain,   // Fit inside
    Fill,      // Stretch
    FitWidth,
    FitHeight,
}

#[derive(Clone, Copy, Debug)]
pub enum CachePolicy {
    MemoryFirst,  // Check memory → disk → network
    DiskFirst,    // Check disk → memory → network
    NetworkOnly,  // Always fetch, update cache
    CacheOnly,    // Never fetch
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum ImagePriority {
    Low = 0,
    Normal = 1,
    High = 2,
    Critical = 3,
}

#[derive(Clone)]
pub struct ImageData {
    pub width: u32,
    pub height: u32,
    pub data: Vec<u8>, // RGBA8
}

#[derive(Clone)]
pub struct LoadConfig {
    pub target_width: Option<u32>,
    pub target_height: Option<u32>,
    pub quality: DecodeQuality,
    pub fit: BoxFit,
    pub cache_policy: CachePolicy,
    pub priority: ImagePriority,
    pub headers: Vec<(String, String)>,
    pub timeout_secs: u64,
    pub retry_count: u32,
}

impl Default for LoadConfig {
    fn default() -> Self {
        Self {
            target_width: None,
            target_height: None,
            quality: DecodeQuality::Balanced,
            fit: BoxFit::Cover,
            cache_policy: CachePolicy::MemoryFirst,
            priority: ImagePriority::Normal,
            headers: vec![],
            timeout_secs: 30,
            retry_count: 2,
        }
    }
}

// ============================================================================
// HTTP CLIENT (Rustls + HTTP/2)
// ============================================================================
use once_cell::sync::Lazy;
use reqwest::Client;

static HTTP_CLIENT: Lazy<Client> = Lazy::new(|| {
    Client::builder()
        .user_agent("Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36")
        .pool_max_idle_per_host(10)
        .pool_idle_timeout(std::time::Duration::from_secs(90))
        .connect_timeout(std::time::Duration::from_secs(15))
        .timeout(std::time::Duration::from_secs(60))
        .tcp_keepalive(Some(std::time::Duration::from_secs(60)))
        .build()
        .expect("Failed to build HTTP client")
});

// ============================================================================
// MULTI-LEVEL CACHE (Memory + Disk)
// ============================================================================

use lru::LruCache;

struct MemoryCache {
    cache: LruCache<String, Arc<Vec<u8>>>,
    total_bytes: usize,
    max_bytes: usize,
}

impl MemoryCache {
    fn new(max_entries: usize, max_bytes: usize) -> Self {
        Self {
            cache: LruCache::new(NonZeroUsize::new(max_entries).unwrap()),
            total_bytes: 0,
            max_bytes,
        }
    }

    fn get(&mut self, key: &str) -> Option<Arc<Vec<u8>>> {
        self.cache.get(key).cloned()
    }

    fn put(&mut self, key: String, value: Arc<Vec<u8>>) {
        let byte_size = value.len();

        // Evict until we have space
        while self.total_bytes + byte_size > self.max_bytes && !self.cache.is_empty() {
            if let Some((_, evicted)) = self.cache.pop_lru() {
                self.total_bytes = self.total_bytes.saturating_sub(evicted.len());
            }
        }

        self.total_bytes += byte_size;
        self.cache.put(key, value);
    }

    fn clear(&mut self) {
        self.cache.clear();
        self.total_bytes = 0;
    }
}

struct CacheState {
    memory: MemoryCache,
    disk_dir: PathBuf,
    disk_max_bytes: u64,
}

static CACHE: Lazy<Arc<RwLock<CacheState>>> = Lazy::new(|| {
    Arc::new(RwLock::new(CacheState {
        memory: MemoryCache::new(100, 100 * 1024 * 1024), // 100MB
        disk_dir: PathBuf::from("glide_cache"),
        disk_max_bytes: 500 * 1024 * 1024, // 500MB
    }))
});

pub async fn init_cache(cache_dir: String, memory_mb: u64, disk_mb: u64) {
    let mut cache = CACHE.write();
    cache.memory = MemoryCache::new(
        (memory_mb * 10) as usize, // ~10 entries per MB estimate
        (memory_mb * 1024 * 1024) as usize,
    );
    cache.disk_dir = PathBuf::from(cache_dir);
    cache.disk_max_bytes = disk_mb * 1024 * 1024;

    // Ensure cache dir exists
    let _ = std::fs::create_dir_all(&cache.disk_dir);
}

pub async fn clear_cache() {
    let mut cache = CACHE.write();
    cache.memory.clear();

    // Clear disk cache
    if cache.disk_dir.exists() {
        let _ = std::fs::remove_dir_all(&cache.disk_dir);
        let _ = std::fs::create_dir_all(&cache.disk_dir);
    }
}

#[derive(Clone)]
pub struct CacheStats {
    pub memory_entries: usize,
    pub memory_bytes: u64,
    pub disk_bytes: u64,
}

pub async fn get_cache_stats() -> CacheStats {
    let cache = CACHE.read();

    let disk_size = std::fs::read_dir(&cache.disk_dir)
        .ok()
        .map(|entries| {
            entries
                .filter_map(|e| e.ok())
                .filter_map(|e| e.metadata().ok())
                .map(|m| m.len())
                .sum()
        })
        .unwrap_or(0);

    CacheStats {
        memory_entries: cache.memory.cache.len(),
        memory_bytes: cache.memory.total_bytes as u64,
        disk_bytes: disk_size,
    }
}

fn cache_key(url: &str, config: &LoadConfig) -> String {
    let mut hasher = Sha256::new();
    hasher.update(url.as_bytes());

    // Include dimensions in key for target-size decoding
    if let (Some(w), Some(h)) = (config.target_width, config.target_height) {
        hasher.update(format!("_{}x{}", w, h).as_bytes());
    }

    format!("{:x}", hasher.finalize())
}

fn disk_path(key: &str) -> PathBuf {
    let cache = CACHE.read();
    cache.disk_dir.join(format!("{}.jpg", key))
}

async fn disk_get(key: &str) -> Option<Vec<u8>> {
    tokio::fs::read(disk_path(key)).await.ok()
}

async fn disk_put(key: &str, data: &[u8]) {
    let path = disk_path(key);
    if let Some(parent) = path.parent() {
        let _ = tokio::fs::create_dir_all(parent).await;
    }
    let _ = tokio::fs::write(path, data).await;
}

// ============================================================================
// FORMAT DETECTION & DECODING
// ============================================================================

#[flutter_rust_bridge::frb(sync)]
pub fn detect_format(bytes: &[u8]) -> ImageFormat {
    if bytes.len() < 12 { return ImageFormat::Unknown; }

    match bytes {
        [0xFF, 0xD8, 0xFF, ..] => ImageFormat::Jpeg,
        [0x89, 0x50, 0x4E, 0x47, ..] => ImageFormat::Png,
        b if b.len() >= 12 && &b[0..4] == b"RIFF" && &b[8..12] == b"WEBP" => ImageFormat::Webp,
        [0x47, 0x49, 0x46, ..] => ImageFormat::Gif,
        _ => ImageFormat::Unknown,
    }
}

fn decode_jpeg(bytes: &[u8]) -> Result<ImageData, String> {
    use zune_jpeg::JpegDecoder;
    use zune_core::{options::DecoderOptions, colorspace::ColorSpace};

    let mut options = DecoderOptions::default();
    options.jpeg_set_out_colorspace(ColorSpace::RGBA);

    let mut decoder = JpegDecoder::new_with_options(bytes, options);

    let pixels = decoder
        .decode()
        .map_err(|e| format!("JPEG decode: {:?}", e))?;

    let info = decoder
        .info()
        .ok_or("No JPEG image info")?;

    // 🔒 HARD invariant: RGBA8 must be width * height * 4
    let expected_len = (info.width as usize)
        * (info.height as usize)
        * 4;

    if pixels.len() != expected_len {
        // 🔥 Slow but correct fallback (runs only for broken / exotic JPEGs)
        let img = image::load_from_memory(bytes)
            .map_err(|e| format!("JPEG fallback decode: {}", e))?
            .to_rgba8();

        let (w, h) = img.dimensions();

        return Ok(ImageData {
            width: w,
            height: h,
            data: img.into_raw(),
        });
    }

    Ok(ImageData {
        width: info.width as u32,
        height: info.height as u32,
        data: pixels,
    })
}

fn decode_standard(bytes: &[u8]) -> Result<ImageData, String> {
    let img = image::load_from_memory(bytes)
        .map_err(|e| format!("Decode: {}", e))?;

    let rgba = img.to_rgba8();
    let (width, height) = rgba.dimensions();

    Ok(ImageData {
        width,
        height,
        data: rgba.into_raw(),
    })
}

#[flutter_rust_bridge::frb(sync)]
pub fn decode_image(bytes: &[u8]) -> Result<ImageData, String> {
    match detect_format(bytes) {
        ImageFormat::Jpeg => decode_jpeg(bytes),
        ImageFormat::Png | ImageFormat::Webp | ImageFormat::Gif => decode_standard(bytes),
        ImageFormat::Unknown => Err("Unknown format".into()),
    }
}

// ============================================================================
// TRANSFORMATIONS (SIMD-optimized)
// ============================================================================

impl DecodeQuality {
    fn to_filter(&self) -> fast_image_resize::FilterType {
        match self {
            DecodeQuality::Fast => fast_image_resize::FilterType::Box,
            DecodeQuality::Balanced => fast_image_resize::FilterType::Bilinear,
            DecodeQuality::High => fast_image_resize::FilterType::Lanczos3,
        }
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn resize_image(
    img: ImageData,
    target_width: u32,
    target_height: u32,
    quality: DecodeQuality,
) -> Result<ImageData, String> {
    if target_width == 0 || target_height == 0 {
        return Err("Invalid dimensions".into());
    }

    if img.width == target_width && img.height == target_height {
        return Ok(img);
    }

    // 🔒 HARD VALIDATION (cheap, mandatory)
    let expected_len = (img.width as usize)
        * (img.height as usize)
        * 4;

    if img.data.len() != expected_len {
        return Err(format!(
            "Invalid RGBA buffer: got {}, expected {} ({}x{})",
            img.data.len(),
            expected_len,
            img.width,
            img.height
        ));
    }

    use fast_image_resize::{Resizer, ResizeOptions, ResizeAlg, PixelType};

    let src = Image::from_vec_u8(
        img.width,
        img.height,
        img.data,
        PixelType::U8x4,
    )
    .map_err(|e| format!("Image create: {}", e))?;

    let mut dst = Image::new(target_width, target_height, PixelType::U8x4);

    let mut resizer = Resizer::new();

    resizer
        .resize(
            &src,
            &mut dst,
            &ResizeOptions::new()
                .resize_alg(ResizeAlg::Convolution(quality.to_filter())),
        )
        .map_err(|e| format!("Resize: {}", e))?;

    Ok(ImageData {
        width: target_width,
        height: target_height,
        data: dst.into_vec(),
    })
}

fn calculate_fit_dimensions(
    src_w: u32,
    src_h: u32,
    target_w: u32,
    target_h: u32,
    fit: BoxFit,
) -> (u32, u32) {
    let src_aspect = src_w as f32 / src_h as f32;
    let target_aspect = target_w as f32 / target_h as f32;

    match fit {
        BoxFit::Fill => (target_w, target_h),
        BoxFit::Cover => {
            if src_aspect > target_aspect {
                (((target_h as f32) * src_aspect) as u32, target_h)
            } else {
                (target_w, ((target_w as f32) / src_aspect) as u32)
            }
        }
        BoxFit::Contain => {
            if src_aspect > target_aspect {
                (target_w, ((target_w as f32) / src_aspect) as u32)
            } else {
                (((target_h as f32) * src_aspect) as u32, target_h)
            }
        }
        BoxFit::FitWidth => (target_w, ((target_w as f32) / src_aspect) as u32),
        BoxFit::FitHeight => (((target_h as f32) * src_aspect) as u32, target_h),
    }
}

#[flutter_rust_bridge::frb(sync)]
pub fn apply_transform(
    img: ImageData,
    target_w: Option<u32>,
    target_h: Option<u32>,
    fit: BoxFit,
    quality: DecodeQuality,
) -> Result<ImageData, String> {
    let (target_w, target_h) = match (target_w, target_h) {
        (Some(w), Some(h)) => (w, h),
        _ => return Ok(img),
    };

    let (new_w, new_h) = calculate_fit_dimensions(img.width, img.height, target_w, target_h, fit);
    resize_image(img, new_w, new_h, quality)
}

// ============================================================================
// ENCODING (MozJPEG for optimal compression)
// ============================================================================

fn encode_jpeg(img: &ImageData, quality: u8) -> Result<Vec<u8>, String> {
    let quality = quality.clamp(1, 100);

    let mut encoder = mozjpeg::Compress::new(mozjpeg::ColorSpace::JCS_EXT_RGBA);
    encoder.set_size(img.width as usize, img.height as usize);
    encoder.set_quality(quality as f32);

    let mut output = Vec::new();
    let mut comp = encoder.start_compress(&mut output)
        .map_err(|e| format!("JPEG compress: {:?}", e))?;

    comp.write_scanlines(&img.data)
        .map_err(|e| format!("Write scanlines: {:?}", e))?;

    comp.finish()
        .map_err(|e| format!("Finish: {:?}", e))?;

    Ok(output)
}

#[flutter_rust_bridge::frb(sync)]
pub fn encode_image_jpeg(data: ImageData, quality: u8) -> Result<Vec<u8>, String> {
    encode_jpeg(&data, quality)
}

#[flutter_rust_bridge::frb(sync)]
pub fn encode_image_png(data: ImageData) -> Result<Vec<u8>, String> {
    let img = image::RgbaImage::from_raw(data.width, data.height, data.data)
        .ok_or("Create image")?;

    let mut output = Vec::new();
    img.write_to(&mut std::io::Cursor::new(&mut output), image::ImageFormat::Png)
        .map_err(|e| format!("PNG encode: {}", e))?;

    Ok(output)
}

#[flutter_rust_bridge::frb(sync)]
pub fn encode_image_webp(data: ImageData, quality: u8) -> Result<Vec<u8>, String> {
    let quality = quality.clamp(0, 100);
    let encoder = webp::Encoder::from_rgba(&data.data, data.width, data.height);
    let encoded = encoder.encode(quality as f32);
    Ok(encoded.to_vec())
}

// ============================================================================
// NETWORK FETCHING
// ============================================================================

async fn fetch_bytes(url: &str, config: &LoadConfig) -> Result<Vec<u8>, String> {
    let mut req = HTTP_CLIENT.get(url);

    for (key, value) in &config.headers {
        req = req.header(key.as_str(), value.as_str());
    }

    req = req.timeout(std::time::Duration::from_secs(config.timeout_secs));

    let mut last_err = String::new();

    for attempt in 0..=config.retry_count {
        if attempt > 0 {
            tokio::time::sleep(std::time::Duration::from_millis(300 * attempt as u64)).await;
        }

        match req.try_clone().unwrap().send().await {
            Ok(resp) if resp.status().is_success() => {
                return resp.bytes().await
                    .map(|b| b.to_vec())
                    .map_err(|e| format!("Read body: {}", e));
            }
            Ok(resp) => last_err = format!("HTTP {}", resp.status()),
            Err(e) => last_err = format!("Request: {}", e),
        }
    }

    Err(last_err)
}

// ============================================================================
// UNIFIED LOAD PIPELINE
// ============================================================================

pub async fn load_image(url: String, config: LoadConfig) -> Result<ImageData, String> {
    let key = cache_key(&url, &config);

    // 1. Memory cache
    if matches!(config.cache_policy, CachePolicy::MemoryFirst | CachePolicy::DiskFirst) {
        let cached = CACHE.write().memory.get(&key);
        if let Some(bytes) = cached {
            let mut img = decode_image(&bytes)?;

            if let (Some(w), Some(h)) = (config.target_width, config.target_height) {
                img = apply_transform(img, Some(w), Some(h), config.fit, config.quality)?;
            }

            return Ok(img);
        }
    }

    // 2. Disk cache
    if matches!(config.cache_policy, CachePolicy::MemoryFirst | CachePolicy::DiskFirst) {
        if let Some(bytes) = disk_get(&key).await {
            let bytes_arc = Arc::new(bytes);
            CACHE.write().memory.put(key.clone(), bytes_arc.clone());

            let mut img = decode_image(&bytes_arc)?;

            if let (Some(w), Some(h)) = (config.target_width, config.target_height) {
                img = apply_transform(img, Some(w), Some(h), config.fit, config.quality)?;
            }

            return Ok(img);
        }
    }

    // 3. Network fetch
    if matches!(config.cache_policy, CachePolicy::CacheOnly) {
        return Err("Cache only mode, no network".into());
    }

    let original_bytes = fetch_bytes(&url, &config).await?;

    // 4. Decode
    let mut img = decode_image(&original_bytes)?;

    // 5. Apply transformations
    if let (Some(w), Some(h)) = (config.target_width, config.target_height) {
        img = apply_transform(img, Some(w), Some(h), config.fit, config.quality)?;
    }

    // 6. Smart caching: store JPEG if possible
    let format = detect_format(&original_bytes);
    let cache_bytes = if format == ImageFormat::Jpeg {
        Arc::new(original_bytes)
    } else {
        Arc::new(encode_jpeg(&img, 85)?)
    };

    // 7. Update caches (async)
    CACHE.write().memory.put(key.clone(), cache_bytes.clone());
    let cache_bytes_clone = cache_bytes.clone();
    let key_clone = key.clone();
    tokio::spawn(async move {
        disk_put(&key_clone, &cache_bytes_clone).await;
    });

    Ok(img)
}

// ============================================================================
// BATCH OPERATIONS
// ============================================================================

pub async fn prefetch_images(urls: Vec<String>, config: LoadConfig) -> Vec<Result<(), String>> {
    use futures::future::join_all;

    let tasks: Vec<_> = urls.into_iter()
        .map(|url| {
            let cfg = config.clone();
            async move {
                load_image(url, cfg).await.map(|_| ())
            }
        })
        .collect();

    join_all(tasks).await
}

pub async fn load_batch(
    urls: Vec<String>,
    config: LoadConfig,
) -> Vec<Result<ImageData, String>> {
    use futures::future::join_all;

    let tasks: Vec<_> = urls.into_iter()
        .map(|url| {
            let cfg = config.clone();
            load_image(url, cfg)
        })
        .collect();

    join_all(tasks).await
}

// ============================================================================
// UTILITIES
// ============================================================================

#[flutter_rust_bridge::frb(sync)]
pub fn get_image_dimensions(bytes: Vec<u8>) -> Result<(u32, u32), String> {
    let reader = image::ImageReader::new(std::io::Cursor::new(bytes))
        .with_guessed_format()
        .map_err(|e| format!("Format: {}", e))?;

    reader.into_dimensions()
        .map_err(|e| format!("Dimensions: {}", e))
}

#[flutter_rust_bridge::frb(sync)]
pub fn calculate_memory_size(width: u32, height: u32) -> u64 {
    width as u64 * height as u64 * 4
}

pub async fn init() {

    // Initialize HTTP client (triggers lazy initialization)
    let _ = &*HTTP_CLIENT;

    // Initialize cache
    init_cache("glide_cache".into(), 100, 500).await;
}

// ============================================================================
// TESTS
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_format_detection() {
        let jpeg = vec![0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0, 0, 0, 0];
        assert_eq!(detect_format(&jpeg), ImageFormat::Jpeg);

        let png = vec![0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0, 0, 0, 0, 0];
        assert_eq!(detect_format(&png), ImageFormat::Png);
    }

    #[test]
    fn test_fit_dimensions() {
        let (w, h) = calculate_fit_dimensions(800, 600, 400, 400, BoxFit::Cover);
        assert_eq!((w, h), (533, 400));

        let (w, h) = calculate_fit_dimensions(800, 600, 400, 400, BoxFit::Contain);
        assert_eq!((w, h), (400, 300));
    }
}