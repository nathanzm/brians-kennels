# Test plan

## Strategy
- **Unit**: each requirement's behavior, including error paths, at 100% statement and branch coverage, enforced by CI.
- **Integration**: the tests run the real program with real Tk widgets on a virtual display, and real CSV, marker, log and backup files in a temporary folder. `main.t` starts the program as its own process. Only the answers to dialogs come from the test. GitHub, `curl` and the setup are stand-ins, so no test uses the network; `openssl` is real where a signature or a support file is checked.
- **Fuzz**: `fuzz.t` does random user actions on made-up entries, with clicks in the middle of them, and checks the records on disk after each one. It runs with the other tests, in a few short sessions with new random seeds. A failure shows the seed that repeats it. Long runs are done locally.
- **Installer**: `installer.t` checks the installer script's rules. On every pull request, `ci_installer.bat` builds the installer on Windows, runs `crypto.t` with the Perl that it installs, installs it, updates the running program twice (from outside, and by the program itself), and uninstalls it. The build itself stops if a download's hash is wrong or the program doesn't load.
- **Manual**: the steps below, on 64-bit Windows, for every release.
- Tests are written against the requirements, not the implementation. Every `REQ-` ID has at least one test.

## Manual checks per release
Use made-up entries, never real customer data.

- [ ] **Manual 1, start:** install on a computer without Perl and start the program from the Start menu.
- [ ] **Manual 2, print:** add an entry and print it. The slip opens in the browser with the entry's values.
- [ ] **Manual 3, upgrade:** install the previous release, add an entry and change the password. Install the new release over it. The setup says that it upgrades, and from which version to which. The entry and the password still work, and `strawberry-perl` is the only Perl folder left.
- [ ] **Manual 4, uninstall:** uninstall and answer No when asked about deleting the customer data. `gdrive\database.csv` and `gdrive\config` are still there. Install again: the entry is back. Uninstall again and answer Yes to both questions about the data: the `Brian's Kennels` folder is gone.
- [ ] **Manual 5, update, right after publishing:** install the release, and make the installed program think that it's older: change `VERSION` in its `src\updates.pm` to an earlier version. Start it with a standard Windows account. It offers the update. Choose Update Now, and No when Windows asks: the program stays open and says that the update wasn't installed. Start it again and choose Yes: it closes and opens again by itself, and Help > About shows the new version. Its link opens the release notes in the browser. The entry and the password still work. Change `VERSION` again, and repeat it with the window minimized during the download.
- [ ] **Manual 6, support:** Help > About shows the version and says that it checked for updates today. Help > Contact Support, then Email Support: the file is in the program's `support` folder, which opens with the file selected, and a new email opens with the address, subject and text. This opens the file with the maintainer's private key, and the zip has the records and the logs:

      openssl cms -decrypt -binary -inform DER -in <file> -inkey brians_kennels_support.key -out support.zip

## Test cases
Sections match [requirements.md](requirements.md). Tests are named by file and title.

### 2. Functional requirements
| Requirement | Test | Kind |
|---|---|---|
| [REQ-001](requirements.md#req-001) | `records.t`: every field of an entry is kept | Unit |
| [REQ-001](requirements.md#req-001) | `records.t`: shots the form cannot show are kept | Unit |
| [REQ-001](requirements.md#req-001) | `records.t`: a birth date is kept as written | Unit |
| [REQ-001](requirements.md#req-001) | `fuzz.t`: random actions never damage the records | Fuzz |
| [REQ-002](requirements.md#req-002) | `records.t`: required names | Unit |
| [REQ-003](requirements.md#req-003) | `records.t`: a new entry is added and saved | Unit |
| [REQ-003](requirements.md#req-003) | `records.t`: another pet of the same owner is a new entry | Unit |
| [REQ-004](requirements.md#req-004) | `records.t`: the selected entry is updated in place | Unit |
| [REQ-004](requirements.md#req-004) | `records.t`: updating from the search results and the admin list | Unit |
| [REQ-004](requirements.md#req-004) | `records.t`: sorting keeps the selected entry | Unit |
| [REQ-005](requirements.md#req-005) | `records.t`: a changed name renames the entry or adds a new one | Unit |
| [REQ-006](requirements.md#req-006) | `records.t`: stray spaces do not make a new pet | Unit |
| [REQ-006](requirements.md#req-006) | `records.t`: an existing pet is only changed from its own entry | Unit |
| [REQ-006](requirements.md#req-006) | `records.t`: a pet stored twice can be edited through either entry | Unit |
| [REQ-007](requirements.md#req-007) | `records.t`: nothing changed | Unit |
| [REQ-008](requirements.md#req-008) | `records.t`: a new entry is added and saved | Unit |
| [REQ-008](requirements.md#req-008) | `records.t`: the user is told only after the entry is saved | Unit |
| [REQ-009](requirements.md#req-009) | `records.t`: new pet for the same owner | Unit |
| [REQ-009](requirements.md#req-009) | `records.t`: new pet for the owner of a boarded one | Unit |
| [REQ-010](requirements.md#req-010) | `records.t`: known values are suggested | Unit |
| [REQ-011](requirements.md#req-011) | `records.t`: unsaved changes are never dropped silently | Unit |
| [REQ-011](requirements.md#req-011) | `records.t`: a new pet does not silently drop pet details | Unit |
| [REQ-011](requirements.md#req-011) | `search.t`: unsaved changes stop a search | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: names match from their start, sorted | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: search text is taken literally | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: the first match is shown | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: a row picked while searching stays selected | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: a new search replaces a running one | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: opening the admin list ends the search | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: other fields match anywhere | Unit |
| [REQ-012](requirements.md#req-012) | `search.t`: an entry is listed once, however often it matches | Unit |
| [REQ-013](requirements.md#req-013) | `search.t`: an empty search is refused | Unit |
| [REQ-014](requirements.md#req-014) | `search.t`: no match | Unit |
| [REQ-015](requirements.md#req-015) | `search.t`: a search can be cancelled | Unit |
| [REQ-016](requirements.md#req-016) | `health.t`: vaccination dates are marked | Unit |
| [REQ-017](requirements.md#req-017) | `health.t`: vaccination dates are marked | Unit |
| [REQ-018](requirements.md#req-018) | `health.t`: age outside the accepted range is marked | Unit |
| [REQ-018](requirements.md#req-018) | `health.t`: a two-digit birth year is understood | Unit |
| [REQ-019](requirements.md#req-019) | `health.t`: stay history | Unit |
| [REQ-019](requirements.md#req-019) | `health.t`: stays sort by date, however the year is written | Unit |
| [REQ-020](requirements.md#req-020) | `health.t`: a boarded pet is locked | Unit |
| [REQ-020](requirements.md#req-020) | `records.t`: a boarded pet's shots, birth date and notes can change | Unit |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing checks the pet in | Unit |
| [REQ-021](requirements.md#req-021) | `printing.t`: a pet that left today can come back today | Unit |
| [REQ-021](requirements.md#req-021) | `printing.t`: sorting before printing keeps the pet in the form | Unit |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing from the search results | Unit |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing from the admin list | Unit |
| [REQ-021](requirements.md#req-021) | Manual 2 | Manual |
| [REQ-021](requirements.md#req-021) | `printing.t`: a missing in date does not hide a new stay | Unit |
| [REQ-021](requirements.md#req-021) | `fuzz.t`: random actions never damage the records | Fuzz |
| [REQ-022](requirements.md#req-022) | `printing.t`: printing asks before it adds a stay to an open one | Unit |
| [REQ-022](requirements.md#req-022) | `printing.t`: a pet listed with two open stays is asked about once | Unit |
| [REQ-023](requirements.md#req-023) | `printing.t`: one slip for several pets of one owner | Unit |
| [REQ-024](requirements.md#req-024) | `printing.t`: a slip for several pets is confirmed | Unit |
| [REQ-025](requirements.md#req-025) | `printing.t`: pets of different owners are refused | Unit |
| [REQ-026](requirements.md#req-026) | `printing.t`: when printing is refused | Unit |
| [REQ-027](requirements.md#req-027) | `printing.t`: when printing is refused | Unit |
| [REQ-028](requirements.md#req-028) | `printing.t`: chosen services are marked | Unit |
| [REQ-029](requirements.md#req-029) | `printing.t`: the slip shows text as entered | Unit |
| [REQ-030](requirements.md#req-030) | `admin.t`: admin mode needs the password | Unit |
| [REQ-031](requirements.md#req-031) | `admin.t`: the admin sees who is boarded | Unit |
| [REQ-031](requirements.md#req-031) | `admin.t`: in dates sort by date | Unit |
| [REQ-032](requirements.md#req-032) | `admin.t`: checking pets out | Unit |
| [REQ-032](requirements.md#req-032) | `admin.t`: the admin list follows the main list | Unit |
| [REQ-032](requirements.md#req-032) | `admin.t`: only the pet that was picked is changed | Unit |
| [REQ-033](requirements.md#req-033) | `admin.t`: checking pets out | Unit |
| [REQ-034](requirements.md#req-034) | `admin.t`: the oldest open stay is checked out first | Unit |
| [REQ-035](requirements.md#req-035) | `admin.t`: deleting needs confirmation | Unit |
| [REQ-035](requirements.md#req-035) | `admin.t`: the admin list follows the main list | Unit |
| [REQ-035](requirements.md#req-035) | `admin.t`: only the pet that was picked is changed | Unit |
| [REQ-036](requirements.md#req-036) | `admin.t`: changing the password | Unit |
| [REQ-037](requirements.md#req-037) | `admin.t`: changing the password | Unit |
| [REQ-038](requirements.md#req-038) | `admin.t`: logging out | Unit |
| [REQ-039](requirements.md#req-039) | `instances.t`: changes from another computer are loaded | Integration |
| [REQ-040](requirements.md#req-040) | `instances.t`: the admin decides | Integration |
| [REQ-041](requirements.md#req-041) | `instances.t`: the admin asks another computer to save | Integration |
| [REQ-041](requirements.md#req-041) | `instances.t`: the admin asks all other computers | Integration |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request saves the database | Integration |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request never saves over newer records | Integration |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request only writes records that differ | Integration |
| [REQ-042](requirements.md#req-042) | `instances.t`: a message nobody answers does not hold up a request | Integration |
| [REQ-043](requirements.md#req-043) | `instances.t`: unsaved work is asked about first | Integration |
| [REQ-044](requirements.md#req-044) | `instances.t`: one instance per computer | Integration |
| [REQ-044](requirements.md#req-044) | `instances.t`: a second start shows the running window | Integration |
| [REQ-044](requirements.md#req-044) | `main.t`: a second start on the same computer | Integration |
| [REQ-078](requirements.md#req-078) | `installer.t`: CI sees that the installed one can check | Unit |
| [REQ-078](requirements.md#req-078) | `main.t`: the program looks for an update when it starts | Integration |
| [REQ-079](requirements.md#req-079) | `updates.t`: a check without internet | Unit |
| [REQ-079](requirements.md#req-079) | `updates.t`: checking does not hold anything up | Unit |
| [REQ-080](requirements.md#req-080) | `installer.t`: the program and its setup have the same version | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: the version and where things are | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: only a newer version is an update | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: a usable answer | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: what a check asks | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: an offer that waited an hour is not followed | Unit |
| [REQ-080](requirements.md#req-080) | `updates.t`: an offer answered after an hour | Unit |
| [REQ-081](requirements.md#req-081) | `fuzz.t`: updates were offered along the way | Fuzz |
| [REQ-081](requirements.md#req-081) | `updates.t`: an update is offered at a free moment | Unit |
| [REQ-081](requirements.md#req-081) | `updates.t`: nothing is offered in a minimized window | Unit |
| [REQ-081](requirements.md#req-081) | `updates.t`: no offer right after a key press | Unit |
| [REQ-082](requirements.md#req-082) | `updates.t`: the offer | Unit |
| [REQ-082](requirements.md#req-082) | Manual 5 | Manual |
| [REQ-083](requirements.md#req-083) | `main.t`: closing the program while an update is offered | Integration |
| [REQ-083](requirements.md#req-083) | `updates.t`: the offer | Unit |
| [REQ-083](requirements.md#req-083) | Manual 5 | Manual |
| [REQ-084](requirements.md#req-084) | `updates.t`: the offer | Unit |
| [REQ-084](requirements.md#req-084) | `updates.t`: an offer that waited an hour is not followed | Unit |
| [REQ-084](requirements.md#req-084) | `updates.t`: an offer answered after an hour | Unit |
| [REQ-085](requirements.md#req-085) | `updates.t`: the download can be cancelled | Unit |
| [REQ-085](requirements.md#req-085) | `updates.t`: an installation | Unit |
| [REQ-086](requirements.md#req-086) | `installer.t`: an update is installed without a question | Unit |
| [REQ-086](requirements.md#req-086) | `installer.t`: the setup can replace the running program | Unit |
| [REQ-086](requirements.md#req-086) | `installer.t`: CI updates the running program | Unit |
| [REQ-086](requirements.md#req-086) | `main.t`: an update, in the real program | Integration |
| [REQ-086](requirements.md#req-086) | `updates.t`: an installation | Unit |
| [REQ-086](requirements.md#req-086) | `updates.t`: only the setup shows a window | Unit |
| [REQ-086](requirements.md#req-086) | `ci_installer.bat`: the setup updates the running program | Integration |
| [REQ-086](requirements.md#req-086) | `ci_installer.bat`: the program installs an update itself | Integration |
| [REQ-086](requirements.md#req-086) | Manual 5 | Manual |
| [REQ-087](requirements.md#req-087) | `installer.t`: the program opens again after an update | Unit |
| [REQ-087](requirements.md#req-087) | `installer.t`: CI updates the running program | Unit |
| [REQ-087](requirements.md#req-087) | `ci_installer.bat`: the setup updates the running program | Integration |
| [REQ-087](requirements.md#req-087) | Manual 5 | Manual |
| [REQ-088](requirements.md#req-088) | `support.t`: the Help menu | Unit |
| [REQ-088](requirements.md#req-088) | `support.t`: the version and its release notes | Unit |
| [REQ-088](requirements.md#req-088) | Manual 5 | Manual |
| [REQ-088](requirements.md#req-088) | Manual 6 | Manual |
| [REQ-089](requirements.md#req-089) | `support.t`: the version and its release notes | Unit |
| [REQ-089](requirements.md#req-089) | Manual 6 | Manual |
| [REQ-090](requirements.md#req-090) | `support.t`: when a check last succeeded | Unit |
| [REQ-091](requirements.md#req-091) | `support.t`: the Help menu | Unit |
| [REQ-091](requirements.md#req-091) | `support.t`: what the window says | Unit |
| [REQ-091](requirements.md#req-091) | Manual 6 | Manual |
| [REQ-092](requirements.md#req-092) | `storage.t`: the log is written as the program runs | Integration |
| [REQ-092](requirements.md#req-092) | `support.t`: what the file holds | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: the log of the running program | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: Email Support | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: an empty or missing log folder | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: a support file that cannot be made | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: a folder and an email that cannot be opened | Unit |
| [REQ-092](requirements.md#req-092) | `support.t`: support files have a folder of their own | Unit |
| [REQ-092](requirements.md#req-092) | Manual 6 | Manual |

### 3. Non-functional requirements
| Requirement | Test | Kind |
|---|---|---|
| [REQ-045](requirements.md#req-045) | `admin.t`: changing the password | Unit |
| [REQ-046](requirements.md#req-046) | `admin.t`: typed passwords are hidden | Unit |
| [REQ-047](requirements.md#req-047) | `storage.t`: a damaged database is refused | Integration |
| [REQ-047](requirements.md#req-047) | `storage.t`: a database damaged later is refused | Integration |
| [REQ-048](requirements.md#req-048) | `storage.t`: only curl uses the network, to reach GitHub | Integration |
| [REQ-048](requirements.md#req-048) | `support.t`: Email Support | Unit |
| [REQ-048](requirements.md#req-048) | `updates.t`: what a check asks | Unit |
| [REQ-049](requirements.md#req-049) | `main.t`: a normal run | Integration |
| [REQ-049](requirements.md#req-049) | `main.t`: no run without a log | Integration |
| [REQ-049](requirements.md#req-049) | `storage.t`: logs | Integration |
| [REQ-050](requirements.md#req-050) | `main.t`: an unreadable database stops the start | Integration |
| [REQ-050](requirements.md#req-050) | `main.t`: cleaning up can fail | Integration |
| [REQ-050](requirements.md#req-050) | `main.t`: no run without a log | Integration |
| [REQ-050](requirements.md#req-050) | `records.t`: failures in form helpers are logged, not fatal | Unit |
| [REQ-050](requirements.md#req-050) | `window.t`: an error in a button or menu is shown and logged | Unit |
| [REQ-051](requirements.md#req-051) | `storage.t`: logs | Integration |
| [REQ-052](requirements.md#req-052) | `admin.t`: changing the password | Unit |
| [REQ-053](requirements.md#req-053) | `storage.t`: saving keeps recent backups | Integration |
| [REQ-054](requirements.md#req-054) | `storage.t`: saving keeps recent backups | Integration |
| [REQ-055](requirements.md#req-055) | `storage.t`: a new installation starts empty | Integration |
| [REQ-056](requirements.md#req-056) | `admin.t`: failures reach the user | Unit |
| [REQ-056](requirements.md#req-056) | `instances.t`: a marker file that cannot be made | Integration |
| [REQ-056](requirements.md#req-056) | `instances.t`: failures reach the user | Integration |
| [REQ-056](requirements.md#req-056) | `main.t`: an unreadable database stops the start | Integration |
| [REQ-056](requirements.md#req-056) | `printing.t`: failures reach the user | Unit |
| [REQ-056](requirements.md#req-056) | `storage.t`: a damaged database is refused | Integration |
| [REQ-056](requirements.md#req-056) | `storage.t`: a database damaged later is refused | Integration |
| [REQ-056](requirements.md#req-056) | `storage.t`: a failed save reaches the user | Integration |
| [REQ-056](requirements.md#req-056) | `window.t`: an error in a button or menu is shown and logged | Unit |
| [REQ-057](requirements.md#req-057) | `main.t`: an unreadable database stops the start | Integration |
| [REQ-057](requirements.md#req-057) | `storage.t`: a damaged database is refused | Integration |
| [REQ-057](requirements.md#req-057) | `storage.t`: a database damaged later is refused | Integration |
| [REQ-057](requirements.md#req-057) | `storage.t`: a failed save reaches the user | Integration |
| [REQ-058](requirements.md#req-058) | `main.t`: starting after a crash | Integration |
| [REQ-059](requirements.md#req-059) | `instances.t`: losing the database file offers a retry | Integration |
| [REQ-059](requirements.md#req-059) | `instances.t`: losing the marker file offers a retry | Integration |
| [REQ-060](requirements.md#req-060) | `window.t`: closing the window | Unit |
| [REQ-061](requirements.md#req-061) | `window.t`: closing the window | Unit |
| [REQ-062](requirements.md#req-062) | `storage.t`: a failed save reaches the user | Integration |
| [REQ-062](requirements.md#req-062) | `storage.t`: the records on disk are complete throughout a save | Integration |
| [REQ-062](requirements.md#req-062) | `storage.t`: a failed reload keeps the entries | Integration |
| [REQ-063](requirements.md#req-063) | `storage.t`: empty rows are left out | Integration |
| [REQ-064](requirements.md#req-064) | `storage.t`: nothing else happens during a save or a sort | Integration |
| [REQ-064](requirements.md#req-064) | `instances.t`: changes wait until an open message is closed | Integration |
| [REQ-064](requirements.md#req-064) | `instances.t`: a request waits until an open message or list is closed | Integration |
| [REQ-064](requirements.md#req-064) | `fuzz.t`: random actions never damage the records | Fuzz |
| [REQ-065](requirements.md#req-065) | `ci_installer.bat`: the program starts and closes | Integration |
| [REQ-065](requirements.md#req-065) | Manual 1 | Manual |
| [REQ-066](requirements.md#req-066) | The whole suite, which runs on Ubuntu | Integration |
| [REQ-067](requirements.md#req-067) | `main.t`: a normal run | Integration |
| [REQ-068](requirements.md#req-068) | `installer.t`: everything the app needs is installed, and nothing else | Unit |
| [REQ-068](requirements.md#req-068) | `installer.t`: the build puts everything the app needs in that Perl | Unit |
| [REQ-068](requirements.md#req-068) | `ci_installer.bat`: the program starts and closes | Integration |
| [REQ-068](requirements.md#req-068) | Manual 1 | Manual |
| [REQ-069](requirements.md#req-069) | `installer.t`: customer data survives upgrades and uninstalls | Unit |
| [REQ-069](requirements.md#req-069) | Manual 3 | Manual |
| [REQ-070](requirements.md#req-070) | `installer.t`: customer data survives upgrades and uninstalls | Unit |
| [REQ-070](requirements.md#req-070) | `installer.t`: the user can have the data deleted too | Unit |
| [REQ-070](requirements.md#req-070) | `ci_installer.bat`: uninstalling keeps the records and the password file | Integration |
| [REQ-070](requirements.md#req-070) | Manual 4 | Manual |
| [REQ-071](requirements.md#req-071) | `installer.t`: the previous version leaves no program files | Unit |
| [REQ-071](requirements.md#req-071) | `ci_installer.bat`: only the data is left after uninstalling | Integration |
| [REQ-071](requirements.md#req-071) | Manual 3 | Manual |
| [REQ-072](requirements.md#req-072) | `installer.t`: a newer version is not replaced | Unit |
| [REQ-073](requirements.md#req-073) | `installer.t`: every change has to build a working installer | Unit |
| [REQ-073](requirements.md#req-073) | `ci_installer.bat`: the installer installs, starts the program and uninstalls | Integration |
| [REQ-074](requirements.md#req-074) | `installer.t`: a version tag makes a draft release | Unit |
| [REQ-075](requirements.md#req-075) | `installer.t`: a version tag makes a draft release | Unit |
| [REQ-076](requirements.md#req-076) | `installer.t`: a version tag makes a draft release | Unit |
| [REQ-077](requirements.md#req-077) | `installer.t`: an upgrade and a reinstallation are called that | Unit |
| [REQ-077](requirements.md#req-077) | `installer.t`: an update is installed without a question | Unit |
| [REQ-077](requirements.md#req-077) | Manual 3 | Manual |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a valid signature is accepted | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: anything else is refused | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a failed write is told from a wrong signature | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a file that cannot be read is an error | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: checking a signature leaves no temporary file | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: openssl runs without a window | Unit |
| [REQ-093](requirements.md#req-093) | `crypto.t`: without that function, as on Linux | Unit |
| [REQ-093](requirements.md#req-093) | `installer.t`: CI tests what is installed | Unit |
| [REQ-093](requirements.md#req-093) | `main.t`: an update, in the real program | Integration |
| [REQ-093](requirements.md#req-093) | `updates.t`: a wrong signature | Unit |
| [REQ-093](requirements.md#req-093) | `updates.t`: an installation | Unit |
| [REQ-093](requirements.md#req-093) | `ci_installer.bat`: `crypto.t` runs with the Windows Perl | Integration |
| [REQ-093](requirements.md#req-093) | Manual 5 | Manual |
| [REQ-094](requirements.md#req-094) | `updates.t`: a usable answer | Unit |
| [REQ-094](requirements.md#req-094) | `updates.t`: a release without its files is not offered | Unit |
| [REQ-095](requirements.md#req-095) | `updates.t`: a release without its files is not offered | Unit |
| [REQ-095](requirements.md#req-095) | `updates.t`: a minimized window comes back for a message | Unit |
| [REQ-095](requirements.md#req-095) | `updates.t`: a wrong signature | Unit |
| [REQ-096](requirements.md#req-096) | `updates.t`: the version and where things are | Unit |
| [REQ-096](requirements.md#req-096) | `updates.t`: a check without internet | Unit |
| [REQ-096](requirements.md#req-096) | `updates.t`: an installation | Unit |
| [REQ-096](requirements.md#req-096) | Manual 5 | Manual |
| [REQ-097](requirements.md#req-097) | `updates.t`: an unusable answer is refused | Unit |
| [REQ-097](requirements.md#req-097) | `updates.t`: random answers never break anything | Unit |
| [REQ-097](requirements.md#req-097) | `updates.t`: the offer | Unit |
| [REQ-098](requirements.md#req-098) | `crypto.t`: only the private key of the certificate opens a file | Unit |
| [REQ-098](requirements.md#req-098) | `crypto.t`: a file that cannot be encrypted is not written | Unit |
| [REQ-098](requirements.md#req-098) | `crypto.t`: a file that does not fit on the disk is not left | Unit |
| [REQ-098](requirements.md#req-098) | `crypto.t`: openssl runs without a window | Unit |
| [REQ-098](requirements.md#req-098) | `crypto.t`: without that function, as on Linux | Unit |
| [REQ-098](requirements.md#req-098) | `installer.t`: CI tests what is installed | Unit |
| [REQ-098](requirements.md#req-098) | `support.t`: what the file holds | Unit |
| [REQ-098](requirements.md#req-098) | `ci_installer.bat`: `crypto.t` runs with the Windows Perl | Integration |
| [REQ-098](requirements.md#req-098) | Manual 6 | Manual |
| [REQ-099](requirements.md#req-099) | `crypto.t`: the plain text is never in a file | Unit |
| [REQ-099](requirements.md#req-099) | `crypto.t`: a file that cannot be encrypted is not written | Unit |
| [REQ-099](requirements.md#req-099) | `support.t`: a support file that cannot be made | Unit |
| [REQ-100](requirements.md#req-100) | `support.t`: what the file holds | Unit |
| [REQ-101](requirements.md#req-101) | `standards / secrets`: the secret scan of every change | Integration |
| [REQ-102](requirements.md#req-102) | `storage.t`: only curl uses the network, to reach GitHub | Integration |
| [REQ-102](requirements.md#req-102) | `updates.t`: what a check asks | Unit |
| [REQ-103](requirements.md#req-103) | `support.t`: what the window says | Unit |
| [REQ-103](requirements.md#req-103) | Manual 6 | Manual |
| [REQ-104](requirements.md#req-104) | `installer.t`: uninstalling deletes support files | Unit |
| [REQ-104](requirements.md#req-104) | `support.t`: support files that are a day old go | Unit |
| [REQ-104](requirements.md#req-104) | `support.t`: what cannot be deleted does no harm | Unit |
| [REQ-104](requirements.md#req-104) | `support.t`: every check for an update deletes them | Unit |
| [REQ-105](requirements.md#req-105) | `updates.t`: a check without internet | Unit |
| [REQ-105](requirements.md#req-105) | `updates.t`: a setup that fails | Unit |
| [REQ-106](requirements.md#req-106) | `main.t`: closing the program during a download ends curl | Integration |
| [REQ-106](requirements.md#req-106) | `main.t`: an update while the window is minimized | Integration |
| [REQ-106](requirements.md#req-106) | `updates.t`: nothing is offered in a minimized window | Unit |
| [REQ-106](requirements.md#req-106) | `updates.t`: a download that fails | Unit |
| [REQ-106](requirements.md#req-106) | `updates.t`: a setup that fails | Unit |
| [REQ-106](requirements.md#req-106) | `updates.t`: closing the program ends curl | Unit |
| [REQ-106](requirements.md#req-106) | `updates.t`: the program is closed during the offer, the download and the installation | Unit |
| [REQ-106](requirements.md#req-106) | Manual 5 | Manual |
| [REQ-107](requirements.md#req-107) | `updates.t`: a minimized window comes back for a message | Unit |
| [REQ-107](requirements.md#req-107) | `updates.t`: a download that fails | Unit |
| [REQ-107](requirements.md#req-107) | `updates.t`: a setup that fails | Unit |
| [REQ-107](requirements.md#req-107) | Manual 5 | Manual |
| [REQ-108](requirements.md#req-108) | `updates.t`: an unusable answer is refused | Unit |
| [REQ-108](requirements.md#req-108) | `updates.t`: a check without internet | Unit |
| [REQ-108](requirements.md#req-108) | `updates.t`: a check that fails is only logged | Unit |
| [REQ-109](requirements.md#req-109) | `updates.t`: checking does not hold anything up | Unit |
| [REQ-109](requirements.md#req-109) | `updates.t`: no offer right after a key press | Unit |
| [REQ-109](requirements.md#req-109) | `updates.t`: only the setup shows a window | Unit |
| [REQ-110](requirements.md#req-110) | `installer.t`: CI updates the running program | Unit |
| [REQ-110](requirements.md#req-110) | `main.t`: an update, in the real program | Integration |
| [REQ-110](requirements.md#req-110) | `main.t`: an update while the window is minimized | Integration |
| [REQ-110](requirements.md#req-110) | `updates.t`: an installation | Unit |
| [REQ-110](requirements.md#req-110) | `updates.t`: closing with unsaved changes can be refused | Unit |
| [REQ-110](requirements.md#req-110) | `updates.t`: the program is closed during the offer, the download and the installation | Unit |
| [REQ-110](requirements.md#req-110) | `ci_installer.bat`: the setup updates the running program | Integration |
| [REQ-110](requirements.md#req-110) | Manual 5 | Manual |
| [REQ-111](requirements.md#req-111) | `main.t`: closing the window while a message is open | Integration |
| [REQ-111](requirements.md#req-111) | `window.t`: a message keeps the program open | Unit |
| [REQ-112](requirements.md#req-112) | `storage.t`: the shared files keep their format | Integration |
