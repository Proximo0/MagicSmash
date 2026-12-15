//! Gathering (rules 6, gathering): nodes placed by the seed on open ground of their ring, worked by holding interact beside
//! one, paid to the hero who worked it alone, lost when she lets go, grown back after their time, kept by the state.
mod common;
use common::*;

fn node(f: &Field, k: usize) -> ((i32, i32), u8, Node) {
    f.nodes().nth(k).expect("a node")
}

fn gather_events(f: &Field) -> Vec<(u8, u8, u16)> {
    f.events().iter().filter_map(|e| if let Event::Gather { index, state, hero } = *e { Some((index, state, hero)) } else { None }).collect()
}

fn gather_paid(f: &Field) -> Vec<(u8, Vec<u16>)> {
    f.events()
        .iter()
        .filter_map(|e| if let Event::Reward { kind, seals, first, count, .. } = *e { (kind == R_GATHER).then(|| (seals, f.rewarded(first, count).iter().map(|r| r.0).collect())) } else { None })
        .collect()
}

#[test]
fn every_field_places_its_nodes_on_open_ground_in_their_rings_and_apart() {
    for field in 0..6u8 {
        let mut counts = Vec::new();
        for seed in 1..=6u64 {
            let f = Field::open(field, seed, Config { monsters: 64, threads: 1 });
            let t = f.terrain();
            assert_eq!(t.nodes, Field::open(field, seed, Config { monsters: 64, threads: 1 }).terrain().nodes, "the seed places them");
            counts.push(t.nodes.len());
            assert!(t.nodes.len() <= NODES);
            // The ring nodes come first (the fishing spots after them: tests/life.rs).
            let ring: Vec<(i32, i32, u8)> = t.nodes.iter().copied().filter(|n| n.2 != NODE_FISH).collect();
            assert_eq!(ring[..], t.nodes[..ring.len()]);
            assert!(ring.len() >= NODE_RING - 2, "field {field} seed {seed}: {} nodes", ring.len());
            for kind in [NODE_VEIN, NODE_SEAM, NODE_HERB] {
                assert!(ring.iter().filter(|n| n.2 == kind).count() >= 3, "field {field} seed {seed}: kind {kind}");
            }
            assert!(ring.iter().filter(|n| n.2 == NODE_CAIRN).count() >= 2, "field {field} seed {seed}: cairns");
            for (k, &(x, y, _)) in ring.iter().enumerate() {
                assert!(!t.wall(x, y) && !t.quiet(x, y), "field {field} seed {seed}: node {k} on closed ground");
                for &(sx, sy) in t.waystones.iter().chain(t.altars.iter()).chain(t.chests.iter()).chain(t.camps.iter()).chain([t.gate, t.heart].iter()) {
                    assert!(dist(x, y, sx, sy) >= px(NODE_APART_PX) as i64, "field {field} seed {seed}: node {k} by a site");
                }
            }
        }
        println!("NODES field {field}: {counts:?} over 6 seeds");
    }
}

#[test]
fn holding_interact_by_a_node_gathers_it_for_her_alone_then_it_grows_back() {
    let mut f = quiet(2);
    let ((x, y), kind, n) = node(&f, 0);
    assert_eq!(n.state, NODE_READY);
    let me = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    let other = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x + px(10), y);
    guard(&mut f, me);
    guard(&mut f, other);
    // Standing by it does nothing.
    idle(&mut f, 3);
    assert_eq!(node(&f, 0).2, Node::ready());
    let mut inputs = [0u16; 2];
    inputs[me as usize] = IN_INTERACT;
    f.step(&inputs);
    assert_eq!(gather_events(&f), vec![(0, GATHER_BEGUN, me)]);
    // The other hero holding interact too does not take it over.
    inputs[other as usize] = IN_INTERACT;
    let mut paid = Vec::new();
    let mut ticks = 1;
    while paid.is_empty() && ticks < NODE_WORK[kind as usize] + 5 {
        f.step(&inputs);
        ticks += 1;
        paid = gather_paid(&f);
    }
    assert_eq!(ticks, NODE_WORK[kind as usize], "it takes the node's time");
    assert_eq!(paid, vec![(kind, vec![me])], "paid to her alone, with the node's kind");
    assert_eq!(gather_events(&f), vec![(0, GATHER_DONE, me)]);
    assert_eq!(node(&f, 0).2.state, NODE_SPENT);
    // Spent: holding interact gets nothing until it grows back.
    for _ in 0..NODE_REGROW[kind as usize] - 1 {
        f.step(&inputs);
        assert!(gather_paid(&f).is_empty());
        assert!(gather_events(&f).is_empty());
    }
    f.step::<u16>(&[]);
    assert_eq!(gather_events(&f), vec![(0, GATHER_GROWN, u16::MAX)]);
    assert_eq!(node(&f, 0).2, Node::ready());
    // A key held down (a weight on it while she is away) gathers the node once and never again: when it has
    // grown back, work begins only on a new press.
    let mut held = [0u16; 2];
    held[me as usize] = IN_INTERACT;
    let mut states = Vec::new();
    for _ in 0..NODE_WORK[kind as usize] + NODE_REGROW[kind as usize] * 2 {
        f.step(&held);
        states.extend(gather_events(&f).into_iter().map(|e| e.1));
    }
    assert_eq!(states, vec![GATHER_BEGUN, GATHER_DONE, GATHER_GROWN]);
    f.step::<u16>(&[]);
    f.step(&held);
    assert_eq!(gather_events(&f), vec![(0, GATHER_BEGUN, me)]);
}

#[test]
fn letting_go_or_walking_off_loses_the_work_and_the_state_keeps_a_node() {
    let mut f = quiet(1);
    let ((x, y), kind, _) = node(&f, 1);
    let me = add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 30), x, y);
    guard(&mut f, me);
    for _ in 0..NODE_WORK[kind as usize] / 2 {
        f.step(&[IN_INTERACT]);
    }
    assert!(node(&f, 1).2.work > 0);
    let back = Field::from_bytes(&f.to_bytes(), 1).expect("state reads back");
    assert_eq!(back.nodes().map(|n| n.2).collect::<Vec<_>>(), f.nodes().map(|n| Node { held: false, ..n.2 }).collect::<Vec<_>>());
    assert_eq!(back.hash(), f.hash());
    f.step::<u16>(&[]);
    assert_eq!(gather_events(&f), vec![(1, GATHER_DROPPED, me)]);
    assert_eq!(node(&f, 1).2, Node::ready(), "the work is lost");
    // Starting again takes the whole time.
    let mut ticks = 0;
    while gather_paid(&f).is_empty() {
        f.step(&[IN_INTERACT]);
        ticks += 1;
        assert!(ticks <= NODE_WORK[kind as usize]);
    }
    assert_eq!(ticks, NODE_WORK[kind as usize]);
}

#[test]
fn now_and_then_a_gathered_node_wakes_a_pack_round_it() {
    let (mut done, mut woke) = (0u32, 0u32);
    for seed in 1..=12u64 {
        let mut f = Field::open(3, seed, Config { monsters: 4096, threads: 1 });
        let spots: Vec<((i32, i32), u8)> = f.nodes().map(|n| (n.0, n.1)).collect();
        let ids: Vec<u16> = spots.iter().map(|&((x, y), _)| add(&mut f, &Sheet::bench(KNIGHT, HUMAN, 60), x, y)).collect();
        for &id in &ids {
            guard(&mut f, id);
        }
        let inputs = vec![IN_INTERACT; ids.len()];
        for _ in 0..NODE_WORK[0] + 2 {
            let before = f.monster_count();
            f.step(&inputs);
            for (index, state, hero) in gather_events(&f) {
                if state == GATHER_DONE {
                    done += 1;
                }
                if state == GATHER_WOKE {
                    woke += 1;
                    assert_eq!(hero, ids[index as usize]);
                    let at = spots[index as usize].0;
                    let m = f.monsters();
                    let near = (0..m.hp.len()).filter(|&i| m.hp[i] > 0 && dist(m.x[i], m.y[i], at.0, at.1) <= px(NODE_WAKE_MAX_PX + 2) as i64).count();
                    assert!(near as u32 >= NODE_WAKE_PACK / 2, "seed {seed} node {index}: {near} round it");
                    assert!(f.monster_count() >= before, "the pack adds to the field");
                }
            }
        }
    }
    println!("NODE_WAKE {woke} of {done} gathered");
    assert!(done >= 12 * 11, "{done} gathered");
    let p = 1.0 / NODE_WAKE_ONE_IN as f64;
    let sd = (done as f64 * p * (1.0 - p)).sqrt();
    assert!((woke as f64 - done as f64 * p).abs() <= 4.0 * sd + 1.0, "{woke} woke of {done}");
}

#[test]
fn a_higher_gathering_skill_works_a_node_faster() {
    assert_eq!(node_work(NODE_VEIN, 1), NODE_WORK[0]);
    assert_eq!(node_work(NODE_VEIN, 0), NODE_WORK[0], "0 reads as level 1");
    assert!(node_work(NODE_HERB, 99) * 2 <= NODE_WORK[2] + 1, "level 99 works about twice as fast");
    for kind in [NODE_VEIN, NODE_SEAM, NODE_HERB] {
        let mut f = quiet(2);
        let k = f.nodes().position(|n| n.1 == kind).expect("a node of the kind");
        let ((x, y), _, _) = node(&f, k);
        let mut s = Sheet::bench(KNIGHT, HUMAN, 30);
        s.gather[kind as usize] = 50;
        let me = add(&mut f, &s, x, y);
        guard(&mut f, me);
        let mut inputs = [0u16; 1];
        inputs[me as usize] = IN_INTERACT;
        let mut ticks = 0;
        while gather_paid(&f).is_empty() && ticks < NODE_WORK[kind as usize] + 5 {
            f.step(&inputs);
            ticks += 1;
        }
        assert_eq!(ticks, node_work(kind, 50), "kind {kind}: level 50's time");
        assert!(ticks < NODE_WORK[kind as usize] * 3 / 4, "kind {kind}: {ticks} ticks");
    }
}
