use crate::models::{HttpRequest, HttpResponse};
use crate::client_config::ClientConfig;
use crate::header_utils::HeaderUtils;
use crate::method_utils::MethodUtils;
use crate::shared_client::MOBILE_CLIENT;

use reqwest::{Client, Version};
use std::sync::Arc;
use std::time::Instant;
use anyhow::Result;
use futures_util::stream::{self, StreamExt};

pub struct HttpClient {
    client: Arc<Client>,
}

impl HttpClient {
    pub fn new() -> Self {
        Self {
            client: Arc::new(ClientConfig::build_mobile_client()),
        }
    }

    pub fn shared() -> Self {
        Self {
            client: Arc::new(
                MOBILE_CLIENT.get_or_init(|| ClientConfig::build_shared_mobile_client()).clone()
            ),
        }
    }

    /// Executes a single HTTP/2 request, optimized for JSON
    pub async fn execute_request(&self, request: HttpRequest<'_>) -> Result<HttpResponse> {
        let start_time = Instant::now();

        let method = MethodUtils::parse_method(request.method)?;
        let mut req_builder = self.client.request(method, request.url);

        if !request.headers.is_empty() {
            let headers = HeaderUtils::build_header_map(&request.headers)?;
            req_builder = req_builder.headers(headers);
        }

        if !request.query_params.is_empty() {
            req_builder = req_builder.query(&request.query_params);
        }

        if let Some(body) = request.body {
            req_builder = req_builder.body(body.to_string());
        }

        req_builder = req_builder.version(Version::HTTP_2);

        let response = req_builder.send().await?;
        let status_code = response.status().as_u16();
        let version = Self::version_to_string(response.version());
        let headers = HeaderUtils::extract_response_headers(response.headers());
        let body_bytes = response.bytes().await?;

        // Convert bytes to UTF-8 string efficiently with validation
        // This avoids the unnecessary JSON parsing copy and handles invalid UTF-8 gracefully
        let body = String::from_utf8(body_bytes.to_vec())
            .map_err(|e| anyhow::anyhow!("Response body contains invalid UTF-8: {}", e))?;

        let elapsed_ms = start_time.elapsed().as_millis();

        Ok(HttpResponse {
            status_code,
            headers,
            body,
            version: version.to_string(),
            url: request.url.to_string(),
            elapsed_ms,
        })
    }

    pub async fn execute_requests_batch(&self, requests: Vec<HttpRequest<'_>>, concurrency: usize) -> Vec<HttpResponse> {
        stream::iter(requests.into_iter())
            .map(|req| self.execute_request(req))
            .buffer_unordered(concurrency)
            .filter_map(|res| async move { res.ok() })
            .collect::<Vec<_>>()
            .await
    }

    fn version_to_string(version: Version) -> &'static str {
        match version {
            Version::HTTP_09 => "HTTP/0.9",
            Version::HTTP_10 => "HTTP/1.0",
            Version::HTTP_11 => "HTTP/1.1",
            Version::HTTP_2 => "HTTP/2",
            _ => "Unknown",
        }
    }

    pub async fn prewarm(&self, urls: &[&str]) {
        // Fire and forget for connection establishment, but don't wait for response bodies
        // This populates the connection pool without wasting bandwidth
        let _ = futures_util::future::join_all(
            urls.iter().map(|&url| {
                self.client
                    .get(url)
                    .version(Version::HTTP_2)
                    .send()
            })
        ).await;
    }
}

impl Default for HttpClient {
    fn default() -> Self {
        Self::new()
    }
}