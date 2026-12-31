# AGENTS.md

Guidance for anyone, human or AI, working in this repository. It's the only AI guidance file: never add vendor-specific ones (`CLAUDE.md`, `.claude/`, `GEMINI.md`, `.cursor/`, `.github/copilot-instructions.md`, and so on); CI rejects them.

## Start here
- [README.md](README.md): what it is and how users run it.
- [docs/requirements.md](docs/requirements.md): what it must do, as SHALL/SHOULD/MAY requirements with permanent `REQ-` IDs, one per row, grouped by section.
- [docs/architecture.md](docs/architecture.md): how it's built, trust boundaries, threat model.
- [docs/test-plan.md](docs/test-plan.md): how each requirement is tested. Each ID links to its row in the requirements, which has an anchor.

Keep these current in the same change as the code. Write them in the present tense, short, with no history narration. Keep their fixed sections; leave one out only when it has nothing to say.

## Principles
- **Security first, then privacy.** Validate all input at trust boundaries, use least privilege, no secrets in the repo, and keep dependencies to a minimum. If a change would weaken security or privacy, stop and raise it.
- **Never commit or open real customer data.** `gdrive/customer_database.csv`, `backup/` and `log/` may hold it. `gdrive/database.csv` stays empty except for its header.
- **Simplicity first.** The least code that meets the requirements: no speculative features, layers or configuration.
- **Everything the program writes stays in its own folder**, so that it can manage and delete it. The one exception is a downloaded update and the files for checking its signature: they're in the user's temp folder, because every Windows user can write to the program's folder (REQ-096). The program deletes them when it closes, or at its next check.
- **Change `src/` as little as possible.** It's working code. Fix what needs fixing and leave the rest.
- **Requirements drive tests.** Each requirement has tests that cite its `REQ-` ID. Tests check behavior, not implementation details.

## Develop
On Ubuntu 24.04, set up as root. This installs what CI installs, from the same lists:

```sh
apt-get install --no-install-recommends build-essential cpanminus curl libdevel-cover-perl \
    libperl-critic-perl perltidy $(grep -v '^#' packages-apt.txt)
grep -v '^#' packages-cpan.txt | while read -r sha path; do
    file="$(mktemp -d)/${path##*/}"
    curl -fsSLo "$file" "https://www.cpan.org/authors/id/$path"
    echo "$sha  $file" | sha256sum -c - && cpanm --notest "$file" </dev/null
done
```

Then format, lint and test:

```sh
perltidy -b -bext=/ src/*.p[lm] t/*.t t/lib/*.pm
perlcritic --gentle --quiet src t
PERL5OPT='-MDevel::Cover=-silent,1,-select,^src/,-ignore,.,-coverage,statement,branch,condition' \
    prove -r t
cover -report text
```

- **Fuzzing:** `t/fuzz.t` runs a few random sessions with the other tests. After a change to saving, lists or selections, run a longer round with `FUZZ_SESSIONS=300 prove t/fuzz.t`. When it fails, it shows a seed; `FUZZ_SEED=<seed>` repeats it. Fix the bug and add a test for it. When the user can do something new, add it to the actions there.
- **Where a test belongs:** on Linux, unless it depends on Windows or the installation; then in `t/windows.t`, which only runs in CI. Never test the same thing on both. A test that checks a requirement cites its ID in its title and is in the table in the [test plan](docs/test-plan.md); `t/plan.t` compares both. Other tests need neither.
- Layout: the program is in `src/`, its tests in `t/`, the installer script in `tools/`. Tests drive the real program and real widgets on a virtual display, in a temporary copy of the app (`t/lib/TestApp.pm`); only dialogs are answered by the test.
- Run the program with `perl src/main.pl`.
- **Coverage is 100% statement and branch.** Exclude a line only with Devel::Cover's inline `# uncoverable` comment and a reason. Never lower the floor. Put code that branches in named subs: the coverage tool can't see branches in anonymous subs at a module's top level.
- Code style: perltidy's defaults, with spaces. Split long strings and comments, because perltidy moves those that pass column 80 to the left. Every import has a short comment that says what it's for. Comments in `src/` follow the style of `functions.pm`, also in new files: block headers with Description, Precondition, Postcondition, Inputs and Outputs for subs, a "Helper function ..." comment for small ones, and its section banners. Subs in `t/` have `##` headers with Args and Returns. Text files use LF line endings, except batch files, which use CRLF: with LF, Windows can miss their labels.

## Release
1. Set the version in `MyAppVersion` in `tools/brians_kennels_installation_script.iss` and in `VERSION` in `src/updates.pm`, and merge it.
2. Tag that commit on `main` with `v<version>` and push the tag. `release.yml` builds the installer and makes a draft release with it. It refuses a tag that isn't merged or doesn't match `MyAppVersion`.
3. Do the manual checks in the [test plan](docs/test-plan.md) with the draft's installer, except Manual 3, which needs a published release.
4. Put the setup that you tested in the repo's folder (never commit it), sign it there under its own file name, and add the `.sig` file to the draft:

   ```sh
   f=Brians-Kennels-Setup-<version>.exe
   ssh-keygen -Y sign -f <release key> -n "$f" "$f"
   perl -Isrc -Mcrypto -e '$crypto::openssl = "/usr/bin/openssl"; $crypto::keys = "src";
       print crypto::signature_ok( ( $ARGV[0] ) x 2 ) ? "ok\n" : "WRONG\n"' "$f"
   ```

   The last command checks the signature the way the program does. Only go on if it says `ok`. The key belongs to `src/release_key.pub` and is never on GitHub. With a missing or wrong signature, every installed program warns its user, and a published release can't be changed.
5. Write the release notes, with the known issues, and publish the draft. The program links to them. Installed programs offer the release that's marked as latest. To hold one back, publish it as a pre-release.
6. Do Manual 3 of the test plan right away. If the update doesn't work, mark the previous release as latest again.

`tools\build_installer.bat` builds the same `tools/Brians-Kennels-Setup-<version>.exe` on your own computer. It needs 64-bit Windows 10 or later, a folder whose path has no spaces, and the 64-bit [Inno Setup 7](https://jrsoftware.org/isinfo.php). It downloads Strawberry Perl, its project's patched Tk and the CPAN modules in `packages-cpan-windows.txt` and `packages-cpan.txt`, checks each against its SHA-256, replaces the `strawberry-perl` folder of an earlier build, compiles the modules, checks that the program loads, and runs Inno Setup. Never commit the result.

## CI (required to merge)
`.github/workflows/ci.yml` calls two workflows in `nathanzm/.github` at `@main`, so this repo pins no actions. Its required checks:
- **`standards / result`** detects the languages here and runs a gitleaks secret scan, the vendor-file ban, actionlint, and the Perl checks above. Code in a language with no gate fails CI until `nathanzm/.github` gets one. `.gitleaks.toml` skips only the third-party Perl in the first commit.
- **`installer / build`** runs `tools/ci_installer.bat` on Windows: it installs Inno Setup, runs `build_installer.bat`, and tests that installer with `t/windows.t`: installing, upgrading, printing, updating, support files and uninstalling. The job stops after 25 minutes. The installer can be downloaded from the run.

## Contributing
- Branch from `main` and open a PR. PRs are squash-merged, and the branch is deleted on merge. Releases are tags on `main`.
- Commits are signed. Never force-push `main` or rewrite published history.
- Before and after a change, check for dependencies that nothing uses, in the code and in the `packages-*.txt` lists, and remove them.
- Add a dependency only when Perl's core modules can't reasonably do the job. List it, and everything it needs, for both systems: in `packages-cpan.txt` with its hash, or, if Ubuntu has a package, in `packages-apt.txt` and, unless Strawberry Perl contains it, `packages-cpan-windows.txt`. Check its license first: permissive licenses (MIT, BSD, Apache-2.0, ISC) and Perl's own terms are fine; anything copyleft-only (GPL, AGPL, LGPL) needs the maintainer's approval.
