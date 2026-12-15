//! The router port mapper (realm_ops::portmap) against stand-in routers on 127.0.0.1: a UPnP IGD (SSDP answer,
//! chunked description, SOAP control) and a NAT-PMP server. Each test has its own stand-ins on free ports.

use realm_ops::portmap::{self, Opts, Proto, http};
use std::collections::HashMap;
use std::io::{Read, Write};
use std::net::{SocketAddr, TcpListener, UdpSocket};
use std::sync::{Arc, Mutex};
use std::time::Duration;

#[derive(Default)]
struct Router {
    /// (protocol, port) -> (internal client, lease)
    table: HashMap<(String, u16), (String, u32)>,
    refuse: bool,
    permanent_only: bool,
    calls: Vec<String>,
}

type Shared = Arc<Mutex<Router>>;

const DESC: &str = "<?xml version=\"1.0\"?><root xmlns=\"urn:schemas-upnp-org:device-1-0\"><device>\
<deviceType>urn:schemas-upnp-org:device:InternetGatewayDevice:1</deviceType><deviceList><device><deviceList><device>\
<serviceList><service><serviceType>urn:schemas-upnp-org:service:WANCommonInterfaceConfig:1</serviceType>\
<controlURL>/ctl/CmnIfCfg</controlURL></service><service><serviceType>urn:schemas-upnp-org:service:WANIPConnection:1</serviceType>\
<serviceId>urn:upnp-org:serviceId:WANIPConn1</serviceId><controlURL>ctl/IPConn</controlURL><eventSubURL>/evt/IPConn</eventSubURL>\
</service></serviceList></device></deviceList></device></deviceList></device></root>";

fn soap_ok(action: &str, inner: &str) -> String {
    let body = format!(
        "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\"><s:Body><u:{action}Response xmlns:u=\"urn:schemas-upnp-org:service:WANIPConnection:1\">{inner}</u:{action}Response></s:Body></s:Envelope>"
    );
    format!("HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nContent-Length: {}\r\n\r\n{body}", body.len())
}

fn soap_err(code: u32, desc: &str) -> String {
    let body = format!(
        "<?xml version=\"1.0\"?><s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\"><s:Body><s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring><detail><UPnPError xmlns=\"urn:schemas-upnp-org:control-1-0\"><errorCode>{code}</errorCode><errorDescription>{desc}</errorDescription></UPnPError></detail></s:Fault></s:Body></s:Envelope>"
    );
    format!("HTTP/1.1 500 Internal Server Error\r\nContent-Length: {}\r\n\r\n{body}", body.len())
}

fn answer(r: &Shared, req: &str) -> String {
    let (head, body) = req.split_once("\r\n\r\n").unwrap_or((req, ""));
    let path = head.split_whitespace().nth(1).unwrap_or("");
    if head.starts_with("GET ") && path == "/rootDesc.xml" {
        // Chunked, as some routers send it.
        let (a, b) = DESC.split_at(100);
        return format!("HTTP/1.1 200 OK\r\nContent-Type: text/xml\r\nTransfer-Encoding: chunked\r\n\r\n{:x}\r\n{a}\r\n{:x}\r\n{b}\r\n0\r\n\r\n", a.len(), b.len());
    }
    if path != "/ctl/IPConn" {
        return "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n".into();
    }
    let action = head.lines().find_map(|l| l.strip_prefix("SOAPAction: ")).and_then(|a| a.trim_matches('"').split('#').nth(1)).unwrap_or("").to_string();
    let arg = |k: &str| http::xml_text(body, k).unwrap_or_default();
    let mut g = r.lock().unwrap();
    g.calls.push(action.clone());
    let key = (arg("NewProtocol"), arg("NewExternalPort").parse::<u16>().unwrap_or(0));
    match action.as_str() {
        "GetExternalIPAddress" => soap_ok(&action, "<NewExternalIPAddress>203.0.113.7</NewExternalIPAddress>"),
        "AddPortMapping" => {
            let lease: u32 = arg("NewLeaseDuration").parse().unwrap_or(0);
            let client = arg("NewInternalClient");
            if g.refuse {
                soap_err(606, "Action not authorized")
            } else if g.permanent_only && lease != 0 {
                soap_err(725, "OnlyPermanentLeasesSupported")
            } else if g.table.get(&key).is_some_and(|(c, _)| *c != client) {
                soap_err(718, "ConflictInMappingEntry")
            } else if arg("NewInternalPort") != key.1.to_string() || arg("NewEnabled") != "1" {
                soap_err(402, "Invalid Args")
            } else {
                g.table.insert(key, (client, lease));
                soap_ok(&action, "")
            }
        }
        "GetSpecificPortMappingEntry" => match g.table.get(&key) {
            Some((c, l)) => soap_ok(&action, &format!("<NewInternalPort>{}</NewInternalPort><NewInternalClient>{c}</NewInternalClient><NewEnabled>1</NewEnabled><NewLeaseDuration>{l}</NewLeaseDuration>", key.1)),
            None => soap_err(714, "NoSuchEntryInArray"),
        },
        "DeletePortMapping" => {
            if g.table.remove(&key).is_some() {
                soap_ok(&action, "")
            } else {
                soap_err(714, "NoSuchEntryInArray")
            }
        }
        _ => soap_err(401, "Invalid Action"),
    }
}

/// A stand-in UPnP router; returns the SSDP address to search.
fn fake_igd(r: Shared) -> SocketAddr {
    let web = TcpListener::bind("127.0.0.1:0").unwrap();
    let web_port = web.local_addr().unwrap().port();
    let rr = r.clone();
    std::thread::spawn(move || {
        for s in web.incoming() {
            let Ok(mut s) = s else { continue };
            s.set_read_timeout(Some(Duration::from_secs(2))).unwrap();
            let mut buf = Vec::new();
            let mut chunk = [0u8; 4096];
            // Read the header, then the body by Content-Length.
            loop {
                let Ok(n) = s.read(&mut chunk) else { break };
                if n == 0 {
                    break;
                }
                buf.extend_from_slice(&chunk[..n]);
                let t = String::from_utf8_lossy(&buf).to_string();
                if let Some((h, b)) = t.split_once("\r\n\r\n") {
                    let len = h.lines().find_map(|l| l.strip_prefix("Content-Length: ")).and_then(|v| v.trim().parse::<usize>().ok()).unwrap_or(0);
                    if b.len() >= len {
                        break;
                    }
                }
            }
            let out = answer(&rr, &String::from_utf8_lossy(&buf));
            let _ = s.write_all(out.as_bytes());
        }
    });
    let ssdp = UdpSocket::bind("127.0.0.1:0").unwrap();
    let addr = ssdp.local_addr().unwrap();
    std::thread::spawn(move || {
        let mut buf = [0u8; 1024];
        while let Ok((n, from)) = ssdp.recv_from(&mut buf) {
            let m = String::from_utf8_lossy(&buf[..n]);
            if m.starts_with("M-SEARCH") && m.contains("InternetGatewayDevice:1") {
                let reply = format!("HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=120\r\nST: urn:schemas-upnp-org:device:InternetGatewayDevice:1\r\nLocation: http://127.0.0.1:{web_port}/rootDesc.xml\r\nSERVER: stand-in\r\n\r\n");
                let _ = ssdp.send_to(reply.as_bytes(), from);
            }
        }
    });
    addr
}

/// A stand-in NAT-PMP router keeping (op, port) -> lease.
fn fake_natpmp(table: Arc<Mutex<HashMap<(u8, u16), u32>>>) -> SocketAddr {
    let s = UdpSocket::bind("127.0.0.1:0").unwrap();
    let addr = s.local_addr().unwrap();
    std::thread::spawn(move || {
        let mut buf = [0u8; 64];
        while let Ok((n, from)) = s.recv_from(&mut buf) {
            let mut out = vec![0u8, buf[1] + 128, 0, 0, 0, 0, 0, 42];
            if n == 2 && buf[1] == 0 {
                out.extend_from_slice(&[198, 51, 100, 9]);
            } else if n == 12 {
                let port = u16::from_be_bytes([buf[4], buf[5]]);
                let lease = u32::from_be_bytes([buf[8], buf[9], buf[10], buf[11]]);
                let mut t = table.lock().unwrap();
                if lease == 0 {
                    t.remove(&(buf[1], port));
                } else {
                    t.insert((buf[1], port), lease.min(1800));
                }
                out.extend_from_slice(&port.to_be_bytes());
                out.extend_from_slice(&port.to_be_bytes());
                out.extend_from_slice(&lease.min(1800).to_be_bytes());
            } else {
                out[3] = 5;
            }
            let _ = s.send_to(&out, from);
        }
    });
    addr
}

/// An address nobody answers on (bound and silent while the test runs).
fn silent() -> (UdpSocket, SocketAddr) {
    let s = UdpSocket::bind("127.0.0.1:0").unwrap();
    let a = s.local_addr().unwrap();
    (s, a)
}

fn opts(ssdp: SocketAddr, natpmp: SocketAddr) -> Opts {
    let mut o = Opts::new(vec![7700], vec![7800, 7801]);
    o.ssdp = ssdp;
    o.natpmp = Some(natpmp);
    o.wait = Duration::from_millis(400);
    o
}

#[test]
fn upnp_opens_every_port_renews_and_closes_them() {
    let r: Shared = Arc::default();
    let (_q, quiet) = silent();
    let o = opts(fake_igd(r.clone()), quiet);
    let rep = portmap::map_all(&o);
    assert!(rep.ok(), "{}", rep.line());
    assert_eq!((rep.method.as_str(), rep.external_ip.as_str(), rep.local_ip.as_str(), rep.lease), ("upnp", "203.0.113.7", "127.0.0.1", 3600));
    assert_eq!(rep.mapped, vec![(Proto::Tcp, 7700), (Proto::Udp, 7800), (Proto::Udp, 7801)]);
    {
        let g = r.lock().unwrap();
        assert_eq!(g.table.len(), 3);
        assert_eq!(g.table[&("UDP".to_string(), 7801)], ("127.0.0.1".to_string(), 3600));
    }
    assert!(rep.line().starts_with("PORTMAP mapped upnp") && rep.line().contains("tcp=7700 udp=7800-7801 lease=3600"), "{}", rep.line());
    let st = rep.status_file(100);
    assert!(st.contains("state=mapped\n") && st.contains("udp=7800-7801\n") && st.contains("external_private=no\n"), "{st}");
    // The renewal: the same PC asks again and keeps its ports.
    assert!(portmap::map_all(&o).ok());
    assert_eq!(r.lock().unwrap().table.len(), 3);
    assert!(portmap::unmap_all(&o).contains("upnp: removed 3"), "{}", portmap::unmap_all(&o));
    assert!(r.lock().unwrap().table.is_empty());
}

#[test]
fn a_port_held_by_another_pc_is_left_alone_and_said() {
    let r: Shared = Arc::default();
    r.lock().unwrap().table.insert(("UDP".into(), 7801), ("192.168.1.99".into(), 0));
    let (_q, quiet) = silent();
    let rep = portmap::map_all(&opts(fake_igd(r.clone()), quiet));
    assert_eq!(rep.state(), "partial", "{}", rep.line());
    assert!(rep.failed[0].2.contains("forwarded to 192.168.1.99"), "{:?}", rep.failed);
    assert_eq!(r.lock().unwrap().table[&("UDP".to_string(), 7801)].0, "192.168.1.99");
}

#[test]
fn a_router_that_keeps_only_permanent_mappings_gets_lease_0() {
    let r: Shared = Arc::default();
    r.lock().unwrap().permanent_only = true;
    let (_q, quiet) = silent();
    let rep = portmap::map_all(&opts(fake_igd(r.clone()), quiet));
    assert!(rep.ok() && rep.lease == 0, "{}", rep.line());
    assert!(r.lock().unwrap().table.values().all(|(_, l)| *l == 0));
}

#[test]
fn a_refusing_router_is_said_plainly() {
    let r: Shared = Arc::default();
    r.lock().unwrap().refuse = true;
    let (_q, quiet) = silent();
    let rep = portmap::map_all(&opts(fake_igd(r.clone()), quiet));
    assert_eq!(rep.state(), "refused", "{}", rep.line());
    assert!(rep.problem.contains("606") && rep.problem.contains("allows UPnP to read but not to change"), "{}", rep.problem);
    assert!(rep.status_file(1).contains("state=refused\n"));
    assert!(r.lock().unwrap().table.is_empty());
}

#[test]
fn nat_pmp_when_no_upnp_router_answers() {
    let t = Arc::new(Mutex::new(HashMap::new()));
    let (_q, quiet) = silent();
    let o = opts(quiet, fake_natpmp(t.clone()));
    let rep = portmap::map_all(&o);
    assert!(rep.ok(), "{}", rep.line());
    assert_eq!((rep.method.as_str(), rep.external_ip.as_str(), rep.lease), ("natpmp", "198.51.100.9", 1800));
    assert_eq!(t.lock().unwrap().len(), 3);
    assert!(t.lock().unwrap().contains_key(&(2, 7700)) && t.lock().unwrap().contains_key(&(1, 7800)));
    portmap::unmap_all(&o);
    assert!(t.lock().unwrap().is_empty());
}

#[test]
fn no_router_at_all() {
    let (_a, q1) = silent();
    let (_b, q2) = silent();
    let rep = portmap::map_all(&opts(q1, q2));
    assert_eq!(rep.state(), "none");
    assert!(rep.problem.contains("UPnP is probably off"), "{}", rep.problem);
    assert!(portmap::manual_steps("7700", "7800-7815", "192.168.1.50").contains("to 192.168.1.50: TCP 7700 and UDP 7800-7815"));
}
