use serde::{Serialize, Deserialize};
use simd_json::OwnedValue;
use std::collections::HashMap;

#[derive(Debug, Serialize, Deserialize)]
pub struct HttpRequest<'a> {
    pub url: &'a str,
    pub method: &'a str,
    pub headers: HashMap<&'a str, &'a str>,
    pub body: Option<&'a str>,
    pub query_params: HashMap<&'a str, &'a str>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct HttpResponse {
    pub status_code: u16,
    pub headers: HashMap<String, String>,
    pub body: String,
    pub version: String,
    pub url: String,
    pub elapsed_ms: u128,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct HttpError {
    pub code: String,
    pub message: String,
    pub details: Option<OwnedValue>,
}

// Optional: Add a version enum for more efficient internal handling
#[derive(Debug, Serialize, Deserialize, Clone, Copy)]
pub enum HttpVersion {
    #[serde(rename = "HTTP/0.9")]
    Http09,
    #[serde(rename = "HTTP/1.0")]
    Http10,
    #[serde(rename = "HTTP/1.1")]
    Http11,
    #[serde(rename = "HTTP/2")]
    Http2,
    #[serde(rename = "HTTP/3")]
    Http3,
    #[serde(rename = "Unknown")]
    Unknown,
}

impl HttpVersion {
    pub fn as_str(&self) -> &'static str {
        match self {
            Self::Http09 => "HTTP/0.9",
            Self::Http10 => "HTTP/1.0",
            Self::Http11 => "HTTP/1.1",
            Self::Http2 => "HTTP/2",
            Self::Http3 => "HTTP/3",
            Self::Unknown => "Unknown",
        }
    }
}

// Optional: Alternative HttpError with cheaper details representation
#[derive(Debug, Serialize, Deserialize)]
pub struct SimpleHttpError {
    pub code: String,
    pub message: String,
    pub details: Option<String>, // Cheaper than OwnedValue for most cases
}