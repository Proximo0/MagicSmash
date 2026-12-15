//! One UDP port for every field host of a realm (docs/realm/wire.md, "One UDP port"). A tunnel such as playit.gg
//! gives a free account a handful of ports, and a router or firewall rule is one line instead of a range, so every
//! field copy, vault and trial of a `realm-gateway` shares one socket. A lone host (the crowd test's `realm-server`,
//! a test's host on port 0) has a socket of its own the same way, with itself as the open route.
//!
//! The socket is read by one thread, which hands each datagram to its host's channel:
//! - a HELLO that carries a ticket goes to the host the gateway admitted that ticket to (`Route::claim`, done by the
//!   host when its `HostCmd::Admit` arrives);
//! - anything else goes by the sender's address, once its host has bound it (`Route::bind`: the HELLO proved the
//!   ticket's key and she joined). A client opens a new socket for every field link, so an address is one session;
//! - else to the open route, if there is one (a lone host takes every stranger, as it always did);
//! - else it is dropped (`MuxStats::unknown`): a forged or stale datagram never reaches a host.
//!
//! The flood limit (`realm_ops::flood::allow_udp`) is counted per sender address, after routing, so a tunnel that
//! delivers everyone from 127.0.0.1 still limits each session on its own, and junk from addresses nobody bound never
//! grows the limiter's table.

use crate::MSG_HELLO;
use std::collections::HashMap;
use std::net::{SocketAddr, UdpSocket};
use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::time::Duration;

/// A datagram and who sent it.
pub type Datagram = (SocketAddr, Vec<u8>);

/// Where the HELLO's ticket sits: `0x01, u32 proto, u8 class, u8 race, u64 ticket` (`hello_ticket`).
const HELLO_TICKET_AT: usize = 7;

/// What the reading thread did with what it read.
#[derive(Default, Debug)]
pub struct MuxStats {
    pub routed: AtomicU64,
    /// Nobody's: no bound address, no claimed ticket, no open route.
    pub unknown: AtomicU64,
    /// Over the flood limit of its session.
    pub flooded: AtomicU64,
}

#[derive(Default)]
struct Table {
    hosts: HashMap<u32, Sender<Datagram>>,
    tickets: HashMap<u64, u32>,
    addrs: HashMap<SocketAddr, u32>,
    open: Option<u32>,
    next: u32,
}

impl Table {
    /// The route a datagram from `from` belongs to: a HELLO's claimed ticket first (a session's own HELLO repeats
    /// go to the same host either way), then the sender's bound address, then the open route.
    fn route_of(&self, from: SocketAddr, msg: &[u8]) -> Option<u32> {
        if msg.first() == Some(&MSG_HELLO) {
            if let Some(b) = msg.get(HELLO_TICKET_AT..HELLO_TICKET_AT + 8) {
                let ticket = u64::from_le_bytes(b.try_into().unwrap_or([0; 8]));
                if let Some(&id) = (ticket != 0).then(|| self.tickets.get(&ticket)).flatten() {
                    return Some(id);
                }
            }
        }
        self.addrs.get(&from).copied().or(self.open)
    }

    fn forget(&mut self, id: u32) {
        self.hosts.remove(&id);
        self.tickets.retain(|_, h| *h != id);
        self.addrs.retain(|_, h| *h != id);
        if self.open == Some(id) {
            self.open = None;
        }
    }
}

struct Inner {
    sock: UdpSocket,
    table: Mutex<Table>,
    stats: MuxStats,
}

/// The shared socket. Cheap to clone; the reading thread ends when the last `Mux` and `Route` are gone.
#[derive(Clone)]
pub struct Mux(Arc<Inner>);

impl Mux {
    /// Binds `0.0.0.0:port` (0: a free port) and starts the reading thread.
    pub fn bind(port: u16) -> std::io::Result<Mux> {
        let sock = UdpSocket::bind(("0.0.0.0", port))?;
        let rsock = sock.try_clone()?;
        // The thread looks up now and then whether anyone is left to read for.
        rsock.set_read_timeout(Some(Duration::from_millis(200)))?;
        let inner = Arc::new(Inner { sock, table: Mutex::new(Table::default()), stats: MuxStats::default() });
        let weak = Arc::downgrade(&inner);
        let name = format!("udp-{}", inner.sock.local_addr()?.port());
        std::thread::Builder::new().name(name).spawn(move || {
            let mut buf = [0u8; 2048];
            loop {
                let got = rsock.recv_from(&mut buf);
                let Some(inner) = weak.upgrade() else { break };
                match got {
                    Ok((len, from)) => inner.deliver(from, &buf[..len]),
                    // Windows reports an earlier send to a client that has gone (ICMP port unreachable) as an error
                    // on the next receive: the socket is still good.
                    Err(e) if e.kind() == std::io::ErrorKind::ConnectionReset => {}
                    Err(e) if matches!(e.kind(), std::io::ErrorKind::WouldBlock | std::io::ErrorKind::TimedOut) => {}
                    Err(e) => {
                        eprintln!("realm udp: receive: {e}");
                        std::thread::sleep(Duration::from_millis(10));
                    }
                }
            }
        })?;
        Ok(Mux(inner))
    }

    pub fn addr(&self) -> std::io::Result<SocketAddr> {
        self.0.sock.local_addr()
    }

    pub fn stats(&self) -> &MuxStats {
        &self.0.stats
    }

    /// A new host's way in: its route (a send socket and the claims) and the channel its datagrams arrive on.
    /// `open`: it also takes every datagram no other route claims (a lone host).
    pub fn route(&self, open: bool) -> std::io::Result<(Route, Receiver<Datagram>)> {
        let sock = self.0.sock.try_clone()?;
        let (tx, rx) = channel();
        let mut t = self.0.table.lock().unwrap();
        t.next += 1;
        let id = t.next;
        t.hosts.insert(id, tx);
        if open {
            t.open = Some(id);
        }
        Ok((Route { inner: self.0.clone(), id, sock }, rx))
    }

    /// Sessions bound now (tests and the status line).
    pub fn bound(&self) -> usize {
        self.0.table.lock().unwrap().addrs.len()
    }
}

impl Inner {
    fn deliver(&self, from: SocketAddr, msg: &[u8]) {
        let mut t = self.table.lock().unwrap();
        let Some(id) = t.route_of(from, msg) else {
            self.stats.unknown.fetch_add(1, Relaxed);
            return;
        };
        if !realm_ops::flood::allow_udp(from) {
            self.stats.flooded.fetch_add(1, Relaxed);
            return;
        }
        let gone = t.hosts.get(&id).is_none_or(|tx| tx.send((from, msg.to_vec())).is_err());
        if gone {
            // Its host has ended without dropping its route yet (a panic): nothing more goes there.
            t.forget(id);
            self.stats.unknown.fetch_add(1, Relaxed);
        } else {
            self.stats.routed.fetch_add(1, Relaxed);
        }
    }
}

/// One host's place on the shared socket. Dropped with the host: its tickets and sessions are forgotten.
pub struct Route {
    inner: Arc<Inner>,
    id: u32,
    /// The shared socket, for sending (every host answers from the one port its clients sent to).
    pub sock: UdpSocket,
}

impl Route {
    /// A ticket admitted here: its HELLO comes here.
    pub fn claim(&self, ticket: u64) {
        self.inner.table.lock().unwrap().tickets.insert(ticket, self.id);
    }

    /// The ticket is used, handed back or expired.
    pub fn unclaim(&self, ticket: u64) {
        let mut t = self.inner.table.lock().unwrap();
        if t.tickets.get(&ticket) == Some(&self.id) {
            t.tickets.remove(&ticket);
        }
    }

    /// A session that joined here: everything from `addr` comes here.
    pub fn bind(&self, addr: SocketAddr) {
        self.inner.table.lock().unwrap().addrs.insert(addr, self.id);
    }

    /// The session has left (BYE, timeout): its address is a stranger again, unless another host took it since.
    pub fn unbind(&self, addr: SocketAddr) {
        let mut t = self.inner.table.lock().unwrap();
        if t.addrs.get(&addr) == Some(&self.id) {
            t.addrs.remove(&addr);
        }
    }
}

impl Drop for Route {
    fn drop(&mut self) {
        if let Ok(mut t) = self.inner.table.lock() {
            t.forget(self.id);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::{hello_ticket, TicketKey};
    use std::time::Instant;

    fn take(rx: &Receiver<Datagram>) -> Option<Datagram> {
        rx.recv_timeout(Duration::from_millis(500)).ok()
    }

    fn quiet(rx: &Receiver<Datagram>) -> bool {
        rx.recv_timeout(Duration::from_millis(150)).is_err()
    }

    #[test]
    fn many_sessions_on_one_port_reach_their_own_hosts() {
        let mux = Mux::bind(0).unwrap();
        let port = mux.addr().unwrap().port();
        let hosts: Vec<(Route, Receiver<Datagram>)> = (0..4).map(|_| mux.route(false).unwrap()).collect();
        let key = TicketKey([3; 16]);
        // Eight clients, two to each host, each from its own socket.
        let mut clients = Vec::new();
        for i in 0..8u64 {
            let h = (i % 4) as usize;
            let ticket = 0x1000 + i;
            hosts[h].0.claim(ticket);
            let s = UdpSocket::bind("127.0.0.1:0").unwrap();
            s.connect(("127.0.0.1", port)).unwrap();
            clients.push((s, h, ticket));
        }
        for (s, h, ticket) in &clients {
            s.send(&hello_ticket(4, 0, 0, *ticket, Some((&key, 9)))).unwrap();
            let (from, msg) = take(&hosts[*h].1).expect("the HELLO reached the host its ticket was admitted to");
            assert_eq!(from, s.local_addr().unwrap());
            assert_eq!(msg[0], MSG_HELLO);
            hosts[*h].0.bind(from);
            hosts[*h].0.unclaim(*ticket);
        }
        assert_eq!(mux.bound(), 8);
        // Then each session's INPUTs go to its host only, by address.
        for (n, (s, _, _)) in clients.iter().enumerate() {
            s.send(&[crate::MSG_SEALED_INPUT, n as u8]).unwrap();
        }
        for (h, (_, rx)) in hosts.iter().enumerate() {
            let mut got: Vec<u8> = Vec::new();
            while let Some((from, m)) = take(rx) {
                let n = m[1] as usize;
                assert_eq!(clients[n].1, h, "datagram {n} went to host {h}");
                assert_eq!(clients[n].0.local_addr().unwrap(), from);
                got.push(m[1]);
                if got.len() == 2 {
                    break;
                }
            }
            assert_eq!(got.len(), 2, "host {h} got its two sessions' inputs");
        }
        // A host answers from the shared port.
        let (s, h, _) = &clients[0];
        hosts[*h].0.sock.send_to(b"hi", s.local_addr().unwrap()).unwrap();
        let mut b = [0u8; 8];
        s.set_read_timeout(Some(Duration::from_millis(500))).unwrap();
        assert_eq!(s.recv_from(&mut b).unwrap(), (2, ([127, 0, 0, 1], port).into()));
    }

    #[test]
    fn forged_and_unknown_datagrams_are_dropped() {
        let mux = Mux::bind(0).unwrap();
        let port = mux.addr().unwrap().port();
        let (a, arx) = mux.route(false).unwrap();
        a.claim(77);
        let s = UdpSocket::bind("127.0.0.1:0").unwrap();
        s.connect(("127.0.0.1", port)).unwrap();
        // An INPUT from an address nobody bound, a HELLO with a ticket nobody claimed, one with none, junk.
        s.send(&[crate::MSG_SEALED_INPUT, 1, 2, 3]).unwrap();
        s.send(&hello_ticket(4, 0, 0, 78, None)).unwrap();
        s.send(&hello_ticket(4, 0, 0, 0, None)).unwrap();
        s.send(&[0xFF; 3]).unwrap();
        s.send(&[MSG_HELLO, 1]).unwrap();
        assert!(quiet(&arx), "nothing reached the host");
        let t0 = Instant::now();
        while mux.stats().unknown.load(Relaxed) < 5 && t0.elapsed() < Duration::from_secs(2) {
            std::thread::sleep(Duration::from_millis(5));
        }
        assert_eq!(mux.stats().unknown.load(Relaxed), 5);
        // A bound session that leaves is a stranger again; a host that ends takes its claims with it.
        a.bind(s.local_addr().unwrap());
        s.send(&[crate::MSG_SEALED_BYE, 0]).unwrap();
        assert!(take(&arx).is_some());
        a.unbind(s.local_addr().unwrap());
        s.send(&[crate::MSG_SEALED_INPUT, 0]).unwrap();
        assert!(quiet(&arx));
        drop(a);
        s.send(&hello_ticket(4, 0, 0, 77, None)).unwrap();
        assert!(quiet(&arx));
        assert_eq!(mux.bound(), 0);
    }

    #[test]
    fn an_open_route_takes_strangers_and_a_ticket_beats_an_address() {
        let mux = Mux::bind(0).unwrap();
        let port = mux.addr().unwrap().port();
        let (open, orx) = mux.route(true).unwrap();
        let (other, xrx) = mux.route(false).unwrap();
        let s = UdpSocket::bind("127.0.0.1:0").unwrap();
        s.connect(("127.0.0.1", port)).unwrap();
        s.send(&crate::hello(4, 1, 0)).unwrap();
        assert!(take(&orx).is_some(), "a lone host's bench HELLO");
        open.bind(s.local_addr().unwrap());
        other.claim(5);
        s.send(&hello_ticket(4, 0, 0, 5, None)).unwrap();
        assert!(take(&xrx).is_some(), "the ticket's host, though the address is bound elsewhere");
        drop(open);
        s.send(&crate::hello(4, 1, 0)).unwrap();
        assert!(quiet(&xrx) && quiet(&orx));
    }
}
