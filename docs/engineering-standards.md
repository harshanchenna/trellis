# Engineering standards

These are the lab's rules for its code repos (Python first). Implementation work follows them when it writes code, and a reviewer can check a diff against them. Each rule is written so a reviewer can say yes or no. A repo's own `AGENTS.md` wins where it differs from these rules, and it gives its reason when it sets one aside. They draw on the Python PEPs, the pytest, Hypothesis, import-linter and ruff docs, and well-known practitioner work (Fowler, Feathers, Percival and Gregory's *Cosmic Python*, matklad's ARCHITECTURE.md post).

The goal is software that is high-quality, maintainable, testable, and extendable. Rules that a tool can check (lint, import contracts, CI) beat prose rules, because agents drift from prose. When a rule here can be enforced mechanically in a repo, that repo should do it.

## Docs: README and AGENTS.md stay current

The README is the human map of the repo: what it is, how it works, how it's organized, where things are, and how to run and test it. AGENTS.md is the agents' version: commands, conventions, boundaries and gotchas an agent can't work out from the code. They're kept up to date as part of the work, not afterwards.

1. **Same PR.** A PR that adds, removes, moves or renames a top-level package or folder, changes how the system works (a component, a data flow, a boundary), or changes a build, test, run or deploy command updates the README, AGENTS.md, or both, in the same PR. If neither needs a change, the PR body says so in a line, with the reason.
2. **The README is the living design.** It has a short bird's-eye view, a layout map (each top-level package: what it does, in one line), the main flows, the invariants and boundaries ("strategies never import a broker"), and how to run and test. It names files and types but doesn't link line numbers. Only slow-changing facts go in it.
3. **AGENTS.md stays short.** Each line passes the test "would removing this cause an agent to make a mistake?" No file-by-file tours, nothing the code already says, no tutorials. Growth cites the mistake it prevents.
4. **One owner per fact.** A fact lives in one of the two files, and the other links to it.
5. **A rule that must always hold** becomes a lint rule, a test or a CI check, not only a line in AGENTS.md.
6. **An agent-locked AGENTS.md** (one its repo marks as the owner's to merge) still gets its update in the PR. The PR just follows that repo's merge rule.

## Layout

7. **Group by feature or domain, not by class.** Several related classes in one module is normal Python. One class per file is not a goal, and splitting a module only to reach it is a finding.
8. **No dumping grounds.** No `utils.py`, `helpers.py` or `common/`. Name each module for what it does.
9. **A folder earns its place.** A new package needs at least 3 modules that share a concept, or it is a plugin family (one adapter per broker). A one-module package is a finding.
10. **Stay shallow.** At most 3 package levels below the root.
11. **Size.** Over 600 lines, the reviewer asks whether the module has a seam to split along. Over 1000 lines, it's a finding. Going the other way, a module that holds a single small function or constant used from one place is a prompt to fold it into that place. Protocols, adapters, `__init__.py` and config modules are exempt.
12. **No import cycles.** Fix one by extracting the shared piece or by inverting the dependency through a Protocol. Never hide a cycle with a function-local import. Imports under `if TYPE_CHECKING:` and lazy imports of an optional dependency are fine.

## Interfaces and extension

13. **Ports and adapters.** Every external system (broker, market data, storage, network) sits behind a small `typing.Protocol` defined in the core. A clock can be a plain callable (`Callable[[], datetime]`). Its adapters live outside the core, and the core never imports them.
14. **One composition root.** Dependencies are wired in one place (`bootstrap` or `main`) by plain constructor injection, and that's also where the strategy, broker and data registries are built. No module-level singletons or global state.
15. **No hidden inputs in the core.** No `datetime.now()`, env reads, network calls or global random state. Time comes from an injected clock, and randomness from a seeded generator passed in.
16. **Extending touches only the new piece.** Adding a strategy, broker or data source means a new file plus one registry line in the composition root, or one config line. A PR that edits the core to add one is a finding, unless the PR is changing the port itself.
17. **Contract tests.** Each port has one shared test suite that every adapter runs, including the in-memory fake.

## Testing

18. **Test the money math hardest.** Accounting, sizing, risk limits and the order state machine get fast unit tests, plus property tests (Hypothesis) for their invariants: value conserved across a fill net of fees, flat after a round trip, weights summing to the stated gross, the sizing cap never exceeded, and P&L unchanged when an order is split into partial fills, each within a stated tolerance.
19. **Fakes over mocks.** Broker and data edges use an in-memory fake that implements the port. The unit under test is never mocked. Patching a private method is a finding.
20. **Assertions check values.** A test whose only assertion is `is not None`, a truthiness check or `mock.called` is a finding. Floats get stated tolerances.
21. **Bug fixes come with a red test.** The regression test fails on the code before the fix. The PR shows it or explains why.
22. **No look-ahead,** checked in three places:
    - Strategy and signal code keeps a truncation-invariance test green: decisions at time t are the same on data up to t as on the full data.
    - The backtest engine fills an order no earlier than the bar after its signal.
    - Data joins are as-of the simulated time: no row is used before its `available_at` (or publication) time.
23. **Golden backtests.** A small committed dataset runs through the whole engine and is compared with a stored result. A golden file changes only in a PR that says why and shows the metrics diff. A refactor PR never changes one.
24. **Determinism.** Two runs on the same inputs give the same output. One seeded entry point, an injected clock, and sorted iteration where order matters.
25. **Coverage is a floor, not a proof.** Branch coverage of the core (the money-math modules the repo's README names) may not drop below `main`'s in a PR. A rise in coverage on its own isn't evidence that the tests are good.

## Review of the test diff

26. **Read the test diff first.** Any change to an existing assertion, expected value, tolerance, golden file, skip or xfail marker needs a reason in the PR body. Weakening a test to make it pass is a finding.
27. **No silent fallbacks.** A swallowed exception, `fillna(0)`, a forward-fill across a gap, or a retry that hides a broker error is a finding unless the PR says why it's safe.
28. **Suppressions carry a debt id.** A new `noqa`, `type: ignore` or `skip` carries the id of its item in the debt register (rule 29), for example `# noqa: E501  DEBT-12`.

## Tech debt

29. **A debt register.** Each repo keeps its debt in one place (`docs/debt.md`, or an issue label). Each item has an id, where it is, what it costs to leave it, the trigger to fix it, and a date.
30. **TODOs carry an id.** Each TODO has the form `TODO(DEBT-<n>): …`. A bare TODO is a finding.
31. **The rule of three.** A second copy of some logic is tolerated. The third is extracted. Before writing a helper, search for an existing one.
32. **Refactor safely.** Pin the current behavior with characterization tests (the golden suite for a backtester) before changing structure. Keep refactor-only PRs separate from behavior changes. To replace a subsystem, run old and new side by side and compare their outputs, then retire the old one.
33. **Hotspots first.** When choosing what to refactor, start with files that change often and are complex: rank them by their change count in `git log` over the last 90 days, times their size or cyclomatic complexity.

## From an approved design to merged work

These apply when an approved design or blueprint is too big for one PR. Work that fits in one PR skips them.

34. **Break it into issues with their dependencies.** Each issue is one PR that can be reviewed and merged on its own and has its own check. Its "Depends on" line (the `/spec --impl` template has one) names every issue that must merge first, or says none. A cycle means two issues are really one.
35. **Build in waves.** A wave is every open issue whose dependencies have all merged. Its issues run in parallel, each in its own worktree. Two that edit the same file go in different waves, or one agent does both in turn.
36. **Close a wave before starting the next.** Every PR in the wave is reviewed, fixed and merged under the repo's merge rules, and the main branch's tests pass with the whole wave in. The next wave branches from that. An issue that is stuck holds back only the issues that depend on it: move it to a later wave and say so.
37. **Keep going to the last wave.** Finishing a wave is not a reason to stop and ask. Redraw the dependencies if the wave changed them, then start the next one. Stop only for a decision that belongs to the repo's owner (the repo's `AGENTS.md` lists the ones it reserves) or a change beyond the approved design, and only on the issues it affects.
