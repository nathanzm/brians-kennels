# Architecture

## Overview
One Perl/Tk process per computer, which starts other programs only for updates, support files and slips. It loads all entries from a CSV file into a list widget, which is the in-memory copy of the records, and writes the whole list back on every save. Several computers can share records through a folder that a separate file-syncing program keeps the same on all of them. On Windows, an installer delivers the program with its own copy of Perl.

## Components
| Component | Responsibility |
|---|---|
| `src/main.pl` | Starts the log, refuses a second instance, loads the records, runs the window, reports fatal errors, removes the marker file and the slip at the end |
| `src/gui.pm` | Builds the window, menus and lists, holds the form's variables, and connects them to `functions.pm` |
| `src/functions.pm` | Everything else: loading, saving, searching, date checks, printing, admin features, watching the shared files |
| `src/updates.pm` | The version, the hourly check, the offer, the download and starting the setup. Starts programs in the background |
| `src/support.pm` | The Help menu's windows and the support file |
| `src/crypto.pm` | Checks a setup's signature and encrypts support files, with `openssl` |
| `src/release_key.pub`, `src/support_key.pem` | The maintainer's public keys: for the signatures of releases, and for encrypting support files |
| `gdrive/database.csv` | The records: a header and one row per pet |
| `gdrive/config` | The hash of the admin password |
| `gdrive/template.htm` | The slip, with placeholders for the entry's values |
| `gdrive/running_<host>.instance` | Tells the other computers that the program runs, and is the mailbox for save requests |
| `backup/`, `log/` | Earlier copies of the records, and one log per run |
| `database.new` | The new records while they're being written |
| `brians-kennels-update` in the user's temp folder | GitHub's answer and the downloaded setup. Deleted when the program closes, or by the next check if the setup is still running |
| `support/` | Support files, each for a day |
| `running.lock` | Locked while the program runs, so that a second start on the same computer is noticed |
| `Brian's Kennels.bat` | Starts the program with the installed Perl |
| `tools/brians_kennels_installation_script.iss` | Inno Setup script for the Windows installer |
| `tools/build_installer.bat` | Downloads and checks Perl and its modules, then builds the installer |
| `tools/ci_installer.bat` | On GitHub's Windows runners: installs Inno Setup, builds the installer, tests `crypto.pm` with the Windows Perl, and checks that the installer installs over 1.0's files, updates the program while it runs, and uninstalls |
| `.github/workflows/` | `ci.yml` checks every pull request and `release.yml` turns a version tag into a draft release, both through the shared workflows in `nathanzm/.github` |
| `t/` | Tests; `t/lib/TestApp.pm` runs the program in a temporary folder and answers its dialogs |

## Data flow
1. **Start:** `main.pl` sends all output to a new log, creates the marker file, checks the CSV's columns and fills the list.
2. **Save:** the form's values go into the list. The current CSV is copied to `backup/`. The list is written to `database.new`, which replaces the CSV once it's complete, so a crash can't leave half of the records.
3. **Print:** the entry gets a new in date and is saved. Its values replace the template's placeholders in `temp.htm`, which Windows opens in the default browser.
4. **Share:** every two seconds the program checks whether the CSV or its marker file changed. A changed CSV is reloaded. The admin's program writes a save request into the marker file of every other computer. Each of those programs loads newer records if there are any, saves only entries that aren't on disk yet, and answers in its marker file.
5. **Update:** `curl` asks GitHub for the release that's marked as latest. If its version is newer, the program offers it at a moment without unsaved changes or open messages. It then downloads the signature and the setup to the user's temp folder, checks the signature, and starts the setup silently. The setup closes the program, replaces it and opens it again. If the setup ends without closing the program, the update failed, and the user goes on working.
6. **Support file:** the records and the logs go into a zip in memory, through a pipe to `openssl`, and encrypted into the `support` folder. The user attaches the file to an email.

## Trust boundaries and threat model
| Boundary | Untrusted input | Threats | Mitigation |
|---|---|---|---|
| Form | Text typed by staff | Changes or deletions by accident | Boarded pets are locked (REQ-020), deletion and check-out need the admin password (REQ-030) and a confirmation (REQ-035), every save keeps a copy (REQ-053) |
| Shared folder | CSV and marker files written by other computers or the syncing program | A damaged or foreign file replaces the records | Columns and CSV syntax are checked before loading (REQ-047), unknown requests are ignored, copies are kept (REQ-053) |
| Slip | Entry text placed in an HTML page | Text with HTML tags is run by the browser or garbles the slip | Entry text is encoded before it's placed in the page (REQ-029) |
| Computer | Anyone who can use it | Reading or changing the records, or replacing the password hash | Outside the program: Windows accounts and disk encryption. The password is stored only as a salted hash (REQ-045) and never logged (REQ-052) |
| Installation folder | Any Windows user of the computer | Changing the program that others run | Accepted: every user may write there, because the program keeps its records in its own folder. Install it only where all users are trusted |
| GitHub | The answer to a check: version, file names and size | Someone in the GitHub account, or on the network, offers something else | Only a version made of numbers is used and shown (REQ-097); addresses are built from it, not taken from the answer; HTTPS only; a limited size and time |
| Downloaded setup | A program that runs as administrator | Someone in the GitHub account publishes their own setup, or an old one as a new version | It has to be signed with a key that isn't on GitHub (REQ-093, REQ-101), under a file name that has the version in it; the installer refuses older versions (REQ-072); it's in a folder that other users can't write to (REQ-096) |
| Support file | An email with all customer details | Someone else reads it | Encrypted for the maintainer's key (REQ-098); never on disk unencrypted (REQ-099); deleted after a day (REQ-104) |
| Installer build | Perl and CPAN downloads | A changed download ends up on customers' computers | Every file's SHA-256 is checked before it's unpacked, and nothing outside the lists can be downloaded |
| Logs | Log files sent to someone else | Customer details leak | Logs leave the computer only in a support file, encrypted (REQ-048, REQ-098), and only recent ones are kept (REQ-051). The README warns about their content |

## Design decisions
- **A CSV file instead of a database:** it's readable without the program, easy to back up, and enough for one kennel.
- **The list widget holds the records:** there's no second copy that could differ from what's on screen.
- **Files instead of a network protocol:** the shared folder already exists for backups, and the program needs no server.
- **Perl comes with the installer:** the target computer needs nothing else, and an update of a system-wide Perl can't break the program. Its C compiler stays out, except for the DLLs that modules use.
- **The installer build downloads Perl and compiles the modules:** nothing third-party is stored in the repo, and every download is pinned by SHA-256. The modules come from MetaCPAN's archive, which keeps versions that their authors remove from CPAN. Tk comes from the Strawberry Perl project, because the release on CPAN doesn't compile with current Strawberry Perl and cuts off 64-bit pointers.
- **`gui.pm` corrects two CPAN widgets while loading**, `Tk::MListbox` and `Tk::ChooseDate`, so the program works with their public releases.
- **The installer creates the records and the password file only when they're missing**, and leaves them on uninstall unless the user wants them deleted (REQ-069, REQ-070). It starts a new uninstall list on every upgrade, because the one written by 1.0 names both files. That list doesn't know the previous version's files, so the installer deletes those first (REQ-071).
- **The setup does the update:** the program only downloads, checks and starts it. So an update is installed the same way as by hand, and a later version may be a completely different program.
- **`curl` and `openssl` run as separate programs:** the window doesn't wait for `curl`, and only shortly for `openssl`, and no Perl modules are needed. Windows has `curl`, and `openssl` comes with Perl.
- **Releases are signed with an SSH key instead of a code signing certificate:** it's free, and the program checks it itself. Windows still says that the publisher is unknown.
- **The signature is made for the setup's file name**, which has the version in it, so an old setup can't be passed off as a new version. Only its last 64 bytes are read from the signature file; everything else is what the program expects.
- **GitHub's "latest" mark decides what is offered**, so the maintainer can hold back or withdraw a release without a new version of the program.
- **1.x never changes the format of the shared files** (REQ-112), because computers that share records update at different times.
- **The release's installer is built on GitHub, from the tag:** it comes from a clean computer and exactly the released code, by the same script that every pull request has to pass. A person checks and publishes it, because printing and the look of the program can't be checked there.

## Dependencies
"Perl" means the same terms as Perl itself: Artistic License or GPL, at the user's choice.

| Dependency | Why | License |
|---|---|---|
| Tk, Tk::Splash, Tk::StayOnTop | The window and its widgets | Perl |
| Tk::ChooseDate, Tk::JBrowseEntry, Tk::MatchEntry | Date picker, drop-down lists, suggestions while typing | Perl |
| Tk::MListbox | Lists with several columns | None stated; public on CPAN |
| Text::CSV | Reads and writes the records | Perl |
| Crypt::PBKDF2 | Hashes the admin password | Perl |
| File::Modified, Data::Compare | Notices changes on disk and in the form | Perl |
| Date::Calc, Bit::Vector | Needed by Tk::ChooseDate | Perl; Bit::Vector's C library is LGPL |
| List::MoreUtils | List helpers | Perl or Apache-2.0 |
| Try::Tiny | Error handling | MIT |
| Switch | Needed by Tk::StayOnTop | Perl |
| curl (part of Windows) | Looks for updates and downloads them | curl license (MIT-like) |
| OpenSSL (from Strawberry Perl) | Checks signatures, encrypts support files | Apache-2.0 |
| Strawberry Perl 5.42 (installer only) | Perl and all of the above for Windows | Perl; its `licenses` folder has the bundled libraries' terms |
| Inno Setup 7 (build only) | Builds the installer | Inno Setup License |
| Devel::Cover, Perl::Critic, Perl::Tidy (tests only) | Coverage, lint, formatting | Perl; Perl::Tidy is GPL |
