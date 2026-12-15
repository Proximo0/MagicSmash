//! The little HTTP/1.1 a router's UPnP needs: GET its description, POST a SOAP call. Plain TCP, `Connection: close`,
//! chunked bodies undone. Std only.

use std::io::{Read, Write};
use std::net::{TcpStream, ToSocketAddrs};
use std::time::Duration;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Url {
    pub host: String,
    pub port: u16,
    pub path: String,
}

impl Url {
    /// `http://host[:port]/path` (a router's URLs are plain http on the home network).
    pub fn parse(u: &str) -> Option<Url> {
        let rest = u.trim().strip_prefix("http://").or_else(|| u.trim().strip_prefix("HTTP://"))?;
        let (hp, path) = match rest.find('/') {
            Some(i) => (&rest[..i], &rest[i..]),
            None => (rest, "/"),
        };
        let (host, port) = match hp.rsplit_once(':') {
            Some((h, p)) if !h.ends_with(']') || h.starts_with('[') => (h, p.parse().ok()?),
            _ => (hp, 80),
        };
        if host.is_empty() {
            return None;
        }
        Some(Url { host: host.trim_matches(['[', ']']).to_string(), port, path: path.to_string() })
    }

    /// `rel` against this URL: absolute stays, `/x` takes this host, `x` goes beside this path.
    pub fn join(&self, rel: &str) -> Option<Url> {
        let rel = rel.trim();
        if rel.starts_with("http://") {
            return Url::parse(rel);
        }
        let path = if rel.starts_with('/') {
            rel.to_string()
        } else {
            let dir = self.path.rsplit_once('/').map(|(d, _)| d).unwrap_or("");
            format!("{dir}/{rel}")
        };
        Some(Url { host: self.host.clone(), port: self.port, path })
    }

    pub fn base(&self) -> String {
        if self.host.contains(':') { format!("http://[{}]:{}", self.host, self.port) } else { format!("http://{}:{}", self.host, self.port) }
    }
}

/// One request; returns (status code, body).
pub fn request(url: &Url, method: &str, headers: &[(&str, String)], body: &str, timeout: Duration) -> Result<(u16, String), String> {
    let addr = (url.host.as_str(), url.port).to_socket_addrs().map_err(|e| format!("{}: {e}", url.base()))?.next().ok_or(format!("{}: no address", url.base()))?;
    let mut s = TcpStream::connect_timeout(&addr, timeout).map_err(|e| format!("{}: {e}", url.base()))?;
    s.set_read_timeout(Some(timeout)).map_err(|e| e.to_string())?;
    s.set_write_timeout(Some(timeout)).map_err(|e| e.to_string())?;
    let host = if url.port == 80 { url.host.clone() } else { format!("{}:{}", url.host, url.port) };
    let mut req = format!("{method} {} HTTP/1.1\r\nHost: {host}\r\nConnection: close\r\nUser-Agent: realm-ops UPnP/1.1\r\n", url.path);
    for (k, v) in headers {
        req += &format!("{k}: {v}\r\n");
    }
    if method == "POST" {
        req += &format!("Content-Length: {}\r\n", body.len());
    }
    req += "\r\n";
    req += body;
    s.write_all(req.as_bytes()).map_err(|e| format!("{}: {e}", url.base()))?;
    let mut raw = Vec::new();
    // A router may keep the connection open past its answer: what came before a timeout still counts.
    if let Err(e) = s.take(1 << 20).read_to_end(&mut raw) {
        if raw.is_empty() {
            return Err(format!("{}: {e}", url.base()));
        }
    }
    parse_response(&String::from_utf8_lossy(&raw))
}

/// Status code and body of a whole response (chunked or not).
pub fn parse_response(text: &str) -> Result<(u16, String), String> {
    let (head, body) = text.split_once("\r\n\r\n").or_else(|| text.split_once("\n\n")).ok_or("no HTTP header in the answer")?;
    let code = head.split_whitespace().nth(1).and_then(|c| c.parse::<u16>().ok()).ok_or("no HTTP status in the answer")?;
    let chunked = head.lines().any(|l| {
        let l = l.to_ascii_lowercase();
        l.starts_with("transfer-encoding:") && l.contains("chunked")
    });
    Ok((code, if chunked { dechunk(body) } else { body.to_string() }))
}

fn dechunk(mut body: &str) -> String {
    let mut out = String::new();
    loop {
        let Some((size, rest)) = body.split_once("\r\n") else { break };
        let Ok(n) = usize::from_str_radix(size.split(';').next().unwrap_or("").trim(), 16) else { break };
        if n == 0 || rest.len() < n {
            out += &rest[..n.min(rest.len())];
            break;
        }
        out += &rest[..n];
        body = rest[n..].strip_prefix("\r\n").unwrap_or(&rest[n..]);
    }
    out
}

/// The text of the first element named `name` (any namespace prefix), entities undone.
pub fn xml_text(xml: &str, name: &str) -> Option<String> {
    let mut i = 0;
    while let Some(off) = xml[i..].find('<') {
        let s = i + off + 1;
        let end = s + xml[s..].find('>')?;
        let tag = &xml[s..end];
        let tname = tag.split_whitespace().next().unwrap_or("").trim_end_matches('/');
        if !tname.starts_with('/') && tname.rsplit(':').next() == Some(name) {
            if tag.ends_with('/') {
                return Some(String::new());
            }
            let close = xml[end + 1..].find("</")?;
            let t = xml[end + 1..end + 1 + close].trim();
            return Some(t.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&apos;", "'").replace("&amp;", "&"));
        }
        i = end + 1;
    }
    None
}

/// Each `<name>...</name>` block (any prefix), in order.
pub fn xml_blocks<'a>(xml: &'a str, name: &str) -> Vec<&'a str> {
    let mut out = Vec::new();
    let mut i = 0;
    while let Some(off) = xml[i..].find('<') {
        let s = i + off + 1;
        let Some(e) = xml[s..].find('>') else { break };
        let end = s + e;
        let tname = xml[s..end].split_whitespace().next().unwrap_or("");
        if !tname.starts_with('/') && tname.rsplit(':').next() == Some(name) {
            let close = format!("</{tname}>");
            match xml[end + 1..].find(&close) {
                Some(c) => {
                    out.push(&xml[end + 1..end + 1 + c]);
                    i = end + 1 + c + close.len();
                }
                None => break,
            }
        } else {
            i = end + 1;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn urls_parse_and_join() {
        let u = Url::parse("http://192.168.1.1:5000/rootDesc.xml").unwrap();
        assert_eq!((u.host.as_str(), u.port, u.path.as_str()), ("192.168.1.1", 5000, "/rootDesc.xml"));
        assert_eq!(u.join("/ctl/IPConn").unwrap().path, "/ctl/IPConn");
        assert_eq!(u.join("ctl/IPConn").unwrap().path, "/ctl/IPConn");
        assert_eq!(Url::parse("http://10.0.0.1/a/b.xml").unwrap().join("c").unwrap().path, "/a/c");
        assert_eq!(u.join("http://10.0.0.2:80/x").unwrap().host, "10.0.0.2");
        assert!(Url::parse("https://x/").is_none() && Url::parse("http://").is_none());
    }

    #[test]
    fn responses_and_xml() {
        let r = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n";
        assert_eq!(parse_response(r).unwrap(), (200, "hello world".to_string()));
        let x = "<s:Body><u:R xmlns:u=\"x\"><NewExternalIPAddress>1.2.3.4</NewExternalIPAddress><e/></u:R><b>a &amp; b</b></s:Body>";
        assert_eq!(xml_text(x, "NewExternalIPAddress").as_deref(), Some("1.2.3.4"));
        assert_eq!(xml_text(x, "e").as_deref(), Some(""));
        assert_eq!(xml_text(x, "b").as_deref(), Some("a & b"));
        assert_eq!(xml_blocks("<service><a>1</a></service><x/><service><a>2</a></service>", "service"), vec!["<a>1</a>", "<a>2</a>"]);
    }
}
