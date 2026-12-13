#!/usr/bin/env bash
# Builds the server, copies it and the bot to play:/opt/snapracers-gallery and
# installs the service and timer. The settings file and token are made by hand
# (see README.md).
set -euo pipefail

cd "$(dirname "$0")/../.."
tools/build-server.sh
rsync -a --delete build/server/ play:/opt/snapracers-gallery/server/
rsync -a tools/gallery/gallery_bot.py play:/opt/snapracers-gallery/
rsync -a tools/gallery/snapracers-gallery.service tools/gallery/snapracers-gallery.timer play:/tmp/
ssh play 'sudo install -m 644 /tmp/snapracers-gallery.service /tmp/snapracers-gallery.timer /etc/systemd/system/ \
	&& rm /tmp/snapracers-gallery.service /tmp/snapracers-gallery.timer \
	&& sudo systemctl daemon-reload'
echo "Installed. Enable with: ssh play sudo systemctl enable --now snapracers-gallery.timer"
