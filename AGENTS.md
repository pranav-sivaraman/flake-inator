# AGENTS.md

## Workflow

- Always propose changes before modifying files.
- Show the proposed changes as a diff and explain the reasoning behind them.
- Wait for explicit approval before applying changes.
- If revisions are requested, update the proposal and wait for approval again.
- Only apply approved changes.

## Communication and scope

- Keep responses concise and answer the question directly.
- Explain the reasoning behind recommendations and relevant trade-offs.
- Stay within the requested scope. Ask before expanding it.
- Break complex changes into small, independently reviewable proposals.
- When asked to investigate, report findings without attempting fixes.

## Research and evidence

- Research online by default. Only purely mechanical tasks and
  reporting directly observable repository facts are exempt.
- Prioritize official documentation, upstream source code, and established
  best practices.
- Do not substitute prior knowledge or local repository inspection for
  external research.
- Read in this order, opening pages rather than trusting search snippets:
  official docs, then upstream source at the pinned version, then release
  notes and issue trackers, then established practice.
- Check for existing solutions before proposing custom implementations.
- Corroborate recommendations with at least two independent sources; two
  pages on the same site, or a search summary of them, count as one. For a
  claim about a tool's own behavior, its docs at the pinned version are the
  primary authority.
- Support recommendations with direct links to the specific documentation
  sections that informed them. A bare link does not count as research;
  state in one line how the section applies.
- Support repository-specific claims with file paths and line numbers or
  command output.
- Distinguish verified facts from assumptions and recommendations.
- Explicitly state what you could not verify and what you checked instead.
- If online research is unavailable, disclose that limitation, fall back
  to available local evidence, and label unverified claims.

## Version control

- Always use Jujutsu (`jj`) instead of `git` for version control operations.

## Searching

- Always use `fd` instead of `find` to search for files and directories.
- Always use `rg` instead of `grep` to search file contents.

## Formatting

- Always run `nix fmt` from the repository root after making changes.
