# Gallery bot

Reads the forum channel on Discord, and a week after a post it checks the cup, course, kart or driver with the game and lists it at https://play.hunke.ws/gallery/. Deleting the post takes it off the list on the next run. Editing it takes it off too, and it comes back a week after the edit.

A post needs a .json file from Share (1 MB at most) or a pasted SNAPRACERS: code. The list credits the poster's Discord display name.

## Two parts

- `gallery_bot.py fetch` runs as `gallery` in `snapracers-gallery.service`. It has the token and the network. It puts each post that's waited its week in the queue folder, and the ids of deleted or edited posts in the queue's `takedown.json`.
- `gallery_bot.py publish` runs as `gallery-check` in `snapracers-gallery-check.service`, started when fetch works. It has no network and can't see the token or fetch's state. It runs the game's checker on what's new in the queue and writes `index.json` and `items/` in the output folder.

A post with no file or code, a file over 1 MB or a download that fails is skipped until it's edited. A rejected post is checked again when it's edited or the checker's game version changes. If the checker crashes or times out on a post 3 times, it waits for the same.

## Setup on the VPS

    sudo useradd -r -s /usr/sbin/nologin gallery
    sudo useradd -r -s /usr/sbin/nologin gallery-check
    sudo install -d -o gallery -g gallery-check -m 2750 /var/lib/snapracers-gallery-queue
    sudo install -d -o gallery-check -g gallery-check -m 755 /srv/snapracers-gallery
    sudo install -d -m 700 /etc/snapracers-gallery

| Folder | Owner | Mode | What |
|---|---|---|---|
| `/etc/snapracers-gallery/token` | root | 600 | the bot's token, given to fetch by systemd |
| `/etc/snapracers-gallery.json` | root | 644 | settings, from `settings.example.json` |
| `/var/lib/snapracers-gallery` | gallery | 700 | fetch's state, made by systemd |
| `/var/lib/snapracers-gallery-queue` | gallery, group gallery-check | 2750 | the queue, readable by publish |
| `/var/lib/snapracers-gallery-check` | gallery-check | 700 | publish's state and Godot's user data, made by systemd |
| `/srv/snapracers-gallery` | gallery-check | 755 | what Caddy serves |

- Put the token in `/etc/snapracers-gallery/token` yourself. Never in git.
- The bot needs Message Content Intent, and View Channel and Read Message History on the forum.
- `checker` in the settings is the command that runs the game's `--check-gallery IN OUT`.
- `deploy.sh` builds the server and copies it, the bot and the units over. It only runs on a clean checkout of a v* release tag, so the game version the checker gives is always a released one. Then `sudo systemctl enable --now snapracers-gallery.timer`.

## By hand

    sudo -u gallery-check gallery_bot.py publish --list    what's listed and rejected
    sudo -u gallery gallery_bot.py fetch --list            what's queued, skipped and taken down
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
