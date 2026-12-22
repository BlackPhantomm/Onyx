#!/usr/bin/env bash
# Runs once when the codespace is made. Downloads each Phantom script into
# scripts/, as its own repo. Safe to run again: it never touches a script that
# is already there.
cd "$(dirname "$0")/.." || exit 1

OWNER="BlackPhantomm"
SCRIPTS="Phantom-Inventory Phantom-Doorlock PhantomFuel Phantom-Postal
Phantom-Weather Phantom-Protocol Phantom-AFK-Kicker StaffLog ServerPulse"

# Commits show as BlckPhantom, with GitHub's private email.
sign() {
    git -C "$1" config user.name "BlckPhantom"
    git -C "$1" config user.email "61260288+BlackPhantomm@users.noreply.github.com"
}

sign .
mkdir -p scripts
missing=""
for name in $SCRIPTS; do
    if [ -d "scripts/$name/.git" ]; then
        echo "$name: already here, left alone"
    elif git clone --quiet "https://github.com/$OWNER/$name.git" "scripts/$name"; then
        echo "$name: ready"
    else
        missing="$missing $name"
        continue
    fi
    sign "scripts/$name"
done

if [ -n "$missing" ]; then
    echo "Couldn't download:$missing. Run this again: bash .devcontainer/get-scripts.sh"
fi
