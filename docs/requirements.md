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
  - Two computers or more **share** records when a file-syncing program keeps their data folders the same.
- **Out of scope:** billing, reservations, syncing the files itself, and encrypting the records.

## 2. Functional requirements

### 2.1 Entries
*As staff, I want to keep one entry per pet, so that I can find an owner's details at every visit.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-001 | The system SHALL keep every field of an entry exactly as entered across saving and restarting. | Owner, address, three phone numbers, pet details, vet, notes, shots, stays. A shot the form can't show, or a birth date that isn't a full date, is kept as it is |
| REQ-002 | The system SHALL refuse to save an entry that lacks the owner's last name, first name or the pet's name. | |
| REQ-003 | The system SHALL add a new entry when the owner and pet aren't in the records yet. | |
| REQ-004 | The system SHALL update the selected entry in place when it's changed and saved. | |
| REQ-005 | The system SHALL ask whether to rename the selected entry or add a new one when its owner's or pet's name was changed. | A renamed entry keeps its stays; a new one starts without any. Not asked after the pet's fields were cleared (REQ-009), or when only capital letters change |
| REQ-006 | The system SHALL refuse to save over an existing pet that isn't the selected entry. | Same owner and pet name, ignoring case and spaces around them. Happens when a stored pet is typed in again instead of selected, or another pet is renamed to it. Saving would overwrite its entry and lose its stays, or store it twice |
| REQ-007 | The system SHOULD tell the user when there's nothing to save. | For example, when someone presses Add/Save without having changed anything |
| REQ-008 | The system SHALL write the records to disk as soon as an entry is saved. | |
| REQ-009 | The system SHALL let the user clear the pet's fields but keep the owner's, to add another pet of the same owner. | The "New Pet Entry" button. Works for a boarded pet too |
| REQ-010 | The system SHOULD suggest values already in the records while the user types. | |
| REQ-011 | The system SHALL ask before it drops unsaved changes. | |

### 2.2 Search
*As staff, I want to find a pet quickly, so that an owner isn't kept waiting.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-012 | The system SHALL let the user search one chosen field, or all fields at once. | Choices: last, first and pet name, address, phone, in date, out date. Other fields, such as city, breed, vet and notes, are only searched together with all the rest. Names match from their start and sort the results; the rest matches anywhere. Ignores case, takes the text literally, and lists an entry once |
| REQ-013 | The system SHALL refuse an empty search. | |
| REQ-014 | The system SHALL tell the user when nothing matches. | |
| REQ-015 | The system SHALL let the user cancel a running search. | |

### 2.3 Health and stays
*As staff, I want to see problems at a glance, so that no pet is boarded without its shots.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-016 | The system SHALL mark a shot that's due today or overdue, or whose date can't be read. | Red |
| REQ-017 | The system SHALL mark a shot that's still valid. | Green |
| REQ-018 | The system SHALL mark a birth date that makes the pet 17 weeks or younger, or 10 years or older. | A year counts as 365 days |
| REQ-019 | The system SHALL show all stays of the selected pet. | |
| REQ-020 | The system SHALL NOT let staff change a boarded pet's entry, except its shots, birth date and notes. | The admin can |

### 2.4 Printing
*As staff, I want one step to check a pet in and print its slip.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-021 | The system SHALL record a new stay, starting from when the slip is printed for a pet that isn't already boarded. | Also when its history has out dates without an in date |
| REQ-022 | The system SHALL ask whether to start a new stay when a slip is printed for a pet that's already boarded. | The admin may not have set its out date yet. A new stay is the default; the other choice prints the slip again. Not asked if the pet was checked in today |
| REQ-023 | The system SHALL print one slip for several selected pets of the same owner. | |
| REQ-024 | The system SHALL ask for confirmation before it prints one slip for several pets. | Names the pets, and which of them start a new stay |
| REQ-025 | The system SHALL refuse to print one slip for pets of different owners. | |
| REQ-026 | The system SHALL refuse to print while there are unsaved changes. | |
| REQ-027 | The system SHALL refuse to print when no entry is selected. | |
| REQ-028 | The system SHALL show the chosen services on the slip. | Groom, walk, playgroup |
| REQ-029 | The system SHALL show every character of an entry's text on the slip. | Pet details are in capitals. Including accents and characters that mean something in HTML |

### 2.5 Admin
*As the admin, I want check-out and deletion behind a password, so that staff can't do them by accident.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-030 | The system SHALL open the admin features only after the correct admin password is entered. | |
| REQ-031 | The system SHALL list the boarded pets for the admin. | |
| REQ-032 | The system SHALL let the admin set the out date of the selected boarded pets. | |
| REQ-033 | The system SHALL refuse an out date before the in date. | |
| REQ-034 | The system SHALL refuse an out date for a stay while an older stay of the same pet is open. | Both can be checked out together |
| REQ-035 | The system SHALL delete entries only after the admin confirms. | |
| REQ-036 | The system SHALL change the admin password only when the current one is entered correctly. | |
| REQ-037 | The system SHALL change the admin password only when the new one is entered the same way twice. | It can't be empty |
| REQ-038 | The system SHALL close the admin features when the admin logs out. | |

### 2.6 Several computers
*As the admin, I want to work on the same records as the front desk, so that we can work together and every copy of the customer data stays in sync.*

| ID | Requirement | Notes |
|---|---|---|
| REQ-039 | The system SHALL load records changed by another computer and tell staff about it. | Checked every 2 seconds |
| REQ-040 | The system SHALL let the admin choose whether to load records changed by another computer. | |
| REQ-041 | The system SHALL let the admin ask all other computers to save. | |
| REQ-042 | The system SHALL save the records when another computer asks and there are no unsaved changes. | Loads newer records first. Leaves the file alone when it already holds the same entries |
| REQ-043 | The system SHALL ask the user to finish unsaved changes when another computer asks for a save. | It then saves |
| REQ-044 | The system SHALL refuse to run twice at once on the same computer. | It shows the window of the one that's running |

## 3. Non-functional requirements

### 3.1 Security
| ID | Requirement | Notes |
|---|---|---|
| REQ-045 | The system SHALL store the admin password only as a salted, slow hash. | PBKDF2, HMAC-SHA-512, 210,000 rounds |
| REQ-046 | The system SHALL hide passwords while they're typed. | |
| REQ-047 | The system SHALL refuse to load records whose columns aren't the expected ones. | Also when they change while running |

### 3.2 Privacy
The records and logs hold customers' names, addresses and phone numbers. They're kept until the user deletes them, or, for backups and logs, until newer ones replace them.

| ID | Requirement | Notes |
|---|---|---|
| REQ-048 | The system SHALL NOT send anything over a network. | |

### 3.3 Logging
| ID | Requirement | Notes |
|---|---|---|
| REQ-049 | The system SHALL write a separate log for each run. | Messages, warnings and errors, in the `log` folder |
| REQ-050 | The system SHALL log every error. | If the log can't be written, the program says so and doesn't start |
| REQ-051 | The system SHALL keep only the most recent logs. | 21, counting the current one |
| REQ-052 | The system SHALL NOT log a password or its hash. | |

### 3.4 Reliability
| ID | Requirement | Notes |
|---|---|---|
| REQ-053 | The system SHALL keep a copy of the previous records every time it saves. | In the `backup` folder |
| REQ-054 | The system SHALL keep only the most recent copies. | 21 |
| REQ-055 | The system SHALL work with a database with no entries. | A new installation |
| REQ-056 | The system SHOULD report an error to the user when it happens. | Minor ones, such as a shot's date that can't be read, are only logged |
| REQ-057 | The system SHALL tell the user when reading or saving the database fails. | |
| REQ-058 | The system SHALL start when the user opens it after a crash, without manual cleanup. | At the first try |
| REQ-059 | The system SHALL let the user retry or quit when it can't read the files in its data folder while running. | The database, and the marker file that tells other computers it's running. Both are checked every 2 seconds. For example, Google Drive may have one locked while it syncs, or Excel while the database is open in it |
| REQ-060 | The system SHALL ask the user whether to quit anyway or cancel when they close it with unsaved changes. | |
| REQ-061 | The system SHALL NOT close while it's saving. | |
| REQ-062 | The system SHALL keep the previous records until the new ones are completely written. | A crash or a full disk during a save loses only the change being saved |
| REQ-063 | The system SHALL leave out empty rows when it loads the records. | Only commas, or only in and out dates. Spreadsheet programs add the former |
| REQ-064 | The system SHALL finish an action before it handles the next click or loads changes from another computer. | A running search can still be cancelled |

### 3.5 Performance
None. One kennel's records are small, and a progress bar shows longer steps.

### 3.6 Compatibility
| ID | Requirement | Notes |
|---|---|---|
| REQ-065 | The system SHALL run on 64-bit Windows. | |
| REQ-066 | The system MAY run on Linux, for development and testing. | Ubuntu 24.04; opening the slip works only on Windows |

### 3.7 Operations
| ID | Requirement | Notes |
|---|---|---|
| REQ-067 | The system SHALL delete the last slip from disk when it closes. | |
| REQ-068 | The installer SHALL contain everything the program needs. | Including Perl |
| REQ-069 | The installer SHALL keep existing records and the admin password when it upgrades. | |
| REQ-070 | The uninstaller SHALL keep the records and the admin password. | |
| REQ-071 | The installer SHALL remove the previous Perl when it upgrades. | |
| REQ-072 | The installer SHALL refuse to replace a newer version of the program. | The same version can be installed again, to repair it |
