#!/bin/bash

set -u

echo "========================================"
echo "Start local backup: $(date '+%Y-%m-%d %H:%M:%S')"
echo "========================================"

backup_folder="${1:-}"
log_folder="/home/azdad/log"
errors="$log_folder/backup-error.txt"

if [[ -z "$backup_folder" ]]; then
    echo "ERROR: Please specify the backup destination."
    echo "Usage: $0 /path/to/backup [-sendNotification]"
    exit 1
fi

mkdir -p "$log_folder" "$backup_folder"

# Initialize error log
: > "$errors"

# Run backup and display ALL output in console,
# but save ONLY errors to the error file.
run_backup() {
    local description="$1"
    shift

    echo
    echo "========================================"
    echo "Starting: $description"
    echo "========================================"

    # Capture stderr separately while displaying it in console.
    "$@" 2> >(tee -a "$errors" >&2)

    local status=$?

    if [[ $status -ne 0 ]]; then
        echo "ERROR: $description failed (exit code: $status)" | tee -a "$errors"
    else
        echo "SUCCESS: $description completed"
    fi

    return "$status"
}

failures=0

# GCOM
mkdir -p "$backup_folder/gcom"

run_backup "rsync GCOM" \
    rsync -av --no-compress --partial \
    --rsync-path="sudo rsync" \
    azdad@192.168.100.70:/home/azdad/files \
    "$backup_folder/gcom/" || ((failures+=1))

# MISE
# mkdir -p "$backup_folder/mise"
# run_backup "rsync MISE" \
#     rsync -avz --partial \
#     azdad@192.168.100.130:/home/azdad/files \
#     "$backup_folder/mise/" || ((failures+=1))

# ORANGEBW
mkdir -p "$backup_folder/orangebw"

run_backup "rsync ORANGEBW" \
    rsync -avz --partial \
    azdad@192.168.100.121:/home/azdad/files \
    "$backup_folder/orangebw/" || ((failures+=1))

# DB GCOM
mkdir -p "$backup_folder/db_gcom"

run_backup "rsync DB GCOM" \
    rsync -av --no-compress --partial --progress \
    azdad@192.168.100.120:/home/azdad/backup/mysqldump/ \
    "$backup_folder/db_gcom/" || ((failures+=1))

# DB ORANGEBW
mkdir -p "$backup_folder/db_orangebw"

run_backup "rsync DB ORANGEBW" \
    rsync -avz --partial \
    azdad@192.168.100.121:/home/azdad/backup/db/ \
    "$backup_folder/db_orangebw/" || ((failures+=1))

# Final report
echo
echo "========================================"
echo "BACKUP FINISHED: $(date '+%Y-%m-%d %H:%M:%S')"
echo "Failed operations: $failures"
echo "========================================"

# Send error attachment only if errors exist
if [[ -s "$errors" ]]; then
    echo "Errors found. Sending error log..."

    curl -f -F "file=@$errors" \
        http://utils.3gcominside.com/sendEmailAttachement/a.azdad@3gcom-int.com/backup_error
else
    echo "No errors found. No error email required."
fi

# Optional notification
if [[ "${2:-}" == "-sendNotification" ]]; then
    echo "Sending backup notification..."

    curl -f -u admin:admin \
        http://utils.3gcominside.com/sendEmail/a.azdad@3gcom-int.com/backup_script
fi

exit "$(( failures > 0 ? 1 : 0 ))"
