# Backup System


## Project Overview
This is a Bash-based backup tool that automatically creates compressed backups (tar.gz) of a user-specified folder, verifies them, and rotates old backups. It supports configuration via `backup.config`, logging, dry-run mode, lock-file to prevent concurrent runs, and basic restore & list features.


Why useful: Ensures important data is regularly saved, verified, and old copies removed to save disk space.


## How to Use


### Installation
1. Clone the repo or copy files to a folder.
2. Edit `backup.config` to set `BACKUP_DESTINATION` and other settings.
3. Make the script executable:


```bash
chmod +x backup.sh