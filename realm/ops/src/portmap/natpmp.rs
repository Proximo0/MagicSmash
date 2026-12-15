//! NAT-PMP (RFC 6886) port mapping: UDP to the default gateway's port 5351. Asked only when UPnP did not open
//! everything.

use super::{Opts, Proto, Report};
use std::net::{Ipv4Addr, SocketAddr, UdpSocket};
use std::time::Duration;

pub const PORT: u16 = 5351;

/// The default gateway (from /proc/net/route; Linux only, which is where the friends server runs).
pub fn default_gateway() -> Option<Ipv4Addr> {
    let text = std::fs::read_to_string("/proc/net/route").ok()?;
    gateway_from_route(&text)
}

/// The default route's gateway in a /proc/net/route table (hex, little-endian).
pub fn gateway_from_route(text: &str) -> Option<Ipv4Addr> {
    for line in text.lines().skip(1) {
        let f: Vec<&str> = line.split_whitespace().collect();
        if f.len() > 2 && f[1] == "00000000" {
            let g = u32::from_str_radix(f[2], 16).ok()?;
            if g != 0 {
                return Some(Ipv4Addr::from(g.to_le_bytes()));
            }
        }
    }
    None
}

fn server(o: &Opts) -> Option<SocketAddr> {
    o.natpmp.or_else(|| default_gateway().map(|g| SocketAddr::from((g, PORT))))
}

/// One request with the RFC's retries (250 ms, doubling, three tries here); the answer's bytes.
fn ask(to: SocketAddr, req: &[u8], wait: Duration) -> Option<Vec<u8>> {
    let s = UdpSocket::bind("0.0.0.0:0").ok()?;
    s.connect(to).ok()?;
    let mut t = Duration::from_millis(250);
    let mut buf = [0u8; 64];
    let mut spent = Duration::ZERO;
    for _ in 0..3 {
        s.send(req).ok()?;
        let _ = s.set_read_timeout(Some(t));
        if let Ok(n) = s.recv(&mut buf) {
            if n >= 4 && buf[1] == req[1] + 128 {
                return Some(buf[..n].to_vec());
            }
        }
        spent += t;
        if spent >= wait {
            break;
        }
        t *= 2;
    }
    None
}

fn result_code(b: &[u8]) -> u16 {
    u16::from_be_bytes([b[2], b[3]])
}

/// Plain words for NAT-PMP's result codes.
pub fn explain(code: u16) -> String {
    match code {
        1 => "1 unsupported version".into(),
        2 => "2 not authorized: NAT-PMP is off in the router".into(),
        3 => "3 network failure: the router has no internet address yet".into(),
        4 => "4 out of resources".into(),
        5 => "5 unsupported request".into(),
        c => format!("{c}"),
    }
}

/// One mapping request; Ok(lease the router gave) or Err(why).
pub fn request(to: SocketAddr, p: Proto, port: u16, lease: u32, wait: Duration) -> Result<u32, String> {
    let op = if p == Proto::Udp { 1 } else { 2 };
    let mut req = vec![0u8, op, 0, 0];
    req.extend_from_slice(&port.to_be_bytes());
    req.extend_from_slice(&(if lease == 0 { 0 } else { port }).to_be_bytes());
    req.extend_from_slice(&lease.to_be_bytes());
    let b = ask(to, &req, wait).ok_or("no answer")?;
    if b.len() < 16 {
        return Err("short answer".into());
    }
    match result_code(&b) {
        0 => {
            let ext = u16::from_be_bytes([b[10], b[11]]);
            if lease != 0 && ext != port {
                return Err(format!("the router gave outside port {ext}, not {port}"));
            }
            Ok(u32::from_be_bytes([b[12], b[13], b[14], b[15]]))
        }
        c => Err(explain(c)),
    }
}

/// The router's internet address.
pub fn external(to: SocketAddr, wait: Duration) -> Result<Ipv4Addr, String> {
    let b = ask(to, &[0, 0], wait).ok_or("no answer")?;
    if b.len() < 12 {
        return Err("short answer".into());
    }
    match result_code(&b) {
        0 => Ok(Ipv4Addr::new(b[8], b[9], b[10], b[11])),
        c => Err(explain(c)),
    }
}

/// Opens every port of `o` through NAT-PMP.
pub fn map_all(o: &Opts) -> Report {
    let mut r = Report { lease: o.lease.max(60), ..Report::default() };
    let Some(to) = server(o) else {
        r.problem = "no default gateway".into();
        return r;
    };
    let ext = match external(to, o.wait) {
        Ok(ip) => ip,
        Err(e) => {
            r.problem = format!("no NAT-PMP router answered ({e})");
            return r;
        }
    };
    r.method = "natpmp".into();
    r.router = to.to_string();
    r.external_ip = ext.to_string();
    r.local_ip = super::local_ip_towards(to).map(|i| i.to_string()).unwrap_or_default();
    for (p, port) in o.all() {
        match request(to, p, port, r.lease, o.wait) {
            Ok(l) => {
                r.lease = r.lease.min(l.max(60));
                r.mapped.push((p, port));
            }
            Err(e) => r.failed.push((p, port, e)),
        }
    }
    if r.mapped.is_empty() {
        r.problem = format!("the router refused: {}", r.failed.first().map(|f| f.2.as_str()).unwrap_or("?"));
    }
    r
}

/// Closes every port of `o` (lease 0).
pub fn unmap_all(o: &Opts) -> String {
    let Some(to) = server(o) else { return "no default gateway".into() };
    if external(to, o.wait).is_err() {
        return "no router answered".into();
    }
    let gone = o.all().into_iter().filter(|&(p, port)| request(to, p, port, 0, o.wait).is_ok()).count();
    format!("removed {gone}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_default_route_names_the_gateway() {
        let t = "Iface\tDestination\tGateway\tFlags\nenp3s0\t0001A8C0\t00000000\t0001\nenp3s0\t00000000\t0101A8C0\t0003\n";
        assert_eq!(gateway_from_route(t), Some(Ipv4Addr::new(192, 168, 1, 1)));
        assert_eq!(gateway_from_route("Iface\tDestination\tGateway\n"), None);
    }
}
