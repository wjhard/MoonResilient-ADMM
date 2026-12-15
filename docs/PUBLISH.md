# Publication gates for 0.1.0

On 2026-12-15, `gh auth status` found no authenticated GitHub host and `moon whoami` reported “Not logged in”. The command `moon publish --dry-run` stopped at registry authentication. The project remains local, with no remote CI run. This checkout uses `wjhard/moonresilient-admm` without reserving a name on either service.

## Before making anything public

1. Obtain permission from all applicable rights holders for the source work, data, figures, screenshots and third-party contributions. Confirm that prior contest terms allow this use. Check [migration notes](MIGRATION.md). The upstream tree at `e1699b9` has no tracked LICENSE or COPYING file.
2. Document provenance and any required notices. Once authorized, add the complete chosen [OSI-approved license](https://opensource.org/licenses) in `LICENSE`, use the matching SPDX identifier in `moon.mod`, and specify the intended repository using `repository = "https://github.com/wjhard/MoonResilient-ADMM"`. Check README and package metadata for consistency. Commit the reviewed changes on main.
3. Review **all** commits for personal data, credentials and third-party files. Do not publish a history containing private paths or registration materials. Run the project tests and dashboard production build again. Use `moon package --list` to check the final archive contents against `.moonignore`. Keep library sources, manifests, public interfaces, tests, README and license available. Check relative links if examples, images or documentation are excluded from the archive.

`moon check` and `moon package --list` accepted the hyphenated name locally with Moon 0.1.20261207. The latter warned about missing license and repository during development. Passing these checks does not grant registry permissions. See the official [module manifest reference](https://docs.moonbitlang.com/en/stable/toolchain/moon/module.html) and [publishing guide](https://docs.moonbitlang.com/en/stable/toolchain/moon/package-manage-tour.html).

## GitHub

After confirming permission, run in PowerShell 7.4 or later from the repository root. These commands create a public repository and push the existing history. Stop if the name belongs to another repository or a remote already exists.

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
gh auth login --hostname github.com --web --git-protocol https
gh auth setup-git
if ((gh api user --jq .login) -cne 'wjhard') { throw 'Wrong GitHub account' }
if ((git branch --show-current) -ne 'main' -or (git status --porcelain) -or (git remote)) { throw 'Check branch, changes and remotes' }
if (!(Test-Path LICENSE) -or !(Select-String -Path moon.mod -Pattern '^license\s*=')) { throw 'Review license' }
moon fmt --check
moon check
moon test
moon build
moon package --list
```

Review the list before publishing. If any command failed, resolve the issue first.

```powershell
$repo = 'wjhard/MoonResilient-ADMM'
gh repo create $repo --public --source=. --remote=origin --push --description 'MoonBit edge-consensus ADMM for resource allocation over impaired networks'
gh repo edit $repo --default-branch main --add-topic moonbit --add-topic admm --add-topic distributed-optimization
gh repo view $repo --json url,visibility,defaultBranchRef
git ls-remote origin refs/heads/main
git rev-parse HEAD
(Invoke-WebRequest "https://github.com/$repo").StatusCode
gh run list --repo $repo --branch main --limit 5
```

Compare both commit IDs, verify anonymous access and review the latest main run with `gh run watch --exit-status` while it is active, or `gh run view` after completion. Resolve failures and push normal follow-up commits. Do not count a local workflow file as a completed run.

## Mooncakes

Use the same GitHub account for [Mooncakes login](https://docs.moonbitlang.com/en/stable/tutorial/tour.html#publishing-the-library). Confirm the namespace and verify 0.1.0 has never been released. Increase the version according to semantic versioning on future releases. Verify the default visibility is public and no `private = true` option remains.

```powershell
moon login
moon whoami
moon search moonresilient-admm --json
moon package --list
moon publish --dry-run
```

Only after reviewing the authenticated validation result and confirming rights, perform the actual publication.

```powershell
moon publish
moon search moonresilient-admm --json
```

Open the version page from [Mooncakes search](https://mooncakes.io/search?q=moonresilient-admm) and record the actual URL, version, repository, license and rendered README. Confirm a new project can resolve the registry version outside this workspace. The example targets the current public API and uses an explicit alias because the package name contains a hyphen.

```powershell
$probe = Join-Path ([IO.Path]::GetTempPath()) ("moonprobe" + [guid]::NewGuid().ToString('N'))
moon new $probe
Push-Location $probe
try {
  moon add wjhard/moonresilient-admm@0.1.0
  New-Item -ItemType Directory -Path cmd/checklib | Out-Null
  'import { "wjhard/moonresilient-admm" @mr }' + "`n" + 'pkgtype(kind: "executable")' | Set-Content cmd/checklib/moon.pkg -Encoding utf8
  'fn main { println(@mr.norm([3.0, 4.0])) }' | Set-Content cmd/checklib/main.mbt -Encoding utf8
  moon run cmd/checklib --target wasm
} finally {
  Pop-Location
}
```

The printed norm should equal 5. This registry install requires a real release.
