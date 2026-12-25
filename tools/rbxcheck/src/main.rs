// Parse a Roblox .rbxlx with the rbx-dom library (the one Rojo uses), print its
// instance tree, and write the same place in Roblox's binary .rbxl format.
use std::fs::File;
use std::io::{BufReader, BufWriter};

fn walk(dom: &rbx_dom_weak::WeakDom, id: rbx_dom_weak::types::Ref, depth: usize, scripts: &mut usize) {
    let inst = dom.get_by_ref(id).unwrap();
    if depth > 0 {
        let mut extra = String::new();
        for (name, value) in &inst.properties {
            if name.as_str() != "Source" && name.as_str() != "Name" {
                extra.push_str(&format!("  {}={:?}", name, value));
            }
            if name.as_str() == "Source" {
                if let rbx_dom_weak::types::Variant::String(s) = value {
                    extra.push_str(&format!("  [{} lines of source]", s.lines().count()));
                    *scripts += 1;
                }
            }
        }
        println!("{}{} ({}){}", "  ".repeat(depth - 1), inst.name, inst.class, extra);
    }
    for child in inst.children() {
        walk(dom, *child, depth + 1, scripts);
    }
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let input = BufReader::new(File::open(&args[1]).expect("open input"));
    let dom = rbx_xml::from_reader_default(input).expect("rbx_xml could not parse the place file");
    let mut scripts = 0;
    walk(&dom, dom.root_ref(), 0, &mut scripts);
    println!("parsed OK: {} scripts with source", scripts);
    if args.len() > 2 {
        let out = BufWriter::new(File::create(&args[2]).expect("create output"));
        rbx_binary::to_writer(out, &dom, dom.root().children()).expect("write rbxl");
        println!("wrote {}", args[2]);
        // Read the binary file back to prove it round-trips.
        let back = BufReader::new(File::open(&args[2]).expect("reopen output"));
        let again = rbx_binary::from_reader(back).expect("rbx_binary could not read back what it wrote");
        let mut scripts_again = 0;
        println!("--- read back from {} ---", args[2]);
        walk(&again, again.root_ref(), 0, &mut scripts_again);
        assert_eq!(scripts, scripts_again, "script count changed in the binary file");
        println!("binary read back OK: {} scripts with source", scripts_again);
    }
}
