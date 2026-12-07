# CI optimization for ubiquity/arbitrage-bot

## Checklist

- [x] Read repository documentation and all workflows and inventory current behavior.
- [x] Implement PR change detection, event routing, and job gating.
- [x] Apply dependency caches, checkout settings, concurrency, and job timeouts.
- [x] Validate workflows and local commands, and document the savings and owner actions.

## Baseline inventory

These are estimated Linux runner minutes per job attempt. The unauthenticated Actions API request returned HTTP 403 with a rate limit message, so the ranges are based on checkout, install, and job steps. A range describes an expected successful run unless the row specifies otherwise. All jobs had the default Actions timeout and none used a matrix.

| Workflow | Original triggers | Job or check | Runner | Verification or output | Estimated minutes |
| --- | --- | --- | --- | --- | --- |
| Build | All pushes, pull requests, manual | `build` | Ubuntu 22.04 | Install dependencies, bundle the static app with esbuild, and upload `static` for Cloudflare. | 1–3 |
| Conventional Commits | All pushes | `Conventional Commits` | Ubuntu latest | The upstream action clones and installs its toolchain, then checks the latest commit message with its conventional commit validator. | 0.5–2 |
| Spell Check | All pushes | `Check for spelling errors` | Ubuntu latest | Install cspell and check repository text with `yarn format:cspell`. | 1–3 |
| Run Cypress testing suite | Manual, after any completed Build | `cypress-run` | Ubuntu latest | Install dependencies, build and serve the app, run browser tests, and upload diagnostic artifacts on failure. The checkout uses the default-branch ref for the chained event. | 2–5 |
| Deploy to Cloudflare Pages | After any completed Build | `Automatic Cloudflare Deploy` | Ubuntu 22.04 | On successful builds, publish the `static` artifact with the triggering branch and SHA. Other conclusions still allocate a runner for the job. | 1–3 for deployment, under 1 otherwise |
| Run Jest testing suite | Pull requests, manual | `testing` | Ubuntu latest | Install dependencies, run Jest with coverage, and append its Markdown report to the Actions summary. | 1–3 |
| Knip | Pull requests | `run-knip` | Ubuntu latest | Install dependencies, check unused code and dependencies, and upload a JSON report and PR number on failure. | 1–3 |
| Knip-reporter | After any completed Knip run | `knip-reporter` | Ubuntu latest | On a non-success conclusion, download and publish Knip results on the PR. | 0.5–1 on a reportable failure |
| release-please | Push to `main`, manual | `release-please` | Ubuntu latest | Maintain release PRs, tags, and releases for `main` using simple release semantics. | 0.5–1 |

The README documents the Yarn entry points for Jest and Cypress. The repository had no `AGENTS.md`, local composite actions, or separate CI documentation. The dependency manifest, runner configs, and build and test entry points define the affected areas.

## Event routing and job costs

Each of Build, Spell Check, Cypress, Jest, and Knip has one `changes` job. It runs on `ubuntu-latest`, checks out the repository, and executes the shared Git diff action. It requires no package install. Budget one GitHub runner minute per detector for the savings estimate.

| Workflow | Resulting triggers and job behavior | Estimated minutes per job that starts |
| --- | --- | --- |
| Build | PRs, pushes to `development` and tags, and manual dispatch. `build` runs when the static bundle or artifact could change. | `changes` 1, `build` 1–2 |
| Conventional Commits | PRs and pushes to `development` and tags. The check always evaluates the latest PR head or last pushed commit because a commit message can change independently of its files. | 1 |
| Spell Check | PRs and pushes to `development` and tags. `Check for spelling errors` runs the existing `yarn format:cspell` command against its full scope when relevant. | `changes` 1, spelling 1–2 |
| Run Cypress testing suite | PRs, pushes to `development` and tags, and manual dispatch. Manual Build completion also still runs Cypress. Other Build completions launch zero Cypress jobs. Browser tests check out the triggering SHA. | `changes` 1, `cypress-run` 2–4 |
| Deploy to Cloudflare Pages | Build completion. The job starts for a successful Build workflow and invokes the existing deployment action only when the upstream `build` job succeeded. It forwards the same artifact name, output directory, branch, SHA, and run ID. | 1 for the guard alone, 1–3 with deploy |
| Run Jest testing suite | PRs, pushes to `development`, and manual dispatch. Relevant changes run the full suite with coverage. | `changes` 1, `testing` 1–2 |
| Knip | PRs. Relevant changes run the same Knip configuration in a single scan. A failing scan logs and uploads its JSON findings for the reporter. | `changes` 1, `run-knip` 1–2 |
| Knip-reporter | Failed Knip workflows. The existing reporter consumes the same artifact name, report, and PR-number file. | 1 |
| release-please | Pushes to `main` and manual dispatch. The release target and type are unchanged. | 1 |

Automatic feature-branch verification and preview builds now start with the PR. A branch without a PR can still be built and deployed through the existing **Build** manual dispatch. PR and branch CI cancels superseded work in the same workflow and event group. Deploy and release groups allow in-progress runs to finish. GitHub's standard concurrency groups can supersede a pending run before it starts.

Build, Jest, Knip, and spelling restore the Yarn cache keyed by the lockfile and still perform a frozen install. They install the Cypress JavaScript package without downloading the browser binary. Cypress uses the pinned v6 action's lockfile-keyed dependency and browser caches and runs the browser tests on every applicable change. Build regenerates its artifact on every applicable change. Existing job runner images stay in use, and jobs have 3–15 minute timeouts. Conventional Commits uses Python on the runner with the previous action's commit types, exceptions, and latest-commit scope. Its PR check reads the exact head commit from Git.

## Change detection

PRs use the merge base of the event's base and head SHAs. Default-branch pushes compare the event's before and after SHAs. The diff includes deleted paths and both sides of renames. New branches, missing history, tags, and manual runs select full verification for their triggered workflows. Shared inputs such as workflow files, local actions and scripts, Node and Yarn configuration, lockfiles, and the TypeScript config select every check. Unfamiliar paths also select every check.

The current dependency boundaries are the build and static application, Jest and its fixtures, Cypress and its fixtures, and each tool's own config. Jest and Cypress test-only changes also run Knip because it analyzes project dependencies and their usage. Spelling skips paths excluded by the current CSpell config or command, including JSON/CSS/log files in the test areas and the root README. If a future change expands an entry point or CSpell's input, update the corresponding path rules along with it.

Jest runs the full one-suite test set when relevant, including on `development` pushes. The affected selection probe `NODE_ENV=test yarn test --findRelatedTests static/main.ts --listTests --runInBand` listed zero tests, although `tests/main.test.ts` directly imports that module. The current Jest roots make affected selection unsafe. Cypress has one browser spec with shared support/configuration and serves the built application, so every relevant Cypress change runs the complete browser suite.

### Example pull requests

All five `changes` jobs and `Conventional Commits` run in each example. The table shows the existing expensive PR jobs. For a skipped Build, the deployment guard can run briefly and skip Cloudflare publication. Knip-reporter only starts after a failed Knip workflow.

| Changed files | `build` | `cypress-run` | `testing` | `run-knip` | `Check for spelling errors` |
| --- | --- | --- | --- | --- | --- |
| Docs only, `README.md` | Skip | Skip | Skip | Skip | Skip |
| One source area, `tests/main.test.ts` | Skip | Skip | Run | Run | Run |
| Workflow file, `.github/workflows/jest-testing.yml` | Run | Run | Run | Run | Run |
| Nested docs, `docs/usage.md` | Skip | Skip | Skip | Skip | Run |
| Cypress fixture, `cypress/fixtures/example.json` | Skip | Run | Skip | Run | Skip |

## Validation

- `actionlint -verbose` from the official v1.7.12 Linux release exited 0 and reported `Found 0 errors in 9 files`. PyYAML parsed all nine workflows and the local composite action. ShellCheck passed for the detector, and Pyflakes passed for the commit validator.
- Temporary Git fixtures confirmed all table rows and exercised a lockfile, a divergent PR base, a rename, a deletion, a filename containing a newline, an empty diff, a default-branch push, a new branch, missing history, a tag, and manual dispatch. Synthetic PR and push events exercised valid and invalid commit messages, a merge message, and an empty tag payload.
- An isolated depth-one checkout with Node 20.10.0 and Yarn 1.22.22 passed `CYPRESS_INSTALL_BINARY=0 NODE_ENV=test yarn install --frozen-lockfile --non-interactive` without creating a browser cache. `yarn build` passed. `NODE_ENV=test yarn test` passed one suite and one test and generated the coverage dashboard. `yarn format:cspell` checked 12 files with zero issues, and a nested Markdown fixture was included in a subsequent run.
- `yarn --silent knip --reporter json` returned clean JSON on the checkout. An unused dependency fixture caused exit 1 and valid JSON containing the finding. `yarn cy:run` against the local build server passed one Electron spec and one test.
- The deploy guard distinguished successful and skipped Build jobs with a stubbed API. A missing result or failed API request failed the guard. Hosted check reporting, cache restoration, and Cloudflare publication were not exercised locally.

## Estimated savings and owner actions

**About 8–9 Linux runner minutes per typical same-repository PR update and about 160 minutes per month.** The estimate budgets at least one minute per runner job and uses the timing ranges above because the Actions API was rate-limited. A successful update that previously fired both push and PR runs is modeled at 21 minutes. With warm caches, the model gives about 14 minutes for an app-code update, 10 for a Jest-only source update, and 7 for a README-only update. That saves 7, 11, and 14 minutes respectively, including the detector and deployment guard overhead. For 20 updates and 20 corresponding default-branch merges per month, with a 70% app, 20% Jest-only, and 10% README mix, this models 170 minutes saved on PRs and about 12 minutes of added net merge overhead, including the new default-branch Jest coverage. Actual savings depend on cache hits, PR mix, and how often feature pushes previously duplicated PR runs.

**Owner actions.** Existing check names are unchanged, so the change requires no branch-protection renames, secret updates, or settings changes. Use **Build** manual dispatch for a preview from a branch with no PR.
