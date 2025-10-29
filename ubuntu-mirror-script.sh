#!/bin/bash

# === Configuration ===
ARCH="amd64"
UBUNTU_DIST="noble"
UBUNTU_SECTIONS="main,restricted,universe,multiverse"
UBUNTU_PROTO="http"
UBUNTU_HOST="archive.ubuntu.com"
UBUNTU_ROOT="/ubuntu"
UBUNTU_MIRROR_DIR="/Ubuntu-Repository"
LOGFILE="/var/log/ubuntu-mirror-update.log"

# === Color Codes ===
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# === Start logging ===
exec > >(tee -a "$LOGFILE") 2>&1
echo -e "${CYAN}🕒 $(date '+%Y-%m-%d %H:%M:%S') — Starting Ubuntu 24.04 mirror update${NC}"

# === Ask user which suites to include ===
echo -e "${CYAN}🔧 You can choose additional suites to mirror:${NC}"
echo -ne "${CYAN}🔐 Include security updates? [y/N]: ${NC}"
read INCLUDE_SECURITY
echo -ne "${CYAN}🔄 Include stable updates? [y/N]: ${NC}"
read INCLUDE_UPDATES
echo -ne "${CYAN}📦 Include backports? [y/N]: ${NC}"
read INCLUDE_BACKPORTS

# === Build suite list ===
SUITES=("$UBUNTU_DIST")
[[ "$INCLUDE_SECURITY" =~ ^[Yy]$ ]] && SUITES+=("${UBUNTU_DIST}-security")
[[ "$INCLUDE_UPDATES" =~ ^[Yy]$ ]] && SUITES+=("${UBUNTU_DIST}-updates")
[[ "$INCLUDE_BACKPORTS" =~ ^[Yy]$ ]] && SUITES+=("${UBUNTU_DIST}-backports")

# === Loop through suites ===
for SUITE in "${SUITES[@]}"; do
    echo -e "${BLUE}🔄 Syncing $SUITE...${NC}"
    TARGET_DIR="$UBUNTU_MIRROR_DIR/$SUITE"
    LOCKFILE="$TARGET_DIR/Archive-Update-in-Progress-ubuntu"
    TIMESTAMP_FILE="$TARGET_DIR/.last_update"

    # === Handle lock file ===
    if [ -f "$LOCKFILE" ]; then
        PID=$(pgrep -f "debmirror.*$SUITE")
        if [ -z "$PID" ]; then
            echo -e "${YELLOW}⚠️ Stale lock detected. Removing: $LOCKFILE${NC}"
            rm -f "$LOCKFILE"
        else
            echo -e "${YELLOW}⏳ debmirror is running with PID $PID.${NC}"
            echo -ne "${CYAN}❓ Do you want to kill it and continue? [y/N]: ${NC}"
            read CONFIRM
            if [[ "$CONFIRM" =~ ^[Yy]$ ]]; then
                echo -e "${RED}🛑 Killing process $PID...${NC}"
                kill -9 "$PID"
                rm -f "$LOCKFILE"
                echo -e "${GREEN}✅ Process killed. Continuing...${NC}"
            else
                echo -e "${RED}🚫 Aborting as requested.${NC}"
                continue
            fi
        fi
    fi

    mkdir -p "$TARGET_DIR"

    # === Run debmirror ===
    echo -e "${BLUE}🚀 Running debmirror for $SUITE...${NC}"
    START_TIME=$(date +%s)

    debmirror \
        --arch="$ARCH" \
        --dist="$SUITE" \
        --section="$UBUNTU_SECTIONS" \
        --method="$UBUNTU_PROTO" \
        --host="$UBUNTU_HOST" \
        --root="$UBUNTU_ROOT" \
        --progress \
        --ignore-release-gpg \
        --ignore-small-errors \
        --nosource \
        --getcontents \
        --passive \
        --rsync-options="--timeout=10" \
        "$TARGET_DIR"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✅ debmirror completed successfully...${NC}"
        END_TIME=$(date +%s)
        DURATION=$((END_TIME - START_TIME))
        DISK_USAGE=$(du -sh "$TARGET_DIR" 2>/dev/null | cut -f1)
        echo -e "${CYAN}📊 Duration: ${DURATION}s | Disk usage: $DISK_USAGE${NC}"
        echo "$(date +%s)" > "$TIMESTAMP_FILE"
    else
        echo -e "${RED}❌ debmirror failed for $SUITE...${NC}"
    fi

    echo -e "${BLUE}-----------------------------${NC}"
done

echo -e "${GREEN}🏁 All Ubuntu 24.04 suites processed.${NC}"
