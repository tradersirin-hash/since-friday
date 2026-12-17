# Since Friday online

The online demo is the same image as the Docker install. Only how it starts is different: the hosting
platform calls `SinceFriday.Online.Server` after IRIS has started, and that closes everything a stranger
should not reach. The classes in this folder are part of the image, not of the IPM package.

## Put it on InterSystems Developer Cloud

[Developer Cloud](https://cloud.sandbox.developer.intersystems.com/) builds the `Dockerfile` of the
repository and starts one container from it. Create a project with:

| Setting | Value |
|---|---|
| Repository | this repository |
| Branch | `main`; every push to it builds and starts the demo again |
| IRIS init method | `SC:##class(SinceFriday.Online.Server).Start()` |
| Memory | 1 GB |
| Variables | none |
| Daily backups | off: the demo keeps nothing |

Then check it from your own computer, it only reads:

```
python tests/online/test_online.py https://<your demo>/
```

## What is different from your own copy

| | Your own copy (`docker compose`) | Online |
|---|---|---|
| Who can reach it | only your computer | everybody |
| What answers | the page, the Management Portal, the native dashboard, the APIs of IRIS and SCO | the page and its API only, everything else answers 403 |
| Accounts | `superuser` / `SYS` | none: every password is random and shown nowhere, `SuperUser` and `Admin` are switched off |
| SQL port | for Power BI | closed |
| Weather | recorded, in a second container; *live* on request | recorded, next to IRIS; *live* is refused, so nobody can make the server call out |
| When somebody changed something | it stays | back to Friday 11 December and the usual rules 15 minutes after the last change, or at once with the button in the note at the top |
| After a restart | as you left it | Friday again: nothing is kept |

The page itself needs no account in either case. Its code runs with the IRIS role `SinceFriday`, which
reads SCO's data and changes only what this project writes.

How the doors are closed:

- [`docker/httpd-local.conf`](../httpd-local.conf): the web server inside the image answers only for
  `/` and `/sincefriday/`, unless `SF_PORTAL=1`, which [`compose.yaml`](../../compose.yaml) sets for your
  own computer. A platform may still ask from inside whether the server is alive.
- [`Server.cls`](cls/SinceFriday/Online/Server.cls): new random passwords, the web server's own account
  usable from inside the container only, no SQL from outside, the recorded weather, the task that brings
  Friday back.
- [`docker/memory.cpf`](../memory.cpf): IRIS sizes its memory after the whole machine, not after the
  limit of its container. With 256 MB of database cache it fits in 1 GB.

## Try it on your own computer

```
docker build -t since-friday .
docker run -d --name since-friday-online --memory 1g -p 127.0.0.1:52790:52773 since-friday --check-caps false
docker exec since-friday-online iris session IRIS -U SC "##class(SinceFriday.Online.Server).Start()"
python tests/online/test_online.py http://127.0.0.1:52790
```

`Since Friday is online` after about 15 seconds means it is ready.
