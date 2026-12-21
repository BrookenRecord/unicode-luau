//! Reads base64 lines on standard input and prints, for each, the line, then after a tab each: the string's width,
//! its width in CJK mode, and the width of each of its code points as `width/cjk`, separated by spaces, with `-` for a
//! control character.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use std::io::{self, BufRead, Write};
use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

fn decode_line(value: &str) -> Result<String, Box<dyn std::error::Error>> {
    if value == "-" || value.is_empty() {
        return Ok(String::new());
    }
    Ok(String::from_utf8(STANDARD.decode(value)?)?)
}

fn char_width(width: Option<usize>) -> String {
    match width {
        Some(width) => width.to_string(),
        None => "-".to_string(),
    }
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let stdin = io::stdin();
    let stdout = io::stdout();
    let mut out = io::BufWriter::new(stdout.lock());
    for line in stdin.lock().lines() {
        let line = line?;
        let line = line.trim_end_matches('\r');
        let text = decode_line(line)?;
        let chars: Vec<String> = text
            .chars()
            .map(|c| format!("{}/{}", char_width(c.width()), char_width(c.width_cjk())))
            .collect();
        writeln!(
            out,
            "{}\t{}\t{}\t{}",
            if line.is_empty() { "-" } else { line },
            text.width(),
            text.width_cjk(),
            chars.join(" ")
        )?;
    }
    Ok(())
}
