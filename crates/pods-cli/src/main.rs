// SPDX-License-Identifier: 0BSD
mod manual;

use std::io::{self, Write};
use std::process::ExitCode;

fn answer(args: &[String]) -> Result<String, String> {
    let model = manual::model();
    if args.is_empty() || matches!(args, [a] if a == "--help" || a == "-h" || a == "help") {
        return pod_manual::help::render(&model, &[]);
    }
    if matches!(args, [a] if a == "--version" || a == "-V") {
        return Ok(format!("pods {}\n", env!("CARGO_PKG_VERSION")));
    }
    if matches!(args, [a, b] if a == "man" && (b == "--help" || b == "-h")) {
        return pod_manual::help::render(&model, &["man".into()]);
    }
    if args.first().is_none_or(|a| a != "man") {
        return Err("command: unknown command or option; fix: run pods --help".into());
    }
    let mut request = pod_manual::Request::default();
    let mut sections = Vec::new();
    for arg in &args[1..] {
        match arg.as_str() {
            "--no-pager" => request.no_pager = true,
            "--json" => request.json = true,
            "--roff" => request.roff = true,
            word if word.starts_with('-') => {
                return Err("man: unknown option; fix: run pods man --help".into());
            }
            word => sections.push(word),
        }
    }
    if !sections.is_empty() {
        request.section = Some(sections.join(" "));
    }
    pod_manual::body(&model, &request)
}

fn main() -> ExitCode {
    let args = std::env::args_os().skip(1).map(|a| a.into_string()).collect::<Result<Vec<_>, _>>();
    let result =
        args.map_err(|_| "command: text is not UTF-8; fix: use UTF-8 arguments".into()).and_then(|a| answer(&a));
    match result {
        Ok(text) => match io::stdout().lock().write_all(text.as_bytes()) {
            Ok(()) => ExitCode::from(pods_core::SUCCESS),
            Err(error) => {
                let _ = writeln!(io::stderr().lock(), "{}", pods_core::error_line(&format!("output: {error}")));
                ExitCode::from(pods_core::FAILURE)
            }
        },
        Err(error) => {
            let _ = writeln!(io::stderr().lock(), "{}", pods_core::error_line(&error));
            ExitCode::from(pods_core::USAGE)
        }
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn command_fault_classes_are_refused() {
        for words in
            [vec!["install"], vec!["--version", "extra"], vec!["man", "--bad"], vec!["man", "--json", "--roff"]]
        {
            let args = words.iter().map(|s| s.to_string()).collect::<Vec<_>>();
            assert!(super::answer(&args).is_err(), "{words:?}");
        }
    }

    #[test]
    fn manual_forms_and_version_are_available() {
        for words in [vec![], vec!["--version"], vec!["man"], vec!["man", "--json"], vec!["man", "--roff"]] {
            let args = words.iter().map(|s| s.to_string()).collect::<Vec<_>>();
            assert!(!super::answer(&args).unwrap().is_empty(), "{words:?}");
        }
    }
}
