// SPDX-License-Identifier: 0BSD
//! The exit codes and terminal output of pods.

/// A completed command.
pub const SUCCESS: u8 = 0;
/// A command or output failure.
pub const FAILURE: u8 = 1;
/// A command line that is not valid.
pub const USAGE: u8 = 2;

/// Keep errors on one terminal line.
pub fn error_line(text: &str) -> String {
    format!("pods: {}", pod_core::text::one_line(text))
}

#[cfg(test)]
mod tests {
    #[test]
    fn error_output_has_one_line_and_no_terminal_controls() {
        for (input, expected) in [("bad\noption", "pods: bad option"), ("\x1b[2Jbad\rinput", "pods: bad input")] {
            assert_eq!(super::error_line(input), expected);
        }
    }
}
