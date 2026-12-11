// SPDX-License-Identifier: 0BSD
use std::ffi::OsString;

const PROFILES: &[&str] = &[
    "userns-off",
    "inherited-fds",
    "chroot-denied",
    "noexec-tmp",
    "noexec-home",
    "no-passwd-entry",
    "ro-etc-ssl",
    "nonroot-nocaps",
];

fn verdict(verdict: &pod_lab::Verdict) {
    for part in &verdict.parts {
        eprintln!("pods-lab: {}: {}: {}", verdict.profile, part.part, part.state.word());
    }
}

pub fn main() -> i32 {
    let settings = pod_lab::Settings::default();
    pod_lab::dispatch(&settings);
    let args: Vec<OsString> = std::env::args_os().skip(1).collect();
    if matches!(args.as_slice(), [a] if a == "list") {
        for name in PROFILES {
            let Some(profile) = pod_lab::find(settings.profiles, name) else {
                eprintln!("pods-lab: the shared tag has no configured profile");
                return 125;
            };
            println!("{}: {}", profile.name, profile.about);
        }
        return 0;
    }
    if args.len() < 4 || args[0] != "run" || args[2] != "--" {
        eprintln!("usage: pods-lab list | pods-lab run PROFILE -- COMMAND [ARG...]");
        return 2;
    }
    let Some(name) = args[1].to_str().filter(|name| PROFILES.contains(name)) else {
        eprintln!("pods-lab: unknown profile; run pods-lab list");
        return 2;
    };
    let Some(profile) = pod_lab::find(settings.profiles, name) else {
        eprintln!("pods-lab: the shared tag has no configured profile");
        return 125;
    };
    match pod_lab::run(&settings, profile, &args[3..], pod_lab::Options::default()) {
        Ok(ran) => {
            verdict(&ran.verdict);
            pod_lab::exit_code(ran.status)
        }
        Err(pod_lab::RunError::Refused(result)) => {
            verdict(&result);
            eprintln!("pods-lab: the profile did not hold; the command did not run");
            125
        }
        Err(pod_lab::RunError::Exec { verdict: result, errno }) => {
            verdict(&result);
            eprintln!("pods-lab: the command did not start; errno: {errno}");
            if errno == 2 { 127 } else { 126 }
        }
        Err(pod_lab::RunError::Lab(_)) => {
            eprintln!("pods-lab: the lab did not start or report its state");
            125
        }
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn each_configured_profile_exists_in_the_pinned_shared_table() {
        for name in super::PROFILES {
            assert!(pod_lab::find(pod_lab::PROFILES, name).is_some(), "{name}");
        }
    }
}
