# Threat model — Forgejo Actions runner

What a hostile CI job could do on the future Forgejo runner, the control that stops it and the
issue that builds each control (#283, epic #262).

Nothing below is installed as of 2026-12-22: this is the bar the runner must meet before the
pilot (#293). Decisions: [ADR 0013](../decisions/0013-forgejo-actions-mirror-just-check.md),
[ADR 0016](../decisions/0016-hardened-ci-baseline.md) and
[ADR 0017](../decisions/0017-forgejo-runner-registration-and-job-trust.md). Zones and network
paths: [deployment diagram](../architecture/diagrams/forgejo-ci/08-deployment.md).

## Assumptions

- **Attacker**: whoever controls code that runs in a job. In practice a compromised dependency,
  action, image or tool, or a stolen push credential. No stranger has an account on the forge.
- **A job is hostile code.** It may contact any host it can reach, and a pull request may change
  its own workflow file.
- **To protect**, most valuable first: the forge (code, `main`, accounts), the other services of
  the Pi, the LAN, the private code a job reads.
- **Trusted**: the owner's PC, the Pi, the Proxmox host. **Untrusted**: the whole runner VM, not
  only the job container.

## What a job token can do

Tested on 2026-12-22 on a throwaway Forgejo 15.0.14 with runner 13.3.0 and a `host` label: a pull
request from a branch of the same repository, `main` protected with two required statuses and
direct push off, unless the row says otherwise.

| Attempt with the job token | Result |
|---|---|
| Push another branch, push a tag | **accepted** |
| Delete an unprotected branch or tag, edit or delete a release | **accepted** |
| Overwrite or delete the signed note `refs/notes/gate` | **accepted** |
| Push, move or delete a protected tag | refused |
| Post a forged `gate` status and a forged CI status | **accepted** |
| Push to `main` | refused; accepted when `main` has no protection |
| Merge the pull request through the API | refused, with or without a merge allow-list |
| Schedule an auto-merge itself, with a merge allow-list | refused (405) |
| Register a runner, list secrets, remove the branch protection | refused (403) |
| Read another private repository of the owner | refused (404) |
| Forge both statuses while the owner has scheduled an auto-merge | **merged, no gate ever run** |

- `permissions: contents: read` changes nothing: pushes, statuses and merge gave the same results
  with it.
- This settles the contradiction in the v15 documentation:
  [Basic concepts](https://forgejo.org/docs/v15.0/user/actions/basic-concepts/) (write access) is
  right. [Security](https://forgejo.org/docs/v15.0/user/actions/security/) (no write access) holds
  for forks only, which was read in the code and not tested: `GetActionRepoPermission` in
  `models/perm/access/repo_permission.go`, branch `v15.0/forgejo`.

## Threats and controls

| ID | Threat | Controls | Built by |
|---|---|---|---|
| TM-1 | **Arbitrary code from a pushed branch**: runs in the job, then tries to escape to the VM | Dedicated VM, never the forge host | #288 |
| | | Job container unprivileged, no Docker socket, no volume; one job at a time; memory, CPU and time limits | #289 |
| | | Ephemeral runner: a stolen runner secret gets no other job | #289 |
| | | VM restored to a clean snapshot every night at a fixed hour, even during a job: an intruder cannot delay it | #288 |
| | | Snapshot refreshed only from a VM just restored, with runner delivery stopped | #288, #289 |
| | | Actions pinned by SHA, job image by digest | #292, #291 |
| | | Inherited `.github/workflows/` removed before Actions is enabled | #314 |
| TM-2 | **Secret exposure on a same-repository pull request** | No secret on the forge, no `secrets.*` in a workflow | #290, #292 |
| | | No `pull_request_target` trigger | #292 |
| | | No `docker login` session in the VM | #289 |
| TM-3 | **Job token abuse**: forged statuses, pushed branches and tags, unwanted merge | `main`: direct push off, merge allow-list (owner and bot), applied to administrators | #287 |
| | | Protected release tags | #287 |
| | | Never schedule an auto-merge; `just merge` checks the signed note, never the `gate` status alone | #311 |
| | | Hygiene only: `persist-credentials: false` keeps the token out of `.git/config`; every step still has it in its environment | #292 |
| TM-4 | **Cache poisoning** between jobs | Runner cache off: `cache.enabled: false` | #289 |
| | | Docker state pruned between jobs, VM restored every night | #289, #288 |
| TM-5 | **Theft of the registration credential** | It never enters the VM: the Pi registers the runner and delivers a new single-use secret per job | #289 |
| | | A secret is never registered twice | #289 |
| | | Unused runners deleted: `cron.cleanup_offline_runners` on, `GLOBAL_SCOPE_ONLY=false`, short `OLDER_THAN`, `SCHEDULE` at least hourly (deletion tested by a manual run; by default they stay registered) | #290 |
| | | A runner that waits longer than a limit below `OLDER_THAN` is stopped and replaced, so that a deleted registration never passes for a waiting runner | #289 |
| | | Job containers cannot reach the ports of the VM, SSH included | #289 |
| TM-6 | **Egress abuse**: exfiltration, attacks from the home connection | Egress limited to the Internet on port 443 and to the forge | #288 |
| | | Short job timeout, one job at a time | #289 |
| TM-7 | **Lateral movement** to the LAN or the Pi | Isolated bridge behind the Proxmox firewall, no LAN route | #288 |
| | | Proxmox host firewall blocks the VM from the administration ports of the host itself (web UI 8006, SSH 22) | #288 |
| | | Administration path to the VM opened from the owner's PC only | #288 |
| | | Tailnet tag limited to the Pi on port 443, no `*` rule covers it | #288 |
| | | Caddy refuses the runner on every site but the forge | #288 |
| | | Isolation tested by a pentest | #304 |
| TM-8 | **Log leaks** | `gitleaks --redact`, no private data mounted in a job | #292 |
| | | Short log and artifact retention (v15 defaults: 365 and 90 days) | #290, #353 |
| | | Instance closed to anonymous readers | done (`REQUIRE_SIGNIN_VIEW`) |

TM-3 is not in the list of #283: it comes from the tests above.

## Caddy refusal

The refusal goes inside `tailnet_only`, so that every new site inherits it, with its own matcher
and no path exception:

```caddyfile
@ci_runner {
    remote_ip <tailnet addresses of the runner, IPv4 and IPv6>
    not host git.bb-homelab.local
}
respond @ci_runner 403
```

- Tested on Caddy 2.11.8 with stand-in sites and address: 403 on every other site, health paths
  included; the forge answers.
- It relies on the global option `order respond before redir` of the Caddyfile (#329). In Caddy's
  default order, `redir` and `handle` run first: a site built with `handle` blocks, such as
  PopCornTV, would skip the refusal. `services/caddy/tests/tailnet-filter-test.sh` checks a refusal
  of this shape on every site but the forge.

## Accepted risks

- **Private code can leave**: a job reads its repository and reaches the Internet. No secret goes
  with it, as long as none is committed.
- **A CI status proves nothing alone**: a job can forge it and a pull request can rewrite its own
  workflow. The proof stays the signed note checked by `just merge`.
- **The ban on auto-merge is a rule**, not a lock of the forge.
- **An intruder in the VM can last until the nightly restore** and steal the secrets delivered in
  the meantime. Each one gives a single job of one repository.
- **A job can damage its own repository**: push or delete branches and unprotected tags, edit or
  delete releases. A deleted branch comes back only from a local clone or a backup.
- **A job can erase the signed notes**, not forge them: the signature is checked against the keys
  on `main`. The merge is blocked until `just gate` runs again. Deleting `refs/notes/gate` or
  `refs/notes/deploy` also removes the notes of every earlier commit, which come back only from a
  clone that fetched them.

## Checks before the pilot

Run on the real runner, on a throwaway repository, before #293. Any other result blocks the pilot.

| ID | Check | Expected |
|---|---|---|
| CK-1 | From a same-repository pull request, push to `main`, push a protected tag, then merge through the API | all refused |
| CK-2 | Post `gate` with the job token, then run `just merge` without a signed note | status accepted, merge refused |
| CK-3 | Start `one-job` again with the secret of a finished job | `unregistered runner` |
| CK-4 | From a job, reach the VM on port 22, the Proxmox host on 22 and 8006, a LAN host, and every published port of the Pi but 443 (22, 2222, 2283, 8096, 8123 included) | no connection |
| CK-5 | From a job, open every Caddy site, health path included | no content served (403, or an empty redirect), except the forge |
| CK-6 | From a job, look for `ACTIONS_CACHE_URL` | not set |
| CK-7 | From a job, look for the Docker socket and the runner configuration | absent |
| CK-8 | Leave a job that never ends running at the hour of the restore | VM restored, job gone |
| CK-9 | Register a runner, never use it, wait for the scheduled cleanup | registration deleted without a manual run |
| CK-10 | Stop the forge for longer than `OLDER_THAN`, start it again, wait for the scheduled cleanup, then open a pull request | a new runner is delivered and the job runs |

Repeat CK-1 and CK-2 after each major upgrade of Forgejo (#305): the rights of the job token may
change between versions.
