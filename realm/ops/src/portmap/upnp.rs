//! UPnP IGD port mapping: SSDP search, the router's description, SOAP AddPortMapping / DeletePortMapping /
//! GetExternalIPAddress on its WANIPConnection (or WANPPPConnection) service.

use super::http::{self, Url};
use super::{Opts, Proto, Report, local_ip_towards};
use std::net::{ToSocketAddrs, UdpSocket};
use std::time::{Duration, Instant};

/// What the search asks for: the router itself, and its connection services (some routers answer only those).
const SEARCH: [&str; 4] = [
    "urn:schemas-upnp-org:device:InternetGatewayDevice:1",
    "urn:schemas-upnp-org:device:InternetGatewayDevice:2",
    "urn:schemas-upnp-org:service:WANIPConnection:1",
    "urn:schemas-upnp-org:service:WANPPPConnection:1",
];

/// A router's connection service.
#[derive(Clone, Debug)]
pub struct Igd {
    pub location: String,
    pub control: Url,
    pub service: String,
}

/// The routers' description URLs that answered the search (each once).
pub fn discover(o: &Opts) -> Vec<String> {
    let Ok(s) = UdpSocket::bind(if o.ssdp.is_ipv4() { "0.0.0.0:0" } else { "[::]:0" }) else { return Vec::new() };
    let _ = s.set_multicast_ttl_v4(2);
    for st in SEARCH {
        let msg = format!("M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nST: {st}\r\nMAN: \"ssdp:discover\"\r\nMX: 2\r\n\r\n");
        let _ = s.send_to(msg.as_bytes(), o.ssdp);
    }
    let end = Instant::now() + o.wait;
    let mut out: Vec<String> = Vec::new();
    let mut buf = [0u8; 2048];
    while let Some(left) = end.checked_duration_since(Instant::now()).filter(|d| !d.is_zero()) {
        let _ = s.set_read_timeout(Some(left));
        let Ok((n, _)) = s.recv_from(&mut buf) else { break };
        let text = String::from_utf8_lossy(&buf[..n]);
        for line in text.lines() {
            if let Some((k, v)) = line.split_once(':') {
                if k.trim().eq_ignore_ascii_case("location") && !out.iter().any(|l| l == v.trim()) {
                    out.push(v.trim().to_string());
                }
            }
        }
    }
    out
}

/// The connection services a description lists (WANIPConnection first).
pub fn services(location: &str, desc: &str) -> Vec<Igd> {
    let Some(loc) = Url::parse(location) else { return Vec::new() };
    let base = http::xml_text(desc, "URLBase").filter(|b| !b.is_empty()).and_then(|b| Url::parse(&b)).unwrap_or(loc);
    let mut out = Vec::new();
    for want in ["WANIPConnection", "WANPPPConnection"] {
        for block in http::xml_blocks(desc, "service") {
            let st = http::xml_text(block, "serviceType").unwrap_or_default();
            let Some(ctl) = http::xml_text(block, "controlURL") else { continue };
            if st.contains(want) {
                if let Some(control) = base.join(&ctl) {
                    out.push(Igd { location: location.to_string(), control, service: st });
                }
            }
        }
    }
    out
}

/// A SOAP call; Ok(body) or Err((UPnP error code, its description)).
pub fn soap(g: &Igd, action: &str, args: &[(&str, String)], wait: Duration) -> Result<String, (u32, String)> {
    let mut inner = String::new();
    for (k, v) in args {
        inner += &format!("<{k}>{}</{k}>", v.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;"));
    }
    let body = format!(
        "<?xml version=\"1.0\"?>\r\n<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\" s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body><u:{action} xmlns:u=\"{}\">{inner}</u:{action}></s:Body></s:Envelope>\r\n",
        g.service
    );
    let headers = [("Content-Type", "text/xml; charset=\"utf-8\"".to_string()), ("SOAPAction", format!("\"{}#{action}\"", g.service))];
    match http::request(&g.control, "POST", &headers, &body, wait) {
        Ok((200, b)) => Ok(b),
        Ok((code, b)) => {
            let n = http::xml_text(&b, "errorCode").and_then(|c| c.parse().ok()).unwrap_or(0);
            let d = http::xml_text(&b, "errorDescription").unwrap_or_else(|| format!("HTTP {code}"));
            Err((n, d))
        }
        Err(e) => Err((0, e)),
    }
}

/// The first service that answers GetExternalIPAddress, with that address.
pub fn find(o: &Opts) -> Option<(Igd, String)> {
    for loc in discover(o) {
        let Some(url) = Url::parse(&loc) else { continue };
        let Ok((200, desc)) = http::request(&url, "GET", &[], "", o.wait) else { continue };
        for g in services(&loc, &desc) {
            if let Ok(b) = soap(&g, "GetExternalIPAddress", &[], o.wait) {
                return Some((g, http::xml_text(&b, "NewExternalIPAddress").unwrap_or_default()));
            }
        }
    }
    None
}

fn add(g: &Igd, o: &Opts, p: Proto, port: u16, client: &str, lease: u32) -> Result<(), (u32, String)> {
    let args = [
        ("NewRemoteHost", String::new()),
        ("NewExternalPort", port.to_string()),
        ("NewProtocol", p.name().to_string()),
        ("NewInternalPort", port.to_string()),
        ("NewInternalClient", client.to_string()),
        ("NewEnabled", "1".to_string()),
        ("NewPortMappingDescription", format!("{} {} {port}", o.label, p.name())),
        ("NewLeaseDuration", lease.to_string()),
    ];
    soap(g, "AddPortMapping", &args, o.wait).map(|_| ())
}

fn delete(g: &Igd, o: &Opts, p: Proto, port: u16) -> Result<(), (u32, String)> {
    let args = [("NewRemoteHost", String::new()), ("NewExternalPort", port.to_string()), ("NewProtocol", p.name().to_string())];
    soap(g, "DeletePortMapping", &args, o.wait).map(|_| ())
}

/// Which PC a port is forwarded to now ("" when unknown).
fn holder(g: &Igd, o: &Opts, p: Proto, port: u16) -> String {
    let args = [("NewRemoteHost", String::new()), ("NewExternalPort", port.to_string()), ("NewProtocol", p.name().to_string())];
    soap(g, "GetSpecificPortMappingEntry", &args, o.wait).ok().and_then(|b| http::xml_text(&b, "NewInternalClient")).unwrap_or_default()
}

/// Plain words for the errors routers give.
pub fn explain(code: u32, desc: &str) -> String {
    let why = match code {
        606 | 401 => "the router allows UPnP to read but not to change (switch on \"allow changes\" or similar)",
        718 => "another PC has this port",
        725 => "the router keeps only permanent mappings",
        728 => "the router's table of mappings is full",
        _ => "",
    };
    if why.is_empty() { format!("{code} {desc}") } else { format!("{code} {desc}: {why}") }
}

/// Opens every port of `o` through UPnP.
pub fn map_all(o: &Opts) -> Report {
    let mut r = Report { lease: o.lease, ..Report::default() };
    let Some((g, ext)) = find(o) else {
        r.problem = "no UPnP router answered".into();
        return r;
    };
    r.method = "upnp".into();
    r.router = g.control.base();
    r.external_ip = ext;
    let to = (g.control.host.as_str(), g.control.port).to_socket_addrs().ok().and_then(|mut a| a.next());
    let Some(me) = to.and_then(local_ip_towards) else {
        r.problem = format!("no route to the router at {}", r.router);
        return r;
    };
    r.local_ip = me.to_string();
    for (p, port) in o.all() {
        let mut res = add(&g, o, p, port, &r.local_ip, r.lease);
        if matches!(res, Err((725, _))) && r.lease != 0 {
            r.lease = 0;
            res = add(&g, o, p, port, &r.local_ip, 0);
        }
        if matches!(res, Err((718, _))) {
            // Ours from before (this PC's address, an older lease) is renewed; another PC's is left alone.
            let who = holder(&g, o, p, port);
            if who == r.local_ip {
                let _ = delete(&g, o, p, port);
                res = add(&g, o, p, port, &r.local_ip, r.lease);
            } else if !who.is_empty() {
                res = Err((718, format!("ConflictInMappingEntry (forwarded to {who})")));
            }
        }
        match res {
            Ok(()) => r.mapped.push((p, port)),
            Err((c, d)) => r.failed.push((p, port, explain(c, &d))),
        }
    }
    if r.mapped.is_empty() {
        r.problem = format!("the router refused: {}", r.failed.first().map(|f| f.2.as_str()).unwrap_or("?"));
    }
    r
}

/// Closes every port of `o` (a plain summary: "removed N" or why not).
pub fn unmap_all(o: &Opts) -> String {
    let Some((g, _)) = find(o) else { return "no router answered".into() };
    let (mut gone, mut kept) = (0, 0);
    for (p, port) in o.all() {
        match delete(&g, o, p, port) {
            Ok(()) => gone += 1,
            Err(_) => kept += 1,
        }
    }
    format!("removed {gone}, {kept} not there")
}
