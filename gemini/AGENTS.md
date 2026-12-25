## Planning & External Contracts

- **Keep handoff plans decision-level:** When writing an implementation plan for a fresh conversation, cover architecture decisions, boundaries, file/module map with a rough LOC budget, key interfaces/invariants, and verification steps (~60–120 lines) — do not write pseudo-code or freeze exact CLI flags, IAM conditions, or third-party action syntax from memory.
- **Verify external contracts against official docs:** Before freezing or implementing exact cloud IAM roles/conditions, CLI flags/`--format` paths, IaC attributes, or external API schemas, verify them against official documentation (using `domain`-filtered web search) or a live probe.
