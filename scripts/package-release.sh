#!/usr/bin/env bash
# Package a locked release build from the repository root.
set -euo pipefail

revision="${1:?usage: package-release.sh <fork revision or preview> <Rust target>}"
target="${2:?Rust target required}"
upstream_version="$(sed -n 's/^version = "\([0-9][0-9.]*\)"$/\1/p' Cargo.toml)"

if [[ ! "$upstream_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo 'Expected a three-part upstream version in Cargo.toml' >&2
  exit 1
fi
if [[ "$revision" == preview ]]; then
  version="${upstream_version}-preview"
elif [[ "$revision" =~ ^[1-9][0-9]*$ ]]; then
  version="${upstream_version}-fork.${revision}"
else
  echo 'Expected a positive fork revision without leading zeros' >&2
  exit 1
fi
if [[ ! "$target" =~ ^[a-z0-9_]+(-[a-z0-9_]+)+$ ]]; then
  echo 'Expected a Rust target triple' >&2
  exit 1
fi

fork_commit="$(git rev-parse HEAD)"
upstream_commit="$(git merge-base "$fork_commit" refs/remotes/origin/main)"
if command -v sha256sum >/dev/null 2>&1; then
  checksum=(sha256sum)
else
  checksum=(shasum -a 256)
fi
lock_checksum="$("${checksum[@]}" Cargo.lock | cut -d ' ' -f1)"

extension=''
if [[ "$target" == *-windows-* ]]; then
  extension='.exe'
fi
artifact="leantmcp-${version}-${target}${extension}"
mkdir -p dist
cp LICENSE dist/LICENSE
cp "${CARGO_TARGET_DIR:-target}/${target}/release/leantmcp${extension}" "dist/$artifact"
(
  cd dist
  "${checksum[@]}" "$artifact" > "${artifact}.sha256"
  "${checksum[@]}" --check "${artifact}.sha256"
  "./$artifact" --version
  {
    printf 'version=%s\n' "$version"
    printf 'target=%s\n' "$target"
    printf 'fork_commit=%s\n' "$fork_commit"
    printf 'upstream_commit=%s\n' "$upstream_commit"
    printf 'cargo_lock_sha256=%s\n' "$lock_checksum"
    if [[ -n "${REQUIRED_CI_RUN_ID:-}" ]]; then
      printf 'required_ci_run_id=%s\nrequired_ci_run_attempt=%s\n' \
        "$REQUIRED_CI_RUN_ID" "${REQUIRED_CI_RUN_ATTEMPT:?CI run attempt required}"
    fi
    rustc -Vv
  } > "${artifact}.build-info.txt"
)
