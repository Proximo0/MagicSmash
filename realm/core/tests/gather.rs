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
            assert!(t.nodes.len() >= NODES - 2, "field {field} seed {seed}: {} nodes", t.nodes.len());
            for kind in [NODE_VEIN, NODE_SEAM, NODE_HERB] {
                assert!(t.nodes.iter().filter(|n| n.2 == kind).count() >= 3, "field {field} seed {seed}: kind {kind}");
            }
            for (k, &(x, y, _)) in t.nodes.iter().enumerate() {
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
