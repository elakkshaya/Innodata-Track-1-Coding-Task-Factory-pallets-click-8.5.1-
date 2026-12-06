# Technical explanation

## 1. Goal and scope
Track 1 asks for an **automated task factory**: a pipeline that reads one supplied repository at a verified commit and
keeps producing realistic *feature-development* tasks, each packaged for Harbor 0.25.x and proven valid.
Chosen repository: `pallets/click`, tag `8.5.1`, commit `cf19179e8e2fd54c601378cec9e0d21bb12b6fb1`
(the profile asserts that the tag resolves to this hash; the hash is written to `task.toml` as `metadata.base_commit`).
The baseline builds and its existing suite passes: 2,410 tests are stable across 3 runs; 24 pager tests fail in a slim
image (no `less`) and are excluded and recorded.

## 2. Architecture
```
profiles/click.toml ──► repo.py       clone, verify ref->hash, export clean baseline tree
                        runner.py     pytest with an outcome-recording plugin; 3x baseline -> stable pass_to_pass
                        analyze.py    AST API index (LLM context, fairness gate, upstream novelty gate)
 ideate.py  LiveGenerator (LLM: ideate -> draft -> repair)  |  ReplayGenerator (seeds/, same JSON schema)
                        ideate.plan   diversity planner (distinct subsystems, token-Jaccard de-duplication)
                        edits.py      search/replace edits -> patch via `git diff`; path policy
                        validate.py   12 gates            mutate.py   mutation testing
                        package.py    Harbor task folder  harbor_check.py   lint, schema load, nop/oracle emulation
                        report.py     evidence/REPORT.md  selftest.py       defective-task negative tests
```
Everything repo-specific (URL, commit, layout, image, pytest pin, editable/protected paths, subsystem taxonomy, gate
thresholds) is in `profiles/click.toml`. The code is generic over "git repo + pytest"; another repository needs a
new profile and, for non-Python repos, new templates and runner (see section 9).

**Draft schema** (shared by LLM output and seeds): `instruction_md`, `source_edits` (search/replace `{path, old, new}`
or whole-file `{path, content}`), `test_files` (new files only). The pipeline, never the model, turns edits into the
patch, so patches cannot be malformed.

## 3. Task variation strategy
- A **subsystem taxonomy** (parameter types, option semantics, help formatting, prompts, testing utilities, shell
  completion, utilities). The planner takes at most one candidate per subsystem first, then rejects near-duplicates
  (token Jaccard > 0.45). `evidence/diversity.json` holds the pairwise similarity matrix.
- Each task carries real **behavioural rules** (precedence, error text, edge cases, validation), not renaming.
- Delivered five: `IPAddress` type (conversion + messages), `requires`/`conflicts_with` (parse-time cross-option
  rules, value-source semantics), command `section=` headings (ordering/hiding rules in help rendering),
  `max_attempts` + `TooManyAttempts` (counting rules across conversion/confirmation), list-of-lines `CliRunner` input
  (new input contract, error propagation). They touch `types.py`, `core.py` (twice, different classes), `termui.py` +
  `exceptions.py`, `testing.py`.
- Realism check applied while choosing: an early candidate extended `CliRunner.isolated_filesystem`, which is
  **deprecated** in this release; it was dropped for a non-deprecated API.

## 4. Task package (Harbor 0.25)
`instruction.md` (the only file the solver sees; ends with a standard environment/rules footer), `task.toml`
(`[task]`, `[metadata]` incl. `base_commit`, `repository`, `license`, counts, mutation ratio; `[agent]`, `[verifier]`,
`[environment]`), `environment/Dockerfile` (python:3.12-slim, clone, pin to the 40-char hash and *verify* it, delete
upstream history so later commits cannot be looked up, re-init as a one-commit repo, install, keep a pristine copy in
`/opt/baseline`), `solution/{patch.diff,solve.sh}`, `tests/{test.sh,grade.py,grade_plugin.py,fail_to_pass.json,
pass_to_pass.json,files/...}`.

**Verifier contract** (`tests/test.sh` + `grade.py`): restore pristine existing tests from `/opt/baseline` (the agent
cannot edit them), add hidden feature tests, run the pristine baseline *in the same container* and run the agent's
repo, then reward = `0.0` if any regression test fails, else `|passed F2P| / |F2P|`. `pass_to_pass.json` is the 2,410
stable baseline ids; ids that also fail on the live pristine run in the evaluation container are excluded and
reported (`grading.json`), so environment differences cannot produce a false 0.0. No outcomes recorded means no
reward file (a null reward), as Harbor defines for environment crashes.

## 5. Validation gates (all in `validate.py`)
| gate | what it proves |
|---|---|
| `edits_apply` | edits apply exactly once; only `src/`, `docs/` editable; existing tests never modified; tests are new files |
| `python_compiles` | changed modules compile |
| `tests_fail_on_base` | >= 15 feature tests, **every one fails individually** on the baseline (no collection errors) -> nop = 0.0 |
| `tests_pass_with_solution` | every feature test passes with the reference patch -> oracle = 1.0 |
| `no_regressions` | all 2,410 stable baseline tests still pass with the solution (fails if the list is empty) |
| `deterministic` | identical outcomes over 3 runs |
| `instruction_specifies_api` | AST diff of the solution: every new public class/function/method/parameter/export is named in `instruction.md` (fairness) |
| `no_solution_leak` | no >= 40-char solution line appears verbatim in the instruction |
| `novel_vs_upstream` | the new API does not exist on upstream default branch (commit recorded in evidence) |
| `tests_offline` | no network/credential use in the tests |
| `mutation_kill_ratio` | up to 60 deliberate bugs injected only into lines the solution adds (compare flips, and/or, if-negation, removed raise/call/assign, constants, returns); tests must kill >= 60% |
| `spec_coverage` (advisory) | the vocabulary of asserted messages is covered by the instruction |

`python -m taskfactory selftest` feeds six defective drafts through the gates (always-passing tests, missing solution,
hidden regression, underspecified instruction, weak tests, edits to existing tests); each is rejected by the intended
gate (`evidence/failure_cases.json`).

## 6. Results
See `evidence/REPORT.md` (regenerated by every run). 5/5 tasks pass 12/12 gates; mutation kill ratios 0.68-0.85;
emulated Harbor verifier nop = 0.0 and oracle = 1.0 for all five; Harbor 0.25.0 loads each `task.toml`;
`harbor lint` has no findings except the waiver below.

## 7. Models, tools and reused components (declaration)
- **Claude (Anthropic, Claude Sonnet 5.5) used interactively** to author the five seed tasks (reference solutions,
  hidden tests, instructions) and to write this pipeline, in a chat session with a code sandbox. Those seeds are
  what `--replay` serves, in the same schema the live stage emits. *Edit this section to add any other tools or
  models your team uses.*
- Live mode (`LiveGenerator`) calls the Anthropic Messages API (`ANTHROPIC_API_KEY`, `TF_MODEL`, default
  `claude-sonnet-5-5`); prompts are in `prompts/`.
- Reused: `harbor==0.25.0` (schema models, `harbor lint`, official runs), `pytest==9.0.2`, `git`, Python stdlib
  (`ast`, `difflib`, `subprocess`). The pipeline has **no third-party runtime dependency**.

## 8. Manual interventions and honest limitations
Manual work, documented as the guide requires:
1. Seed tasks were authored interactively, not generated by the live loop. The deterministic stages (baseline, gates,
   mutation, packaging, emulation) are fully automatic and re-run by `--replay`; **the live LLM path has only been
   unit-tested with a fake client, never against the real API.** Run it once with your key before submitting.
2. The gates found genuine defects in the first versions of two test suites (tests that also pass on the unmodified
   repo, e.g. `TypeError`-for-unknown-keyword). The tests were corrected by anchoring them to the new feature;
   the gate was not relaxed.
3. The native validation venv registers Click's distribution metadata (a test calls `importlib.metadata.version`);
   Docker pip-installs the package so this is native-only.

Limitations:
- **Docker was unavailable while authoring**: the Dockerfile build and official `harbor run -a nop|oracle` were not
  executed. `test.sh`, `solve.sh`, the grader and the patch were executed for real in an emulation (same scripts,
  path overrides). Run `scripts/verify_docker.sh` and keep its output as official evidence.
- `harbor lint` rule `shared-verifier` is **waived on purpose**: the verifier runs in the agent's container so it sees
  the agent's edits. A `separate` verifier would need an artifact hand-over of the diff. Threat model: a root agent
  could tamper with `/opt/baseline` or the interpreter; the verifier mitigates test editing and flaky/env-specific
  regressions but is not a sandbox against a hostile agent.
- Mutation kill ratio is below 1.0: some survivors are equivalent mutants; all survivors are listed per task in
  `evidence/<task>/validation.json` for review.
- The Dockerfile clones from GitHub at build time (network needed); zod/jsoncpp are not implemented.

## 9. Extending to zod / jsoncpp
Add `profiles/<repo>.toml`; supply templates for that language (Dockerfile with Node/pnpm or CMake, a verifier that
runs `vitest`/`ctest` and emits per-test outcomes in the same JSON shape, and an AST indexer for TS/C++ in
`analyze.py`). Gates, planner, packaging, mutation driver and report are language-agnostic except the indexer and
the mutation operators (Python `ast` today).
