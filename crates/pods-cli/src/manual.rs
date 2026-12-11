// SPDX-License-Identifier: 0BSD
use pod_manual::{Arg, Command, Exit, Facts, Flag, Manual};

pub fn model() -> Manual {
    Manual {
        name: "pods".into(),
        version: env!("CARGO_PKG_VERSION").into(),
        about: "The static umbrella installer for PodUtils tools".into(),
        description: vec!["This build provides the command help and the manual.".into()],
        commands: vec![
            Command {
                flags: vec![
                    Flag { short: Some('h'), ..Flag::long("help", "Print the command help") },
                    Flag { short: Some('V'), ..Flag::long("version", "Print the version") },
                ],
                ..Command::default()
            },
            Command {
                path: vec!["man".into()],
                about: "Print the manual".into(),
                args: vec![Arg { name: "SECTION".into(), help: "A manual section".into(), ..Arg::default() }],
                flags: vec![
                    Flag::long("no-pager", "Print plain text"),
                    Flag::long("roff", "Print the man page source"),
                    Flag::long("json", "Print the manual as JSON"),
                ],
                ..Command::default()
            },
        ],
        facts: Facts {
            exits: vec![
                Exit::new(0, "success", "The command completed."),
                Exit::new(1, "failure", "The command or output failed."),
                Exit::new(2, "usage", "The command line is not valid."),
            ],
            ..Facts::default()
        },
        ..Manual::default()
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn manual_text_obeys_the_shared_rules() {
        pod_manual::check::assert_none(pod_manual::check::texts(&super::model()));
    }
}
