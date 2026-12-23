//! Reads base64 lines on standard input and prints, for each, the line and how `unicode-bidi` resolves the text with
//! each paragraph direction: auto, left to right and right to left. With `--conformance <BidiCharacterTest.txt>`,
//! checks `unicode-bidi` against the official test file first, so that a difference from the Luau package always
//! points at the package.
//!
//! For each direction, each paragraph prints as `index-finish@level:directions:order`, as `.lute/lib/fuzz-bidi.luau`
//! describes. The offsets are 1-based byte offsets, both inclusive.
//!
//! `lute run fuzz bidi` compares the package with ICU, and asks this program only about texts where they differ.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use icu_properties::props::BidiClass as IcuBidiClass;
use icu_properties::CodePointMapData;
use std::io::{self, BufRead, Write};
use unicode_bidi::{BidiClass, BidiInfo, Level, LTR_LEVEL, RTL_LEVEL};

fn decode_line(value: &str) -> Result<String, Box<dyn std::error::Error>> {
    if value == "-" || value.is_empty() {
        return Ok(String::new());
    }
    Ok(String::from_utf8(STANDARD.decode(value)?)?)
}

fn removed_by_x9(class: BidiClass) -> bool {
    matches!(
        class,
        BidiClass::RLE | BidiClass::LRE | BidiClass::RLO | BidiClass::LRO | BidiClass::PDF | BidiClass::BN
    )
}

/// One paragraph, laid out as one line: its level, the level of each character, and the visual order.
struct Paragraph {
    start: usize,
    end: usize,
    level: u8,
    levels: Vec<u8>,
    /// Whether rule X9 removes each character.
    removed: Vec<bool>,
    /// 0-based byte offsets.
    order: Vec<usize>,
}

fn resolve(text: &str, direction: Option<Level>) -> Vec<Paragraph> {
    let data = CodePointMapData::<IcuBidiClass>::new();
    let info = BidiInfo::new_with_data_source(&data, text, direction);
    let mut result = Vec::new();
    for para in &info.paragraphs {
        let line = para.range.clone();
        let levels = info.reordered_levels(para, line.clone());
        let starts: Vec<usize> = text[line.clone()].char_indices().map(|(i, _)| line.start + i).collect();
        let char_levels: Vec<Level> = starts.iter().map(|&i| levels[i]).collect();
        let order = BidiInfo::reorder_visual(&char_levels)
            .into_iter()
            .map(|position| starts[position])
            .filter(|&i| !removed_by_x9(info.original_classes[i]))
            .collect();
        let removed = starts.iter().map(|&i| removed_by_x9(info.original_classes[i])).collect();
        result.push(Paragraph {
            start: line.start,
            end: line.end,
            level: para.level.number(),
            levels: char_levels.iter().map(|level| level.number()).collect(),
            removed,
            order,
        });
    }
    result
}

fn describe(paragraphs: &[Paragraph]) -> String {
    let join = |values: Vec<String>| values.join(",");
    paragraphs
        .iter()
        .map(|p| {
            format!(
                "{}-{}@{}:{}:{}",
                p.start + 1,
                p.end,
                p.level,
                p.levels
                    .iter()
                    .zip(&p.removed)
                    .map(|(level, &removed)| if removed { 'x' } else if level % 2 == 0 { 'l' } else { 'r' })
                    .collect::<String>(),
                join(p.order.iter().map(|i| (i + 1).to_string()).collect()),
            )
        })
        .collect::<Vec<_>>()
        .join(" ")
}

/// Every case of BidiCharacterTest.txt. Returns the number of cases that disagree.
fn conformance(path: &str) -> Result<usize, Box<dyn std::error::Error>> {
    let data = std::fs::read_to_string(path)?;
    let mut failures = 0;
    for line in data.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let fields: Vec<&str> = line.split(';').collect();
        let mut text = String::new();
        for hex in fields[0].split_whitespace() {
            text.push(char::from_u32(u32::from_str_radix(hex, 16)?).ok_or("not a scalar value")?);
        }
        let direction = match fields[1] {
            "0" => Some(LTR_LEVEL),
            "1" => Some(RTL_LEVEL),
            _ => None,
        };
        let paragraph = &resolve(&text, direction)[0];
        let starts: Vec<usize> = text.char_indices().map(|(i, _)| i).collect();
        let expected_levels: Vec<&str> = fields[3].split_whitespace().collect();
        let levels: Vec<String> = expected_levels
            .iter()
            .zip(&paragraph.levels)
            .map(|(expected, level)| if *expected == "x" { "x".to_string() } else { level.to_string() })
            .collect();
        let order: Vec<String> = paragraph
            .order
            .iter()
            .map(|i| starts.iter().position(|start| start == i).unwrap_or(usize::MAX).to_string())
            .collect();
        let expected_order: Vec<&str> = fields[4].split_whitespace().collect();
        if paragraph.level.to_string() != fields[2].trim() || levels != expected_levels || order != expected_order {
            failures += 1;
            eprintln!("{line}\n  unicode-bidi {} ; {} ; {}", paragraph.level, levels.join(" "), order.join(" "));
        }
    }
    Ok(failures)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().collect();
    if args.len() == 3 && args[1] == "--conformance" {
        let failures = conformance(&args[2])?;
        if failures > 0 {
            eprintln!("unicode-bidi disagrees with BidiCharacterTest.txt in {failures} cases");
            std::process::exit(1);
        }
        return Ok(());
    }

    let stdout = io::stdout();
    let mut out = io::BufWriter::new(stdout.lock());
    for line in io::stdin().lock().lines() {
        let line = line?;
        let encoded = line.trim_end_matches('\r');
        let encoded = if encoded.is_empty() { "-" } else { encoded };
        let source = decode_line(encoded)?;
        let results: Vec<String> = [None, Some(LTR_LEVEL), Some(RTL_LEVEL)]
            .iter()
            .map(|&direction| describe(&resolve(&source, direction)))
            .collect();
        writeln!(out, "{}\t{}", encoded, results.join("\t"))?;
    }
    Ok(())
}
