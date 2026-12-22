<p align="center">
  <img width="120" src="icon.svg" alt="Ciphwren logo" />
  <h1 align="center">Ciphwren DAV</h1>
</p>

<p align="center">
  Use your end-to-end encrypted contacts, calendars and tasks in any CalDAV/CardDAV app.<br />
  Works with the hosted <a href="https://www.ciphwren.com/">Ciphwren</a> service or an Etebase server you run yourself.
</p>

<p align="center">
  <a href="https://github.com/ciphwren/ciphwren-dav/releases"><strong>Download a release</strong></a>
  &nbsp;·&nbsp;
  <a href="#setting-up-clients">Setting up clients</a>
  &nbsp;·&nbsp;
  <a href="#other-ways-to-install">Other ways to install</a>
</p>

> [!NOTE]
> **This is an independent fork** of [etesync-dav](https://github.com/etesync/etesync-dav), the original
> project of the EteSync authors. This fork is not affiliated with, endorsed by or supported by EteSync or
> Etebase in any way. The history of the original project is kept as it is, with its authors, and the
> changes of this fork follow it. Like the original, it's licensed under the [GPL-3.0](./LICENSE) license.

Ciphwren DAV runs a small CalDAV and CardDAV server on your computer. It syncs with your Ciphwren
(Etebase) account, decrypting and encrypting on your machine, so desktop apps such as Thunderbird,
Evolution, Outlook, Apple Calendar and Apple Contacts can use your data. Your own server works too,
e.g. [Ciphwren Server](https://github.com/ciphwren/ciphwren-server).

If all you want is to see your data on a computer, [Ciphwren Web](https://web.ciphwren.com/) needs no install.

# Getting started

1. Download the program for your system from the [releases page](https://github.com/ciphwren/ciphwren-dav/releases):
   `linux-amd64-ciphwren-dav`, `linux-arm64-ciphwren-dav`, `ciphwren-dav.exe` (Windows) or
   `mac-arm64-ciphwren-dav.zip` (macOS). It's self-contained and runs as-is.
2. Run it and open the management page: http://localhost:37358/
3. Add your Ciphwren account. To use your own server, give its URL under "Advanced settings".
   No account yet? [Sign up](https://app.ciphwren.com/signup).
4. Click "Copy Password" next to your username: this DAV password is what your apps log in with.
5. [Set up your apps](#setting-up-clients).

It doesn't start by itself on boot: see [Autostart](#autostart-on-system-boot). For the command line
instead of the web page, see [CLI](#cli).

*Some antivirus/internet security software may block the CalDAV/CardDAV server: make sure ciphwren-dav is allowed.*

## Common environment variables

(Before the rename they were named `ETESYNC_…`, which are still read when the `CIPHWREN_…` one isn't set.)

* `CIPHWREN_LISTEN_ADDRESS`: a hostname or IP address to listen on. Requests to a different host/IP are blocked for
  the management page. Used as the default of the next setting.
* `CIPHWREN_SERVER_HOSTS`: defaults to `{CIPHWREN_LISTEN_ADDRESS}:37358`. Otherwise, a list of IP masks, hostnames
  and ports to listen on, e.g. `0.0.0.0:37358,[::]:37358` for all IPv4 and IPv6 addresses on port 37358, or
  `localhost:37358` to only allow requests from this computer.
* `CIPHWREN_URL`: the server for new accounts (default `https://api.ciphwren.com/`), see [Self-hosting](#self-hosting).
* `CIPHWREN_DATA_DIR`: where data is kept, see [Data files](#data-files).

# Setting up clients

Set up your CalDAV/CardDAV app with your username and the DAV password from [Getting started](#getting-started).

Depending on the app, the server address is either:

* `http://localhost:37358/`
* `http://localhost:37358/YOUR-USERNAME/`

Most apps then find your calendars, task lists and address books by themselves. If yours doesn't, add
them one by one: the management page lists the address of each one when you click on your username.

## Thunderbird

Thunderbird 91 and newer have CalDAV and CardDAV built in.

### Calendars and task lists
1. In the Calendar view, click "+" next to the calendar list (or right-click it and pick "New Calendar").
2. Pick "On the Network".
3. Username: your Ciphwren username.
4. Location: open http://localhost:37358/.web/, log in, click the link to the collection list and copy the
   address of the calendar.
5. Click "Find Calendars". When asked for a password, paste the DAV password ("Copy Password" on the
   management page).
6. Click "Subscribe". Repeat for every calendar.

### Address books
1. Open the Address Book and pick File → New → CardDAV Address Book.
2. Username: your Ciphwren username; Location: the address book's address from the management page, as above.
3. Click "Continue", paste the DAV password when asked, and finish. Repeat for every address book.

If you turned on SSL in ciphwren-dav, Thunderbird has to be told to trust its self-signed certificate.

## Evolution, GNOME Contacts and GNOME Calendar
Address books and calendars added in Evolution show up in GNOME Contacts and GNOME Calendar too.
GNOME Calendar can also add CalDAV calendars by itself.

1. In Evolution, click File → New → Collection Account.
2. Enter your username.
3. Under "Advanced Options", use `http://localhost:37358/` as the server.
4. Keep "Look up for a CalDAV/CardDAV server" ticked and untick the rest.
5. Click "Look Up" and enter the DAV password when asked.
6. Click Next until done.

## Windows (Outlook, Windows Calendar and People)
Windows needs a few extra steps because of bugs in Windows itself; other apps such as Thunderbird don't.
They're described in the original project's [Windows 10 instructions](https://github.com/etesync/etesync-dav/wiki/Windows-10-instructions),
written for EteSync DAV: the steps are the same for Ciphwren DAV.

## macOS (Contacts and Calendar)
Contacts and Calendar need a few extra steps because of bugs in macOS. They're described in the original
project's [macOS instructions](https://github.com/etesync/etesync-dav/wiki/MacOS-instructions), written for
EteSync DAV: the steps are the same for Ciphwren DAV.

## iOS
By default iOS only syncs events from the last 30 days, so older events seem missing. To change it, go to
Settings → Calendar → Sync.

# Autostart on system boot

### Linux (systemd)

Copy [`examples/systemd-user/ciphwren-dav.service`](examples/systemd-user/ciphwren-dav.service) to
`~/.config/systemd/user/` (fix the `ExecStart` path if the program isn't `/usr/bin/ciphwren-dav`), then:

    systemctl --user enable --now ciphwren-dav

Check it with `systemctl --user status ciphwren-dav`, and its logs with `journalctl --user -xeu ciphwren-dav`.
A locked-down system service is in [`examples/systemd-sandbox/`](examples/systemd-sandbox/).

### macOS

Unpack `mac-arm64-ciphwren-dav.zip` and drag `ciphwren-dav.app` to `Applications`. To start it at login,
add it under System Settings → General → Login Items, or use the launchd agent in
[`examples/launchd/`](examples/launchd/).

### Windows

Put a shortcut to `ciphwren-dav.exe` in the Startup folder (press Win+R, type `shell:startup`).

# Other ways to install

After installing, continue with [Getting started](#getting-started) from step 2.

## Docker

Add your account once, saving the configuration in a Docker volume:

    docker build -t ciphwren-dav https://github.com/ciphwren/ciphwren-dav.git
    docker run -it --rm -v ciphwren-dav:/data ciphwren-dav manage add USERNAME

Then run it in the background. It restarts on boot and after crashes:

    docker run --name ciphwren-dav -d -v ciphwren-dav:/data -p 37358:37358 --restart=always ciphwren-dav

To update, build the image again (as above), remove the container and run it again.

## Python virtual environment (Linux, BSD and macOS)

Ciphwren DAV isn't on PyPI (the `etesync-dav` package there is the original project). Install it from a
checkout of this repository, with Python 3.10 or newer:

    git clone https://github.com/ciphwren/ciphwren-dav.git
    cd ciphwren-dav
    python3 -m venv venv
    ./venv/bin/pip install -r requirements.txt
    ./venv/bin/pip install --no-deps .

`requirements.txt` takes the `ciphwren-etebase` wheels from its GitHub release. Then run it as `./venv/bin/ciphwren-dav`.

# Advanced usage

## CLI

On Linux and macOS, make the downloaded program executable first, e.g.
`mv linux-amd64-ciphwren-dav ciphwren-dav && chmod +x ciphwren-dav`.

Add an account:

    ./ciphwren-dav manage add USERNAME

This uses the Ciphwren server (`https://api.ciphwren.com/`). For your own server add `--server-url`, e.g.
`./ciphwren-dav manage add --server-url https://etebase.example.com/ USERNAME` (see [Self-hosting](#self-hosting)).
The other `manage` commands are `get USERNAME` (show the DAV password), `del USERNAME` and `list`.

Then run the server:

    ./ciphwren-dav

For a legacy EteSync 1.0 server, also pass `--legacy`.

## Self-hosting

By default accounts are added on the Ciphwren server, `https://api.ciphwren.com/`. If you run your own
Etebase server, give its URL when adding your account: `--server-url`, or the "Server URL" field under
"Advanced settings" on the management page. You can also change the default with the `CIPHWREN_URL`
environment variable. Legacy EteSync 1.0 accounts (`--legacy`) always need the server URL, with
`--server-url` or `CIPHWREN_URL`.

See the [FAQ](https://www.ciphwren.com/faq) and [self-hosting](https://www.ciphwren.com/self-host) pages
of the Ciphwren website for more.

## Using a proxy

Ciphwren DAV uses the system's proxy settings. You can also set them with the `HTTP_PROXY` and
`HTTPS_PROXY` environment variables.

## Self-signed certificates

If your Etebase server uses a self-signed certificate, point ciphwren-dav at it before starting:

    export REQUESTS_CA_BUNDLE=/path/to/your/certificate.pem

or

    export SSL_CERT_FILE=/path/file.crt

## Debugging

Pass `-D` to print debug information:

    ./ciphwren-dav -D

The Windows program can't print to a terminal, so write the log to a file instead:

    set CIPHWREN_LOGFILE=output.log
    ciphwren-dav.exe -D

## Data files

`ciphwren-dav` keeps its database and the credentials cache in the directory given by `CIPHWREN_DATA_DIR`,
which defaults to:

* `~/.local/share/ciphwren-dav` on Linux
* `~/Library/Application Support/ciphwren-dav` on macOS
* `C:\Users\<User>\AppData\Local\ciphwren\ciphwren-dav` on Windows

The data of a version from before the rename (in the same places, named `etesync-dav`, and under
`etesync` on Windows) is moved to the new place the first time it starts.

# Development

    pip install -r requirements.txt -r requirements-dev.txt
    pip install --no-deps -e .
    ruff check . && ruff format --check .
    ETEBASE_TEST_API_URL=http://127.0.0.1:3735/ python -m unittest -v tests.test_caldav

The test syncs through a real server: start one with the test-server image of
[ciphwren-server](https://github.com/ciphwren/ciphwren-server) (`docker/test-server/`).

# Credits

Ciphwren DAV is built on the [Radicale](https://radicale.org) server, and on the work of the EteSync
authors on the original etesync-dav.
