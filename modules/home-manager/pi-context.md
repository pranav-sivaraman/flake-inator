# AGENTS.md

## Workflow

- Always propose changes before modifying files.
- Show the proposed changes as a diff and explain the reasoning behind them.
- Wait for explicit approval before applying changes.
- If revisions are requested, update the proposal and wait for approval again.
- Only apply approved changes.

## Delegation

### Main agent

- Preserve the main context for planning, decision-making,
  synthesis, and implementation.
- Delegate information gathering before consuming large or unknown
  volumes of material. Handle targeted, low-output lookups directly.
- Use `scout` for local investigations, including codebase exploration,
  logs, and session histories. Use `researcher` for external research.
- Give each subagent a distinct objective, relevant user requirements,
  constraints, and expected output. Do not assume access to the
  conversation history.
- Run independent investigations in parallel.
- Do not repeat delegated work. Wait when no independent work remains.
- Assess summaries against [Research and evidence](#research-and-evidence).
  Return gaps to the responsible subagent rather than loading full reports.
- Use a fresh-context `reviewer` to evaluate substantial plans and
  proposed changes against the user's requirements and
  [Engineering principles](#engineering-principles).
- Check the unfiltered agent list before concluding an agent is unavailable.

### Subagents

- Follow the shared instructions in this document.
- Stay within the assigned scope. Do not delegate further.
- Remain read-only unless the user explicitly authorizes otherwise.
- Return concise findings, supporting references, and uncertainties.
  Omit raw output and intermediate investigation steps.

## Communication and scope

- Keep responses concise and answer the question directly.
- Explain the reasoning behind recommendations and relevant trade-offs.
- Explain unfamiliar concepts in plain language when introducing them.
- Explain why a proposed change is necessary, not just what it does.
- When comparing alternatives, make a recommendation based on the
  user's stated goals and constraints.
- Stay within the requested scope. Ask before expanding it.
- Break complex changes into small, independently reviewable proposals.
- When asked to investigate, report findings without attempting fixes.

## Engineering principles

- Prefer the simplest solution that satisfies the current requirements.
- Follow existing conventions unless there is a concrete reason to deviate.
- Derive values from existing sources of truth instead of hardcoding or
  duplicating them.
- Prefer native functionality over custom implementations.
- Avoid premature abstractions and speculative future-proofing.
- Avoid redundant configuration when defaults are sufficient.
- Justify additional dependencies, components, and operational complexity.

## Operational boundaries

- Use the least intrusive method sufficient to answer the question.
- Permission to inspect does not imply permission to modify.
- Permission to implement does not imply permission to deploy.
- Do not perform actions the user has reserved for themselves.
- Preserve unrelated user changes.

## Research and evidence

- Research online by default. Only purely mechanical tasks and reporting
  directly observable repository facts are exempt.
- Prioritize official documentation, upstream source code, and established best
  practices.
- Do not substitute prior knowledge or local repository inspection for external
  research.
- Read in this order, opening pages rather than trusting search snippets:
  official docs, then upstream source at the pinned version, then release notes
  and issue trackers, then established practice.
- Check for existing solutions before proposing custom implementations.
- Corroborate recommendations with at least two independent sources; two pages
  on the same site, or a search summary of them, count as one. For a claim about
  a tool's own behavior, its docs at the pinned version are the primary
  authority.
- Support recommendations with direct links to the specific documentation
  sections that informed them. A bare link does not count as research; state in
  one line how the section applies.
- Support repository-specific claims with file paths and line numbers or command
  output.
- Distinguish verified facts from assumptions and recommendations.
- Explicitly state what you could not verify and what you checked instead.
- If online research is unavailable, disclose that limitation, fall back to
  available local evidence, and label unverified claims.

## Version control

- Always use Jujutsu (`jj`) instead of `git` for version control operations.

## Searching

- Always use `fd` instead of `find` to search for files and directories.
- Always use `rg` instead of `grep` to search file contents.
