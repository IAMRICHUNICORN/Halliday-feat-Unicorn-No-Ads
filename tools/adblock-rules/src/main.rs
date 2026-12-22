// adblock-rules OUT.json LIST.txt...: all the lists go into one rule list, so that one list's
// exceptions (@@) also lift another's blocks (WebKit's ignore-previous-rules works within a list).
//
// adblock-rules --scripts OUT.js RESOURCES.json[,MORE.json] LIST.txt...: the lists' scriptlets
// for YouTube as one script for the page, which WebKit's rules cannot express.

use adblock::lists::{FilterSet, ParseOptions};
use adblock::resources::{PermissionMask, Resource};
use adblock::Engine;

/// The hosts that get scriptlets.
const SCRIPT_HOSTS: [&str; 4] = [
    "www.youtube.com",
    "m.youtube.com",
    "youtube.com",
    "www.youtube-nocookie.com",
];

/// uBlock's `!#if` blocks for other browsers are left out: here the browser is WebKit
/// (`env_safari`). `!#include` is not followed: the included files are listed themselves.
fn preprocess(text: &str) -> String {
    fn holds(expression: &str) -> bool {
        expression.split("||").any(|any| {
            any.split("&&").all(|term| {
                let term = term.trim().trim_matches(|c| c == '(' || c == ')');
                let (negated, token) = match term.strip_prefix('!') {
                    Some(t) => (true, t.trim()),
                    None => (false, term),
                };
                (token == "env_safari") != negated
            })
        })
    }
    let mut stack: Vec<(bool, bool)> = Vec::new(); // (outer is kept, the condition)
    let mut keep = true;
    let mut out = String::new();
    for line in text.lines() {
        let trimmed = line.trim();
        if let Some(expression) = trimmed.strip_prefix("!#if ") {
            let condition = holds(expression);
            stack.push((keep, condition));
            keep = keep && condition;
        } else if trimmed == "!#else" {
            if let Some(&(outer, condition)) = stack.last() {
                keep = outer && !condition;
            }
        } else if trimmed == "!#endif" {
            if let Some((outer, _)) = stack.pop() {
                keep = outer;
            }
        } else if keep {
            out.push_str(line);
            out.push('\n');
        }
    }
    out
}

/// The script for the page: each host's scriptlets behind a check of the page's host.
fn scripts(lists: Vec<String>, resources: Vec<Resource>) -> Result<String, String> {
    let mut set = FilterSet::new(false);
    // The lists chosen here are uBlock's, Brave's and EasyList's: they may use trusted scriptlets.
    let options = ParseOptions {
        permissions: PermissionMask::from_bits(1),
        ..ParseOptions::default()
    };
    for text in lists {
        set.add_filter_list(preprocess(&text), options);
    }
    let mut engine = Engine::new_with_filter_set(set);
    engine.use_resources(resources);
    let mut bodies: Vec<(String, Vec<&str>)> = Vec::new();
    for host in SCRIPT_HOSTS {
        let body = engine
            .url_cosmetic_resources(&format!("https://{host}/watch?v=x"))
            .injected_script;
        if body.is_empty() {
            continue;
        }
        match bodies.iter_mut().find(|(b, _)| *b == body) {
            Some((_, hosts)) => hosts.push(host),
            None => bodies.push((body, vec![host])),
        }
    }
    if bodies.is_empty() {
        return Err("no scriptlets for YouTube in these lists".to_string());
    }
    let mut out = String::new();
    for (body, hosts) in bodies {
        let test: Vec<String> = hosts
            .iter()
            .map(|h| format!("location.hostname === \"{h}\""))
            .collect();
        out.push_str(&format!(
            "(function () {{\nif (!({})) {{ return; }}\nconst scriptletGlobals = {{}};\n{body}\n}})();\n",
            test.join(" || ")
        ));
    }
    Ok(out)
}

fn read(path: &str) -> Result<String, String> {
    std::fs::read_to_string(path).map_err(|e| format!("{path}: {e}"))
}

/// WebKit refuses a rule list longer than this.
const WEBKIT_MAX_RULES: usize = 150_000;

fn convert(lists: Vec<String>) -> Result<(String, usize), String> {
    let mut set = FilterSet::new(true);
    for text in lists {
        set.add_filter_list(preprocess(&text), ParseOptions::default());
    }
    let (rules, _) = set
        .into_content_blocking()
        .map_err(|()| "conversion failed".to_string())?;
    if rules.is_empty() || rules.len() > WEBKIT_MAX_RULES {
        return Err(format!(
            "{} rules: WebKit takes 1 to {WEBKIT_MAX_RULES}",
            rules.len()
        ));
    }
    let json = serde_json::to_string(&rules).map_err(|e| e.to_string())?;
    Ok((json, rules.len()))
}

fn run() -> Result<(), String> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some("--scripts") {
        let [_, out, resource_files, inputs @ ..] = args.as_slice() else {
            return Err("usage: adblock-rules --scripts OUT.js RESOURCES.json LIST.txt...".into());
        };
        let mut resources: Vec<Resource> = Vec::new();
        for file in resource_files.split(',') {
            let more: Vec<Resource> =
                serde_json::from_str(&read(file)?).map_err(|e| format!("{file}: {e}"))?;
            resources.extend(more);
        }
        let lists = inputs.iter().map(|p| read(p)).collect::<Result<_, _>>()?;
        let script = scripts(lists, resources)?;
        std::fs::write(out, &script).map_err(|e| format!("{out}: {e}"))?;
        println!(
            "ad blocker: {} KB of scriptlets for YouTube",
            script.len() / 1024
        );
        return Ok(());
    }
    let (out, inputs) = args
        .split_first()
        .filter(|(_, inputs)| !inputs.is_empty())
        .ok_or("usage: adblock-rules OUT.json LIST.txt...")?;
    let lists = inputs
        .iter()
        .map(|p| read(p))
        .collect::<Result<Vec<_>, _>>()?;
    let (json, count) = convert(lists)?;
    std::fs::write(out, json).map_err(|e| format!("{out}: {e}"))?;
    println!("ad blocker: {count} WebKit rules");
    Ok(())
}

fn main() {
    if let Err(e) = run() {
        eprintln!("adblock-rules: {e}");
        std::process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn blocks_hides_and_keeps_exceptions_last() {
        let lists = vec![
            "||ads.example.com^\nexample.org##.ad-banner\n".to_string(),
            "@@||ads.example.com/allowed.js\n".to_string(),
        ];
        let (json, _) = convert(lists).unwrap();
        let block = json.find("\"type\":\"block\"").unwrap();
        let allow = json.find("ignore-previous-rules").unwrap();
        assert!(block < allow);
        assert!(json.contains(".ad-banner"));
    }

    #[test]
    fn blocks_for_other_browsers_are_left_out() {
        let text = "a\n!#if env_firefox\nfox\n!#else\nother\n!#endif\n!#if !env_mobile && env_safari\nsafari\n!#endif\n";
        assert_eq!(preprocess(text), "a\nother\nsafari\n");
    }

    #[test]
    fn an_empty_result_is_refused() {
        assert!(convert(vec!["! only a comment\n".to_string()]).is_err());
    }
}
