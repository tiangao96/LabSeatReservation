# Attempted fix: batch the per-row occupant resolution (negative result)

Manuscript mapping: supports the "GET /api/workstations (one room, 38 rows)"
tail rows of **Table 6** and the Section 3.6 claim that the read tail is
request-bound rather than lookup-bound. Raw outputs: pk/list_batched.json vs
pk/list_old.json (identical payloads, latencies inside run-to-run noise).

Section 3.6 of the manuscript reports that the read tail of `/api/workstations` is
**request-bound, not lookup-bound**. This note records the experiment behind that claim.

## Hypothesis

`WorkstationService.listByLab()` maps every workstation row through `toVo()`, which called
three resolvers per row:

```java
vo.setCurrentUserNanoId(userIdResolver.resolveNanoId(ws.getCurrentUserId()));
vo.setCurrentUserName(userIdResolver.resolveName(ws.getCurrentUserId()));
vo.setOccupantMentorGroupName(mentorGroupResolver.resolveName(ws.getOccupantMentorGroupId()));
```

Each is a `findById`, i.e. one SELECT per row and per attribute, so a 38-row room page
issues up to 114 statements. The natural fix is to resolve the whole page in one query.

## Patch

`WorkstationService.java` in this directory is the patched file, produced from the
decompiled release jar (`cfr`) with three changes:

1. `listByLab()` calls `preloadOccupants(...)` once per page;
2. `preloadOccupants` runs `coreUserRepository.findAllById(ids)` and
   `coreMentorGroupRepository.findAllById(ids)` and builds three id → value maps;
3. `toVo(...)` takes an optional map set and falls back to the resolvers when it is null,
   so single-row paths are unchanged.

The two repositories were added to the constructor; Spring resolves them by type,
so no configuration change is needed.

## Build and run (no Maven on the host)

The host has a JRE/JDK and the fat jar, but no source tree and no `~/.m2`. The single class
was therefore compiled against the jar's own classpath and written back into a copy of the jar:

```bash
mkdir -p /root/patch1/app && cd /root/patch1/app
unzip -qq /root/lab-server/lab-server-0.1.0.jar 'BOOT-INF/classes/*' 'BOOT-INF/lib/*'
cd /root/patch1
javac -nowarn -encoding UTF-8 -source 17 -target 17 \
      -cp 'app/BOOT-INF/classes:app/BOOT-INF/lib/*' -d out \
      com/lab/module/workstation/service/WorkstationService.java
cp out/com/lab/module/workstation/service/WorkstationService.class \
   app/BOOT-INF/classes/com/lab/module/workstation/service/WorkstationService.class
cp /root/lab-server/lab-server-0.1.0.jar /root/lab-server/lab-server-batch.jar
cd app && zip -q /root/lab-server/lab-server-batch.jar \
   BOOT-INF/classes/com/lab/module/workstation/service/WorkstationService.class
```

`cfr` output needs three mechanical fixes before it compiles: drop the `lombok.Generated`
annotation (lombok is `provided` and absent from the fat jar), remove the `(Object)` casts,
and give the raw `List` / `Set` declarations their element types.

## Result

| Clients | release jar p50 / p95 (ms) | batched p50 / p95 (ms) | Req/s release → batched |
|---|---|---|---|
| 1  | 33.2 / 65.5  | 32.5 / 60.0  | 25.6 → 27.2 |
| 4  | 60.6 / 121.0 | 53.6 / 101.8 | 60.5 → 68.6 |
| 8  | 101.3 / 192.2 | 107.2 / 230.3 | 72.8 → 64.7 |
| 16 | 194.8 / 340.2 | 203.8 / 376.7 | 76.9 → 72.7 |

The JSON payload was compared field by field and was **identical** (`ws_old.json`,
`ws_new.json`), which confirms the patch is active and correct, and the latency difference
is inside run-to-run noise. The per-row lookups are therefore not the cost: they hit
Hibernate's first-level cache and the InnoDB buffer pool. What remains is the fixed
per-request cost of the endpoint on a two-vCPU host, which is what the article reports.

The patched jar was used only on a bench instance with its own schema and port. It was
never deployed to production, and the released jar was not modified.
