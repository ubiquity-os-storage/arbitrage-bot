# CI optimization for ubiquity/arbitrage-bot

## Checklist

- [x] Read repository documentation and all workflows and inventory current behavior.
- [x] Implement PR change detection, event routing, and job gating.
- [x] Apply dependency caches, checkout settings, concurrency, and job timeouts.
- [ ] Validate workflows and local commands, and document the savings and owner actions.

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
