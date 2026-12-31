# Publish the Mooncakes package

[GitHub](https://github.com/wjhard/MoonResilient-ADMM) hosts the source. The maintainer handles Mooncakes publication. The local ZIP check uses a separate workspace and does not reserve a registry version.

From the repository root run `node scripts/check.mjs`, then `node scripts/consumer.mjs`. Read [provenance](MIGRATION.md) and verify that the version, README, MIT license and repository URL match the intended release. Check [CI](https://github.com/wjhard/MoonResilient-ADMM/actions) for the commit you plan to publish.

## Mooncakes


Use the same GitHub account for [Mooncakes login](https://docs.moonbitlang.com/en/stable/tutorial/tour.html#publishing-the-library). Confirm the namespace and verify 0.5.0 has never been released. Increase the version according to semantic versioning on future releases. Verify the default visibility is public and no `private = true` option remains.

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
  moon add wjhard/moonresilient-admm@0.5.0
  New-Item -ItemType Directory -Path cmd/checklib | Out-Null
  'import { "wjhard/moonresilient-admm" @mr }' + "`n" + 'pkgtype(kind: "executable")' | Set-Content cmd/checklib/moon.pkg -Encoding utf8
  'fn main { println(@mr.norm([3.0, 4.0])) }' | Set-Content cmd/checklib/main.mbt -Encoding utf8
  moon run cmd/checklib --target wasm
} finally {
  Pop-Location
}
```

The printed norm should equal 5. This registry install requires a real release.
