# Weekly challenge service

## Try it locally

Run `python3 -B tools/weekly/weekly.py --db build/weekly-test.sqlite` from the checkout. It prints the loopback address. Use `--clock-file PATH` with a file containing Unix seconds for rollover tests. The service reads the file on each request. Leave it out in production.

## Prepare a release

1. From the release checkout, run `python3 -B tools/weekly/weekly.py --generate build/catalogue.json`. It checks the stock data and saves the catalogue only after it succeeds. Verify the data files in the export match the catalogue and test course loading on supported builds. Keep the previous catalogue if a check fails.
2. Keep the database between releases. A new catalogue waits for the next cycle. For incompatible physics or stock changes, raise RULES in both client and service. That starts a fresh cycle the next Monday. Keep the service running during the changeover and check the current week has already been created before replacing the catalogue.
3. On play, reserve a free loopback port in the machine registry. Set `PORT=number` in `/etc/snapracers-weekly.conf` and create a dedicated system user and group named `snapracers-weekly`.
4. Install `weekly.py` and `catalogue.json` in `/opt/snapracers-weekly/`, readable by the service account. Install `snapracers-weekly.service` under `/etc/systemd/system/`, reload systemd and enable and start the unit. Back up the database with SQLite's backup command before changes.
5. Add this route inside the existing play.hunke.ws site before the catch-all. Keep the prefix and replace PORT with the reserved number. The browser client uses the same origin. Keep access logging off for this path. Never log request bodies or credentials.

```caddyfile
handle /weekly/* {
    request_body {
        max_size 4KB
    }
    reverse_proxy 127.0.0.1:PORT {
        header_up X-Real-IP {remote_host}
    }
}
```

Validate and reload the proxy. Check `POST /weekly/board` with JSON `{}` over HTTPS. Compare the week, course and stock file hashes with the installed game. Race and post only on a private test database before launch.

## Check times

Run as the service account in `/var/lib/snapracers-weekly`. Use the Monday date in UTC.

```sh
python3 -B /opt/snapracers-weekly/weekly.py --moderate list --week 2026-12-28
python3 -B /opt/snapracers-weekly/weekly.py --moderate approve --week 2026-12-28 --name "Blue Fox 1234"
```

List shows each held player's fastest flagged time in hundredths, with the first crossing and lap durations in milliseconds. Use `dismiss` to drop a held run, `hide` to remove that week's public and held results for the name, or `cancel` with only the week to close a broken event. A player can race again after a removal. These are player-reported times. The service checks the course, attempt, clock and splits and holds implausibly short laps for review.

Each request advances the schedule if needed. Results and held runs stay for this week and last. Attempts expire after one hour or at the deadline, whichever comes first. Old event settings stay in the database without player details. The service keeps request counts by address in memory for one minute.

## Racing names

Back up the database before upgrading. The first startup adds the name reservation and recovery fields to the 1.7.0 database. Existing players keep their credentials and generated names. Their last active date starts at the Monday of the last week they raced. Restore the backup before rolling back to the old service.

The service reserves each name for 90 days after the last authenticated activity. Players can choose a name right away and change it every seven days. A change updates both boards and frees the previous name. Names use 3 to 16 ASCII letters, digits, spaces, underscores or hyphens. They need at least one letter or digit. The service trims and collapses spaces and ignores case when checking availability. It blocks a short list of offensive and staff names in `racing_name`. Review the list if players report abuse.

The server keeps hashes of the player's credential and optional recovery code. Each new code replaces the old one. Using it transfers the name and times to a new credential, cancels outstanding attempts and invalidates the code and previous credential. Keep request bodies and credentials out of logs. Removing times deletes the identity, name reservation, recovery code, results and attempts. Expire database backups with the data they contain.
