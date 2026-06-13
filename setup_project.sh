#!/usr/bin/env bash
#
# ==============================================================================
#  setup_project.sh  -  "Project Factory" for the Student Attendance Tracker
# ==============================================================================
#  Purpose : Bootstrap (deploy) a complete project workspace from a single
#            command. This demonstrates Infrastructure as Code (IaC):
#            reproducible, efficient, and free of human error.
#
#  It will:
#    1. Build the exact directory architecture.
#    2. Generate all source files (attendance_checker.py, assets.csv,
#       config.json, reports.log).
#    3. Optionally update the attendance thresholds using read + sed.
#    4. Trap SIGINT (Ctrl+C): archive the work-in-progress, then clean up.
#    5. Run an environment health check for python3.
#
#  Target shell : bash on Linux (Ubuntu / WSL), GNU sed.
# ==============================================================================

# ------------------------------------------------------------------------------
# GLOBAL STATE
# ------------------------------------------------------------------------------
# These are declared up front so the trap handler (which can fire at ANY moment)
# always knows which directory and input name to clean up.
PROJECT_INPUT=""      # the {input} string the user types, e.g. "v1"
PROJECT_DIR=""        # the full parent directory name, e.g. attendance_tracker_v1

# ------------------------------------------------------------------------------
# TRAP HANDLER  -  Process Management & Error Cleanup
# ------------------------------------------------------------------------------
# This function runs ONLY if the user presses Ctrl+C (sends SIGINT) while the
# script is still working. It bundles whatever has been built so far into a
# .tar.gz archive, then deletes the half-finished directory so the workspace
# is never left in a broken, cluttered state.
cleanup_on_interrupt() {
    echo ""
    echo "=============================================================="
    echo "[SIGNAL] SIGINT (Ctrl+C) caught. Performing graceful shutdown."
    echo "=============================================================="

    # Only attempt cleanup if a project directory was actually created.
    if [ -n "$PROJECT_DIR" ] && [ -d "$PROJECT_DIR" ]; then
        archive_name="attendance_tracker_${PROJECT_INPUT}_archive.tar.gz"

        echo "[SIGNAL] Archiving current state into: ${archive_name}"
        tar -czf "$archive_name" "$PROJECT_DIR" 2>/dev/null

        echo "[SIGNAL] Removing incomplete directory: ${PROJECT_DIR}"
        rm -rf "$PROJECT_DIR"

        echo "[SIGNAL] Done. Recoverable archive saved as: ${archive_name}"
    else
        echo "[SIGNAL] No project directory existed yet. Nothing to clean up."
    fi

    # Exit code 130 is the conventional code for "terminated by Ctrl+C".
    exit 130
}

# Register the handler. From this line on, any Ctrl+C jumps to the function.
trap cleanup_on_interrupt SIGINT

# ------------------------------------------------------------------------------
# STEP 1 - DIRECTORY ARCHITECTURE
# ------------------------------------------------------------------------------
echo "=============================================================="
echo "   STUDENT ATTENDANCE TRACKER - PROJECT FACTORY"
echo "=============================================================="

# Ask the user for the {input} string that names the workspace.
read -p "Enter a name/tag for this build (e.g. v1): " PROJECT_INPUT

# Guard against an empty name, which would create a malformed directory.
if [ -z "$PROJECT_INPUT" ]; then
    echo "[ERROR] No build name was entered. Aborting."
    exit 1
fi

PROJECT_DIR="attendance_tracker_${PROJECT_INPUT}"

# ROBUSTNESS: handle the case where the directory already exists.
if [ -d "$PROJECT_DIR" ]; then
    echo "[WARN] Directory '${PROJECT_DIR}' already exists."
    read -p "       Overwrite it? (y/n): " overwrite_choice
    if [ "$overwrite_choice" = "y" ] || [ "$overwrite_choice" = "Y" ]; then
        rm -rf "$PROJECT_DIR"
        echo "[INFO] Old directory removed. Rebuilding from scratch."
    else
        echo "[INFO] Keeping existing directory. Aborting to avoid conflicts."
        exit 0
    fi
fi

echo "[STEP 1] Creating directory architecture..."

# Create the parent plus both sub-directories in one call.
# 'mkdir -p' will not error if a parent already exists.
# ROBUSTNESS: we check the exit status to catch permission-denied errors.
if ! mkdir -p "${PROJECT_DIR}/Helpers" "${PROJECT_DIR}/reports" 2>/dev/null; then
    echo "[ERROR] Could not create directories. Check your file permissions."
    exit 1
fi

echo "[STEP 1] Directory tree created successfully."

# ------------------------------------------------------------------------------
# STEP 2 - FILE GENERATION
# ------------------------------------------------------------------------------
# Each file is written with a "here-document" (cat << 'EOF').
# Using QUOTED 'EOF' means the text is written EXACTLY as-is, so nothing
# inside the Python code (like $ signs) gets accidentally expanded by bash.
echo "[STEP 2] Generating source files..."

# --- 2a. The main Python logic ------------------------------------------------
cat > "${PROJECT_DIR}/attendance_checker.py" << 'EOF'
import csv
import json
import os
from datetime import datetime

def run_attendance_check():
    # 1. Load Config
    with open('Helpers/config.json', 'r') as f:
        config = json.load(f)

    # 2. Archive old reports.log if it exists
    if os.path.exists('reports/reports.log'):
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        os.rename('reports/reports.log', f'reports/reports_{timestamp}.log.archive')

    # 3. Process Data
    with open('Helpers/assets.csv', mode='r') as f, open('reports/reports.log', 'w') as log:
        reader = csv.DictReader(f)
        total_sessions = config['total_sessions']

        log.write(f"--- Attendance Report Run: {datetime.now()} ---\n")

        for row in reader:
            name = row['Names']
            email = row['Email']
            attended = int(row['Attendance Count'])

            # Simple Math: (Attended / Total) * 100
            attendance_pct = (attended / total_sessions) * 100

            message = ""
            if attendance_pct < config['thresholds']['failure']:
                message = f"URGENT: {name}, your attendance is {attendance_pct:.1f}%. You will fail this class."
            elif attendance_pct < config['thresholds']['warning']:
                message = f"WARNING: {name}, your attendance is {attendance_pct:.1f}%. Please be careful."

            if message:
                if config['run_mode'] == "live":
                    log.write(f"[{datetime.now()}] ALERT SENT TO {email}: {message}\n")
                    print(f"Logged alert for {name}")
                else:
                    print(f"[DRY RUN] Email to {email}: {message}")

if __name__ == "__main__":
    run_attendance_check()
EOF

# --- 2b. The assets data (CSV) ------------------------------------------------
cat > "${PROJECT_DIR}/Helpers/assets.csv" << 'EOF'
Email,Names,Attendance Count,Absence Count
alice@example.com,Alice Johnson,14,1
bob@example.com,Bob Smith,7,8
charlie@example.com,Charlie Davis,4,11
diana@example.com,Diana Prince,15,0
EOF

# --- 2c. The configuration (JSON) ---------------------------------------------
cat > "${PROJECT_DIR}/Helpers/config.json" << 'EOF'
{
    "thresholds": {
        "warning": 75,
        "failure": 50
    },
    "run_mode": "live",
    "total_sessions": 15
}
EOF

# --- 2d. The reports log ------------------------------------------------------
cat > "${PROJECT_DIR}/reports/reports.log" << 'EOF'
--- Attendance Report Run: 2026-02-06 18:10:01.468726 ---
[2026-02-06 18:10:01.469363] ALERT SENT TO bob@example.com: URGENT: Bob Smith, your attendance is 46.7%. You will fail this class.
[2026-02-06 18:10:01.469424] ALERT SENT TO charlie@example.com: URGENT: Charlie Davis, your attendance is 26.7%. You will fail this class.
EOF

echo "[STEP 2] All source files generated."

# ------------------------------------------------------------------------------
# STEP 3 - DYNAMIC CONFIGURATION (read + sed, with validation)
# ------------------------------------------------------------------------------
CONFIG_FILE="${PROJECT_DIR}/Helpers/config.json"

echo "[STEP 3] Configuration setup."
read -p "Do you want to update the attendance thresholds? (y/n): " update_choice

if [ "$update_choice" = "y" ] || [ "$update_choice" = "Y" ]; then

    # --- Warning threshold ---
    read -p "Enter new WARNING threshold [default 75]: " new_warning
    if [ -z "$new_warning" ]; then
        new_warning=75   # fall back to default if the user just hits Enter
    fi
    # VALIDATION: must be digits only before we let it near sed.
    if ! [[ "$new_warning" =~ ^[0-9]+$ ]]; then
        echo "[ERROR] '${new_warning}' is not a valid number. Keeping default 75."
        new_warning=75
    fi

    # --- Failure threshold ---
    read -p "Enter new FAILURE threshold [default 50]: " new_failure
    if [ -z "$new_failure" ]; then
        new_failure=50
    fi
    if ! [[ "$new_failure" =~ ^[0-9]+$ ]]; then
        echo "[ERROR] '${new_failure}' is not a valid number. Keeping default 50."
        new_failure=50
    fi

    # IN-PLACE EDIT with sed (-i). The pattern finds the existing number after
    # the key and swaps in the new value, leaving the rest of the file intact.
    sed -i "s/\"warning\": [0-9]*/\"warning\": ${new_warning}/" "$CONFIG_FILE"
    sed -i "s/\"failure\": [0-9]*/\"failure\": ${new_failure}/" "$CONFIG_FILE"

    echo "[STEP 3] config.json updated -> warning=${new_warning}, failure=${new_failure}"
else
    echo "[STEP 3] Keeping default thresholds (warning=75, failure=50)."
fi

# ------------------------------------------------------------------------------
# STEP 4 - ENVIRONMENT VALIDATION (Health Check)
# ------------------------------------------------------------------------------
echo "[STEP 4] Running environment health check..."

# 'command -v python3' succeeds only if python3 is on the PATH.
if command -v python3 > /dev/null 2>&1; then
    py_version=$(python3 --version 2>&1)
    echo "[HEALTH] SUCCESS: python3 is installed (${py_version})."
else
    echo "[HEALTH] WARNING: python3 was not found on this system."
fi

# ------------------------------------------------------------------------------
# DONE
# ------------------------------------------------------------------------------
echo "=============================================================="
echo "[DONE] Project '${PROJECT_DIR}' is ready."
echo "       Structure:"
echo "         ${PROJECT_DIR}/"
echo "           |- attendance_checker.py"
echo "           |- Helpers/  (assets.csv, config.json)"
echo "           |- reports/  (reports.log)"
echo "=============================================================="
exit 0
