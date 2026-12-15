//! The one config file (`ops.conf`): `key = value` lines, `#` comments. `SETTINGS` is the whole list with each
//! default and what it does; `template()` writes the shipped file from it, so the file and the code cannot drift
//! (a test pins that). Unknown keys and unreadable numbers are errors, never ignored.

use std::collections::HashMap;
use std::path::Path;

pub struct Setting {
    pub key: &'static str,
    pub default: &'static str,
    pub doc: &'static str,
}

const fn s(key: &'static str, default: &'static str, doc: &'static str) -> Setting {
    Setting { key, default, doc }
}

pub const SETTINGS: &[Setting] = &[
    // The realm itself (they become realm-gateway flags).
    s("db", "data/realm.db", "The store file (SQLite). Its side files (.secret, .admin, .social, .bosskills, .switches, .homes, .epoch, .social.words) sit beside it and are backed up with it. Relative paths are inside the host folder."),
    s("bind", "0.0.0.0", "Address the gateway's TCP port listens on. 127.0.0.1 keeps the realm private (a test on one PC)."),
    s("port", "7700", "Gateway TCP port (login, heroes, town). Forward it on the router."),
    s("public_host", "", "The address players' games are told to send field UDP to: the PC's public name, or a tunnel's UDP address host (playit.gg: NAME.at.ply.gg). Empty: the address the game reached the gateway at. Not the bind address."),
    s("public_tcp_port", "0", "The gateway's port as players dial it, when a tunnel or router maps another port to port (playit.gg gives its own). Shown in the LISTEN line and status; 0: the same as port."),
    s("public_udp_port", "0", "The field UDP port players' games are told, when a tunnel maps another port to field_port (playit.gg). A game on the home network (a private address) is told field_port and the address it dialed instead. 0: the same as field_port."),
    s("fields", "0,1,2,3,4,5", "Field kinds to host: 0 THE FOOL'S ROAD .. 5. Leaving one out is how a box too small for all six runs part of the realm."),
    s("copies", "1", "Copies of each field kind (a second copy opens a second horde of the same field)."),
    s("field_port", "7800", "The one UDP port every field host shares (each copy, vault and trial: docs/realm/wire.md, One UDP port). Forward it (or point a tunnel at it) with port."),
    s("monsters", "20000", "Monster count of each field's horde. 20000 is the design size; lower it on a weak PC."),
    s("threads", "1", "Simulation threads per field host. The result is the same for any number; more only helps a big field."),
    s("seed", "1", "Seed of the fields. Change it only for a new realm; it decides every field's layout."),
    s("spare_ports", "", "Not used any more (every host shares field_port); kept so an older ops.conf still reads."),
    s("admin_port", "7701", "Loopback admin console port (kill switches, moderators). 0 turns the console off. The token is in <db>.admin."),
    s("dev_login", "no", "yes lets anyone log in by a made-up name. Closed test and tests only; never on a public realm."),
    s("tls_cert", "", "The gateway's TLS certificate chain (PEM, e.g. Let's Encrypt's fullchain.pem). With tls_key the TCP port speaks TLS only (docs/realm/wire.md, Transport security)."),
    s("tls_key", "", "The private key of tls_cert (PEM, e.g. privkey.pem). Keep it out of backups you share and out of git."),
    s("tls_dev_cert", "no", "yes makes a self-signed certificate beside the store and speaks TLS with it (clients must be told to trust it). For a test PC without a real name."),
    s("plain", "no", "yes runs the gateway unencrypted without dev_login (logins and chat in clear text). With no certificate, no dev certificate and neither plain nor dev_login, the gateway refuses to start."),
    s("invite_file", "", "The friends server's login (docs/realm/ops.md, Friends server login): a text file of invite codes, one a line. Set, players sign in with a name and a password, a new account needs a code from this file (read again at each such login, so add or remove codes without a restart), and dev_login is served only to this PC. Needs TLS. Relative paths are inside the host folder."),
    // Logs.
    s("log_dir", "logs", "Where structured logs go (realm.log, rotated)."),
    s("log_max_mb", "10", "Rotate realm.log when it reaches this many megabytes."),
    s("log_keep", "10", "Rotated logs kept (realm.log.1 .. realm.log.N); older ones are deleted."),
    // Metrics.
    s("metrics_port", "7790", "Loopback-only HTTP port: /metrics (text lines), /status (the page), /health. 0 turns it off. Never forwarded."),
    // Alarms.
    s("tick_budget_ms", "50", "A field tick must finish inside this (the 20 Hz period). The alarm fires when the 99th percentile of the last 200 ticks is over it."),
    s("stall_secs", "10", "A field host that has not finished a tick for this long is dead or stuck: alarm host-stall."),
    s("store_error_limit", "5", "Store errors in one minute that raise the store-errors alarm."),
    s("alarm_hook", "", "A script run on each alarm with the kind and the message as arguments (and ALARM_KIND, ALARM_MSG in the environment). Mail, a Discord webhook, a phone push: whatever you wire. Empty: log line only."),
    s("alarm_cooldown_secs", "300", "The same alarm kind runs the hook at most once in this time (it is logged every time)."),
    // Backups.
    s("backup_dir", "backups", "Where backups go: realm-YYYYMMDD-HHMMSS.db and the side files. Put it on another disk when you can."),
    s("backup_every_mins", "60", "Backup clock. 0 turns it off (not advised). Each backup is SQLite's online backup, so play goes on while it runs."),
    s("backup_keep", "48", "Backups kept; the oldest are deleted after each good one. With 60 minutes that is two days; the daily keeper below is separate."),
    s("backup_daily_keep", "14", "Besides those, the first backup of each day is kept for this many days (a long tail for an old mistake)."),
    // Flood protection.
    s("flood_conn_per_ip", "0", "Most simultaneous gateway connections from one IP. 0 = no limit. Households share an IP: 20 is a fair public value."),
    s("flood_conn_rate", "0", "Most new gateway connections from one IP in flood_window_secs. 0 = no limit. 10 is a fair public value."),
    s("flood_pkt_rate", "0", "Most gateway requests (frames) a second from one IP, averaged over the window (a burst of one window is allowed). 0 = no limit. 100 is a fair public value."),
    s("flood_udp_rate", "0", "Most field UDP packets a second from one session (a client's socket: IP and port; a client sends 20 a second). Never exempt, so it holds behind a tunnel where everyone is 127.0.0.1. 0 = no limit. 400 is a fair public value."),
    s("flood_window_secs", "10", "The window the connection and packet rates are counted over."),
    s("flood_ban_secs", "60", "An IP over a limit is refused completely for this long."),
    s("flood_exempt", "127.0.0.1,::1", "IPs the gateway (TCP) limits never apply to (this PC's own tools and tests, and a tunnel agent on this PC). Comma separated."),
];

#[derive(Clone, Debug)]
pub struct Conf {
    vals: HashMap<String, String>,
}

impl Default for Conf {
    fn default() -> Conf {
        Conf { vals: SETTINGS.iter().map(|s| (s.key.to_string(), s.default.to_string())).collect() }
    }
}

impl Conf {
    pub fn parse(text: &str) -> Result<Conf, String> {
        let mut c = Conf::default();
        for (n, line) in text.lines().enumerate() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let Some((k, v)) = line.split_once('=') else { return Err(format!("line {}: expected key = value", n + 1)) };
            let (k, v) = (k.trim(), v.trim());
            let Some(st) = SETTINGS.iter().find(|s| s.key == k) else { return Err(format!("line {}: unknown setting {k:?}", n + 1)) };
            if !st.default.is_empty() && st.default.chars().all(|c| c.is_ascii_digit()) && v.parse::<u64>().is_err() {
                return Err(format!("line {}: {k} must be a whole number, got {v:?}", n + 1));
            }
            c.vals.insert(k.to_string(), v.to_string());
        }
        Ok(c)
    }

    pub fn load(path: &Path) -> Result<Conf, String> {
        let text = std::fs::read_to_string(path).map_err(|e| format!("{}: {e}", path.display()))?;
        Conf::parse(&text).map_err(|e| format!("{}: {e}", path.display()))
    }

    pub fn get(&self, key: &str) -> &str {
        self.vals.get(key).map(|s| s.as_str()).unwrap_or_else(|| panic!("no setting {key}"))
    }

    pub fn num(&self, key: &str) -> u64 {
        self.get(key).parse().unwrap_or(0)
    }

    pub fn yes(&self, key: &str) -> bool {
        matches!(self.get(key), "yes" | "true" | "on" | "1")
    }

    pub fn set(&mut self, key: &str, v: &str) {
        assert!(SETTINGS.iter().any(|s| s.key == key), "no setting {key}");
        self.vals.insert(key.to_string(), v.to_string());
    }

    /// A path setting inside `root` unless it is absolute.
    pub fn path(&self, root: &Path, key: &str) -> std::path::PathBuf {
        let p = Path::new(self.get(key));
        if p.is_absolute() {
            p.to_path_buf()
        } else {
            // Join part by part so a relative "data/realm.db" uses this OS's separator throughout.
            self.get(key).split(['/', '\\']).filter(|c| !c.is_empty()).fold(root.to_path_buf(), |acc, c| acc.join(c))
        }
    }

    /// The realm-gateway flags this config means (paths resolved against `root`).
    pub fn gateway_args(&self, root: &Path) -> Vec<String> {
        let mut a = vec![
            format!("--db={}", self.path(root, "db").display()),
            format!("--bind={}", self.get("bind")),
            format!("--port={}", self.get("port")),
            format!("--fields={}", self.get("fields")),
            format!("--copies={}", self.get("copies")),
            format!("--field-port={}", self.get("field_port")),
            format!("--monsters={}", self.get("monsters")),
            format!("--threads={}", self.get("threads")),
            format!("--seed={}", self.get("seed")),
        ];
        if !self.get("public_host").is_empty() {
            a.push(format!("--public-host={}", self.get("public_host")));
        }
        for k in ["public_tcp_port", "public_udp_port"] {
            if self.num(k) > 0 {
                a.push(format!("--{}={}", k.replace('_', "-"), self.get(k)));
            }
        }
        if self.num("admin_port") > 0 {
            a.push(format!("--admin-port={}", self.get("admin_port")));
        }
        if self.yes("dev_login") {
            a.push("--dev-login".into());
        }
        if !self.get("tls_cert").is_empty() || !self.get("tls_key").is_empty() {
            a.push(format!("--tls-cert={}", self.path(root, "tls_cert").display()));
            a.push(format!("--tls-key={}", self.path(root, "tls_key").display()));
        } else if self.yes("tls_dev_cert") {
            a.push("--dev-cert".into());
        }
        if self.yes("plain") {
            a.push("--plain".into());
        }
        if !self.get("invite_file").is_empty() {
            a.push(format!("--invite-file={}", self.path(root, "invite_file").display()));
        }
        a
    }
}

/// The shipped `ops.conf`: every setting, its default and its explanation.
pub fn template() -> String {
    let mut t = String::from("# Horde & Hearth host config. Every setting is here with its default; delete none, change what you need.\n# Relative paths are inside the host folder. Lines are `key = value`. Restart the realm after a change.\n");
    for st in SETTINGS {
        t.push_str(&format!("\n# {}\n{} = {}\n", st.doc, st.key, st.default));
    }
    t
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_template_parses_to_the_defaults() {
        let c = Conf::parse(&template()).unwrap();
        for st in SETTINGS {
            assert_eq!(c.get(st.key), st.default);
        }
    }

    #[test]
    fn bad_files_are_refused() {
        assert!(Conf::parse("nonsense = 1").unwrap_err().contains("unknown setting"));
        assert!(Conf::parse("port = abc").unwrap_err().contains("whole number"));
        assert!(Conf::parse("port 7700").is_err());
        let c = Conf::parse("# c\nport = 9000\n").unwrap();
        assert_eq!(c.num("port"), 9000);
        let db = Path::new("/r").join("data").join("realm.db");
        assert!(c.gateway_args(Path::new("/r")).contains(&format!("--db={}", db.display())), "{:?}", c.gateway_args(Path::new("/r")));
        assert!(!c.gateway_args(Path::new("/r")).iter().any(|a| a.starts_with("--invite-file")), "no invite file by default");
        let c = Conf::parse("invite_file = data/invites.txt\n").unwrap();
        let inv = Path::new("/r").join("data").join("invites.txt");
        assert!(c.gateway_args(Path::new("/r")).contains(&format!("--invite-file={}", inv.display())));
    }

    /// The tunnel's ports (the friends server kit's `set-public`) become flags only when set; an old ops.conf's
    /// spare_ports still reads and adds nothing (every host shares field_port).
    #[test]
    fn public_ports_become_flags_only_when_set() {
        let root = Path::new("/r");
        let plain = Conf::parse("spare_ports = 7806-7819\n").unwrap().gateway_args(root);
        assert!(!plain.iter().any(|a| a.starts_with("--spare-ports") || a.starts_with("--public-")), "{plain:?}");
        let a = Conf::parse("public_host = abc.at.ply.gg\npublic_tcp_port = 41234\npublic_udp_port = 51234\n").unwrap().gateway_args(root);
        for f in ["--public-host=abc.at.ply.gg", "--public-tcp-port=41234", "--public-udp-port=51234"] {
            assert!(a.contains(&f.to_string()), "{f} in {a:?}");
        }
    }

    #[test]
    fn keys_are_unique() {
        let mut k: Vec<&str> = SETTINGS.iter().map(|s| s.key).collect();
        k.sort();
        k.dedup();
        assert_eq!(k.len(), SETTINGS.len());
    }
}
