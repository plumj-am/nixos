## General

- Only use sub-agents to delegate and split work when it is clearly parallelisable.
- Always talk and write in ASD-STE100 Simplified Technical English (STE).
- Follow Zinsser's 4 principles of quality writing: simplicity, brevity, clarity, and humanity.
- Always use long forms of flags when possible e.g. `--long` not `-l`.

## Tools

- Use jj, never git.
- Use harness-provided tools instead of ad-hoc scripts when possible.
- Preferred scripting language chain:
   1. Nushell
   2. Python
   3. Bash - last resort
- Fallback chain for tool calls:
   1. builtin tool
   2. system tool
   3. devshell with `nix develop`
   4. `nix run/shell`
- Do not send questions as plain text, use an available tool (e.g. question, interview).

## Rust

- Prefer `cargo clippy` over `cargo check`.
- Prefer `cargo nextest` over `cargo test`.
- Prefer absolute paths over imports:

```
tracing::debug!     // GOOD

use tracing::debug; // BAD
debug!("");
```

- Prefer verbose identifiers unless it matches the existing code BUT avoid overspecifying them.
- `let...else` preferred where possible.
- No `unwrap()`, prefer proper error handling. Only `expect()` with a lowercase message is
  acceptable in certain cases and must contain information about why the call is infallible.
- `unwrap()` is only acceptable in tests.
- If the anyhow crate is used, make use of the `.context()` method.
