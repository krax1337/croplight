# Contributing

## Bugs

Open a [bug report](https://github.com/krax1337/croplight/issues/new?template=bug.yml). Look at a screenshot before you attach it: this page is public. Vulnerabilities go through [SECURITY.md](SECURITY.md), not through a public issue.

## Code

- **Build:** Xcode 26 or its Command Line Tools, and [mise](https://mise.jdx.dev). `mise install`, then `mise run setup` once for the git hooks. `mise run lint` and `mise run test` must pass, as they must in CI.
- **Try it:** `mise run build` makes `build/Croplight Dev.app`. It needs its own Screen Recording permission, again after every rebuild.
- **Rules of the code** are in [AGENTS.md](AGENTS.md). The two that decide most requests: no network connections, and no third-party packages.
- **Size:** one change per pull request. For a new tool or setting, open an issue first. Croplight is meant to stay as simple as it is.
- **Code from other projects:** name the project and its licence in the pull request. Nothing may be taken from Lightshot.

Contributions are accepted under the [Apache License 2.0](LICENSE), as its section 5 says.

## Releasing

1. Set the version in `Resources/Info.plist` (`CFBundleShortVersionString` and `CFBundleVersion`) and add its `## [X.Y.Z]` section to `CHANGELOG.md`.
2. Push the commit, wait for CI, then push the tag `vX.Y.Z`.

The Release workflow checks that the three agree, tests, builds, signs, publishes the archive with its checksum and provenance, and writes `Casks/croplight.rb` to `krax1337/homebrew-tap`.

## The signing certificate

Made once, before the first release. macOS remembers the Screen Recording permission and the login item by this certificate, so losing it means every user has to allow the app again. It is valid for 20 years and self-signed.

**1. Make it.** Start in your clone; the key is made in a temporary directory that only you can read:

```sh
repo=$PWD
work=$(mktemp -d)
cd "$work"
/usr/bin/openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 7300 \
  -subj "/CN=Croplight" \
  -addext "basicConstraints=critical,CA:FALSE" \
  -addext "keyUsage=critical,digitalSignature" \
  -addext "extendedKeyUsage=critical,codeSigning" \
  -keyout key.pem -out cert.pem
/usr/bin/openssl rand -base64 24 | tr -d '\n' > password
/usr/bin/openssl pkcs12 -export -name Croplight -inkey key.pem -in cert.pem \
  -passout file:password -out croplight.p12
rm key.pem
```

`/usr/bin/openssl` on purpose: `security import` cannot read the encryption a newer OpenSSL uses by default.

**2. Keep it** in the login keychain, and save `croplight.p12` and `password` in a password manager:

```sh
security import croplight.p12 -k ~/Library/Keychains/login.keychain-db \
  -P "$(cat password)" -T /usr/bin/codesign
```

**3. Pin it** in the repository. Only the fingerprint is committed:

```sh
sha1=$(/usr/bin/openssl x509 -in cert.pem -noout -fingerprint -sha1 | sed 's/.*=//; s/://g')
echo "identifier \"io.github.krax1337.croplight\" and certificate leaf = H\"$sha1\"" \
  > "$repo/packaging/signing-requirement.txt"
```

**4. Give it to the Release workflow**, in an environment that only version tags can use:

```sh
gh api -X PUT repos/krax1337/croplight/environments/release \
  -F "deployment_branch_policy[protected_branches]=false" \
  -F "deployment_branch_policy[custom_branch_policies]=true"
gh api -X POST repos/krax1337/croplight/environments/release/deployment-branch-policies \
  -f name="v*" -f type=tag
base64 -i croplight.p12 | gh secret set SIGNING_P12 --env release --repo krax1337/croplight
gh secret set SIGNING_P12_PASSWORD --env release --repo krax1337/croplight < password
```

The `homebrew-tap` environment is made the same way and holds `HOMEBREW_TAP_TOKEN`, a fine-grained token that can write the contents of `krax1337/homebrew-tap` and nothing else.

**5. Check it**, then delete the temporary directory. The password manager must have both files by now:

```sh
cd "$repo"
CODESIGN_IDENTITY=$sha1 scripts/bundle.sh
codesign --verify --strict -R packaging/signing-requirement.txt build/Croplight.app
rm -r "$work"
```

`codesign` asks for the login password the first time it uses the key.
