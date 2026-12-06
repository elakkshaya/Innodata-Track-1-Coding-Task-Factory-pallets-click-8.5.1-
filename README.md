# Innodata Track 1: Coding Task Factory (pallets/click 8.5.1)

A pipeline that reads a real open-source repository at a verified commit and automatically produces **validated Harbor 0.25 feature-development tasks**, with automatic proof that every task is fair and solvable.

| | |
|---|---|
| Repository | [`pallets/click`](https://github.com/pallets/click), tag `8.5.1` |
| Base commit | `cf19179e8e2fd54c601378cec9e0d21bb12b6fb1` |
| Output | 5 feature tasks in `tasks/`, each in a different Click subsystem |
| Evidence | `evidence/` (validation logs, report, failure cases, Harbor runs) |
| Write-up | [`TECHNICAL.md`](TECHNICAL.md) |
| Demo video | _add link here_ |

## Why this exists

AI coding assistants are trained and measured on programming tasks. Writing each task by hand is slow, and a badly made task can mislead an evaluation. This project replaces hand-writing with a factory: it reads a repository, invents new-feature exercises, writes the request, the reference solution and the hidden tests, then proves with automatic checks that each task is valid.

A task is a small exam question for an AI: *"Here is a software project. Add this new feature."* The AI sees only the written instruction. Hidden tests then check whether it did the job.

## The five tasks

| Task | Subsystem | What the solver must build | Hidden tests | Mutants killed |
|---|---|---|---:|---:|
| `ip-address-type` | parameter types | `click.IPAddress` type (IPv4/IPv6, CIDR networks, strict mode, exact messages) | 57 | 83% |
| `option-relations` | option semantics | `requires=` and `conflicts_with=` between options, enforced after parsing | 42 | 75% |
| `command-sections` | help formatting | `section=` headings for subcommands in group help | 30 | 85% |
| `prompt-max-attempts` | interactive prompts | `max_attempts` for `prompt` and `confirm`, plus a `TooManyAttempts` exception | 47 | 74% |
| `runner-input-lines` | testing utilities | `CliRunner.invoke(input=[...])` accepting a list of lines | 33 | 68% |

All five are new behaviour (no bug fixes), are not present in upstream `main`, and differ in behaviour, rules and touched code, not just wording.

## Results

- All 5 tasks pass all 12 validation gates.
- **Official Harbor 0.25.0 runs on Docker:** the `nop` agent scores **0.0** and the `oracle` agent scores **1.0** on every task.
- Mutation testing kills 68 to 85% of deliberately broken solutions (threshold: 60%).
- A self-test feeds in 6 deliberately bad tasks, and each one is rejected by the expected gate.

## Quick start

Requirements: Python 3.11 or newer, `git`, and network access to github.com and pypi.org on the first run. Docker is needed only for the official Harbor runs.

```bash
python -m venv .venv && source .venv/bin/activate
pip install "harbor==0.25.*" pytest

python -m taskfactory generate --replay   # regenerate and re-validate all 5 tasks (no API key, about 4 min)
python -m taskfactory selftest            # prove the gates reject 6 kinds of defective task
python -m pytest tests -q                 # unit tests of the factory itself
```

### Official nop and oracle runs (needs Docker)

```bash
docker info
./scripts/verify_docker.sh
```

For each task this runs `harbor run -a nop` and `harbor run -a oracle` and prints every `reward.txt`. Logs are written to `evidence/harbor-runs/`. Expect `0.0` for each nop and `1.0` for each oracle. The same checks can run as part of the pipeline with `python -m taskfactory generate --replay --docker`.

### Run everything in a container

```bash
docker build -t task-factory .
docker run --rm -v "$PWD/out:/work/tasks" -v "$PWD/evidence:/work/evidence" task-factory
```

### Live generation with an LLM

```bash
export ANTHROPIC_API_KEY=...        # optionally TF_MODEL=<model id>
python -m taskfactory generate -n 5 # ideate, draft, validate, auto-repair, package
```

## How it works

```
profile (repo, commit) -> baseline run x3 (stable pass_to_pass) -> ideate -> diversity plan
  -> draft (instruction + solution edits + feature tests) -> 12 validation gates -> repair loop (live mode)
  -> Harbor package -> harbor lint + schema load -> nop/oracle runs -> evidence + report
```

1. **Baseline.** Runs Click's existing tests three times and keeps the 2,410 that pass every time. These must never break.
2. **Ideate and plan.** Proposes feature ideas, picks ones from different subsystems and drops near-duplicates.
3. **Draft.** Writes the instruction, a reference solution and hidden tests for each idea.
4. **Validate.** Twelve gates decide whether the task is kept.
5. **Package.** Builds the Harbor folder: instruction, tests, solution, Dockerfile and `task.toml`.
6. **Prove.** Runs the nop and oracle checks.

### The 12 gates

| Group | Gate |
|---|---|
| Correct | Edits apply and never touch existing tests |
| | Changed Python code compiles |
| | Every feature test **fails** on the baseline |
| | Every feature test **passes** with the reference solution |
| | No regression among the 2,410 existing tests |
| | Identical results over 3 runs (no flaky tests) |
| Fair | The instruction names every new public identifier the tests use |
| | The instruction does not leak the solution |
| | The wording covers the error messages the tests check |
| | Tests need no network access |
| Hard to fool | Mutation testing: tests must catch deliberately broken versions of the solution |
| | The feature does not already exist in upstream Click |

Tests that fail only for environment reasons are excluded automatically, so grading cannot produce false zeros. Details are in [`TECHNICAL.md`](TECHNICAL.md).

## Repository layout

```
taskfactory/        the pipeline (Python standard library only)
profiles/click.toml everything repository-specific
prompts/            LLM prompts (ideate, draft, repair)
seeds/              replay candidates (same JSON schema as LLM output)
tasks/              generated Harbor task packages
evidence/           validation logs, report, failure cases, Harbor runs
tests/              unit tests of the factory
scripts/            Docker verification script
```

Each task folder contains `instruction.md` (all the solver sees), `task.toml`, `environment/Dockerfile`, `solution/` (`patch.diff` and `solve.sh`), and `tests/` (`test.sh`, `fail_to_pass.json`, `pass_to_pass.json`, the grader and the hidden feature tests).

## Status and limitations

**Verified:** all 12 gates for all 5 tasks; Harbor 0.25.0 loads every `task.toml`; `harbor lint` is clean apart from one documented waiver; official `harbor run` with `nop` = 0.0 and `oracle` = 1.0 on Docker for all 5 tasks.

**Not verified:** the live LLM path against the real API. It is unit-tested with a fake client only. The five submitted tasks were produced in replay mode from seeds authored with Claude in an interactive session (see `evidence/run.json`).

## License

Add your license here. Task environments pull `pallets/click`, which is BSD-3-Clause.
