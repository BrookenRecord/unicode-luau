//! Reads base64 lines on standard input and prints, for each, the line and the text in lowercase, uppercase, title case
//! and full case folding, each in base64 after a tab. With `--conformance <unicode-data>`, first checks ICU4X's simple
//! mappings and case folding against UnicodeData.txt and CaseFolding.txt, so that a difference from the Luau package
//! points at the package.
//!
//! Uppercase and case folding are ICU4X's, for the root locale. Lowercase and title case follow R2 and R3 of The Unicode
//! Standard, section 3.13, built on ICU4X's full mapping of each code point and its Cased and Case_Ignorable data.
//! The harness decides Final_Sigma itself because ICU4X skips a code point that is both Cased and Case_Ignorable, such
//! as U+02B0, where the regular expressions of Table 3-17 let it count as cased. Every line checks that the harness's
//! lowercase agrees with ICU4X's wherever the text has no such code point.

use base64::engine::general_purpose::STANDARD;
use base64::Engine;
use icu_casemap::options::{LeadingAdjustment, TitlecaseOptions, TrailingCase};
use icu_casemap::{CaseMapper, CaseMapperBorrowed, TitlecaseMapper, TitlecaseMapperBorrowed};
use icu_locale_core::LanguageIdentifier;
use icu_properties::props::{CaseIgnorable, Cased};
use icu_properties::{CodePointSetData, CodePointSetDataBorrowed};
use std::io::{self, BufRead, Write};
use unicode_segmentation::UnicodeSegmentation;

const CAPITAL_SIGMA: char = '\u{3A3}';
const FINAL_SIGMA: char = '\u{3C2}';

struct Mapper {
    case: CaseMapperBorrowed<'static>,
    title: TitlecaseMapperBorrowed<'static>,
    cased: CodePointSetDataBorrowed<'static>,
    ignorable: CodePointSetDataBorrowed<'static>,
    root: LanguageIdentifier,
}

impl Mapper {
    fn new() -> Self {
        Mapper {
            case: CaseMapper::new(),
            title: TitlecaseMapper::new(),
            cased: CodePointSetData::new::<Cased>(),
            ignorable: CodePointSetData::new::<CaseIgnorable>(),
            root: LanguageIdentifier::UNKNOWN,
        }
    }

    /// The full lowercase mapping of one code point, out of context.
    fn lower_char(&self, c: char) -> String {
        self.case.lowercase_to_string(&c.to_string(), &self.root).into_owned()
    }

    /// The full titlecase mapping of one code point.
    fn title_char(&self, c: char) -> String {
        let mut options = TitlecaseOptions::default();
        options.leading_adjustment = Some(LeadingAdjustment::None);
        options.trailing_case = Some(TrailingCase::Unchanged);
        self.title.titlecase_segment_to_string(&c.to_string(), &self.root, options).into_owned()
    }

    /// Table 3-17: after a Cased code point and any Case_Ignorable ones, and not before any Case_Ignorable code points
    /// and a Cased one. A code point that is both counts as cased.
    fn is_final_sigma(&self, chars: &[char], position: usize) -> bool {
        let mut preceded = false;
        for &c in chars[..position].iter().rev() {
            if self.cased.contains(c) {
                preceded = true;
                break;
            }
            if !self.ignorable.contains(c) {
                break;
            }
        }
        if !preceded {
            return false;
        }
        for &c in &chars[position + 1..] {
            if self.cased.contains(c) {
                return false;
            }
            if !self.ignorable.contains(c) {
                return true;
            }
        }
        true
    }

    fn lower_at(&self, chars: &[char], position: usize) -> String {
        if chars[position] == CAPITAL_SIGMA && self.is_final_sigma(chars, position) {
            return FINAL_SIGMA.to_string();
        }
        self.lower_char(chars[position])
    }

    fn lower(&self, text: &str) -> String {
        let chars: Vec<char> = text.chars().collect();
        (0..chars.len()).map(|position| self.lower_at(&chars, position)).collect()
    }

    /// R3: in each word, the first Cased code point takes its titlecase mapping and the rest of the word its lowercase
    /// mapping, with Final_Sigma decided in the whole text.
    fn title(&self, text: &str) -> String {
        let chars: Vec<char> = text.chars().collect();
        let mut output = String::new();
        let mut position = 0;
        for word in text.split_word_bounds() {
            let mut seen_cased = false;
            for _ in word.chars() {
                let c = chars[position];
                if seen_cased {
                    output.push_str(&self.lower_at(&chars, position));
                } else if self.cased.contains(c) {
                    seen_cased = true;
                    output.push_str(&self.title_char(c));
                } else {
                    output.push(c);
                }
                position += 1;
            }
        }
        output
    }

    fn forms(&self, text: &str) -> Result<[String; 4], String> {
        let lower = self.lower(text);
        if !text.chars().any(|c| self.cased.contains(c) && self.ignorable.contains(c)) {
            let icu = self.case.lowercase_to_string(text, &self.root);
            if icu != lower {
                return Err(format!("the harness lowercases {text:?} to {lower:?}, ICU4X to {icu:?}"));
            }
        }
        Ok([
            lower,
            self.case.uppercase_to_string(text, &self.root).into_owned(),
            self.title(text),
            self.case.fold_string(text).into_owned(),
        ])
    }
}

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

fn parse_char(hex: &str) -> Result<char, Box<dyn std::error::Error>> {
    Ok(char::from_u32(u32::from_str_radix(hex.trim(), 16)?).ok_or("not a scalar value")?)
}

/// Checks ICU4X's simple mappings against UnicodeData.txt and its simple and full case folding against
/// CaseFolding.txt, for every code point. Returns the number of code points that disagree.
fn conformance(directory: &str, mapper: &Mapper) -> Result<usize, Box<dyn std::error::Error>> {
    use std::collections::HashMap;
    let mut simple: HashMap<char, [char; 3]> = HashMap::new();
    for line in std::fs::read_to_string(format!("{directory}/UnicodeData.txt"))?.lines() {
        let fields: Vec<&str> = line.split(';').collect();
        let c = match char::from_u32(u32::from_str_radix(fields[0], 16)?) {
            Some(c) => c,
            None => continue,
        };
        let field = |index: usize| -> Result<Option<char>, Box<dyn std::error::Error>> {
            if fields[index].is_empty() {
                Ok(None)
            } else {
                Ok(Some(parse_char(fields[index])?))
            }
        };
        let upper = field(12)?.unwrap_or(c);
        let lower = field(13)?.unwrap_or(c);
        let title = field(14)?.unwrap_or(upper);
        simple.insert(c, [lower, upper, title]);
    }
    let mut simple_fold: HashMap<char, char> = HashMap::new();
    let mut full_fold: HashMap<char, String> = HashMap::new();
    for line in std::fs::read_to_string(format!("{directory}/CaseFolding.txt"))?.lines() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() {
            continue;
        }
        let fields: Vec<&str> = line.split(';').map(str::trim).collect();
        let c = parse_char(fields[0])?;
        let mut mapping = String::new();
        for hex in fields[2].split_whitespace() {
            mapping.push(parse_char(hex)?);
        }
        match fields[1] {
            "C" => {
                simple_fold.insert(c, mapping.chars().next().ok_or("empty mapping")?);
                full_fold.insert(c, mapping);
            }
            "S" => {
                simple_fold.insert(c, mapping.chars().next().ok_or("empty mapping")?);
            }
            "F" => {
                full_fold.insert(c, mapping);
            }
            _ => {}
        }
    }

    let mut failures = 0;
    for c in (0..=0x10FFFFu32).filter_map(char::from_u32) {
        let [lower, upper, title] = simple.get(&c).copied().unwrap_or([c, c, c]);
        let fold = simple_fold.get(&c).copied().unwrap_or(c);
        let full = full_fold.get(&c).cloned().unwrap_or_else(|| c.to_string());
        let actual = [
            mapper.case.simple_lowercase(c),
            mapper.case.simple_uppercase(c),
            mapper.case.simple_titlecase(c),
            mapper.case.simple_fold(c),
        ];
        if actual != [lower, upper, title, fold] || mapper.case.fold_string(&c.to_string()) != full {
            failures += 1;
            eprintln!("U+{:04X}", c as u32);
        }
    }
    Ok(failures)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mapper = Mapper::new();
    let args: Vec<String> = std::env::args().collect();
    if args.len() == 3 && args[1] == "--conformance" {
        let failures = conformance(&args[2], &mapper)?;
        if failures > 0 {
            eprintln!("ICU4X disagrees with UnicodeData.txt or CaseFolding.txt for {failures} code points");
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
        let results: Vec<String> = mapper.forms(&source)?.iter().map(|text| encode_line(text)).collect();
        writeln!(out, "{}\t{}", encoded, results.join("\t"))?;
    }
    Ok(())
}
