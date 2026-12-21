//! Reads base64 lines on standard input and prints, for each, the line and the 1-based byte offsets of its line break
//! opportunities, as ICU4X finds them. With `--conformance <LineBreakTest.txt>`, checks ICU4X against the official
//! test file first, so that a difference from the Luau package always points at the package.
//!
//! ICU4X's segmenter without dictionaries does not apply LB1 to SA (Complex_Context) characters, and its own tests
//! replace them first. This program does the same, with characters of the same UTF-8 length, so that byte offsets
//! still match the original text.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use icu_properties::props::{GeneralCategory, LineBreak};
use icu_properties::CodePointMapData;
use icu_segmenter::LineSegmenter;
use std::io::{self, BufRead, Write};

fn decode_line(value: &str) -> Result<String, Box<dyn std::error::Error>> {
    if value == "-" || value.is_empty() {
        return Ok(String::new());
    }
    Ok(String::from_utf8(STANDARD.decode(value)?)?)
}

/// LB1: SA resolves to CM if it is Mn or Mc, and to AL otherwise. Each replacement has the length of the original.
fn resolve_complex_context(c: char) -> char {
    if CodePointMapData::<LineBreak>::new().get(c) != LineBreak::ComplexContext {
        return c;
    }
    let mark = matches!(
        CodePointMapData::<GeneralCategory>::new().get(c),
        GeneralCategory::NonspacingMark | GeneralCategory::SpacingMark
    );
    match (mark, c.len_utf8()) {
        (true, 2) => '\u{0300}',
        (true, 3) => '\u{081C}',
        (true, _) => '\u{101FD}',
        (false, 2) => '\u{00C0}',
        (false, 3) => '\u{0800}',
        (false, _) => '\u{10000}',
    }
}

/// Offsets where a line may start, 1-based, without the start of the text.
fn breaks(source: &str) -> Vec<usize> {
    let resolved: String = source.chars().map(resolve_complex_context).collect();
    let segmenter = LineSegmenter::new_17_for_non_complex_scripts(Default::default());
    segmenter
        .segment_str(&resolved)
        .filter(|&index| index > 0)
        .map(|index| index + 1)
        .collect()
}

/// Every case of LineBreakTest.txt. Returns the number of cases that disagree.
fn conformance(path: &str) -> Result<usize, Box<dyn std::error::Error>> {
    let data = std::fs::read_to_string(path)?;
    let mut failures = 0;
    for line in data.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let mut text = String::new();
        let mut expected = Vec::new();
        for token in line.split_whitespace() {
            match token {
                "÷" => {
                    if !text.is_empty() {
                        expected.push(text.len() + 1);
                    }
                }
                "×" => {}
                hex => {
                    let codepoint = u32::from_str_radix(hex, 16)?;
                    text.push(char::from_u32(codepoint).ok_or("not a scalar value")?);
                }
            }
        }
        let actual = breaks(&text);
        if actual != expected {
            failures += 1;
            eprintln!("{line}\n  expected {expected:?}\n  ICU4X    {actual:?}");
        }
    }
    Ok(failures)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().collect();
    if args.len() == 3 && args[1] == "--conformance" {
        let failures = conformance(&args[2])?;
        if failures > 0 {
            eprintln!("ICU4X disagrees with LineBreakTest.txt in {failures} cases");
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
        let offsets: Vec<String> = breaks(&source).iter().map(|index| index.to_string()).collect();
        writeln!(out, "{}\t{}", encoded, offsets.join(","))?;
    }
    Ok(())
}
