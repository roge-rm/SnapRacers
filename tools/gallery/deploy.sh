#!/usr/bin/env bash
# Builds the server from a release tag, copies it and the bot to
# play:/opt/snapracers-gallery and installs the services and timer. The users,
# folders, settings and token are made by hand (see README.md).
set -euo pipefail

cd "$(dirname "$0")/../.."
tag=$(git describe --exact-match --tags --match 'v*' HEAD 2>/dev/null) \
	|| { echo "HEAD isn't a v* release tag; check one out first." >&2; exit 1; }
if [ -n "$(git status --porcelain)" ]; then
	echo "The tree has changes; deploy from a clean checkout of $tag." >&2
	exit 1
fi

tools/build-server.sh
rsync -a --delete build/server/ play:/opt/snapracers-gallery/server/
rsync -a tools/gallery/gallery_bot.py play:/opt/snapracers-gallery/
tmp=$(ssh play mktemp -d)
rsync -a tools/gallery/snapracers-gallery.service tools/gallery/snapracers-gallery-check.service \
	tools/gallery/snapracers-gallery.timer "play:$tmp/"
ssh play "sudo install -m 644 $tmp/snapracers-gallery.service $tmp/snapracers-gallery-check.service \
	$tmp/snapracers-gallery.timer /etc/systemd/system/ \
	&& sudo systemctl daemon-reload; status=\$?; rm -rf $tmp; exit \$status"
echo "Installed $tag. Enable with: ssh play sudo systemctl enable --now snapracers-gallery.timer"
