# Brian's Kennels

A Windows desktop program that keeps a kennel's customer and pet records, tracks who is boarded, and prints a slip for each stay.

## Install

Download `Brians-Kennels-Setup-<version>.exe` from this repository's latest release and run it on 64-bit Windows. Nothing else has to be installed.

The setup isn't signed, so Windows may say "Windows protected your PC". If you downloaded the setup from this repository's releases, select **More info**, then **Run anyway**.

The program finds newer versions by itself and offers to install them. Choose **Update Now**, and **Yes** when Windows asks about an app from an unknown publisher. It needs an administrator's password on accounts without administrator rights. You can also run a newer setup over the old one.

## Use

Start **Brian's Kennels** from the Start menu.

- **Add or change a pet:** fill in the form and save. Last name, first name and pet name are required.
- **Check a pet in:** select its entry and print. Printing records the stay and opens the slip in your browser.
- **Check a pet out:** log in from the **Admin** menu, open the admin list, pick the pet and set its out date.

The admin password starts as `admin`. Change it right after installing: **Admin > Change Password**.

**Help > About** shows the version, a link to what's new, and when the program last looked for updates. **Help > Contact Support** creates an encrypted support file and opens a new email in Gmail to send it with.

To use the same records on two or more computers, keep the `gdrive` folder of all installations in sync with a file-syncing program. The program tells you when another computer changed something.

## Guarantees

- Your records stay on your computer unless you send them. The program connects only to GitHub, to look for updates and download them. GitHub sees your internet address and the time, as with any website, but nothing about you, your customers or your records.
- **Help > Contact Support** can create a support file with all your customer records and logs. It's encrypted so that only the developer can open it, and it goes nowhere until you send it yourself. The program deletes it after a day.
- An update is only installed when you agree to it and it's signed with the developer's key.
- Upgrading and uninstalling keep your customer records and your admin password. When you uninstall, you can choose to delete them, the backups and the logs too.
- Every save first keeps a copy of the previous records in the `backup` folder. The most recent copies are kept and older ones are deleted.
- The records are an ordinary CSV file, `gdrive\database.csv`, that any spreadsheet program can read. It isn't encrypted, so anyone who can use the computer can read it. The admin password only protects the admin features inside the program.
- The `log` folder holds the customer details you worked on, for troubleshooting. Look through a log before sending it to anyone.

## Security

Report vulnerabilities privately to the repository owner.

## License

[MIT](license.txt). It doesn't cover the Brian's Kennels name, logo and pictures.
