# Table 2 — GitHub snapshot of adjacent open-source systems

This file records the raw data behind **Table 2** of the manuscript
("Open-source systems addressing adjacent allocation problems").

## Snapshot

* **Snapshot date:** 26 October 2026 (UTC).
* **Source:** GitHub REST API `GET /repos/{owner}/{repo}` → field `stargazers_count`.
* **License column:** taken from each repository's `LICENSE` file / `license.spdx_id` at
  the snapshot date.
* Star counts change over time; the manuscript quotes the value at the snapshot date
  above. To re-verify today's value, re-run the API call (see below).

| System (license) | Repository | Stars at snapshot |
|---|---|---|
| seatsurfing (GPL-3.0) | https://github.com/seatsurfing/seatsurfing | 316 |
| LibreBooking (GPL-3.0) | https://github.com/LibreBooking/librebooking | 837 |
| classroombookings (AGPL-3.0) | https://github.com/classroombookings/classroombookings | 225 |
| Indico room booking (MIT) | https://github.com/indico/indico | 2,119 |
| eLabFTW (AGPL-3.0) | https://github.com/elabftw/elabftw | 1,463 |
| UniTime (Apache-2.0) | https://github.com/UniTime/unitime | 356 |
| Baobab LIMS (GPL-3.0) | https://github.com/BaobabLims/baobab.lims | 92 |

## How to reproduce / re-verify

```bash
for repo in \
  seatsurfing/seatsurfing \
  LibreBooking/librebooking \
  classroombookings/classroombookings \
  indico/indico \
  elabftw/elabftw \
  UniTime/unitime \
  BaobabLims/baobab.lims ; do
  curl -s "https://api.github.com/repos/$repo" | jq -r '.full_name, .stargazers_count, .license.spdx_id'
done
```

The "Cross-lab group view / Month-granular / Area-month charge / Pending-claim
exclusivity" columns of Table 2 were filled by manual inspection of each project's
documentation and code at the snapshot date (functional capability, not a metric that
can be queried programmatically).
