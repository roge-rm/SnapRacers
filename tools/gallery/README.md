# Gallery bot

Reads the forum channel on Discord, and a week after a post it checks the cup, course, kart or driver with the game and lists it at https://play.hunke.ws/gallery/. Deleting the post takes it off the list on the next run.

A post needs a .json file from Share (1 MB at most) or a pasted SNAPRACERS: code. The list credits the poster's Discord display name.

## Setup on the VPS

- A `gallery` user runs the timer: `sudo useradd -r -m -d /var/lib/snapracers-gallery gallery`.
- Settings in `/etc/snapracers-gallery.json`, copied from `settings.example.json`. `checker` is the command that runs the game's `--check-gallery IN OUT`.
- The bot's token in a file (`token_file`), mode 600, owned by `gallery`. Never in git.
- The bot needs Message Content Intent, and View Channel and Read Message History on the forum.
- `output_dir` and the folder of `state_file` must be writable by `gallery`.
- `deploy.sh` builds the server and copies it, the bot and the units over. Then `sudo systemctl enable --now snapracers-gallery.timer`.

## By hand

    gallery_bot.py --list          what is listed and rejected
    gallery_bot.py --remove ID     take an item off for good (ID is the thread id)
    gallery_bot.py --dry-run       show what a run would do

Rejected posts are tried again when the game version of the checker changes.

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
