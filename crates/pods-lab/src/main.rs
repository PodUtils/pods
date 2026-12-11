// SPDX-License-Identifier: 0BSD
#[cfg(target_os = "linux")]
mod linux;

fn main() {
    #[cfg(target_os = "linux")]
    std::process::exit(linux::main());
    #[cfg(not(target_os = "linux"))]
    {
        eprintln!("pods-lab: host-class labs require Linux");
        std::process::exit(125);
    }
}
