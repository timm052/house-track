# Installing House Track on the server

This installs House Track from published images, with no copy of the source on the server. The images live in GitHub's container registry as `ghcr.io/<owner>/housetrack-{api,web,setup}`, where `<owner>` is the GitHub account that publishes them. Use the original author's (`timm052`) or, if you've forked the repo, your own: pushing a version tag to your fork (`git tag v0.4.25 && git push --tags`) runs `.github/workflows/images.yml`, which tests and publishes the images under your account. The stack's files (`docker-compose.yml`, `.env.example` and the scripts in `deploy/`) travel inside the setup image.

These steps are written for Unraid. On any other Linux host with Docker Compose the same commands work from a terminal: run `docker compose up -d` in the stack folder instead of using Compose Manager, and schedule the jobs in step 3 with cron.

On Unraid, most of the running is done from the GUI:
- **Docker Compose Manager** runs the stack. It has start and stop, logs, settings (the `.env` file) and autostart, and the containers also show on the Docker tab.
- **User Scripts** runs the jobs: the region data, the backup, and the updates to new versions.

## What you need

- Unraid, with two plugins from **Apps**: **Docker Compose Manager** and **User Scripts**.
- A Tailscale account (free). In the admin console:
  - turn on **MagicDNS** and **HTTPS certificates**;
  - create a **reusable auth key**.
- Only if the images are private: a GitHub token that can read them. GitHub's registry only accepts **classic** tokens; fine-grained ones don't work with it. To make one on GitHub:
  1. Go to **Settings → Developer settings → Personal access tokens → Tokens (classic) → Generate new token**.
  2. Tick **only `read:packages`**. That scope can pull your images and nothing else: no access to code, no writes.
  3. Set a long expiry, or none.
- About 4 GB of disk for the data after setup, on a fast disk: use the cache pool.

## 1. Fetch the stack (terminal, once)

This part is typed once in the Unraid terminal (the **>_** icon at the top right of the web UI). It unpacks the stack's files into a folder. Set `IMAGE_OWNER` to the GitHub account whose images you use.

```bash
export IMAGE_OWNER=timm052
mkdir -p /mnt/user/appdata/housetrack-stack && cd /mnt/user/appdata/housetrack-stack
```

Only if the images are private, save the token and sign in:

```bash
nano .github-token          # paste the token, then Ctrl+O, Enter, Ctrl+X
chmod 600 .github-token
docker login ghcr.io -u "$IMAGE_OWNER" --password-stdin < .github-token
```

Then fetch the stack:

```bash
docker run --rm --entrypoint cat ghcr.io/$IMAGE_OWNER/housetrack-setup:latest /stack/deploy/update.sh > update.sh
chmod +x update.sh && ./update.sh latest
```

The last command fetches the newest version's files, creates `.env` (with the version and image owner already set), and stops there. The folder now holds `docker-compose.yml`, `.env`, `update.sh` and `deploy/`.

## 2. Add the stack in Compose Manager

1. Go to **Docker** and scroll to **Compose**. Click **Add New Stack**.
2. Enter **`housetrack`** as the name. It must be exactly this: it's the stack's name inside the compose file, so the GUI and the scripts manage the same stack.
3. Open **Advanced** and set the path to `/mnt/user/appdata/housetrack-stack`. Click OK.
4. Click the stack's **⚙ → Edit Stack → Env File** and fill in:

   | Setting | Value |
   |---|---|
   | `DATA_DIR` | `/mnt/cache/appdata/housetrack` (the cache pool; `/mnt/user/...` is slow for the database) |
   | `BACKUP_DIR` | a folder on the array, e.g. `/mnt/user/backups/housetrack` |
   | `DB_PASSWORD` | a long random password (only used inside the stack) |
   | `TS_AUTHKEY` | the reusable key from Tailscale |
   | `TS_HOSTNAME` | the app's name on your tailnet, e.g. `house` |

   `VERSION` and `IMAGE_OWNER` are already set at the bottom. Leave them. Save. Don't edit the compose file itself: updates replace it.
5. Click **Compose Up**. The first time, it downloads the images (a few minutes). The API creates the database tables as it starts.
6. Tick **Autostart**, so the stack starts with the array.

The stack's containers (`housetrack-db-1`, `-api-1`, `-web-1`, `-tailscale-1`) now also show on the Docker tab. Their logs are under the stack's **⚙ → Logs**.

## 3. Add the jobs in User Scripts

Go to **Settings → User Scripts → Add New Script**. Give each a name, then use **⚙ → Edit Script** to paste the commands (keep the `#!/bin/bash` line at the top), and set the schedule in the dropdown. For a set time, choose *Custom* and enter the cron line. Any of them can be run from the GUI at any time with **Run Script**, or **Run in background** for the long one.

**housetrack-region-data.** Schedule: *Schedule Disabled*. Run it once now with **Run in background**, then again about once a quarter for new addresses. It loads Victoria's addresses (G-NAF, a 1.9 GB download, about 15–20 minutes), the train stations, and the school zones and locations:

```bash
#!/bin/bash
cd /mnt/user/appdata/housetrack-stack && docker compose --profile setup run --rm setup
```

**housetrack-backup.** Schedule: *Custom* `30 3 * * *`. It writes a database dump (kept 60 days) and a copy of the photos to `BACKUP_DIR`:

```bash
#!/bin/bash
cd /mnt/user/appdata/housetrack-stack && docker compose --profile ops run --rm backup
```

**housetrack-update.** Schedule: *Custom* `0 4 * * *`, to update automatically each night. Choose *Schedule Disabled* instead to update only when you click **Run Script**:

```bash
#!/bin/bash
cd /mnt/user/appdata/housetrack-stack && ./update.sh latest 2>&1 | tee -a update.log
```

It asks the registry for the newest version whose images are all published. If that's newer than what's running, it:
1. takes a backup;
2. fetches the new version's files and sets `VERSION` in `.env`;
3. pulls the images and restarts;
4. runs any one-off steps the new version needs (`deploy/after-update.sh`).

Database changes apply by themselves when the API starts, after a `pre-migrate-*.dump` is written to `BACKUP_DIR/db`. It never moves to an older version. Unraid shows a notification when it updates or when an update fails. The script's log, and `update.log`, have the details.

Compose Manager's own **Update Stack** button only pulls fresh copies of the version already in `.env`. Moving to a new version is this script's job.

## 4. Open the app

On any device signed in to your tailnet, open `https://house.<your-tailnet>.ts.net`, using your `TS_HOSTNAME`. The tailnet name is on the admin console's DNS page. The first visit may take a minute while Tailscale issues the certificate. Name the household's members, then go to **Settings → Choose stations and places**.

If you use a token and it expires, make a new one (`read:packages`), put it in `/mnt/user/appdata/housetrack-stack/.github-token`, and run **housetrack-update**.

## Release notes

See [CHANGELOG.md](../CHANGELOG.md).
