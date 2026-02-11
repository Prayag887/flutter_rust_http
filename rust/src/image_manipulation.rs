use std::collections::HashMap;
use std::io::Cursor;
use std::num::NonZeroU32;
use image::{DynamicImage, ImageFormat as ImgFormat, GenericImageView, ImageBuffer, Rgba, Luma, RgbaImage};
use fast_image_resize as fr;
use std::sync::atomic::{AtomicU32, Ordering};

// ============================================================================
// TYPES AND ENUMS
// ============================================================================

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum ImageFormat {
    Png,
    Jpeg,
    WebP,
    Gif,
    Bmp,
}

impl ImageFormat {
    fn to_image_format(&self) -> ImgFormat {
        match self {
            ImageFormat::Png => ImgFormat::Png,
            ImageFormat::Jpeg => ImgFormat::Jpeg,
            ImageFormat::WebP => ImgFormat::WebP,
            ImageFormat::Gif => ImgFormat::Gif,
            ImageFormat::Bmp => ImgFormat::Bmp,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum ResizeFilter {
    Nearest,
    Bilinear,
    CatmullRom,
    Lanczos3,
}

impl ResizeFilter {
    fn to_fr_filter(&self) -> fr::FilterType {
        match self {
            ResizeFilter::Nearest => fr::FilterType::Box,
            ResizeFilter::Bilinear => fr::FilterType::Bilinear,
            ResizeFilter::CatmullRom => fr::FilterType::CatmullRom,
            ResizeFilter::Lanczos3 => fr::FilterType::Lanczos3,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum FilterType {
    Grayscale,
    Sepia,
    Invert,
    Blur,
    Sharpen,
    EdgeDetect,
    Emboss,
}

#[derive(Debug, Clone)]
pub struct CropParams {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

#[derive(Debug, Clone)]
pub struct AdjustmentParams {
    pub brightness: i32,  // -100 to 100
    pub contrast: i32,    // -100 to 100
    pub saturation: i32,  // -100 to 100
    pub hue: i32,         // 0 to 360
}

impl Default for AdjustmentParams {
    fn default() -> Self {
        Self {
            brightness: 0,
            contrast: 0,
            saturation: 0,
            hue: 0,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Position {
    TopLeft,
    TopCenter,
    TopRight,
    CenterLeft,
    Center,
    CenterRight,
    BottomLeft,
    BottomCenter,
    BottomRight,
    Custom(i32, i32),
}

#[derive(Debug, Clone)]
pub struct WatermarkParams {
    pub position: Position,
    pub opacity: f32,  // 0.0 to 1.0
    pub scale: f32,    // Scale watermark (1.0 = original size)
}

impl Default for WatermarkParams {
    fn default() -> Self {
        Self {
            position: Position::BottomRight,
            opacity: 0.5,
            scale: 1.0,
        }
    }
}

// ============================================================================
// IMAGE CACHE
// ============================================================================

pub struct ImageCache {
    images: HashMap<u32, DynamicImage>,
    next_id: AtomicU32,
}

impl ImageCache {
    pub fn new() -> Self {
        Self {
            images: HashMap::new(),
            next_id: AtomicU32::new(1),
        }
    }

    /// Generate a unique handle/receipt
    fn generate_id(&self) -> u32 {
        self.next_id.fetch_add(1, Ordering::SeqCst)
    }

    /// Load image from bytes
    pub async fn load_from_bytes(&mut self, bytes: Vec<u8>) -> anyhow::Result<u32> {
        let img = tokio::task::spawn_blocking(move || {
            image::load_from_memory(&bytes)
        })
        .await??;

        let id = self.generate_id();
        self.images.insert(id, img);
        Ok(id)
    }

    /// Load image from file path
    pub async fn load_from_path(&mut self, path: String) -> anyhow::Result<u32> {
        let img = tokio::task::spawn_blocking(move || {
            image::open(&path)
        })
        .await??;

        let id = self.generate_id();
        self.images.insert(id, img);
        Ok(id)
    }

    /// Get image bytes in specified format
    pub async fn get_bytes(&self, handle: u32, format: ImageFormat) -> anyhow::Result<Vec<u8>> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let fmt = format.to_image_format();

        tokio::task::spawn_blocking(move || {
            let mut bytes = Vec::new();
            let mut cursor = Cursor::new(&mut bytes);
            img.write_to(&mut cursor, fmt)?;
            Ok::<Vec<u8>, anyhow::Error>(bytes)
        })
        .await?
    }

    /// Get image dimensions
    pub fn get_dimensions(&self, handle: u32) -> anyhow::Result<(u32, u32)> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?;
        Ok(img.dimensions())
    }

    /// Dispose of an image
    pub fn remove(&mut self, handle: u32) -> anyhow::Result<()> {
        self.images.remove(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?;
        Ok(())
    }

    /// Clear all images
    pub fn clear_all(&mut self) {
        self.images.clear();
    }

    /// Get cache statistics
    pub fn get_stats(&self) -> super::CacheStats {
        let image_count = self.images.len();
        let total_memory: usize = self.images.values()
            .map(|img| {
                let (w, h) = img.dimensions();
                (w as usize) * (h as usize) * 4 // RGBA bytes
            })
            .sum();

        let average_memory = if image_count > 0 {
            total_memory / image_count
        } else {
            0
        };

        super::CacheStats {
            image_count,
            total_memory_bytes: total_memory,
            average_memory_per_image: average_memory,
        }
    }

    /// Clone an image (create new handle with copy)
    pub async fn clone_image(&mut self, handle: u32) -> anyhow::Result<u32> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let new_id = self.generate_id();
        self.images.insert(new_id, img);
        Ok(new_id)
    }

    // ========================================================================
    // TRANSFORMATION OPERATIONS
    // ========================================================================

    /// Resize using SIMD-optimized fast_image_resize
    pub async fn resize(
        &mut self,
        handle: u32,
        width: u32,
        height: u32,
        filter: ResizeFilter,
    ) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let filter_type = filter.to_fr_filter();

        let resized = tokio::task::spawn_blocking(move || {
            Self::resize_simd(img, width, height, filter_type)
        })
        .await??;

        self.images.insert(handle, resized);
        Ok(())
    }

    /// SIMD-optimized resize using fast_image_resize
    fn resize_simd(
        img: DynamicImage,
        width: u32,
        height: u32,
        filter: fr::FilterType,
    ) -> anyhow::Result<DynamicImage> {
        let src_image = img.to_rgba8();
        let (src_width, src_height) = src_image.dimensions();

        // Create NonZeroU32 dimensions
        let src_width_nz = NonZeroU32::new(src_width)
            .ok_or_else(|| anyhow::anyhow!("Source width cannot be zero"))?;
        let src_height_nz = NonZeroU32::new(src_height)
            .ok_or_else(|| anyhow::anyhow!("Source height cannot be zero"))?;
        let width_nz = NonZeroU32::new(width)
            .ok_or_else(|| anyhow::anyhow!("Width cannot be zero"))?;
        let height_nz = NonZeroU32::new(height)
            .ok_or_else(|| anyhow::anyhow!("Height cannot be zero"))?;

        // Create source image for fast_image_resize
        let src_fr = fr::Image::from_vec_u8(
            src_width_nz,
            src_height_nz,
            src_image.into_raw(),
            fr::PixelType::U8x4,
        )?;

        // Create destination image
        let mut dst_fr = fr::Image::new(width_nz, height_nz, fr::PixelType::U8x4);

        // Create resizer with SIMD support
        let mut resizer = fr::Resizer::new(fr::ResizeAlg::Convolution(filter));

        // Perform resize
        resizer.resize(&src_fr.view(), &mut dst_fr.view_mut())?;

        // Convert back to DynamicImage
        let buffer = ImageBuffer::from_raw(width, height, dst_fr.into_vec())
            .ok_or_else(|| anyhow::anyhow!("Failed to create image buffer"))?;

        Ok(DynamicImage::ImageRgba8(buffer))
    }

    /// Resize to fit within bounds (maintain aspect ratio)
    pub async fn resize_to_fit(
        &mut self,
        handle: u32,
        max_width: u32,
        max_height: u32,
        filter: ResizeFilter,
    ) -> anyhow::Result<()> {
        let (current_width, current_height) = self.get_dimensions(handle)?;

        let ratio = ((max_width as f32 / current_width as f32).min(max_height as f32 / current_height as f32)).min(1.0);

        let new_width = (current_width as f32 * ratio) as u32;
        let new_height = (current_height as f32 * ratio) as u32;

        self.resize(handle, new_width, new_height, filter).await
    }

    /// Resize to fill bounds (maintain aspect ratio, may crop)
    pub async fn resize_to_fill(
        &mut self,
        handle: u32,
        width: u32,
        height: u32,
        filter: ResizeFilter,
    ) -> anyhow::Result<()> {
        let (current_width, current_height) = self.get_dimensions(handle)?;

        let ratio = (width as f32 / current_width as f32).max(height as f32 / current_height as f32);

        let new_width = (current_width as f32 * ratio) as u32;
        let new_height = (current_height as f32 * ratio) as u32;

        self.resize(handle, new_width, new_height, filter).await?;

        // Crop to exact size
        let x = (new_width - width) / 2;
        let y = (new_height - height) / 2;

        self.crop(handle, CropParams { x, y, width, height }).await
    }

    /// Crop image
    pub async fn crop(&mut self, handle: u32, params: CropParams) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let cropped = tokio::task::spawn_blocking(move || {
            img.crop_imm(params.x, params.y, params.width, params.height)
        })
        .await?;

        self.images.insert(handle, cropped);
        Ok(())
    }

    /// Rotate image (90, 180, 270 degrees)
    pub async fn rotate(&mut self, handle: u32, degrees: i32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let rotated = tokio::task::spawn_blocking(move || {
            match degrees % 360 {
                90 | -270 => img.rotate90(),
                180 | -180 => img.rotate180(),
                270 | -90 => img.rotate270(),
                _ => img,
            }
        })
        .await?;

        self.images.insert(handle, rotated);
        Ok(())
    }

    /// Flip horizontal
    pub async fn flip_horizontal(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let flipped = tokio::task::spawn_blocking(move || {
            img.fliph()
        })
        .await?;

        self.images.insert(handle, flipped);
        Ok(())
    }

    /// Flip vertical
    pub async fn flip_vertical(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let flipped = tokio::task::spawn_blocking(move || {
            img.flipv()
        })
        .await?;

        self.images.insert(handle, flipped);
        Ok(())
    }

    // ========================================================================
    // FILTER OPERATIONS
    // ========================================================================

    /// Apply filter
    pub async fn apply_filter(&mut self, handle: u32, filter: FilterType) -> anyhow::Result<()> {
        match filter {
            FilterType::Grayscale => self.grayscale(handle).await,
            FilterType::Sepia => self.sepia(handle).await,
            FilterType::Invert => self.invert(handle).await,
            FilterType::Blur => self.blur(handle, 2.0).await,
            FilterType::Sharpen => self.sharpen(handle, 1.0).await,
            FilterType::EdgeDetect => self.edge_detect(handle).await,
            FilterType::Emboss => self.emboss(handle).await,
        }
    }

    /// Convert to grayscale
    pub async fn grayscale(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let gray = tokio::task::spawn_blocking(move || {
            DynamicImage::ImageLuma8(img.to_luma8())
        })
        .await?;

        self.images.insert(handle, gray);
        Ok(())
    }

    /// Invert colors
    pub async fn invert(&mut self, handle: u32) -> anyhow::Result<()> {
        let mut img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        tokio::task::spawn_blocking(move || {
            img.invert();
            img
        })
        .await
        .map(|inverted| {
            self.images.insert(handle, inverted);
        })?;

        Ok(())
    }

    /// Apply Gaussian blur (custom implementation to avoid version conflicts)
    pub async fn blur(&mut self, handle: u32, sigma: f32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let blurred = tokio::task::spawn_blocking(move || {
            // Use the built-in blur method from image crate instead of imageproc
            img.blur(sigma)
        })
        .await?;

        self.images.insert(handle, blurred);
        Ok(())
    }

    /// Sharpen image (custom implementation)
    pub async fn sharpen(&mut self, handle: u32, amount: f32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let sharpened = tokio::task::spawn_blocking(move || {
            Self::apply_sharpen(img, amount)
        })
        .await?;

        self.images.insert(handle, sharpened);
        Ok(())
    }

    /// Custom sharpen implementation using unsharp mask
    fn apply_sharpen(img: DynamicImage, amount: f32) -> DynamicImage {
        let original = img.to_rgba8();
        let blurred = img.blur(1.0).to_rgba8();
        let (width, height) = original.dimensions();
        let mut result: RgbaImage = ImageBuffer::new(width, height);
        for y in 0..height {
            for x in 0..width {
                let orig_pixel = original.get_pixel(x, y);
                let blur_pixel = blurred.get_pixel(x, y);
                let result_pixel = result.get_pixel_mut(x, y);
                for i in 0..3 {
                    let orig = orig_pixel[i] as f32;
                    let blur = blur_pixel[i] as f32;
                    let diff = orig - blur;
                    let sharpened = orig + (diff * amount);
                    result_pixel[i] = sharpened.clamp(0.0, 255.0) as u8;
                }
                result_pixel[3] = orig_pixel[3]; // Preserve alpha
            }
        }
        DynamicImage::ImageRgba8(result)
    }

    /// Sepia filter
    async fn sepia(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let sepia = tokio::task::spawn_blocking(move || {
            let mut rgba = img.to_rgba8();

            for pixel in rgba.pixels_mut() {
                let r = pixel[0] as f32;
                let g = pixel[1] as f32;
                let b = pixel[2] as f32;

                pixel[0] = ((r * 0.393) + (g * 0.769) + (b * 0.189)).min(255.0) as u8;
                pixel[1] = ((r * 0.349) + (g * 0.686) + (b * 0.168)).min(255.0) as u8;
                pixel[2] = ((r * 0.272) + (g * 0.534) + (b * 0.131)).min(255.0) as u8;
            }

            DynamicImage::ImageRgba8(rgba)
        })
        .await?;

        self.images.insert(handle, sepia);
        Ok(())
    }

    /// Edge detection (Sobel operator)
    async fn edge_detect(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let edges = tokio::task::spawn_blocking(move || {
            Self::apply_sobel_edge_detection(img)
        })
        .await?;

        self.images.insert(handle, edges);
        Ok(())
    }

    /// Custom Sobel edge detection implementation
    fn apply_sobel_edge_detection(img: DynamicImage) -> DynamicImage {
        let gray = img.to_luma8();
        let (width, height) = gray.dimensions();

        let sobel_x = [-1.0, 0.0, 1.0, -2.0, 0.0, 2.0, -1.0, 0.0, 1.0];
        let sobel_y = [-1.0, -2.0, -1.0, 0.0, 0.0, 0.0, 1.0, 2.0, 1.0];

        let mut result = ImageBuffer::new(width, height);

        for y in 1..height-1 {
            for x in 1..width-1 {
                let mut gx = 0.0;
                let mut gy = 0.0;

                for ky in 0..3 {
                    for kx in 0..3 {
                        let px = (x + kx - 1) as u32;
                        let py = (y + ky - 1) as u32;
                        let pixel_val = gray.get_pixel(px, py)[0] as f32;
                        let kernel_idx = (ky * 3 + kx) as usize;

                        gx += pixel_val * sobel_x[kernel_idx];
                        gy += pixel_val * sobel_y[kernel_idx];
                    }
                }

                let magnitude = (gx * gx + gy * gy).sqrt();
                let clamped = magnitude.min(255.0) as u8;
                result.put_pixel(x, y, Luma([clamped]));
            }
        }

        DynamicImage::ImageLuma8(result)
    }

    /// Emboss effect
    async fn emboss(&mut self, handle: u32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let embossed = tokio::task::spawn_blocking(move || {
            Self::apply_emboss(img)
        })
        .await?;

        self.images.insert(handle, embossed);
        Ok(())
    }

    /// Custom emboss implementation
    fn apply_emboss(img: DynamicImage) -> DynamicImage {
        let gray = img.to_luma8();
        let (width, height) = gray.dimensions();

        let kernel = [-2.0, -1.0, 0.0, -1.0, 1.0, 1.0, 0.0, 1.0, 2.0];
        let mut result = ImageBuffer::new(width, height);

        for y in 1..height-1 {
            for x in 1..width-1 {
                let mut sum = 0.0;

                for ky in 0..3 {
                    for kx in 0..3 {
                        let px = (x + kx - 1) as u32;
                        let py = (y + ky - 1) as u32;
                        let pixel_val = gray.get_pixel(px, py)[0] as f32;
                        sum += pixel_val * kernel[(ky * 3 + kx) as usize];
                    }
                }

                let clamped = (sum + 128.0).clamp(0.0, 255.0) as u8;
                result.put_pixel(x, y, Luma([clamped]));
            }
        }

        DynamicImage::ImageLuma8(result)
    }

    // ========================================================================
    // ADJUSTMENT OPERATIONS
    // ========================================================================

    /// Adjust brightness
    pub async fn adjust_brightness(&mut self, handle: u32, value: i32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let adjusted = tokio::task::spawn_blocking(move || {
            img.brighten(value)
        })
        .await?;

        self.images.insert(handle, adjusted);
        Ok(())
    }

    /// Adjust contrast
    pub async fn adjust_contrast(&mut self, handle: u32, value: i32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let contrast_factor = (value as f32 / 100.0) + 1.0;

        let adjusted = tokio::task::spawn_blocking(move || {
            let mut rgba = img.to_rgba8();

            for pixel in rgba.pixels_mut() {
                for channel in 0..3 {
                    let value = pixel[channel] as f32;
                    let adjusted = ((value - 128.0) * contrast_factor + 128.0).clamp(0.0, 255.0);
                    pixel[channel] = adjusted as u8;
                }
            }

            DynamicImage::ImageRgba8(rgba)
        })
        .await?;

        self.images.insert(handle, adjusted);
        Ok(())
    }

    /// Adjust saturation
    pub async fn adjust_saturation(&mut self, handle: u32, value: i32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let saturation_factor = (value as f32 / 100.0) + 1.0;

        let adjusted = tokio::task::spawn_blocking(move || {
            Self::adjust_saturation_impl(img, saturation_factor)
        })
        .await?;

        self.images.insert(handle, adjusted);
        Ok(())
    }

    /// Adjust hue
    pub async fn adjust_hue(&mut self, handle: u32, value: i32) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let hue_shift = value as f32;

        let adjusted = tokio::task::spawn_blocking(move || {
            Self::adjust_hue_impl(img, hue_shift)
        })
        .await?;

        self.images.insert(handle, adjusted);
        Ok(())
    }

    /// Apply all adjustments at once (more efficient)
    pub async fn adjust_all(&mut self, handle: u32, params: AdjustmentParams) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let adjusted = tokio::task::spawn_blocking(move || {
            let mut result = img;

            if params.brightness != 0 {
                result = result.brighten(params.brightness);
            }

            if params.contrast != 0 {
                let contrast_factor = (params.contrast as f32 / 100.0) + 1.0;
                result = Self::adjust_contrast_impl(result, contrast_factor);
            }

            if params.saturation != 0 {
                let saturation_factor = (params.saturation as f32 / 100.0) + 1.0;
                result = Self::adjust_saturation_impl(result, saturation_factor);
            }

            if params.hue != 0 {
                result = Self::adjust_hue_impl(result, params.hue as f32);
            }

            result
        })
        .await?;

        self.images.insert(handle, adjusted);
        Ok(())
    }

    // Helper functions for adjustments
    fn adjust_contrast_impl(img: DynamicImage, factor: f32) -> DynamicImage {
        let mut rgba = img.to_rgba8();

        for pixel in rgba.pixels_mut() {
            for channel in 0..3 {
                let value = pixel[channel] as f32;
                let adjusted = ((value - 128.0) * factor + 128.0).clamp(0.0, 255.0);
                pixel[channel] = adjusted as u8;
            }
        }

        DynamicImage::ImageRgba8(rgba)
    }

    fn adjust_saturation_impl(img: DynamicImage, factor: f32) -> DynamicImage {
        let mut rgba = img.to_rgba8();

        for pixel in rgba.pixels_mut() {
            let (h, s, l) = Self::rgb_to_hsl(pixel[0], pixel[1], pixel[2]);
            let new_s = (s * factor).clamp(0.0, 1.0);
            let (r, g, b) = Self::hsl_to_rgb(h, new_s, l);
            pixel[0] = r;
            pixel[1] = g;
            pixel[2] = b;
        }

        DynamicImage::ImageRgba8(rgba)
    }

    fn adjust_hue_impl(img: DynamicImage, shift: f32) -> DynamicImage {
        let mut rgba = img.to_rgba8();

        for pixel in rgba.pixels_mut() {
            let (h, s, l) = Self::rgb_to_hsl(pixel[0], pixel[1], pixel[2]);
            let new_h = (h + shift) % 360.0;
            let (r, g, b) = Self::hsl_to_rgb(new_h, s, l);
            pixel[0] = r;
            pixel[1] = g;
            pixel[2] = b;
        }

        DynamicImage::ImageRgba8(rgba)
    }

    // Color space conversions
    fn rgb_to_hsl(r: u8, g: u8, b: u8) -> (f32, f32, f32) {
        let r = r as f32 / 255.0;
        let g = g as f32 / 255.0;
        let b = b as f32 / 255.0;

        let max = r.max(g).max(b);
        let min = r.min(g).min(b);
        let delta = max - min;

        let l = (max + min) / 2.0;

        if delta == 0.0 {
            return (0.0, 0.0, l);
        }

        let s = if l < 0.5 {
            delta / (max + min)
        } else {
            delta / (2.0 - max - min)
        };

        let h = if max == r {
            60.0 * (((g - b) / delta) % 6.0)
        } else if max == g {
            60.0 * (((b - r) / delta) + 2.0)
        } else {
            60.0 * (((r - g) / delta) + 4.0)
        };

        let h = if h < 0.0 { h + 360.0 } else { h };

        (h, s, l)
    }

    fn hsl_to_rgb(h: f32, s: f32, l: f32) -> (u8, u8, u8) {
        let c = (1.0 - (2.0 * l - 1.0).abs()) * s;
        let x = c * (1.0 - ((h / 60.0) % 2.0 - 1.0).abs());
        let m = l - c / 2.0;

        let (r, g, b) = if h < 60.0 {
            (c, x, 0.0)
        } else if h < 120.0 {
            (x, c, 0.0)
        } else if h < 180.0 {
            (0.0, c, x)
        } else if h < 240.0 {
            (0.0, x, c)
        } else if h < 300.0 {
            (x, 0.0, c)
        } else {
            (c, 0.0, x)
        };

        (
            ((r + m) * 255.0) as u8,
            ((g + m) * 255.0) as u8,
            ((b + m) * 255.0) as u8,
        )
    }

    // ========================================================================
    // COMPOSITE OPERATIONS
    // ========================================================================

    /// Add watermark
    pub async fn add_watermark(
        &mut self,
        handle: u32,
        watermark_handle: u32,
        params: WatermarkParams,
    ) -> anyhow::Result<()> {
        let img = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let watermark = self.images.get(&watermark_handle)
            .ok_or_else(|| anyhow::anyhow!("Watermark handle {} not found", watermark_handle))?
            .clone();

        let result = tokio::task::spawn_blocking(move || {
            Self::composite_watermark(img, watermark, params)
        })
        .await??;

        self.images.insert(handle, result);
        Ok(())
    }

    fn composite_watermark(
        base: DynamicImage,
        watermark: DynamicImage,
        params: WatermarkParams,
    ) -> anyhow::Result<DynamicImage> {
        let (base_width, base_height) = base.dimensions();
        let (wm_width, wm_height) = watermark.dimensions();

        // Scale watermark if needed
        let scaled_watermark = if params.scale != 1.0 {
            let new_width = (wm_width as f32 * params.scale) as u32;
            let new_height = (wm_height as f32 * params.scale) as u32;
            watermark.resize(new_width, new_height, image::imageops::FilterType::Lanczos3)
        } else {
            watermark
        };

        let (wm_width, wm_height) = scaled_watermark.dimensions();

        // Calculate position
        let (x, y) = match params.position {
            Position::TopLeft => (0, 0),
            Position::TopCenter => ((base_width - wm_width) / 2, 0),
            Position::TopRight => (base_width - wm_width, 0),
            Position::CenterLeft => (0, (base_height - wm_height) / 2),
            Position::Center => ((base_width - wm_width) / 2, (base_height - wm_height) / 2),
            Position::CenterRight => (base_width - wm_width, (base_height - wm_height) / 2),
            Position::BottomLeft => (0, base_height - wm_height),
            Position::BottomCenter => ((base_width - wm_width) / 2, base_height - wm_height),
            Position::BottomRight => (base_width - wm_width, base_height - wm_height),
            Position::Custom(cx, cy) => (cx as u32, cy as u32),
        };

        // Overlay with opacity
        let wm_rgba = scaled_watermark.to_rgba8();
        let mut base_rgba = base.to_rgba8();

        for dy in 0..wm_height {
            for dx in 0..wm_width {
                let px = x + dx;
                let py = y + dy;

                if px < base_width && py < base_height {
                    let wm_pixel = wm_rgba.get_pixel(dx, dy);
                    let base_pixel = base_rgba.get_pixel_mut(px, py);

                    let alpha = (wm_pixel[3] as f32 / 255.0) * params.opacity;

                    for i in 0..3 {
                        let fg = wm_pixel[i] as f32;
                        let bg = base_pixel[i] as f32;
                        base_pixel[i] = ((fg * alpha) + (bg * (1.0 - alpha))) as u8;
                    }
                }
            }
        }

        Ok(DynamicImage::ImageRgba8(base_rgba))
    }

    /// Overlay one image on another
    pub async fn overlay(
        &mut self,
        handle: u32,
        overlay_handle: u32,
        x: i32,
        y: i32,
        opacity: f32,
    ) -> anyhow::Result<()> {
        let base = self.images.get(&handle)
            .ok_or_else(|| anyhow::anyhow!("Image handle {} not found", handle))?
            .clone();

        let overlay = self.images.get(&overlay_handle)
            .ok_or_else(|| anyhow::anyhow!("Overlay handle {} not found", overlay_handle))?
            .clone();

        let result = tokio::task::spawn_blocking(move || {
            Self::composite_overlay(base, overlay, x, y, opacity)
        })
        .await??;

        self.images.insert(handle, result);
        Ok(())
    }

    fn composite_overlay(
        base: DynamicImage,
        overlay: DynamicImage,
        x: i32,
        y: i32,
        opacity: f32,
    ) -> anyhow::Result<DynamicImage> {
        let (base_width, base_height) = base.dimensions();
        let (overlay_width, overlay_height) = overlay.dimensions();

        let mut base_rgba = base.to_rgba8();
        let overlay_rgba = overlay.to_rgba8();

        for dy in 0..overlay_height {
            for dx in 0..overlay_width {
                let px = x + dx as i32;
                let py = y + dy as i32;

                if px >= 0 && py >= 0 && px < base_width as i32 && py < base_height as i32 {
                    let overlay_pixel = overlay_rgba.get_pixel(dx, dy);
                    let base_pixel = base_rgba.get_pixel_mut(px as u32, py as u32);

                    let alpha = (overlay_pixel[3] as f32 / 255.0) * opacity;

                    for i in 0..3 {
                        let fg = overlay_pixel[i] as f32;
                        let bg = base_pixel[i] as f32;
                        base_pixel[i] = ((fg * alpha) + (bg * (1.0 - alpha))) as u8;
                    }
                }
            }
        }

        Ok(DynamicImage::ImageRgba8(base_rgba))
    }
}