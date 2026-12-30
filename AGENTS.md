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
- **Change `src/` as little as possible.** It's working, hand-formatted code in its author's own layout. Fix what needs fixing and leave the rest.
- **Requirements drive tests.** Each requirement has tests that cite its `REQ-` ID. Tests check behavior, not implementation details.

## Develop
On Ubuntu 24.04, set up as root. This installs what CI installs, from the same lists:

```sh
apt-get install --no-install-recommends build-essential cpanminus curl libdevel-cover-perl \
    libperl-critic-perl perltidy $(grep -v '^#' requirements-apt.txt)
grep -v '^#' requirements-cpan.txt | while read -r sha path; do
    file="$(mktemp -d)/${path##*/}"
    curl -fsSLo "$file" "https://www.cpan.org/authors/id/$path"
    echo "$sha  $file" | sha256sum -c - && cpanm --notest "$file" </dev/null
done
```

Then format, lint and test:

```sh
perltidy -b -bext=/ t/*.t t/lib/*.pm
perlcritic --gentle --quiet src t
PERL5OPT='-MDevel::Cover=-silent,1,-select,^src/,-ignore,.,-coverage,statement,branch,condition' \
    prove -r t
cover -report text
```

- **Fuzzing:** `t/fuzz.t` runs a few random sessions with the other tests. After a change to saving, lists or selections, run a longer round with `FUZZ_SESSIONS=300 prove t/fuzz.t`. When it fails, it shows a seed; `FUZZ_SEED=<seed>` repeats it. Fix the bug and add a test for it. When the user can do something new, add it to the actions there.
- Layout: the program is in `src/`, its tests in `t/`, the installer script in `tools/`. Tests drive the real program and real widgets on a virtual display, in a temporary copy of the app (`t/lib/TestApp.pm`); only dialogs are answered by the test.
- Run the program with `perl src/main.pl`.
- **Coverage is 100% statement and branch.** Exclude a line only with Devel::Cover's inline `# uncoverable` comment and a reason. Never lower the floor. Put code that branches in named subs: the coverage tool can't see branches in anonymous subs at a module's top level.
- Code style: new files follow perltidy's defaults and use spaces. The files in `src/` start with a marker that makes perltidy skip them; keep their tabs and layout. Every sub has a header comment, and every import a short comment that says what it's for. Text files use LF line endings.

## Build the installer
On 64-bit Windows 10 or later, in a folder whose path has no spaces, with the 64-bit [Inno Setup 7](https://jrsoftware.org/isinfo.php) installed:

1. Set `MyAppVersion` in `tools/brians_kennels_installation_script.iss`.
2. Run `tools\build_installer.bat`. It downloads Strawberry Perl, its project's patched Tk and the CPAN modules in `requirements-cpan-windows.txt` and `requirements-cpan.txt`, checks each against its SHA-256, replaces the `strawberry-perl` folder of an earlier build, compiles the modules, checks that the program loads, and writes `tools/Setup Brian's Kennels.exe`.
3. Do the manual checks in the [test plan](docs/test-plan.md).
4. Attach the setup program to a GitHub release tagged `v<version>`. Never commit it.

## CI (required to merge)
`.github/workflows/ci.yml` calls `standards.yml` in `nathanzm/.github` at `@main`, so this repo pins no actions. It detects the languages here and runs a gitleaks secret scan, the vendor-file ban, actionlint, and the Perl checks above. Code in a language with no gate fails CI until `nathanzm/.github` gets one. `standards / result` is the only required check. `.gitleaks.toml` skips only the third-party Perl in the first commit.

## Contributing
- Branch from `main` and open a PR. PRs are squash-merged, and the branch is deleted on merge. Releases are tags on `main`.
- Commits are signed. Never force-push `main` or rewrite published history.
- Before and after a change, check for dependencies that nothing uses, in the code and in the `requirements-*.txt` lists, and remove them.
- Add a dependency only when Perl's core modules can't reasonably do the job. List it, and everything it needs, for both systems: in `requirements-cpan.txt` with its hash, or, if Ubuntu has a package, in `requirements-apt.txt` and, unless Strawberry Perl contains it, `requirements-cpan-windows.txt`. Check its license first: permissive licenses (MIT, BSD, Apache-2.0, ISC) and Perl's own terms are fine; anything copyleft-only (GPL, AGPL, LGPL) needs the maintainer's approval.
