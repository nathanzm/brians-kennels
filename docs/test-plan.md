# Test plan

## Strategy
Nothing is tested twice: what's the same on every system is tested on Linux, where tests are fast, and what depends on Windows is tested on Windows, which is what the kennel uses. Every pull request runs both, and both have to pass.

| Runs on | Tests | What they check |
|---|---|---|---|
| Linux (Ubuntu) | All files in `t/` except `windows.t` | What the program does: records, lists, searches, saving, sharing, messages, the log, each step of an update and of a support file, with every error path. Also the rules in the installer's script, and this plan |
| Windows | `windows.t` | What only a real installation shows: installing, upgrading from the published 1.0 and 1.1, starting, printing to the browser, updating the running program, support files and uninstalling. It uses the setup that the same run built |
| Both | `crypto.t` | Signatures and encryption. This is the only code that depends on which `openssl` it runs, so it's tested with Ubuntu's, with the one that was built, and with the installed one |

- **Unit**: each requirement's behavior, including error paths, at 100% statement and branch coverage, enforced by CI. Coverage is measured on Linux.
- **Integration**: the real program with real windows and files. On Linux, `main.t` starts it as its own process on a virtual display, and GitHub, `curl` and the setup are stand-ins. On Windows, `windows.t` uses the installed program, and only GitHub's answer about a newer version is a stand-in.
- **Fuzz**: `fuzz.t` does random user actions on made-up entries, with clicks in the middle of them, and checks the records on disk after each one. It runs with the other tests, in a few short sessions with new random seeds. A failure shows the seed that repeats it. Long runs are done locally.
- **Manual**: the steps below, on 64-bit Windows, for every release. They're only for what a person has to see.
- Tests are written against the requirements, not the implementation. Every `REQ-` ID has at least one automated test: `plan.t` fails if one is missing, or if the table below doesn't match the tests.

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
| Requirement | Test | Kind | Runs on |
|---|---|---|---|
| [REQ-001](requirements.md#req-001) | `records.t`: every field of an entry is kept | Unit | Linux |
| [REQ-001](requirements.md#req-001) | `records.t`: shots the form cannot show are kept | Unit | Linux |
| [REQ-001](requirements.md#req-001) | `records.t`: a birth date is kept as written | Unit | Linux |
| [REQ-001](requirements.md#req-001) | `fuzz.t`: random actions never damage the records | Fuzz | Linux |
| [REQ-002](requirements.md#req-002) | `records.t`: required names | Unit | Linux |
| [REQ-003](requirements.md#req-003) | `records.t`: a new entry is added and saved | Unit | Linux |
| [REQ-003](requirements.md#req-003) | `records.t`: another pet of the same owner is a new entry | Unit | Linux |
| [REQ-004](requirements.md#req-004) | `records.t`: the selected entry is updated in place | Unit | Linux |
| [REQ-004](requirements.md#req-004) | `records.t`: updating from the search results and the admin list | Unit | Linux |
| [REQ-004](requirements.md#req-004) | `records.t`: sorting keeps the selected entry | Unit | Linux |
| [REQ-005](requirements.md#req-005) | `records.t`: a changed name renames the entry or adds a new one | Unit | Linux |
| [REQ-006](requirements.md#req-006) | `records.t`: stray spaces do not make a new pet | Unit | Linux |
| [REQ-006](requirements.md#req-006) | `records.t`: an existing pet is only changed from its own entry | Unit | Linux |
| [REQ-006](requirements.md#req-006) | `records.t`: a pet stored twice can be edited through either entry | Unit | Linux |
| [REQ-007](requirements.md#req-007) | `records.t`: nothing changed | Unit | Linux |
| [REQ-008](requirements.md#req-008) | `records.t`: a new entry is added and saved | Unit | Linux |
| [REQ-008](requirements.md#req-008) | `records.t`: the user is told only after the entry is saved | Unit | Linux |
| [REQ-009](requirements.md#req-009) | `records.t`: new pet for the same owner | Unit | Linux |
| [REQ-009](requirements.md#req-009) | `records.t`: new pet for the owner of a boarded one | Unit | Linux |
| [REQ-010](requirements.md#req-010) | `records.t`: known values are suggested | Unit | Linux |
| [REQ-011](requirements.md#req-011) | `records.t`: unsaved changes are never dropped silently | Unit | Linux |
| [REQ-011](requirements.md#req-011) | `records.t`: a new pet does not silently drop pet details | Unit | Linux |
| [REQ-011](requirements.md#req-011) | `search.t`: unsaved changes stop a search | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: names match from their start, sorted | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: search text is taken literally | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: the first match is shown | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: a row picked while searching stays selected | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: a new search replaces a running one | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: opening the admin list ends the search | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: other fields match anywhere | Unit | Linux |
| [REQ-012](requirements.md#req-012) | `search.t`: an entry is listed once, however often it matches | Unit | Linux |
| [REQ-013](requirements.md#req-013) | `search.t`: an empty search is refused | Unit | Linux |
| [REQ-014](requirements.md#req-014) | `search.t`: no match | Unit | Linux |
| [REQ-015](requirements.md#req-015) | `search.t`: a search can be cancelled | Unit | Linux |
| [REQ-016](requirements.md#req-016) | `health.t`: vaccination dates are marked | Unit | Linux |
| [REQ-017](requirements.md#req-017) | `health.t`: vaccination dates are marked | Unit | Linux |
| [REQ-018](requirements.md#req-018) | `health.t`: age outside the accepted range is marked | Unit | Linux |
| [REQ-018](requirements.md#req-018) | `health.t`: a two-digit birth year is understood | Unit | Linux |
| [REQ-019](requirements.md#req-019) | `health.t`: stay history | Unit | Linux |
| [REQ-019](requirements.md#req-019) | `health.t`: stays sort by date, however the year is written | Unit | Linux |
| [REQ-020](requirements.md#req-020) | `health.t`: a boarded pet is locked | Unit | Linux |
| [REQ-020](requirements.md#req-020) | `records.t`: a boarded pet's shots, birth date and notes can change | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing checks the pet in | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: a pet that left today can come back today | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: sorting before printing keeps the pet in the form | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing from the search results | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: printing from the admin list | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `printing.t`: a missing in date does not hide a new stay | Unit | Linux |
| [REQ-021](requirements.md#req-021) | `fuzz.t`: random actions never damage the records | Fuzz | Linux |
| [REQ-021](requirements.md#req-021) | Manual 2 | Manual | Windows |
| [REQ-022](requirements.md#req-022) | `printing.t`: printing asks before it adds a stay to an open one | Unit | Linux |
| [REQ-022](requirements.md#req-022) | `printing.t`: a pet listed with two open stays is asked about once | Unit | Linux |
| [REQ-023](requirements.md#req-023) | `printing.t`: one slip for several pets of one owner | Unit | Linux |
| [REQ-024](requirements.md#req-024) | `printing.t`: a slip for several pets is confirmed | Unit | Linux |
| [REQ-025](requirements.md#req-025) | `printing.t`: pets of different owners are refused | Unit | Linux |
| [REQ-026](requirements.md#req-026) | `printing.t`: when printing is refused | Unit | Linux |
| [REQ-027](requirements.md#req-027) | `printing.t`: when printing is refused | Unit | Linux |
| [REQ-028](requirements.md#req-028) | `printing.t`: chosen services are marked | Unit | Linux |
| [REQ-029](requirements.md#req-029) | `printing.t`: the slip shows text as entered | Unit | Linux |
| [REQ-029](requirements.md#req-029) | `windows.t`: a slip opens in the browser | Integration | Windows |
| [REQ-030](requirements.md#req-030) | `admin.t`: admin mode needs the password | Unit | Linux |
| [REQ-031](requirements.md#req-031) | `admin.t`: the admin sees who is boarded | Unit | Linux |
| [REQ-031](requirements.md#req-031) | `admin.t`: in dates sort by date | Unit | Linux |
| [REQ-032](requirements.md#req-032) | `admin.t`: checking pets out | Unit | Linux |
| [REQ-032](requirements.md#req-032) | `admin.t`: the admin list follows the main list | Unit | Linux |
| [REQ-032](requirements.md#req-032) | `admin.t`: only the pet that was picked is changed | Unit | Linux |
| [REQ-033](requirements.md#req-033) | `admin.t`: checking pets out | Unit | Linux |
| [REQ-034](requirements.md#req-034) | `admin.t`: the oldest open stay is checked out first | Unit | Linux |
| [REQ-035](requirements.md#req-035) | `admin.t`: deleting needs confirmation | Unit | Linux |
| [REQ-035](requirements.md#req-035) | `admin.t`: the admin list follows the main list | Unit | Linux |
| [REQ-035](requirements.md#req-035) | `admin.t`: only the pet that was picked is changed | Unit | Linux |
| [REQ-036](requirements.md#req-036) | `admin.t`: changing the password | Unit | Linux |
| [REQ-037](requirements.md#req-037) | `admin.t`: changing the password | Unit | Linux |
| [REQ-038](requirements.md#req-038) | `admin.t`: logging out | Unit | Linux |
| [REQ-039](requirements.md#req-039) | `instances.t`: changes from another computer are loaded | Integration | Linux |
| [REQ-040](requirements.md#req-040) | `instances.t`: the admin decides | Integration | Linux |
| [REQ-041](requirements.md#req-041) | `instances.t`: the admin asks another computer to save | Integration | Linux |
| [REQ-041](requirements.md#req-041) | `instances.t`: the admin asks all other computers | Integration | Linux |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request saves the database | Integration | Linux |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request never saves over newer records | Integration | Linux |
| [REQ-042](requirements.md#req-042) | `instances.t`: a request only writes records that differ | Integration | Linux |
| [REQ-042](requirements.md#req-042) | `instances.t`: a message nobody answers does not hold up a request | Integration | Linux |
| [REQ-043](requirements.md#req-043) | `instances.t`: unsaved work is asked about first | Integration | Linux |
| [REQ-044](requirements.md#req-044) | `instances.t`: one instance per computer | Integration | Linux |
| [REQ-044](requirements.md#req-044) | `instances.t`: a second start shows the running window | Integration | Linux |
| [REQ-044](requirements.md#req-044) | `main.t`: a second start on the same computer | Integration | Linux |
| [REQ-044](requirements.md#req-044) | `windows.t`: a second start shows the running program | Integration | Windows |
| [REQ-078](requirements.md#req-078) | `main.t`: the program looks for an update when it starts | Integration | Linux |
| [REQ-078](requirements.md#req-078) | `windows.t`: a new installation works | Integration | Windows |
| [REQ-079](requirements.md#req-079) | `updates.t`: a check without internet | Unit | Linux |
| [REQ-079](requirements.md#req-079) | `updates.t`: checking does not hold anything up | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `installer.t`: the program and its setup have the same version | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: the version and where things are | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: only a newer version is an update | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: a usable answer | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: what a check asks | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: an offer that waited an hour is not followed | Unit | Linux |
| [REQ-080](requirements.md#req-080) | `updates.t`: an offer answered after an hour | Unit | Linux |
| [REQ-081](requirements.md#req-081) | `fuzz.t`: updates were offered along the way | Fuzz | Linux |
| [REQ-081](requirements.md#req-081) | `updates.t`: an update is offered at a free moment | Unit | Linux |
| [REQ-081](requirements.md#req-081) | `updates.t`: nothing is offered in a minimized window | Unit | Linux |
| [REQ-081](requirements.md#req-081) | `updates.t`: no offer right after a key press | Unit | Linux |
| [REQ-082](requirements.md#req-082) | `updates.t`: the offer | Unit | Linux |
| [REQ-082](requirements.md#req-082) | Manual 5 | Manual | Windows |
| [REQ-083](requirements.md#req-083) | `main.t`: closing the program while an update is offered | Integration | Linux |
| [REQ-083](requirements.md#req-083) | `updates.t`: the offer | Unit | Linux |
| [REQ-083](requirements.md#req-083) | `windows.t`: Later installs nothing | Integration | Windows |
| [REQ-083](requirements.md#req-083) | Manual 5 | Manual | Windows |
| [REQ-084](requirements.md#req-084) | `updates.t`: the offer | Unit | Linux |
| [REQ-084](requirements.md#req-084) | `updates.t`: an offer that waited an hour is not followed | Unit | Linux |
| [REQ-084](requirements.md#req-084) | `updates.t`: an offer answered after an hour | Unit | Linux |
| [REQ-085](requirements.md#req-085) | `updates.t`: the download can be cancelled | Unit | Linux |
| [REQ-085](requirements.md#req-085) | `updates.t`: an installation | Unit | Linux |
| [REQ-086](requirements.md#req-086) | `installer.t`: an update is installed without a question | Unit | Linux |
| [REQ-086](requirements.md#req-086) | `installer.t`: the setup can replace the running program | Unit | Linux |
| [REQ-086](requirements.md#req-086) | `main.t`: an update, in the real program | Integration | Linux |
| [REQ-086](requirements.md#req-086) | `updates.t`: an installation | Unit | Linux |
| [REQ-086](requirements.md#req-086) | `updates.t`: only the setup shows a window | Unit | Linux |
| [REQ-086](requirements.md#req-086) | `windows.t`: the program installs an update | Integration | Windows |
| [REQ-086](requirements.md#req-086) | Manual 5 | Manual | Windows |
| [REQ-087](requirements.md#req-087) | `installer.t`: the program opens again after an update | Unit | Linux |
| [REQ-087](requirements.md#req-087) | `windows.t`: the program installs an update | Integration | Windows |
| [REQ-087](requirements.md#req-087) | Manual 5 | Manual | Windows |
| [REQ-088](requirements.md#req-088) | `support.t`: the Help menu | Unit | Linux |
| [REQ-088](requirements.md#req-088) | `support.t`: the version and its release notes | Unit | Linux |
| [REQ-088](requirements.md#req-088) | Manual 5 | Manual | Windows |
| [REQ-088](requirements.md#req-088) | Manual 6 | Manual | Windows |
| [REQ-089](requirements.md#req-089) | `support.t`: the version and its release notes | Unit | Linux |
| [REQ-089](requirements.md#req-089) | Manual 6 | Manual | Windows |
| [REQ-090](requirements.md#req-090) | `support.t`: when a check last succeeded | Unit | Linux |
| [REQ-091](requirements.md#req-091) | `support.t`: the Help menu | Unit | Linux |
| [REQ-091](requirements.md#req-091) | `support.t`: what the window says | Unit | Linux |
| [REQ-091](requirements.md#req-091) | Manual 6 | Manual | Windows |
| [REQ-092](requirements.md#req-092) | `storage.t`: the log is written as the program runs | Integration | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: what the file holds | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: the log of the running program | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: Email Support | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: an empty or missing log folder | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: a support file that cannot be made | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: a folder and an email that cannot be opened | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `support.t`: support files have a folder of their own | Unit | Linux |
| [REQ-092](requirements.md#req-092) | `windows.t`: a support file is made | Integration | Windows |
| [REQ-092](requirements.md#req-092) | Manual 6 | Manual | Windows |

### 3. Non-functional requirements
| Requirement | Test | Kind | Runs on |
|---|---|---|---|
| [REQ-045](requirements.md#req-045) | `admin.t`: changing the password | Unit | Linux |
| [REQ-046](requirements.md#req-046) | `admin.t`: typed passwords are hidden | Unit | Linux |
| [REQ-047](requirements.md#req-047) | `storage.t`: a damaged database is refused | Integration | Linux |
| [REQ-047](requirements.md#req-047) | `storage.t`: a database damaged later is refused | Integration | Linux |
| [REQ-048](requirements.md#req-048) | `storage.t`: only curl uses the network, to reach GitHub | Integration | Linux |
| [REQ-048](requirements.md#req-048) | `support.t`: Email Support | Unit | Linux |
| [REQ-048](requirements.md#req-048) | `updates.t`: what a check asks | Unit | Linux |
| [REQ-049](requirements.md#req-049) | `main.t`: a normal run | Integration | Linux |
| [REQ-049](requirements.md#req-049) | `main.t`: no run without a log | Integration | Linux |
| [REQ-049](requirements.md#req-049) | `storage.t`: logs | Integration | Linux |
| [REQ-050](requirements.md#req-050) | `main.t`: an unreadable database stops the start | Integration | Linux |
| [REQ-050](requirements.md#req-050) | `main.t`: cleaning up can fail | Integration | Linux |
| [REQ-050](requirements.md#req-050) | `main.t`: no run without a log | Integration | Linux |
| [REQ-050](requirements.md#req-050) | `records.t`: failures in form helpers are logged, not fatal | Unit | Linux |
| [REQ-050](requirements.md#req-050) | `window.t`: an error in a button or menu is shown and logged | Unit | Linux |
| [REQ-050](requirements.md#req-050) | `instances.t`: an unknown request is ignored | Unit | Linux |
| [REQ-051](requirements.md#req-051) | `storage.t`: logs | Integration | Linux |
| [REQ-052](requirements.md#req-052) | `admin.t`: changing the password | Unit | Linux |
| [REQ-053](requirements.md#req-053) | `storage.t`: saving keeps recent backups | Integration | Linux |
| [REQ-054](requirements.md#req-054) | `storage.t`: saving keeps recent backups | Integration | Linux |
| [REQ-055](requirements.md#req-055) | `storage.t`: a new installation starts empty | Integration | Linux |
| [REQ-055](requirements.md#req-055) | `windows.t`: a new installation works | Integration | Windows |
| [REQ-056](requirements.md#req-056) | `admin.t`: failures reach the user | Unit | Linux |
| [REQ-056](requirements.md#req-056) | `instances.t`: a marker file that cannot be made | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `instances.t`: failures reach the user | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `main.t`: an unreadable database stops the start | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `printing.t`: failures reach the user | Unit | Linux |
| [REQ-056](requirements.md#req-056) | `storage.t`: a damaged database is refused | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `storage.t`: a database damaged later is refused | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `storage.t`: a failed save reaches the user | Integration | Linux |
| [REQ-056](requirements.md#req-056) | `window.t`: an error in a button or menu is shown and logged | Unit | Linux |
| [REQ-056](requirements.md#req-056) | `records.t`: a failed save is reported | Unit | Linux |
| [REQ-056](requirements.md#req-056) | `records.t`: shots that cannot be read are reported | Unit | Linux |
| [REQ-057](requirements.md#req-057) | `main.t`: an unreadable database stops the start | Integration | Linux |
| [REQ-057](requirements.md#req-057) | `storage.t`: a damaged database is refused | Integration | Linux |
| [REQ-057](requirements.md#req-057) | `storage.t`: a database damaged later is refused | Integration | Linux |
| [REQ-057](requirements.md#req-057) | `storage.t`: a failed save reaches the user | Integration | Linux |
| [REQ-057](requirements.md#req-057) | `records.t`: a failed save is reported | Unit | Linux |
| [REQ-058](requirements.md#req-058) | `main.t`: starting after a crash | Integration | Linux |
| [REQ-059](requirements.md#req-059) | `instances.t`: losing the database file offers a retry | Integration | Linux |
| [REQ-059](requirements.md#req-059) | `instances.t`: losing the marker file offers a retry | Integration | Linux |
| [REQ-060](requirements.md#req-060) | `window.t`: closing the window | Unit | Linux |
| [REQ-060](requirements.md#req-060) | `updates.t`: closing with unsaved changes can be refused | Unit | Linux |
| [REQ-061](requirements.md#req-061) | `window.t`: closing the window | Unit | Linux |
| [REQ-062](requirements.md#req-062) | `storage.t`: a failed save reaches the user | Integration | Linux |
| [REQ-062](requirements.md#req-062) | `storage.t`: the records on disk are complete throughout a save | Integration | Linux |
| [REQ-062](requirements.md#req-062) | `storage.t`: a failed reload keeps the entries | Integration | Linux |
| [REQ-063](requirements.md#req-063) | `storage.t`: empty rows are left out | Integration | Linux |
| [REQ-064](requirements.md#req-064) | `storage.t`: nothing else happens during a save or a sort | Integration | Linux |
| [REQ-064](requirements.md#req-064) | `instances.t`: changes wait until an open message is closed | Integration | Linux |
| [REQ-064](requirements.md#req-064) | `instances.t`: a request waits until an open message or list is closed | Integration | Linux |
| [REQ-064](requirements.md#req-064) | `fuzz.t`: random actions never damage the records | Fuzz | Linux |
| [REQ-064](requirements.md#req-064) | `storage.t`: a save during a save is refused | Integration | Linux |
| [REQ-065](requirements.md#req-065) | `installer.t`: batch files have Windows line ends | Unit | Linux |
| [REQ-065](requirements.md#req-065) | `windows.t`: a new installation works | Integration | Windows |
| [REQ-065](requirements.md#req-065) | Manual 1 | Manual | Windows |
| [REQ-066](requirements.md#req-066) | `main.t`: a normal run | Integration | Linux |
| [REQ-067](requirements.md#req-067) | `main.t`: a normal run | Integration | Linux |
| [REQ-067](requirements.md#req-067) | `windows.t`: a slip opens in the browser | Integration | Windows |
| [REQ-068](requirements.md#req-068) | `installer.t`: everything the app needs is installed, and nothing else | Unit | Linux |
| [REQ-068](requirements.md#req-068) | `installer.t`: the build puts everything the app needs in that Perl | Unit | Linux |
| [REQ-068](requirements.md#req-068) | `windows.t`: a new installation works | Integration | Windows |
| [REQ-068](requirements.md#req-068) | Manual 1 | Manual | Windows |
| [REQ-069](requirements.md#req-069) | `installer.t`: customer data survives upgrades and uninstalls | Unit | Linux |
| [REQ-069](requirements.md#req-069) | `windows.t`: the program installs an update | Integration | Windows |
| [REQ-069](requirements.md#req-069) | `windows.t`: the upgrade from 1.0 and 1.1 | Integration | Windows |
| [REQ-069](requirements.md#req-069) | Manual 3 | Manual | Windows |
| [REQ-070](requirements.md#req-070) | `installer.t`: customer data survives upgrades and uninstalls | Unit | Linux |
| [REQ-070](requirements.md#req-070) | `installer.t`: the user can have the data deleted too | Unit | Linux |
| [REQ-070](requirements.md#req-070) | `windows.t`: the records and the password survive uninstalling | Integration | Windows |
| [REQ-070](requirements.md#req-070) | `windows.t`: all data is deleted after two questions | Integration | Windows |
| [REQ-070](requirements.md#req-070) | `windows.t`: the upgrade from 1.0 and 1.1 | Integration | Windows |
| [REQ-070](requirements.md#req-070) | Manual 4 | Manual | Windows |
| [REQ-071](requirements.md#req-071) | `installer.t`: the previous version leaves no program files | Unit | Linux |
| [REQ-071](requirements.md#req-071) | `windows.t`: the upgrade from 1.0 and 1.1 | Integration | Windows |
| [REQ-071](requirements.md#req-071) | Manual 3 | Manual | Windows |
| [REQ-072](requirements.md#req-072) | `installer.t`: a newer version is not replaced | Unit | Linux |
| [REQ-072](requirements.md#req-072) | `windows.t`: an older setup changes nothing | Integration | Windows |
| [REQ-073](requirements.md#req-073) | `installer.t`: every change has to build a working installer | Unit | Linux |
| [REQ-074](requirements.md#req-074) | `installer.t`: a version tag makes a draft release | Unit | Linux |
| [REQ-074](requirements.md#req-074) | `installer.t`: the setup has a file name that GitHub keeps | Unit | Linux |
| [REQ-075](requirements.md#req-075) | `installer.t`: a version tag makes a draft release | Unit | Linux |
| [REQ-076](requirements.md#req-076) | `installer.t`: a version tag makes a draft release | Unit | Linux |
| [REQ-077](requirements.md#req-077) | `installer.t`: an upgrade and a reinstallation are called that | Unit | Linux |
| [REQ-077](requirements.md#req-077) | `installer.t`: an update is installed without a question | Unit | Linux |
| [REQ-077](requirements.md#req-077) | `windows.t`: the upgrade from 1.0 and 1.1 | Integration | Windows |
| [REQ-077](requirements.md#req-077) | Manual 3 | Manual | Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a valid signature is accepted | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: anything else is refused | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a failed write is told from a wrong signature | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: a file that cannot be read is an error | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: checking a signature leaves no temporary file | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: openssl runs without a window | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `crypto.t`: without that function, as on Linux | Unit | Linux, Windows |
| [REQ-093](requirements.md#req-093) | `main.t`: an update, in the real program | Integration | Linux |
| [REQ-093](requirements.md#req-093) | `updates.t`: a wrong signature | Unit | Linux |
| [REQ-093](requirements.md#req-093) | `updates.t`: an installation | Unit | Linux |
| [REQ-093](requirements.md#req-093) | `windows.t`: the installed openssl signs and encrypts | Integration | Windows |
| [REQ-093](requirements.md#req-093) | `windows.t`: a setup signed by another never starts | Integration | Windows |
| [REQ-093](requirements.md#req-093) | Manual 5 | Manual | Windows |
| [REQ-094](requirements.md#req-094) | `updates.t`: a usable answer | Unit | Linux |
| [REQ-094](requirements.md#req-094) | `updates.t`: a release without its files is not offered | Unit | Linux |
| [REQ-095](requirements.md#req-095) | `updates.t`: a release without its files is not offered | Unit | Linux |
| [REQ-095](requirements.md#req-095) | `updates.t`: a minimized window comes back for a message | Unit | Linux |
| [REQ-095](requirements.md#req-095) | `updates.t`: a wrong signature | Unit | Linux |
| [REQ-095](requirements.md#req-095) | `windows.t`: a setup signed by another never starts | Integration | Windows |
| [REQ-096](requirements.md#req-096) | `updates.t`: the version and where things are | Unit | Linux |
| [REQ-096](requirements.md#req-096) | `updates.t`: a check without internet | Unit | Linux |
| [REQ-096](requirements.md#req-096) | `updates.t`: an installation | Unit | Linux |
| [REQ-096](requirements.md#req-096) | Manual 5 | Manual | Windows |
| [REQ-097](requirements.md#req-097) | `updates.t`: an unusable answer is refused | Unit | Linux |
| [REQ-097](requirements.md#req-097) | `updates.t`: random answers never break anything | Unit | Linux |
| [REQ-097](requirements.md#req-097) | `updates.t`: the offer | Unit | Linux |
| [REQ-098](requirements.md#req-098) | `crypto.t`: only the private key of the certificate opens a file | Unit | Linux, Windows |
| [REQ-098](requirements.md#req-098) | `crypto.t`: a file that cannot be encrypted is not written | Unit | Linux, Windows |
| [REQ-098](requirements.md#req-098) | `crypto.t`: a file that does not fit on the disk is not left | Unit | Linux, Windows |
| [REQ-098](requirements.md#req-098) | `crypto.t`: openssl runs without a window | Unit | Linux, Windows |
| [REQ-098](requirements.md#req-098) | `crypto.t`: without that function, as on Linux | Unit | Linux, Windows |
| [REQ-098](requirements.md#req-098) | `support.t`: what the file holds | Unit | Linux |
| [REQ-098](requirements.md#req-098) | `windows.t`: the installed openssl signs and encrypts | Integration | Windows |
| [REQ-098](requirements.md#req-098) | `windows.t`: a support file is made | Integration | Windows |
| [REQ-098](requirements.md#req-098) | Manual 6 | Manual | Windows |
| [REQ-099](requirements.md#req-099) | `crypto.t`: the plain text is never in a file | Unit | Linux, Windows |
| [REQ-099](requirements.md#req-099) | `crypto.t`: a file that cannot be encrypted is not written | Unit | Linux, Windows |
| [REQ-099](requirements.md#req-099) | `support.t`: a support file that cannot be made | Unit | Linux |
| [REQ-100](requirements.md#req-100) | `support.t`: what the file holds | Unit | Linux |
| [REQ-100](requirements.md#req-100) | `windows.t`: a support file is made | Integration | Windows |
| [REQ-101](requirements.md#req-101) | `standards / secrets`: the secret scan of every change | Integration | Linux |
| [REQ-102](requirements.md#req-102) | `storage.t`: only curl uses the network, to reach GitHub | Integration | Linux |
| [REQ-102](requirements.md#req-102) | `updates.t`: what a check asks | Unit | Linux |
| [REQ-103](requirements.md#req-103) | `support.t`: what the window says | Unit | Linux |
| [REQ-103](requirements.md#req-103) | Manual 6 | Manual | Windows |
| [REQ-104](requirements.md#req-104) | `installer.t`: uninstalling deletes support files | Unit | Linux |
| [REQ-104](requirements.md#req-104) | `support.t`: support files that are a day old go | Unit | Linux |
| [REQ-104](requirements.md#req-104) | `support.t`: what cannot be deleted does no harm | Unit | Linux |
| [REQ-104](requirements.md#req-104) | `support.t`: every check for an update deletes them | Unit | Linux |
| [REQ-104](requirements.md#req-104) | `windows.t`: a support file is made | Integration | Windows |
| [REQ-105](requirements.md#req-105) | `updates.t`: a check without internet | Unit | Linux |
| [REQ-105](requirements.md#req-105) | `updates.t`: a setup that fails | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `main.t`: closing the program during a download ends curl | Integration | Linux |
| [REQ-106](requirements.md#req-106) | `main.t`: an update while the window is minimized | Integration | Linux |
| [REQ-106](requirements.md#req-106) | `updates.t`: nothing is offered in a minimized window | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `updates.t`: a download that fails | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `updates.t`: a setup that fails | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `updates.t`: closing the program ends curl | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `updates.t`: the program is closed during the offer, the download and the installation | Unit | Linux |
| [REQ-106](requirements.md#req-106) | `windows.t`: a setup signed by another never starts | Integration | Windows |
| [REQ-106](requirements.md#req-106) | Manual 5 | Manual | Windows |
| [REQ-107](requirements.md#req-107) | `updates.t`: a minimized window comes back for a message | Unit | Linux |
| [REQ-107](requirements.md#req-107) | `updates.t`: a download that fails | Unit | Linux |
| [REQ-107](requirements.md#req-107) | `updates.t`: a setup that fails | Unit | Linux |
| [REQ-107](requirements.md#req-107) | Manual 5 | Manual | Windows |
| [REQ-108](requirements.md#req-108) | `updates.t`: an unusable answer is refused | Unit | Linux |
| [REQ-108](requirements.md#req-108) | `updates.t`: a check without internet | Unit | Linux |
| [REQ-108](requirements.md#req-108) | `updates.t`: a check that fails is only logged | Unit | Linux |
| [REQ-109](requirements.md#req-109) | `updates.t`: checking does not hold anything up | Unit | Linux |
| [REQ-109](requirements.md#req-109) | `updates.t`: no offer right after a key press | Unit | Linux |
| [REQ-109](requirements.md#req-109) | `updates.t`: only the setup shows a window | Unit | Linux |
| [REQ-110](requirements.md#req-110) | `main.t`: an update, in the real program | Integration | Linux |
| [REQ-110](requirements.md#req-110) | `main.t`: an update while the window is minimized | Integration | Linux |
| [REQ-110](requirements.md#req-110) | `updates.t`: an installation | Unit | Linux |
| [REQ-110](requirements.md#req-110) | `updates.t`: closing with unsaved changes can be refused | Unit | Linux |
| [REQ-110](requirements.md#req-110) | `updates.t`: the program is closed during the offer, the download and the installation | Unit | Linux |
| [REQ-110](requirements.md#req-110) | Manual 5 | Manual | Windows |
| [REQ-111](requirements.md#req-111) | `main.t`: closing the window while a message is open | Integration | Linux |
| [REQ-111](requirements.md#req-111) | `window.t`: a message keeps the program open | Unit | Linux |
| [REQ-112](requirements.md#req-112) | `storage.t`: the shared files keep their format | Integration | Linux |
