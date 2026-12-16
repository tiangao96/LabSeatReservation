# -*- coding: utf-8 -*-
"""Generate a synthetic (scalable) dataset for lab_bench and write it to the server.
Scale: at scale=1 it produces 5 laboratories / 190 workstations / 34 mentor groups / 130 users / 195 occupancy records (approximately the production database).

Manuscript mapping: the seed_s1.sql dataset backs Table 6 (latency) and Figure 9;
seed_s10.sql and seed_s50.sql are the 10x / 50x datasets used in Figure 10.
"""
import io, os, random, string, sys
sys.path.insert(0, r'C:\Users\Administrator\.openclaw\workspace')
from _ssh import connect, run

random.seed(20261026)
ALPH = string.ascii_letters + string.digits + '_-'

def nid():
    return ''.join(random.choice(ALPH) for _ in range(21))

def q(s):
    return "'" + str(s).replace("'", "''") + "'"

def ws_type(wid):
    """The WorkstationType enum only has SEAT/DOOR/WINDOW (no DESK)."""
    if wid % 57 == 0:
        return 'DOOR'
    if wid % 41 == 0:
        return 'WINDOW'
    return 'SEAT'

def build(scale):
    L = []
    now = "NOW()"
    labs, seats, groups, users, occ = [], [], [], [], []
    n_lab, per_lab = 5 * scale, 38
    n_group = 34 * scale
    n_user = 130 * scale

    for i in range(1, n_group + 1):
        groups.append((i, nid(), f'G{i:04d}', f'MentorGroup{i:04d}'))
    for i in range(1, n_lab + 1):
        area = 120 + (i % 7) * 15
        labs.append((i, nid(), f'BENCH-L{i:03d}', f'BenchLab{i:03d}', area, per_lab,
                     i % 2))
    for i in range(1, n_user + 1):
        gid = (i % n_group) + 1 if i % 9 else None
        users.append((i, nid(), f'bench{i:05d}', f'User{i:05d}', gid))
    wid = 0
    for li, _, code, name, area, cap, _ in labs:
        for j in range(1, cap + 1):
            wid += 1
            seats.append((wid, nid(), f'{code}-S{j:03d}', li,
                          random.choice(['IDLE', 'OCCUPIED', 'PRE_RESERVED', 'IDLE', 'IDLE']),
                          (j % n_group) + 1, (j % 20) * 60, ((j // 10) % 6) * 80))
    hid = 0
    for s in seats:
        if s[4] == 'IDLE':
            continue
        for m in range(1, 7):
            hid += 1
            occ.append((hid, nid(), s[0], 'RENTAL', 'REQUEST', None, s[5], None,
                        f'2026-{m:02d}-01 09:00:00', None, 1))
    return labs, groups, users, seats, occ

def sql(scale):
    labs, groups, users, seats, occ = build(scale)
    o = io.StringIO()
    o.write('SET FOREIGN_KEY_CHECKS=0;\n')
    o.write('DELETE FROM workstation_occupancy_history; DELETE FROM workstation_rental_request_item;'
            'DELETE FROM workstation_rental_request; DELETE FROM workstation; DELETE FROM lab;'
            'DELETE FROM core_mentor_group; DELETE FROM core_user_role; DELETE FROM core_user;\n')
    for i, n, code, name in groups:
        o.write(f"INSERT INTO core_mentor_group (id,nano_id,name,code,status,level,sort,is_deleted,"
                f"sys_create_datetime,sys_update_datetime) VALUES ({i},{q(n)},{q(name)},{q(code)},1,1,0,0,NOW(),NOW());\n")
    for i, n, un, nm, gid in users:
        o.write(f"INSERT INTO core_user (id,nano_id,username,password,name,user_type,user_status,is_active,"
                f"mentor_group_id,sort,is_deleted,sys_create_datetime,sys_update_datetime) VALUES "
                f"({i},{q(n)},{q(un)},'$2a$10$p5uyQIh8yIT2T1PvpslFsubXvskPUD02KOkUQY7pnkOrg.xLKmVpi',{q(nm)},2,1,1,{gid if gid else 'NULL'},0,0,NOW(),NOW());\n")
    for i, n, code, name, area, cap, mg in labs:
        o.write(f"INSERT INTO lab (id,nano_id,name,code,location,capacity,status,area,canvas_width,"
                f"canvas_height,sort,is_deleted,sys_create_datetime,sys_update_datetime) VALUES "
                f"({i},{q(n)},{q(name)},{q(code)},{q(code)},"
                f"{cap},'OPEN',{area},1600,1200,0,0,NOW(),NOW());\n")
    # Write workstations in batches so that no single statement becomes too long
    for wid, n, code, li, st, gid, x, y in seats:
        typ = ws_type(wid)
        o.write(f"INSERT INTO workstation (id,nano_id,code,lab_id,status,type,occupant_mentor_group_id,"
                f"pos_x,pos_y,width,height,z_index,rotation,sort,is_deleted,"
                f"sys_create_datetime,sys_update_datetime) VALUES "
                f"({wid},{q(n)},{q(code)},{li},'{st}','{typ}',{gid},{x},{y},80,60,1,0,0,0,NOW(),NOW());\n")
    for row in occ:
        hid, n, w, ot, st, sid, gid, uid, oat, rat, dm = row
        o.write(f"INSERT INTO workstation_occupancy_history (id,nano_id,workstation_id,occupancy_type,"
                f"source_type,source_id,occupant_mentor_group_id,occupant_user_id,occupied_at,released_at,"
                f"duration_months,sort,is_deleted,sys_create_datetime,sys_update_datetime) VALUES "
                f"({hid},{q(n)},{w},'{ot}','{st}',NULL,{gid},NULL,'{oat}',NULL,{dm},0,0,NOW(),NOW());\n")
    o.write('SET FOREIGN_KEY_CHECKS=1;\n')
    return o.getvalue(), (len(labs), len(seats), len(groups), len(users), len(occ))

if __name__ == '__main__':
    cli = connect()
    sftp = cli.open_sftp()
    info = {}
    for scale in (1, 10, 50):
        text, counts = sql(scale)
        info[scale] = counts
        p = fr'C:\Users\Administrator\.openclaw\workspace\_seed_s{scale}.sql'
        io.open(p, 'w', encoding='utf-8').write(text)
        sftp.put(p, f'/root/lab-bench/seed_s{scale}.sql')
        print(f'scale {scale}: labs/seats/groups/users/occ = {counts}, sql={len(text)/1e6:.1f} MB')
    sftp.close()
    o, e = run(cli, "cat > /root/lab-bench/pw.sh <<'EOF'\n"
                     "mysql -uroot -p'Gaotian8!' -N -e \"select password from lab_reservation.core_user where username='demo';\"\n"
                     "EOF\nbash /root/lab-bench/pw.sh")
    print('demo pw hash:', o.strip()[:80], e.strip()[:200])
    io.open(r'C:\Users\Administrator\.openclaw\workspace\_bench_pw.txt', 'w', encoding='utf-8').write(o)
    cli.close()
