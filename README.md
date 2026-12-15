# Crew server

*(Formerly Lion and Sun. A server installed under the old name is moved over by the same command: accounts, channels and the certificate are kept.)*

A light voice-chat server for gamers (voice, channels, text chat, screen sharing). Runs on the smallest VPS: a few MB of RAM.

## Install (one command)

On a 64-bit Linux VPS with systemd (Ubuntu, Debian, ...), as root:

```bash
curl -fsSL https://github.com/EmadNajafi/crew-server/releases/latest/download/install.sh | sudo sh
```

At the end it shows your **server address** and a one-time **OWNER CODE**. In the Crew app press **"I set up a new server"**, enter the address, the owner code, and the username and password you want: that account becomes the owner.

Your friends download the app ([CrewSetup.exe](https://github.com/EmadNajafi/crew-server/releases/latest/download/CrewSetup.exe)), press **"+ Join a server"** and enter the address.

**Open port 7700 for both UDP and TCP** in your hosting provider's firewall panel, if it has one.

Run the same command again to update; accounts, channels and the certificate are kept.

Options: `CREW_PORT=7701`, `CREW_NAME="My Server"`, `CREW_ADDRESS=your.domain` (put them before `sh`, e.g. `... | sudo CREW_PORT=7701 sh`).

Useful commands:

```bash
journalctl -u crew -f                       # logs
systemctl restart crew                      # restart
sudo -u crew CREW_DATA=/var/lib/crew crew-server --set-owner USERNAME   # recover ownership
```

The server runs as its own `crew` user, keeps its data in `/var/lib/crew`, is capped at 128 MB of RAM and sandboxed by systemd.

---

## نصب سرور (یک دستور)

روی یک VPS لینوکسی ۶۴ بیتی، با کاربر root این دستور را اجرا کنید:

```bash
curl -fsSL https://github.com/EmadNajafi/crew-server/releases/latest/download/install.sh | sudo sh
```

در پایان، **آدرس سرور** و یک **کد مالکیت (OWNER CODE)** نمایش داده می‌شود. در برنامه‌ی Crew دکمه‌ی **«I set up a new server»** را بزنید و آدرس، کد مالکیت، و نام کاربری و رمز دلخواهتان را وارد کنید. آن حساب مالک سرور می‌شود.

دوستانتان برنامه را دانلود می‌کنند، دکمه‌ی **«+ Join a server»** را می‌زنند و آدرس را وارد می‌کنند.

پورت **7700** را برای **UDP و TCP** در پنل فایروال سرویس‌دهنده‌ی سرورتان باز کنید.

برای به‌روزرسانی، همان دستور را دوباره اجرا کنید؛ حساب‌ها و کانال‌ها حفظ می‌شوند.
