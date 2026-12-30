# Gallery bot

Reads the forum channel on Discord, and a week after a post it checks what's in it with the game and lists it at https://play.hunke.ws/gallery/. The list credits the poster's Discord display name.

## What counts in a post

- Only the poster's newest message with a .json, a .zip or a SNAPRACERS: code counts. Other people's messages are ignored, and the first message can be just a picture.
- Everything in that message is checked on its own: each `SNAPRACERS:` ... `.` code in the text, each .json (3 MB at most) and each .json inside each .zip (8 MB at most). A zip can hold 50 files, 1 MB each and 16 MB in all. Only the ones that pass are listed, up to 200 per post, and the same file twice is listed once.
- The week counts from that message, or from its last edit if later.
- A listed version stays listed. A newer message or an edit replaces it once it has waited its own week.
- Deleting the thread, or the message the listed version came from, takes the post off on the next run. If a newer version is already in the queue, the post waits for it: it's listed if anything in it passes, and taken off if not.
- A post where nothing passes isn't listed. It's checked again when there's a newer message or edit, or the checker's game version changes (the run after publish first sees the new version). The same goes for a post the checker crashes or times out on 3 times, and one that takes over 10 minutes to check in all.
- A message with a download that fails or only files that are too big is skipped until it's edited or a newer message comes.
- Fetch downloads at most 10 posts and 64 MB a run, oldest ready first. The rest wait for the next hour.
- Publish checks for at most 20 minutes a run, oldest in the queue first, and saves after each post. The rest wait for the next hour. One check stops after 30 seconds.
- Once a post is listed, fetch adds a checkered flag reaction to its first message. It comes off when the post does. If Discord won't take it (thread archived, missing permission) it's tried again a day later.

## Two parts

- `gallery_bot.py fetch` runs as `gallery` in `snapracers-gallery.service`. It has the token and the network. It downloads each post that's waited its week into the queue folder, and the ids of posts to take off go in the queue's `takedown.json`. It reads `index.json` in the output folder to know which posts get the flag, and the done folder to know which version of each post is listed. Once publish has listed or rejected a queued version, fetch deletes its queue file.
- `gallery_bot.py publish` runs as `gallery-check` in `snapracers-gallery-check.service`, started when fetch works. It has no network and can't see the token or fetch's state. It opens the zips in memory, runs the game's checker on each code and file, and writes `index.json` and `items/` in the output folder. In the done folder it writes `<thread id>.json` with the listed version and its last decision, and `game.json` with the checker's game version.

`index.json` is version 2: `{"version": 2, "posts": [{"id", "title", "by", "posted", "added", "items": [{"kind", "name", "about", "game", "file", "size"}]}]}`, newest post first. `posted` is the current Discord message date and `added` is when the bot published that version.

Posts can also include `uploaded` for the first accepted message and `updated` for the last message or edit that changed the files. Older posts can have `first_posted` for the earliest known message when the original upload date is missing. All dates are UTC.

New item files are `items/<thread id>-<n>-<hash>.json`. The hash changes when the checked file changes. Older files keep their names until the bot publishes a replacement. The checker adds a design signature to each item, including older files on the next run. The game compares `signature` and up to eight `previous` signatures with saved designs to show downloads and updates.

## Setup on the VPS

    sudo useradd -r -s /usr/sbin/nologin gallery
    sudo useradd -r -s /usr/sbin/nologin gallery-check
    sudo install -d -o gallery -g gallery-check -m 2750 /var/lib/snapracers-gallery-queue
    sudo install -d -o gallery-check -g gallery -m 2750 /var/lib/snapracers-gallery-done
    sudo install -d -o gallery-check -g gallery-check -m 755 /srv/snapracers-gallery
    sudo install -d -m 700 /etc/snapracers-gallery

| Folder | Owner | Mode | What |
|---|---|---|---|
| `/etc/snapracers-gallery/token` | root | 600 | the bot's token, given to fetch by systemd |
| `/etc/snapracers-gallery.json` | root | 644 | settings, from `settings.example.json` |
| `/var/lib/snapracers-gallery` | gallery | 700 | fetch's state, made by systemd |
| `/var/lib/snapracers-gallery-queue` | gallery, group gallery-check | 2750 | the queue, readable by publish |
| `/var/lib/snapracers-gallery-done` | gallery-check, group gallery | 2750 | what publish listed and rejected, readable by fetch |
| `/var/lib/snapracers-gallery-check` | gallery-check | 700 | publish's state and Godot's user data, made by systemd |
| `/srv/snapracers-gallery` | gallery-check | 755 | what Caddy serves |

- Put the token in `/etc/snapracers-gallery/token` yourself. Never in git.
- The bot needs Message Content Intent, and View Channel, Read Message History and Add Reactions on the forum.
- `checker` in the settings is the command that runs the game's `--check-gallery IN OUT`.
- `deploy.sh` builds the server and copies it, the bot and the units over. It only runs on a clean checkout of a v* release tag, so the game version the checker gives is always a released one. Then `sudo systemctl enable --now snapracers-gallery.timer`.

## By hand

    sudo -u gallery-check gallery_bot.py publish --list    what's listed and rejected
    sudo -u gallery gallery_bot.py fetch --list            what's listed, queued, skipped, taken down and flagged
    sudo -u gallery gallery_bot.py fetch --remove ID       take an item off for good (ID is the thread id)
    sudo gallery_bot.py fetch --dry-run                    what a fetch would do, reading token_file
    sudo -u gallery-check gallery_bot.py publish --dry-run what a publish would do

After `--remove`, `sudo systemctl start snapracers-gallery-check.service` takes it off the list now instead of on the next hour.

## Caddy

Serve the output folder in the play.hunke.ws site, and keep it out of the rsync --delete of `play/`:

    handle_path /gallery/* {
        root * /srv/snapracers-gallery
        @index path /index.json
        header @index Cache-Control "max-age=300"
        file_server
    }

## Tests

    python3 -m unittest tests/gallery_bot_test.py
