//! Opening the friends server's ports on the home router, so no one forwards a port by hand
//! (realm/playtest/server, `hordehearth-portmap.service`; docs/realm/ops.md, Friends server). Std only.
//!
//! - UPnP IGD first: an SSDP search finds the router's description, its WANIPConnection (or WANPPPConnection)
//!   service gets one AddPortMapping a port, and GetExternalIPAddress gives the house's internet address.
//! - NAT-PMP second (Apple and some other routers): UDP to the default gateway's port 5351.
//! - A mapping has a lease (`--lease`, one hour by default) and is renewed at half of it, so a router that reboots
//!   gets it back; a router that takes only permanent mappings (UPnP error 725) gets lease 0. `remove` deletes them
//!   (the service's ExecStopPost). A router that refuses is said plainly, and the status file says what to do by hand.

pub mod http;
pub mod natpmp;
pub mod upnp;

use std::net::{IpAddr, SocketAddr, UdpSocket};
use std::time::Duration;

/// The SSDP multicast address every UPnP device listens on.
pub const SSDP: &str = "239.255.255.250:1900";
/// The lease asked for by default, in seconds (renewed at half of it).
pub const LEASE_S: u32 = 3600;
/// A router that keeps only permanent mappings is checked again this often (it may have rebooted).
pub const PERMANENT_RECHECK_S: u64 = 1200;
/// After a failure, the next try.
pub const RETRY_S: u64 = 300;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Proto {
    Tcp,
    Udp,
}

impl Proto {
    pub fn name(self) -> &'static str {
        match self {
            Proto::Tcp => "TCP",
            Proto::Udp => "UDP",
        }
    }
}

/// What to open and how to find the router.
#[derive(Clone, Debug)]
pub struct Opts {
    pub tcp: Vec<u16>,
    pub udp: Vec<u16>,
    pub lease: u32,
    pub label: String,
    /// Where the SSDP search goes (the multicast address; a test points it at its stand-in).
    pub ssdp: SocketAddr,
    /// The NAT-PMP server (default: the default gateway's port 5351).
    pub natpmp: Option<SocketAddr>,
    /// How long to wait for answers.
    pub wait: Duration,
}

impl Opts {
    pub fn new(tcp: Vec<u16>, udp: Vec<u16>) -> Opts {
        Opts {
            tcp,
            udp,
            lease: LEASE_S,
            label: "Horde and Hearth".into(),
            ssdp: SSDP.parse().expect("SSDP address"),
            natpmp: None,
            wait: Duration::from_millis(2500),
        }
    }

    pub fn all(&self) -> Vec<(Proto, u16)> {
        self.tcp.iter().map(|&p| (Proto::Tcp, p)).chain(self.udp.iter().map(|&p| (Proto::Udp, p))).collect()
    }
}

/// What a try did.
#[derive(Clone, Debug, Default)]
pub struct Report {
    /// "upnp", "natpmp", or "" when no router answered.
    pub method: String,
    pub router: String,
    pub local_ip: String,
    pub external_ip: String,
    /// The lease the router took (0: permanent).
    pub lease: u32,
    pub mapped: Vec<(Proto, u16)>,
    pub failed: Vec<(Proto, u16, String)>,
    /// Why nothing worked, in plain words (empty when every port is open).
    pub problem: String,
}

impl Report {
    pub fn ok(&self) -> bool {
        !self.mapped.is_empty() && self.failed.is_empty() && self.problem.is_empty()
    }

    /// "mapped" (all), "partial" (some), "refused" (a router answered, none mapped) or "none" (no router found).
    pub fn state(&self) -> &'static str {
        if self.ok() {
            "mapped"
        } else if !self.mapped.is_empty() {
            "partial"
        } else if !self.method.is_empty() {
            "refused"
        } else {
            "none"
        }
    }

    /// One log line: `PORTMAP mapped upnp router=... external=... tcp=7700 udp=7800-7815 lease=3600`.
    pub fn line(&self) -> String {
        let mut s = format!("PORTMAP {} {}", self.state(), if self.method.is_empty() { "-" } else { self.method.as_str() });
        if !self.router.is_empty() {
            s += &format!(" router={}", self.router);
        }
        if !self.external_ip.is_empty() {
            s += &format!(" external={}", self.external_ip);
        }
        for p in [Proto::Tcp, Proto::Udp] {
            let ports: Vec<u16> = self.mapped.iter().filter(|m| m.0 == p).map(|m| m.1).collect();
            if !ports.is_empty() {
                s += &format!(" {}={}", p.name().to_lowercase(), ranges(&ports));
            }
        }
        if !self.mapped.is_empty() {
            s += &format!(" lease={}", self.lease);
        }
        if let Some((p, port, why)) = self.failed.first() {
            s += &format!(" failed={} ({} {port}: {why})", self.failed.len(), p.name());
        }
        if !self.problem.is_empty() {
            s += &format!(" problem=\"{}\"", self.problem);
        }
        s
    }

    /// The status file `status.sh` reads (key=value lines; `time` is Unix seconds).
    pub fn status_file(&self, now_s: u64) -> String {
        let list = |p: Proto, v: &[(Proto, u16)]| ranges(&v.iter().filter(|m| m.0 == p).map(|m| m.1).collect::<Vec<_>>());
        let failed: Vec<String> = self.failed.iter().map(|(p, n, w)| format!("{} {n}: {w}", p.name())).collect();
        format!(
            "state={}\nmethod={}\nrouter={}\nlocal_ip={}\nexternal_ip={}\nexternal_private={}\nlease={}\ntcp={}\nudp={}\nfailed={}\nproblem={}\ntime={now_s}\n",
            self.state(),
            self.method,
            self.router,
            self.local_ip,
            self.external_ip,
            if is_private_v4(&self.external_ip) { "yes" } else { "no" },
            self.lease,
            list(Proto::Tcp, &self.mapped),
            list(Proto::Udp, &self.mapped),
            failed.join("; ").replace('\n', " "),
            self.problem.replace('\n', " "),
        )
    }
}

/// "7800-7815,7820": the ports, in order, each once.
pub fn parse_ports(spec: &str) -> Result<Vec<u16>, String> {
    let mut out = Vec::new();
    for part in spec.split(',').map(str::trim).filter(|s| !s.is_empty()) {
        let (a, b) = part.split_once('-').unwrap_or((part, part));
        let num = |s: &str| s.trim().parse::<u16>().ok().filter(|&n| n > 0).ok_or(format!("not a port: {s}"));
        let (a, b) = (num(a)?, num(b)?);
        if b < a || b - a > 64 {
            return Err(format!("bad port range {part}"));
        }
        out.extend(a..=b);
    }
    out.sort_unstable();
    out.dedup();
    Ok(out)
}

/// The ports back as text: "7800-7815,7820".
pub fn ranges(ports: &[u16]) -> String {
    let mut v = ports.to_vec();
    v.sort_unstable();
    v.dedup();
    let mut parts = Vec::new();
    let mut i = 0;
    while i < v.len() {
        let mut j = i;
        while j + 1 < v.len() && v[j + 1] == v[j] + 1 {
            j += 1;
        }
        parts.push(if i == j { v[i].to_string() } else { format!("{}-{}", v[i], v[j]) });
        i = j + 1;
    }
    parts.join(",")
}

/// Whether an IPv4 address is one a home network or a provider's shared network uses (then the "internet address"
/// the router has is not the house's: a second router in front, or the provider's CGNAT).
pub fn is_private_v4(ip: &str) -> bool {
    match ip.parse::<std::net::Ipv4Addr>() {
        Ok(a) => a.is_private() || a.is_loopback() || a.is_link_local() || (a.octets()[0] == 100 && (a.octets()[1] & 0xC0) == 64),
        Err(_) => false,
    }
}

/// This PC's address on the way to `to` (no packet is sent: a connected UDP socket only picks the route).
pub fn local_ip_towards(to: SocketAddr) -> Option<IpAddr> {
    let s = UdpSocket::bind(if to.is_ipv4() { "0.0.0.0:0" } else { "[::]:0" }).ok()?;
    s.connect(to).ok()?;
    s.local_addr().ok().map(|a| a.ip())
}

/// Opens every port: UPnP, then NAT-PMP for what UPnP could not do.
pub fn map_all(o: &Opts) -> Report {
    let mut r = upnp::map_all(o);
    if r.ok() {
        return r;
    }
    let n = natpmp::map_all(o);
    if n.ok() || (r.mapped.is_empty() && !n.method.is_empty()) {
        return n;
    }
    if r.method.is_empty() && n.method.is_empty() {
        r.problem = "no router answered UPnP or NAT-PMP: UPnP is probably off in the router's settings".into();
    }
    r
}

/// Closes every port this opened (both ways; a router that never had them just says so).
pub fn unmap_all(o: &Opts) -> String {
    let u = upnp::unmap_all(o);
    let n = natpmp::unmap_all(o);
    format!("PORTMAP removed upnp: {u}; natpmp: {n}")
}

/// What `status.sh` prints when the ports are not open: the one-time steps in the router's page.
pub fn manual_steps(tcp: &str, udp: &str, local_ip: &str) -> String {
    format!(
        "Open the router's page (the address on its sticker, often 192.168.1.1 or 192.168.0.1). Either switch UPnP on \
         (often under Advanced, NAT or Network; the server then opens its ports itself within 5 minutes), or add port \
         forwarding (\"Port forwarding\", \"Virtual server\" or \"NAT\") to {local_ip}: TCP {tcp} and UDP {udp}. \
         Also reserve that address for this PC (\"DHCP reservation\")."
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ports_parse_and_print_back() {
        assert_eq!(parse_ports("7800-7803, 7700,7801").unwrap(), vec![7700, 7800, 7801, 7802, 7803]);
        assert_eq!(ranges(&[7800, 7801, 7802, 7700, 7810]), "7700,7800-7802,7810");
        assert!(parse_ports("0").is_err() && parse_ports("7900-7800").is_err() && parse_ports("1-9000").is_err());
        assert_eq!(parse_ports("").unwrap(), Vec::<u16>::new());
    }

    #[test]
    fn private_addresses_are_spotted() {
        for ip in ["192.168.1.1", "10.0.0.5", "172.20.1.1", "100.64.3.4", "100.127.0.1"] {
            assert!(is_private_v4(ip), "{ip}");
        }
        for ip in ["8.8.8.8", "100.128.0.1", "", "x"] {
            assert!(!is_private_v4(ip), "{ip}");
        }
    }

    #[test]
    fn a_report_names_its_state() {
        let mut r = Report::default();
        assert_eq!(r.state(), "none");
        r.method = "upnp".into();
        assert_eq!(r.state(), "refused");
        r.mapped.push((Proto::Tcp, 7700));
        assert_eq!(r.state(), "mapped");
        r.failed.push((Proto::Udp, 7800, "718 ConflictInMappingEntry".into()));
        assert_eq!(r.state(), "partial");
        assert!(r.line().contains("tcp=7700") && r.line().contains("failed=1"), "{}", r.line());
        assert!(r.status_file(5).contains("state=partial\n") && r.status_file(5).ends_with("time=5\n"));
    }
}
