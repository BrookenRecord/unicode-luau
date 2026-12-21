//! Reads base64 lines on standard input and prints, for each, the line and the text in NFC, NFD, NFKC and NFKD as ICU4X
//! normalizes it, each in base64 after a tab. With `--conformance <NormalizationTest.txt>`, checks ICU4X against the
//! official test file first, so that a difference from the Luau package always points at the package.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use icu_normalizer::{ComposingNormalizerBorrowed, DecomposingNormalizerBorrowed};
use std::io::{self, BufRead, Write};

fn decode_line(value: &str) -> Result<String, Box<dyn std::error::Error>> {
    if value == "-" || value.is_empty() {
        return Ok(String::new());
    }
    Ok(String::from_utf8(STANDARD.decode(value)?)?)
}

fn encode_line(value: &str) -> String {
    if value.is_empty() {
        return "-".to_string();
    }
    STANDARD.encode(value.as_bytes())
}

/// The text in NFC, NFD, NFKC and NFKD.
fn forms(text: &str) -> [String; 4] {
    [
        ComposingNormalizerBorrowed::new_nfc().normalize(text).into_owned(),
        DecomposingNormalizerBorrowed::new_nfd().normalize(text).into_owned(),
        ComposingNormalizerBorrowed::new_nfkc().normalize(text).into_owned(),
        DecomposingNormalizerBorrowed::new_nfkd().normalize(text).into_owned(),
    ]
}

/// Every case of NormalizationTest.txt, by the invariants its header gives. Returns the number of cases that disagree.
fn conformance(path: &str) -> Result<usize, Box<dyn std::error::Error>> {
    let data = std::fs::read_to_string(path)?;
    let mut failures = 0;
    for line in data.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() || line.starts_with('@') {
            continue;
        }
        let mut columns = Vec::new();
        for field in line.split(';').take(5) {
            let mut text = String::new();
            for hex in field.split_whitespace() {
                text.push(char::from_u32(u32::from_str_radix(hex, 16)?).ok_or("not a scalar value")?);
            }
            columns.push(text);
        }
        // For each form, its expected column for each source column (1-based, as in the file).
        let expected: [[usize; 5]; 4] = [[2, 2, 2, 4, 4], [3, 3, 3, 5, 5], [4, 4, 4, 4, 4], [5, 5, 5, 5, 5]];
        let mut ok = true;
        for (source, column) in columns.iter().enumerate() {
            for (form, actual) in forms(column).iter().enumerate() {
                if *actual != columns[expected[form][source] - 1] {
                    ok = false;
                }
            }
        }
        if !ok {
            failures += 1;
            eprintln!("{line}");
        }
    }
    Ok(failures)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().collect();
    if args.len() == 3 && args[1] == "--conformance" {
        let failures = conformance(&args[2])?;
        if failures > 0 {
            eprintln!("ICU4X disagrees with NormalizationTest.txt in {failures} cases");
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
        let results: Vec<String> = forms(&source).iter().map(|text| encode_line(text)).collect();
        writeln!(out, "{}\t{}", encoded, results.join("\t"))?;
    }
    Ok(())
}
