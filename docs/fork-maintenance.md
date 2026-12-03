# Leantime MCP fork maintenance

[razvan0birsan/leantime-mcp](https://github.com/razvan0birsan/leantime-mcp) is a personal fork of [4lador/leantime-mcp](https://github.com/4lador/leantime-mcp) for independently tested application changes and upstream contributions. The project keeps the upstream MIT license, CLI and standalone setup. Infrastructure and deployment have a separate repository and release lifecycle. See [CONTRIBUTING.md](../CONTRIBUTING.md) for upstream development and publishing conventions.

## Branches and upstream contributions

| Ref | Purpose |
|---|---|
| `main` | Exact upstream mirror, advanced only by fast-forward |
| `uat` | Reviewed, integrated fork work |
| `feature/*` | Changes proposed to `uat` by pull request |
| `fork/vX.Y.Z-fork.N` | Immutable tag for a verified fork application release |

Set up the two remotes with `origin` pointing to the fork and `upstream` to `https://github.com/4lador/leantime-mcp.git`. To advance the mirror, compare the tips and use the maintainer's update bypass on the single reviewed push.

```bash
git fetch --no-tags origin
git fetch --no-tags upstream
git merge-base --is-ancestor origin/main upstream/main &&
  git push --no-follow-tags origin refs/remotes/upstream/main:refs/heads/main
```

If the ancestry check fails, investigate the divergence before updating any refs. Fetch the mirror with `--no-tags` and push only the branch ref. Keep upstream tags out of the fork.

To integrate upstream, start `feature/upstream-sync-<short-sha>` from `origin/uat`, merge `origin/main`, and open a PR to `uat`. Review both sides of any conflicts. Preserve the upstream API and compatible fork changes, particularly CI and publishing guards. Run the required checks and merge the sync PR with **Create a merge commit** so upstream ancestry remains available for source provenance. Ordinary feature PRs may be squashed. Use a focused PR for dependency updates with both manifest and lockfile diffs, advisories and license changes reviewed, and supported Rust and Leantime checks rerun.

For a contribution to upstream, start a fresh branch at current `upstream/main`, cherry-pick or rework the relevant application commits, and run upstream's checks. Complete internal functional validation and obtain explicit operator approval before submitting any upstream issue or PR. Submit approved code contributions from the personal fork to `4lador/leantime-mcp:main` with the behavior change and its tests. Keep fork governance, release and environment files out of the contribution.

## Development and CI

Install Rust with rustup. The package declares Rust 1.88 as its minimum and CI checks all Linux targets at 1.88.0. Normal builds use Rust 1.100.1, the stable version selected at the baseline. Commit `Cargo.lock` with intentional dependency changes. Cargo uses crates.io with Rustls for the HTTP client. Python 3 runs the stdio smoke check.

```bash
rustup toolchain install 1.100.1 --profile minimal --component rustfmt,clippy
cargo +1.100.1 fmt --all --check
cargo +1.100.1 clippy --locked --all-targets -- -D warnings
cargo +1.100.1 test --locked
cargo +1.100.1 build --release --locked
python3 scripts/mcp-smoke.py target/release/leantmcp
rustup toolchain install 1.88.0 --profile minimal
cargo +1.88.0 check --locked --all-targets
cargo deny --locked --all-features check
```

Fork CI runs on PRs to `uat`, pushes to `uat`, and manual dispatch. The fork workflow also accepts `main` to preserve the upstream trigger convention. A push to the clean `main` mirror uses the workflow in the mirrored revision. Linux and Windows are mandatory integration platforms. The separate **macOS advisory CI** workflow retains the upstream native build, Clippy, tests, keyring, URL and MCP smoke checks. Its result is visible but is not a dependency of Required CI; runner provisioning or cancellation cannot block UAT integration. Investigate actual macOS test failures before claiming cross-platform compatibility. Native macOS validation is mandatory on both architectures for release candidates. Ordinary tests cover mocked HTTP behavior, read-only profiles, permission and traversal checks, destructive-mode gating, idempotency regressions and stdio progress. The two live integration tests opt in with explicit fixture credentials. RustSec advisories and the existing `deny.toml` license and dependency policies run through cargo-deny 0.22.2. The required check is **Required CI**.

### Leantime compatibility

| Image tag | Coverage |
|---|---|
| `3.7.3` | Upstream pinned compatibility baseline and local default |
| `3.13.2` | Initial fork compatibility target |
| `3.17.0` | Additional pinned compatibility target |
| `latest` | Required rolling detection of Leantime API drift |

Each CI job uses a separate Compose project and runner, temporary credentials, a loopback-only port, and project-scoped network and volumes. CI removes the fixture during teardown. The API key is masked and container status is available on failures. Run the same suite locally with Docker Compose v2, Bash, curl, timeout and Python 3. Use a fresh project name and free loopback port for each parallel run.

```bash
(
  set -e
  export COMPOSE_PROJECT_NAME="leantime-contract-$$"
  export LEANTIME_IMAGE=leantime/leantime:3.13.2
  export LEANTIME_PORT=8090 LEANTIME_URL=http://localhost:8090
  export LEANTIME_DB_ROOT_PASSWORD="Ci1-$(openssl rand -hex 24)"
  export LEANTIME_DB_PASSWORD="Ci1-$(openssl rand -hex 24)"
  export LEANTIME_SESSION_PASSWORD="Ci1-$(openssl rand -hex 24)"
  export LEANTIME_ADMIN_PASSWORD="Ci1-$(openssl rand -hex 24)"
  trap 'docker compose down --volumes --remove-orphans' EXIT
  cargo +1.100.1 build --locked
  docker compose up -d
  LEANTIME_API_KEY="$(bash scripts/local-instance-bootstrap.sh)"
  export LEANTIME_API_KEY LEANTIME_E2E=local
  bash tests/e2e/run.sh ./target/debug/leantmcp
  cargo +1.100.1 test --locked --no-fail-fast --test e2e_local --test e2e_readonly -- --nocapture --test-threads=1
)
```

The foundation acceptance run found a compatibility failure on both `3.13.2` and `latest`. The seven binary smoke assertions passed, then the exhaustive suite stopped at `leantime_update_milestone` because the server rejected `tickets.patch` with JSON-RPC error `-32601` (`Method is not available via API: patch`). The exhaustive suite remains a required check. Cargo still runs the independent read-only suite after a failure. See the [acceptance run](https://github.com/razvan0birsan/leantime-mcp/actions/runs/46892032871).

### Compatibility prerequisite for integrating the foundation

Hold this foundation PR until a focused application compatibility PR has been reviewed and the combined `uat` check is green. Start the compatibility branch from `uat` so it can be reviewed and contributed independently. Audit every caller of the old `tickets.patch` RPC, including ticket and milestone updates. Preserve partial-update semantics, and add real-instance regressions that re-fetch both records to verify requested values persist and omitted fields retain their original values. Cover `3.7.3`, `3.13.2`, `3.17.0`, and `latest`.

Validate the combined source before integration by applying the compatibility changes to a disposable checkout of the foundation branch, or by opening a temporary draft validation PR against `uat` from that combined source. Integrate the independently reviewed compatibility PR to `uat` first. Bring the resulting `uat` commit into the foundation branch, and rerun **Required CI** on the foundation PR before integrating it. Keep all four contract jobs mandatory throughout.

## Building and approving a release

Use `X.Y.Z-fork.N`, where `X.Y.Z` comes from the upstream package version in `Cargo.toml` and `N` starts at 1 for each upstream version. Keep upstream package and MCP registry metadata for source compatibility. Record the fork version in artifact names, annotated tags and release notes. The CLI continues to report the upstream package version.

1. Complete [legacy tag protection](#legacy-tag-protection) before dispatching candidates or performing tag operations. Review an exact `uat` commit with a successful **Required CI** check from the `uat` push workflow. Prepare release notes under the fork version with the date, upstream revision, fork commit, and user-facing fork changes.
2. Run **Fork release build** on `uat` in Actions. Enter the full reviewed SHA and the planned fork sequence. The workflow verifies the active legacy tag guard and requires the SHA to match the dispatched commit and the successful required check from the exact CI run attempt. Each package checks out the dispatched commit and records the CI run ID and attempt. Both native macOS candidate jobs must additionally pass Clippy, unit and integration tests, CLI/keyring/URL smoke checks and MCP initialization before their artifacts can upload. A successful candidate build provides packaging and native macOS validation evidence. Publication requires separate explicit operator approval.
3. Download all five packages. Each contains a binary, a `.sha256` file, a `.build-info.txt` file and the upstream MIT license. Check each checksum with `sha256sum --check <binary>.sha256` or `shasum -a 256 -c <binary>.sha256` from the directory containing the binary. Verify the reviewed fork commit, upstream ancestor, Cargo.lock hash, Rust compiler, target, CI run ID and attempt. Confirm GitHub Actions built, executed and packaged the binary for each target. All five targets must pass before release acceptance is complete; advisory CI is not a substitute for the two mandatory native macOS candidate validations.
4. After publication approval, verify the legacy tag ruleset again with maintainer access. Create an annotated `fork/vX.Y.Z-fork.N` tag at the exact built commit and push only that tag with `--no-follow-tags`. Create a draft GitHub Release in the fork, attach the verified binaries, checksums, build information and MIT license, and publish the draft as a separate maintainer action. Increment the fork sequence to correct or replace a release.

The supported targets are Linux x86_64 and ARM64, Windows x86_64, and macOS Intel and ARM64. Builds use the committed lockfile, a pinned compiler, explicit Rust target triples, and named GitHub-hosted runner images for each native architecture. Runner image revisions and system toolchains can vary across runs. PRs changing release automation run the same five-target packaging workflow with the `X.Y.Z-preview` identifier and read-only permissions. Preview artifacts supply packaging evidence while the foundation is under review.

### Legacy tag protection

Set up the tag guard on the public fork as soon as possible, including while the foundation PR is open. The clean `main` mirror still contains upstream release automation triggered by `v*` tags. GitHub Free supports tag rulesets for public repositories. In **Settings → Rules → Rulesets**, create an active **tag** ruleset with the single inclusion pattern `v*`, no exclusions, **Restrict creations**, and an empty bypass list. Save it and obtain its numeric ruleset ID from the ruleset details page. Check the ruleset using an authenticated GitHub CLI session with permission to view its bypass list. Run the following from the fork checkout with the actual ID.

```bash
FORK_LEGACY_TAG_RULESET_ID=123456 bash scripts/check-release-candidate.sh --verify-tag-guard
```

Once verification succeeds, set the Actions repository variable `FORK_LEGACY_TAG_RULESET_ID` in **Settings → Secrets and variables → Actions → Variables** to that ID. Verify the full guard again before pushing any release tag. The read-only workflow token verifies the active tag, pattern, and creation rule. GitHub can hide the bypass list from this token, so the maintainer check requires it to be visible and empty.

If the ruleset cannot be created or independently verified, leave the variable unset and suspend candidate builds, tag pushes, tag synchronization, and publication. Branch-only synchronization with `--no-tags` and `--no-follow-tags` remains available. Do not fetch upstream tags into the fork or push tags in bulk.

## Repository settings for the maintainer

1. Open the fork's **Actions** tab and enable workflows if the fork activation banner is present. In **Settings → Actions → General**, select the read-only default token permissions and leave **Allow GitHub Actions to create and approve pull requests** unchecked. CI itself only requests `contents: read`.
2. After the foundation PR merges, change **Settings → General → Default branch** to `uat`. GitHub uses the default branch's workflow definitions for manual dispatch. Keep `main` as the upstream mirror, and use the explicit synchronization command above. Verify the **Run workflow** control appears for **CI** and **Fork release build**.
3. Under **Settings → Rules → Rulesets**, create an active branch ruleset targeting `uat`. Enable **Require a pull request before merging** with zero approvals, **Require status checks to pass** with **Required CI** from GitHub Actions and the up-to-date branch option, **Block force pushes**, and **Restrict deletions**. Use the first successful PR run to populate the check picker. Leave the bypass list empty.
4. Create two active branch rulesets for `main`. In the first, enable **Block force pushes** and **Restrict deletions** with an empty bypass list. In the second, enable **Restrict updates** and grant **Repository admin** an **Always** bypass for the reviewed fast-forward command. Keeping the rules separate ensures the sync bypass applies only to updates.
5. Complete [legacy tag protection](#legacy-tag-protection) as a prerequisite. Create a separate active tag ruleset for `fork/v*` with **Restrict updates** and **Restrict deletions**, also with an empty bypass list.
6. Verify all rulesets are active and match just their intended refs. Confirm the fork's next PR and push to `uat` produce **Required CI**. Use the reviewed-SHA release procedure to validate all five packages before any publication.

[GitHub Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository) · [Manual workflow execution](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) · [Repository rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)
