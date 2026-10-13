# Gas Tracker Privacy Policy

Last updated: October 13, 2026

Gas Tracker ("the app") is a personal fuel and charging log. This policy explains what it does with your information. The short version: your data stays on your phone, and the app has no accounts, ads or tracking.

## What the app stores

The app stores the vehicles and fill-ups you enter (dates, amounts, prices, distances, and optional notes, station, fuel grade, octane or charging details) and your settings (units, currency, theme). This is kept in private storage on your device.

## What the app sends, and where

By default, nothing leaves your phone. The app has no account system, no analytics, no advertising and no crash-reporting service, and it does not send anything to the developer.

The app can make backups, but only if you set that up:

- **Folder backup.** You choose a folder with Android's file picker. The app writes a backup file there. If that folder belongs to a cloud app on your phone (for example Google Drive, OneDrive, Dropbox or Nextcloud), that app's own privacy policy applies to the file once it is there.
- **Server backup.** You type in the web address of a server you control (for example a NAS that supports WebDAV), plus a username and password. The app connects to that address over HTTPS and uploads backup files. Plain, non-secure addresses are refused. The password is stored on your phone, encrypted with a key held in Android's secure keystore, and is never written into a backup file.

Backup files are plain text (JSON) containing your vehicles, fill-ups and display settings. Anyone who can open the place where you saved them can read them, so choose destinations accordingly.

## Permissions

- **Internet and network state:** only used to reach a backup server you configured.
- **Run at startup and keep awake briefly:** only used so scheduled backups you turned on can run in the background.

The app does not ask for your location, contacts, camera, microphone, photos or files.

## Android's own backup

Your phone may include this app's data in its built-in Google backup, depending on your device settings. That is handled by Android and your Google account, not by this app. The saved server password is excluded from it.

## Your choices

You can export your data as CSV at any time, delete all fill-ups or any vehicle from within the app, remove a backup destination, or uninstall the app to remove everything it stores on your phone. Backups you made yourself stay where you put them until you delete them.

## Children

The app is a general-purpose tool and is not directed at children.

## Changes

If this policy changes, the date above will change with it.

## Contact

[Your name] - [your contact email]
