# Supernote Private Cloud for Unraid

Run [Supernote Private Cloud](https://support.supernote.com/setting-up-your-own-supernote-private-cloud-beta) on Unraid as one Docker Compose stack.

This is unofficial and not affiliated with Supernote. It uses the images Supernote publishes on Docker Hub, plus the official MariaDB and Redis images. The MIT license covers the files in this repository, not the images.

## Before You Start

1. Install **Compose Manager Plus** from the **Apps** tab.
2. In the Unraid terminal, download Supernote's database file:

   ```bash
   mkdir -p /mnt/user/appdata/supernote
   curl -fL -o /mnt/user/appdata/supernote/supernotedb.sql https://supernote-privatecloud.supernote.com/cloud/supernotedb.sql
   ```

If you already run Supernote Private Cloud, go to [Move an Existing Install](#move-an-existing-install).

## New Install

1. Copy [`compose.yaml`](compose.yaml) to `/mnt/user/appdata/supernote`.
2. Copy [`.env.example`](.env.example) to the same folder, and rename it to `supernote.env`. Fill in the user and three passwords.
3. [Add the stack](#add-the-stack).
4. Open `http://YOUR-SERVER-IP:19072`.

## Add the Stack

1. Go to **Docker > Compose**, click **Add Stack**, and name it `supernote`.
2. Fill in **Compose Sources & Files**:

   | Setting | Value |
   |---|---|
   | Compose Source | **Specific compose file** |
   | File path | `/mnt/user/appdata/supernote/compose.yaml` |
   | External ENV File Path | `/mnt/user/appdata/supernote/supernote.env` |
   | Compose File Discovery | **Explicit -f flags** |

   Don't use **External folder**. It looks for a file ending in `.yml`, and this one ends in `.yaml`.

3. Save, then click **Compose Up**.
4. Turn on autostart for the stack, so it starts with your server.

The health of `supernote-service` and `supernote-notelib` shows as **n/a**. That's normal, because they don't have a health check.

## Move an Existing Install

This keeps your notes, accounts, and database. It needs your existing containers to be named `supernote-mariadb` and `supernote-redis`. If `supernote-service` has already been removed, it uses the default notes folder and asks you to check the port.

1. Turn off sync on your Supernote.
2. Copy [`import-existing.sh`](import-existing.sh) to `/mnt/user/appdata/supernote`, then run it:

   ```bash
   bash /mnt/user/appdata/supernote/import-existing.sh
   ```

   It reads your current settings and saves them to `supernote.env`. It doesn't change your containers. If it says **STOP**, don't go any further. [Open an issue](https://github.com/pauby/unraid-supernote-private-cloud/issues) with the message.

3. Stop the containers:

   ```bash
   docker stop supernote-service supernote-notelib supernote-redis supernote-mariadb
   ```

4. Back up your notes and database folders. They're listed as `NOTES_PATH` and `MARIADB_PATH` in `supernote.env`.
5. Remove the old service, and keep the other three as a fallback:

   ```bash
   docker rm supernote-service   # skip this if it's already gone
   for c in notelib redis mariadb; do
     docker update --restart=no supernote-$c
     docker rename supernote-$c supernote-$c-old
   done
   ```

   **Never start an `-old` container while the stack is running.** Two databases using the same folder can damage your data.

6. Copy [`compose.yaml`](compose.yaml) to `/mnt/user/appdata/supernote`.
7. [Add the stack](#add-the-stack). Check your notes in the web portal, then turn sync back on.
8. When you're happy with it, remove the fallback containers:

   ```bash
   docker rm supernote-notelib-old supernote-redis-old supernote-mariadb-old
   ```

## Update

Supernote doesn't publish a `latest` tag, so Unraid can't tell you when there's a new version. Watch this repository, or check the [changelog](https://support.supernote.com/supernote-private-cloud-changelog).

1. Back up your notes and database.
2. In `/mnt/user/appdata/supernote/compose.yaml`, change the version after `supernote/supernote-service:`.
3. Click **Compose Up**.

Supernote advises against upgrading MariaDB on a working setup, so leave that version alone. New installs use 10.6.24. If you moved an existing install, `MARIADB_VERSION` in `supernote.env` keeps your database on the version it already used. **Never set it to an older version**, because that can damage your database.

## Upload Files Filling Your Server

Some versions leave temporary upload files in `/home/supernote/part`. Supernote's setup guide doesn't map this folder, so the files fill the Docker image. This stack keeps them in `sndata/part` instead. Check its size from time to time.

## Use Your Own HTTPS Certificate

Certificate settings aren't included, because Supernote warns that the service may not start if they're present but not used. To use your own certificate, add these to `supernote-service` in `compose.yaml`:

```yaml
    environment:
      DOMAIN_NAME: your.domain.com
      SSL_CERT_NAME: your-certificate.crt
      SSL_KEY_NAME: your-key.key
    volumes:
      - /mnt/user/appdata/supernote/sndata/cert:/etc/nginx/cert
```

Add the lines to the existing `environment` and `volumes` lists. Don't create second ones.

## Community Apps

This isn't in Community Apps yet. Compose apps there need Unraid 8, which hasn't been released.

## Get Help

[Open an issue](https://github.com/pauby/unraid-supernote-private-cloud/issues) for problems with this stack. For problems with the service itself, contact [Supernote support](https://support.supernote.com/en_US/contact-us).
