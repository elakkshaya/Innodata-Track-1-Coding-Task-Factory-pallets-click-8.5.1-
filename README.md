# Innodata Track 1: Coding Task Factory (pallets/click @ 8.5.1)

A **pipeline** (not a hand-made task set) that reads a repository at a verified commit and produces
**validated Harbor 0.25 feature-development tasks**, with automatic proof that every task is fair and solvable.

| | |
|---|---|
| Repository | `pallets/click`, release tag `8.5.1` |
| Base commit (`base_commit` in every `task.toml`) | `cf19179e8e2fd54c601378cec9e0d21bb12b6fb1` |
| Output | 5 feature tasks in `tasks/`, each in a different Click subsystem |
| Evidence | `evidence/REPORT.md`, per-task `evidence/<task>/*.json`, `evidence/failure_cases.json` |
| Write-up | [`TECHNICAL.md`](TECHNICAL.md) |

## The five tasks

| task | subsystem | what the solver must build | hidden tests | mutants killed |
|---|---|---|---:|---:|
| `ip-address-type` | parameter types | `click.IPAddress` param type (IPv4/IPv6, CIDR networks, strict mode, exact messages) | 57 | 83% |
| `option-relations` | option semantics | `requires=` / `conflicts_with=` between options, enforced after parsing | 42 | 75% |
| `command-sections` | help formatting | `section=` headings for subcommands in group help | 30 | 85% |
| `prompt-max-attempts` | interactive prompts | `max_attempts` for `prompt`/`confirm` + new `TooManyAttempts` exception | 47 | 74% |
| `runner-input-lines` | testing utilities | `CliRunner.invoke(input=[...])` as a list of lines | 33 | 68% |

All five are *new behaviour* (no bug fixes), are not present in upstream `main`, and differ in behaviour, rules and
touched code, not in wording.

## Quick start

```bash
pip install "harbor==0.25.*"                 # only needed for lint and the official runs
python -m taskfactory generate --replay      # regenerate + re-validate all 5 tasks (no API key needed, ~4 min)
python -m taskfactory selftest               # prove the gates reject 6 kinds of defective task
python -m pytest tests -q                    # unit tests of the factory itself (23)
```

Needs: Python >= 3.11, `git`, network access to github.com/pypi.org on first run. Docker is **not** needed for the
pipeline; it is needed only for the official Harbor runs:

```bash
docker info && ./scripts/verify_docker.sh    # official `harbor run -a nop` / `-a oracle` for every task
python -m taskfactory generate --replay --docker   # same, as part of the pipeline run
```

Live generation with an LLM (the pipeline's real "factory" mode):

```bash
export ANTHROPIC_API_KEY=...                 # optionally TF_MODEL=<model id>
python -m taskfactory generate -n 5          # ideate -> draft -> validate -> auto-repair -> package
```

Or run everything in a standard container: `docker build -t task-factory . && docker run --rm task-factory`.

## What the pipeline does

```
profile (repo, commit)  ->  baseline run x3 (stable pass_to_pass)  ->  ideate  ->  diversity plan
   ->  draft (instruction + solution edits + feature tests)  ->  12 validation gates  ->  repair loop (live mode)
   ->  Harbor package  ->  harbor lint + schema load  ->  nop/oracle emulation  ->  evidence + report
```

The 12 gates (details in TECHNICAL.md): edits apply and never touch existing tests, python compiles, every feature
test **fails** on the baseline, every feature test **passes** with the solution, no regression among 2,410 existing
tests, determinism over 3 runs, the instruction names every new public identifier, the instruction doesn't leak the
solution, the feature isn't already upstream, tests are offline, **mutation testing** of the solution, spec coverage.

## Layout

```
taskfactory/      the pipeline (stdlib only)        prompts/   LLM prompts (ideate / draft / repair)
profiles/click.toml  everything repo-specific       seeds/     replay candidates (same JSON schema as LLM output)
tasks/            generated Harbor task packages    evidence/  validation logs, report, failure cases
tests/            factory unit tests                tools/     seed authoring helper     scripts/  docker verification
```

Each task folder: `instruction.md` (all the solver sees), `task.toml`, `environment/Dockerfile`, `solution/`
(`patch.diff` + `solve.sh`), `tests/` (`test.sh`, `fail_to_pass.json`, `pass_to_pass.json`, grader, hidden feature tests).

## Honest status

Verified here: all 12 gates for all 5 tasks; Harbor 0.25.0 loads every `task.toml`; `harbor lint` clean apart from one
documented waiver; the generated `test.sh`/`solve.sh`/grader emulated end to end (nop = 0.0, oracle = 1.0).
**Not verified here:** the real Docker image build and the official `harbor run` (no Docker in the authoring
sandbox), and the live-LLM path against the real API (unit-tested with a fake client). See TECHNICAL.md.
