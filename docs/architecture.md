# Architecture

## Overview
One Perl/Tk process per computer. It loads all entries from a CSV file into a list widget, which is the in-memory copy of the records, and writes the whole list back on every save. Several computers can share records through a folder that a separate file-syncing program keeps the same on all of them. On Windows, an installer delivers the program with its own copy of Perl.

## Components
| Component | Responsibility |
|---|---|
| `src/main.pl` | Starts the log, refuses a second instance, loads the records, runs the window, reports fatal errors, removes the marker file and the slip at the end |
| `src/gui.pm` | Builds the window, menus and lists, holds the form's variables, and connects them to `functions.pm` |
| `src/functions.pm` | Everything else: loading, saving, searching, date checks, printing, admin features, watching the shared files |
| `gdrive/database.csv` | The records: a header and one row per pet |
| `gdrive/config` | The hash of the admin password |
| `gdrive/template.htm` | The slip, with placeholders for the entry's values |
| `gdrive/running_<host>.instance` | Tells the other computers that the program runs, and is the mailbox for save requests |
| `backup/`, `log/` | Earlier copies of the records, and one log per run |
| `database.new` | The new records while they're being written |
| `running.lock` | Locked while the program runs, so that a second start on the same computer is noticed |
| `Brian's Kennels.bat` | Starts the program with the installed Perl |
| `tools/brians_kennels_installation_script.iss` | Inno Setup script for the Windows installer |
| `tools/build_installer.bat` | Downloads and checks Perl and its modules, then builds the installer |
| `tools/ci_installer.bat` | On GitHub's Windows runners: installs Inno Setup, builds the installer, and checks that it installs over 1.0's files, starts the program and uninstalls |
| `.github/workflows/` | `ci.yml` checks every pull request and `release.yml` turns a version tag into a draft release, both through the shared workflows in `nathanzm/.github` |
| `t/` | Tests; `t/lib/TestApp.pm` runs the program in a temporary folder and answers its dialogs |

## Data flow
1. **Start:** `main.pl` sends all output to a new log, creates the marker file, checks the CSV's columns and fills the list.
2. **Save:** the form's values go into the list. The current CSV is copied to `backup/`. The list is written to `database.new`, which replaces the CSV once it's complete, so a crash can't leave half of the records.
3. **Print:** the entry gets a new in date and is saved. Its values replace the template's placeholders in `temp.htm`, which Windows opens in the default browser.
4. **Share:** every two seconds the program checks whether the CSV or its marker file changed. A changed CSV is reloaded. The admin's program writes a save request into the marker file of every other computer. Each of those programs loads newer records if there are any, saves only entries that aren't on disk yet, and answers in its marker file.

## Trust boundaries and threat model
| Boundary | Untrusted input | Threats | Mitigation |
|---|---|---|---|
| Form | Text typed by staff | Changes or deletions by accident | Boarded pets are locked (REQ-020), deletion and check-out need the admin password (REQ-030) and a confirmation (REQ-035), every save keeps a copy (REQ-053) |
| Shared folder | CSV and marker files written by other computers or the syncing program | A damaged or foreign file replaces the records | Columns and CSV syntax are checked before loading (REQ-047), unknown requests are ignored, copies are kept (REQ-053) |
| Slip | Entry text placed in an HTML page | Text with HTML tags is run by the browser or garbles the slip | Entry text is encoded before it's placed in the page (REQ-029) |
| Computer | Anyone who can use it | Reading or changing the records, or replacing the password hash | Outside the program: Windows accounts and disk encryption. The password is stored only as a salted hash (REQ-045) and never logged (REQ-052) |
| Installation folder | Any Windows user of the computer | Changing the program that others run | Accepted: every user may write there, because the program keeps its records in its own folder. Install it only where all users are trusted |
| Installer build | Perl and CPAN downloads | A changed download ends up on customers' computers | Every file's SHA-256 is checked before it's unpacked, and nothing outside the lists can be downloaded |
| Logs | Log files sent to someone else | Customer details leak | Logs stay on the computer (REQ-048) and only recent ones are kept (REQ-051). The README warns about their content |

## Design decisions
- **A CSV file instead of a database:** it's readable without the program, easy to back up, and enough for one kennel.
- **The list widget holds the records:** there's no second copy that could differ from what's on screen.
- **Files instead of a network protocol:** the shared folder already exists for backups, and the program needs no network access.
- **Perl comes with the installer:** the target computer needs nothing else, and an update of a system-wide Perl can't break the program. Its C compiler stays out, except for the DLLs that modules use.
- **The installer build downloads Perl and compiles the modules:** nothing third-party is stored in the repo, and every download is pinned by SHA-256. The modules come from MetaCPAN's archive, which keeps versions that their authors remove from CPAN. Tk comes from the Strawberry Perl project, because the release on CPAN doesn't compile with current Strawberry Perl and cuts off 64-bit pointers.
- **`gui.pm` corrects two CPAN widgets while loading**, `Tk::MListbox` and `Tk::ChooseDate`, so the program works with their public releases.
- **The installer creates the records and the password file only when they're missing**, and leaves them on uninstall unless the user wants them deleted (REQ-069, REQ-070). It starts a new uninstall list on every upgrade, because the one written by 1.0 names both files. That list doesn't know the previous version's files, so the installer deletes those first (REQ-071).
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
| Strawberry Perl 5.42 (installer only) | Perl and all of the above for Windows | Perl; its `licenses` folder has the bundled libraries' terms |
| Inno Setup 7 (build only) | Builds the installer | Inno Setup License |
| Devel::Cover, Perl::Critic, Perl::Tidy (tests only) | Coverage, lint, formatting | Perl; Perl::Tidy is GPL |
