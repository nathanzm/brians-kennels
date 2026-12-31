# Requirements

Keywords: **SHALL** (mandatory), **SHALL NOT** (prohibited), **SHOULD** / **SHOULD NOT** (recommended / discouraged), and **MAY** (optional), as in RFC 2119 and RFC 8174. They're normative only in uppercase; text without one is context, not a requirement.

Each row holds one requirement with one keyword, so it can be tested on its own. IDs are permanent: never reuse or renumber them, and mark a dropped requirement "Removed" instead of deleting its row.

## 1. Scope
- **Purpose:** keep a kennel's customer and pet records, track which pets are boarded, and print a slip for each stay.
- **Users:** kennel staff, who add pets, search and print; and the admin, who also checks pets out and deletes entries.
- **Terms:**
  - An **entry** is one pet with its owner, shots, notes and stays.
  - A **stay** has an in date and, once the pet has left, an out date. A pet whose latest stay has no out date is **boarded**.
  - A **slip** is the printed page that goes with a boarded pet.
  - The **records** are all entries together, stored on disk in the database.
  - An **update** is a release that's newer than the installed version.
  - A **support file** is a copy of the records and the logs that helps the maintainer find a problem.
  - The **maintainer** publishes the releases and answers requests for help.
  - Two computers or more **share** records when a file-syncing program keeps their data folders the same.
- **Out of scope:** billing, reservations, syncing the files itself, and encrypting the records.

## 2. Functional requirements

### 2.1 Entries
*As staff, I want to keep one entry per pet, so that I can find an owner's details at every visit.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-001"></a>REQ-001 | The system SHALL keep every field of an entry exactly as entered across saving and restarting. | Owner, address, three phone numbers, pet details, vet, notes, shots, stays. A shot the form can't show, or a birth date that isn't a full date, is kept as it is |
| <a name="req-002"></a>REQ-002 | The system SHALL refuse to save an entry that lacks the owner's last name, first name or the pet's name. | |
| <a name="req-003"></a>REQ-003 | The system SHALL add a new entry when the owner and pet aren't in the records yet. | |
| <a name="req-004"></a>REQ-004 | The system SHALL update the selected entry in place when it's changed and saved. | |
| <a name="req-005"></a>REQ-005 | The system SHALL ask whether to rename the selected entry or add a new one when its owner's or pet's name was changed. | A renamed entry keeps its stays; a new one starts without any. Not asked after the pet's fields were cleared (REQ-009), or when only capital letters change |
| <a name="req-006"></a>REQ-006 | The system SHALL refuse to save over an existing pet that isn't the selected entry. | Same owner and pet name, ignoring case and spaces around them. Happens when a stored pet is typed in again instead of selected, or another pet is renamed to it. Saving would overwrite its entry and lose its stays, or store it twice |
| <a name="req-007"></a>REQ-007 | The system SHOULD tell the user when there's nothing to save. | For example, when someone presses Add/Save without having changed anything |
| <a name="req-008"></a>REQ-008 | The system SHALL write the records to disk as soon as an entry is saved. | |
| <a name="req-009"></a>REQ-009 | The system SHALL let the user clear the pet's fields but keep the owner's, to add another pet of the same owner. | The "New Pet Entry" button. Works for a boarded pet too |
| <a name="req-010"></a>REQ-010 | The system SHOULD suggest values already in the records while the user types. | |
| <a name="req-011"></a>REQ-011 | The system SHALL ask before it drops unsaved changes. | |

### 2.2 Search
*As staff, I want to find a pet quickly, so that an owner isn't kept waiting.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-012"></a>REQ-012 | The system SHALL let the user search one chosen field, or all fields at once. | Choices: last, first and pet name, address, phone, in date, out date. Other fields, such as city, breed, vet and notes, are only searched together with all the rest. Names match from their start and sort the results; the rest matches anywhere. Ignores case, takes the text literally, and lists an entry once |
| <a name="req-013"></a>REQ-013 | The system SHALL refuse an empty search. | |
| <a name="req-014"></a>REQ-014 | The system SHALL tell the user when nothing matches. | |
| <a name="req-015"></a>REQ-015 | The system SHALL let the user cancel a running search. | |

### 2.3 Health and stays
*As staff, I want to see problems at a glance, so that no pet is boarded without its shots.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-016"></a>REQ-016 | The system SHALL mark a shot that's due today or overdue, or whose date can't be read. | Red |
| <a name="req-017"></a>REQ-017 | The system SHALL mark a shot that's still valid. | Green |
| <a name="req-018"></a>REQ-018 | The system SHALL mark a birth date that makes the pet 17 weeks or younger, or 10 years or older. | A year counts as 365 days |
| <a name="req-019"></a>REQ-019 | The system SHALL show all stays of the selected pet. | |
| <a name="req-020"></a>REQ-020 | The system SHALL NOT let staff change a boarded pet's entry, except its shots, birth date and notes. | The admin can |

### 2.4 Printing
*As staff, I want one step to check a pet in and print its slip.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-021"></a>REQ-021 | The system SHALL record a new stay, starting from when the slip is printed for a pet that isn't already boarded. | Also when its history has out dates without an in date |
| <a name="req-022"></a>REQ-022 | The system SHALL ask whether to start a new stay when a slip is printed for a pet that's already boarded. | The admin may not have set its out date yet. A new stay is the default; the other choice prints the slip again. Not asked if the pet was checked in today |
| <a name="req-023"></a>REQ-023 | The system SHALL print one slip for several selected pets of the same owner. | |
| <a name="req-024"></a>REQ-024 | The system SHALL ask for confirmation before it prints one slip for several pets. | Names the pets, and which of them start a new stay |
| <a name="req-025"></a>REQ-025 | The system SHALL refuse to print one slip for pets of different owners. | |
| <a name="req-026"></a>REQ-026 | The system SHALL refuse to print while there are unsaved changes. | |
| <a name="req-027"></a>REQ-027 | The system SHALL refuse to print when no entry is selected. | |
| <a name="req-028"></a>REQ-028 | The system SHALL show the chosen services on the slip. | Groom, walk, playgroup |
| <a name="req-029"></a>REQ-029 | The system SHALL show every character of an entry's text on the slip. | Pet details are in capitals. Including accents and characters that mean something in HTML |

### 2.5 Admin
*As the admin, I want check-out and deletion behind a password, so that staff can't do them by accident.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-030"></a>REQ-030 | The system SHALL open the admin features only after the correct admin password is entered. | |
| <a name="req-031"></a>REQ-031 | The system SHALL list the boarded pets for the admin. | |
| <a name="req-032"></a>REQ-032 | The system SHALL let the admin set the out date of the selected boarded pets. | |
| <a name="req-033"></a>REQ-033 | The system SHALL refuse an out date before the in date. | |
| <a name="req-034"></a>REQ-034 | The system SHALL refuse an out date for a stay while an older stay of the same pet is open. | Both can be checked out together |
| <a name="req-035"></a>REQ-035 | The system SHALL delete entries only after the admin confirms. | |
| <a name="req-036"></a>REQ-036 | The system SHALL change the admin password only when the current one is entered correctly. | |
| <a name="req-037"></a>REQ-037 | The system SHALL change the admin password only when the new one is entered the same way twice. | It can't be empty |
| <a name="req-038"></a>REQ-038 | The system SHALL close the admin features when the admin logs out. | |

### 2.6 Several computers
*As the admin, I want to work on the same records as the front desk, so that we can work together and every copy of the customer data stays in sync.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-039"></a>REQ-039 | The system SHALL load records changed by another computer and tell staff about it. | Checked every 2 seconds |
| <a name="req-040"></a>REQ-040 | The system SHALL let the admin choose whether to load records changed by another computer. | |
| <a name="req-041"></a>REQ-041 | The system SHALL let the admin ask all other computers to save. | |
| <a name="req-042"></a>REQ-042 | The system SHALL save the records when another computer asks and there are no unsaved changes. | Loads newer records first. Leaves the file alone when it already holds the same entries |
| <a name="req-043"></a>REQ-043 | The system SHALL ask the user to finish unsaved changes when another computer asks for a save. | It then saves |
| <a name="req-044"></a>REQ-044 | The system SHALL refuse to run twice at once on the same computer. | It shows the window of the one that's running |

### 2.7 Updates
*As staff, I want fixes to arrive with as few steps as possible, so that a known problem is fixed in a timely manner and features can be upgraded.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-078"></a>REQ-078 | The system SHALL check for an update when it starts. | |
| <a name="req-079"></a>REQ-079 | The system SHALL check for an update once an hour while it stays open. | A front-desk computer may run for weeks |
| <a name="req-080"></a>REQ-080 | The system SHALL offer only the release that's marked as the latest on GitHub, and only when it's an update. | The maintainer chooses which release is marked. A pre-release can't be. 1.10 is newer than 1.9 |
| <a name="req-081"></a>REQ-081 | The system SHALL offer an update only when there are no unsaved changes and no other question is open. | |
| <a name="req-082"></a>REQ-082 | The update message SHOULD urge the user to install the update now instead of later. | The message names the new version. It says that the records and settings are kept, and that Windows may ask for permission and an administrator's password. "Update Now" is the default; the other choice is "Later" |
| <a name="req-083"></a>REQ-083 | The system SHALL install an update only after the user agrees. | |
| <a name="req-084"></a>REQ-084 | The system SHALL offer an update again at the next check when it wasn't installed. | After "Later", a cancelled download or a failure |
| <a name="req-085"></a>REQ-085 | The system SHALL let the user cancel the download of an update. | A progress bar shows how far it is |
| <a name="req-086"></a>REQ-086 | The system SHALL install an update without asking anything else once it's downloaded. | The setup only shows its progress. Windows itself asks for permission |
| <a name="req-087"></a>REQ-087 | The system SHALL open again by itself once an update is installed. | |

### 2.8 Support
*As staff, I want to ask for help with as few steps as possible, so that a problem is solved quickly.*

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-088"></a>REQ-088 | The system SHALL show the installed version under Help > About. | |
| <a name="req-089"></a>REQ-089 | The system SHOULD link to the installed version's release notes under Help > About. | On GitHub, in the user's browser |
| <a name="req-090"></a>REQ-090 | The system SHOULD show under Help > About when an update check last succeeded. | Otherwise nobody would notice when checks keep failing |
| <a name="req-091"></a>REQ-091 | The system SHALL show the support email address under Help > Contact Support. | support@nathanzmorse.com. It can be copied, for computers without a mail program |
| <a name="req-092"></a>REQ-092 | The system SHALL let the user send a support file to the maintainer. | With as few steps as possible. It holds the records and all logs, but not the backups |

## 3. Non-functional requirements

### 3.1 Security
| ID | Requirement | Notes |
|---|---|---|
| <a name="req-045"></a>REQ-045 | The system SHALL store the admin password only as a salted, slow hash. | PBKDF2, HMAC-SHA-512, 210,000 rounds |
| <a name="req-046"></a>REQ-046 | The system SHALL hide passwords while they're typed. | |
| <a name="req-047"></a>REQ-047 | The system SHALL refuse to load records whose columns aren't the expected ones. | Also when they change while running |
| <a name="req-093"></a>REQ-093 | The system SHALL run a downloaded setup only when the maintainer's signature on it is valid. | An SSH signature with an Ed25519 key that's only used for releases. The program contains the public key |
| <a name="req-094"></a>REQ-094 | The system SHALL NOT offer an update whose release lacks the setup or its signature. | It's logged |
| <a name="req-095"></a>REQ-095 | The system SHALL warn the user, and ask them to report it, when an update's setup or signature is missing or its signature isn't valid. | It can be a mistake in the release or an attack. The message says that nothing was installed, and how to contact the maintainer |
| <a name="req-096"></a>REQ-096 | The system SHALL keep a downloaded setup where other Windows users can't change it. | The user's own temp folder, so that nobody can swap it after the check. Administrators still could |
| <a name="req-097"></a>REQ-097 | The system SHALL NOT show any text it loads from GitHub, except a version number. | That text isn't signed |
| <a name="req-098"></a>REQ-098 | The system SHALL encrypt every support file so that only the maintainer can open it. | With a public key. Only the maintainer has the private one |
| <a name="req-099"></a>REQ-099 | The system SHALL NOT write the contents of a support file to disk unencrypted. | The zip is built in memory. The records and logs it's made from aren't encrypted |
| <a name="req-100"></a>REQ-100 | The system SHALL NOT put the admin password or its hash in a support file. | |
| <a name="req-101"></a>REQ-101 | The private keys for releases and support files SHALL NOT be stored on GitHub. | So that someone who takes over the GitHub account can't run code on the kennel's computers or open support files. Both have a passphrase |

### 3.2 Privacy
The records and logs hold customers' names, addresses and phone numbers. They're kept until the user deletes them, or, for backups and logs, until newer ones replace them. A support file stays on the user's computer for a day, and with the maintainer until the problem is solved.

| ID | Requirement | Notes |
|---|---|---|
| <a name="req-048"></a>REQ-048 | The system SHALL NOT send anything over a network, except requests to GitHub to look for and download updates. | The user sends support files with their own mail program, and opens the release notes in their browser |
| <a name="req-102"></a>REQ-102 | An update request SHALL NOT contain anything about the records, the user or the computer. | As with any website, GitHub still sees the internet address and the time, and that the request is about this program |
| <a name="req-103"></a>REQ-103 | The system SHALL say what a support file contains before it creates one. | The details of all customers. It's in the Contact Support window, so it isn't an extra step |
| <a name="req-104"></a>REQ-104 | The system SHALL delete a support file from the user's computer once it's a day old. | While the program is open, or when it starts next. A day leaves time to send it. Uninstalling deletes it too |

### 3.3 Logging
| ID | Requirement | Notes |
|---|---|---|
| <a name="req-049"></a>REQ-049 | The system SHALL write a separate log for each run. | Messages, warnings and errors, in the `log` folder |
| <a name="req-050"></a>REQ-050 | The system SHALL log every error. | If the log can't be written, the program says so and doesn't start |
| <a name="req-051"></a>REQ-051 | The system SHALL keep only the most recent logs. | 21, counting the current one |
| <a name="req-052"></a>REQ-052 | The system SHALL NOT log a password or its hash. | |
| <a name="req-105"></a>REQ-105 | The system SHALL log every check for an update and each step of installing one. | Up to the start of the setup |

### 3.4 Reliability
| ID | Requirement | Notes |
|---|---|---|
| <a name="req-053"></a>REQ-053 | The system SHALL keep a copy of the previous records every time it saves. | In the `backup` folder |
| <a name="req-054"></a>REQ-054 | The system SHALL keep only the most recent copies. | 21 |
| <a name="req-055"></a>REQ-055 | The system SHALL work with a database with no entries. | A new installation |
| <a name="req-056"></a>REQ-056 | The system SHOULD report an error to the user when it happens. | Minor ones, such as a shot's date that can't be read, are only logged |
| <a name="req-057"></a>REQ-057 | The system SHALL tell the user when reading or saving the database fails. | |
| <a name="req-058"></a>REQ-058 | The system SHALL start when the user opens it after a crash, without manual cleanup. | At the first try |
| <a name="req-059"></a>REQ-059 | The system SHALL let the user retry or quit when it can't read the files in its data folder while running. | The database, and the marker file that tells other computers it's running. Both are checked every 2 seconds. For example, Google Drive may have one locked while it syncs, or Excel while the database is open in it |
| <a name="req-060"></a>REQ-060 | The system SHALL ask the user whether to quit anyway or cancel when they close it with unsaved changes. | |
| <a name="req-061"></a>REQ-061 | The system SHALL NOT close while it's saving. | |
| <a name="req-062"></a>REQ-062 | The system SHALL keep the previous records until the new ones are completely written. | A crash or a full disk during a save loses only the change being saved |
| <a name="req-063"></a>REQ-063 | The system SHALL leave out empty rows when it loads the records. | Only commas, or only in and out dates. Spreadsheet programs add the former |
| <a name="req-064"></a>REQ-064 | The system SHALL finish an action before it handles the next click or loads changes from another computer. | A running search can still be cancelled |
| <a name="req-106"></a>REQ-106 | The system SHALL keep the installed version working when an update can't be downloaded, verified or started. | Also when the user answers No to Windows' question. If the setup itself breaks off, running it again repairs the program |
| <a name="req-107"></a>REQ-107 | The system SHALL tell the user when an update they agreed to fails. | And how to contact the maintainer |
| <a name="req-108"></a>REQ-108 | The system SHALL work without an internet connection. | A failed check is only logged |
| <a name="req-109"></a>REQ-109 | The system SHALL NOT interrupt or delay the user's work to check for updates. | |
| <a name="req-110"></a>REQ-110 | The system SHALL NOT let the user cancel an update once its installation has started. | The setup removes the old version first, so stopping halfway could leave a broken program |
| <a name="req-111"></a>REQ-111 | The system SHALL NOT close while a message is open. | It shows the message instead. Otherwise the program would go on running without a window. Only an update may close it then |

### 3.5 Performance
None. One kennel's records are small, and a progress bar shows longer steps.

### 3.6 Compatibility
| ID | Requirement | Notes |
|---|---|---|
| <a name="req-065"></a>REQ-065 | The system SHALL run on 64-bit Windows. | |
| <a name="req-066"></a>REQ-066 | The system MAY run on Linux, for development and testing. | Ubuntu 24.04; opening the slip works only on Windows |
| <a name="req-112"></a>REQ-112 | A 1.x release SHALL NOT change the format of the files that computers share. | Records, password, slip template and marker files. The computers don't all update at the same time |

### 3.7 Operations
| ID | Requirement | Notes |
|---|---|---|
| <a name="req-067"></a>REQ-067 | The system SHALL delete the last slip from disk when it closes. | |
| <a name="req-068"></a>REQ-068 | The installer SHALL contain everything the program needs. | Including Perl |
| <a name="req-069"></a>REQ-069 | The installer SHALL keep existing records and the admin password when it upgrades. | |
| <a name="req-070"></a>REQ-070 | The uninstaller SHALL keep the records and the admin password, unless the user confirms twice that all data can be deleted. | Both questions default to No. The backups and logs are deleted too. On shared records, the other computers lose them as well |
| <a name="req-071"></a>REQ-071 | The installer SHALL remove the previous version's program files when it upgrades. | Including its Perl |
| <a name="req-072"></a>REQ-072 | The installer SHALL refuse to replace a newer version of the program. | The same version can be installed again, to repair it |
| <a name="req-073"></a>REQ-073 | The project SHALL accept a change only when a working installer can be built from it. | Checked on Windows for every pull request. Working means that the file is a Windows program, installs, starts the program and uninstalls. The installer can be downloaded from the check |
| <a name="req-074"></a>REQ-074 | A release tag SHALL create an unpublished release with the installer built from that tag. | For example, `v1.1`. A person does the manual checks with that installer, signs it and then publishes the release |
| <a name="req-075"></a>REQ-075 | A release tag SHALL be refused when it differs from the installer's version. | |
| <a name="req-076"></a>REQ-076 | A release tag SHALL be refused when its code isn't merged. | So that nothing is released without passing the checks |
| <a name="req-077"></a>REQ-077 | The installer SHALL say whether it upgrades or reinstalls the program, and name the versions, before it replaces an installed version, unless the program started it for an update. | The update message has already named the new version |
