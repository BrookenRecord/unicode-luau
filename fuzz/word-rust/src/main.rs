use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use std::collections::HashSet;
use std::io::{self, Read};
use unicode_segmentation::UnicodeSegmentation;

fn encode_line(value: &str) -> String {
    if value.is_empty() {
        "-".to_string()
    } else {
        STANDARD.encode(value.as_bytes())
    }
}

fn decode_line(value: &str) -> Result<String, Box<dyn std::error::Error>> {
    if value == "-" || value.is_empty() {
        return Ok(String::new());
    }

    let decoded = STANDARD.decode(value)?;
    Ok(String::from_utf8(decoded)?)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut input = String::new();
    io::stdin().read_to_string(&mut input)?;

    let mut lines: Vec<&str> = input.split('\n').collect();
    if input.ends_with('\n') {
        lines.pop();
    }

    for line in lines {
        let trimmed = line.trim_end_matches('\r');
        let input_b64 = if trimmed.is_empty() { "-" } else { trimmed };
        let source = decode_line(input_b64)?;

        let word_like: HashSet<usize> =
            source.unicode_word_indices().map(|(idx, _)| idx).collect();

        let mut parts = Vec::new();
        for (start, segment) in source.split_word_bound_indices() {
            let flag = if word_like.contains(&start) { "1" } else { "0" };
            let encoded = encode_line(segment);
            parts.push(format!("{}:{}:{}", start + 1, flag, encoded));
        }

        println!("{}\t{}", input_b64, parts.join("|"));
    }

    Ok(())
}
