#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate Figure 4 (core database schema and occupancy accounting).

Draws the entity-relationship diagram of the accounting-relevant tables from
the release DDL (repository: sql/schema.sql). The table and column list is
hand-maintained here to match Figure 4; the authoritative definition is
sql/schema.sql.

Usage:
    python3 plot_schema.py --out-dir ./docs/images

Requires: Python 3.8+, matplotlib.
"""
import argparse
import os

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

HERE = os.path.dirname(os.path.abspath(__file__))

# (table_name, [(column, key)], )  -- key in {'PK','FK',''} ; FK columns list target table
TABLES = {
    'core_user': [
        ('id', 'PK'), ('username', ''), ('name', ''), ('mentor_group_id', 'FK'),
        ('dept_id', 'FK'), ('user_type', ''), ('user_status', ''),
    ],
    'core_mentor_group': [
        ('id', 'PK'), ('name', ''), ('code', ''), ('department', ''), ('lead_id', 'FK'),
    ],
    'core_role': [
        ('id', 'PK'), ('code', ''), ('name', ''),
    ],
    'audit_log': [
        ('id', 'PK'), ('user_id', 'FK'), ('module', ''), ('action', ''),
        ('target_id', ''), ('create_time', ''),
    ],
    'lab': [
        ('id', 'PK'), ('name', ''), ('code', ''), ('capacity', ''), ('area', ''),
        ('status', ''),
    ],
    'workstation': [
        ('id', 'PK'), ('code', ''), ('lab_id', 'FK'), ('status', ''), ('type', ''),
        ('occupant_mentor_group_id', 'FK'), ('current_user_id', 'FK'),
    ],
    'workstation_rental_request': [
        ('id', 'PK'), ('requester_mentor_group_id', 'FK'), ('lab_id', 'FK'),
        ('start_month', ''), ('end_month', ''), ('month_count', ''),
        ('workstation_count', ''), ('status', ''), ('workstation_area', ''),
    ],
    'workstation_rental_request_item': [
        ('id', 'PK'), ('rental_request_id', 'FK'), ('workstation_id', 'FK'),
        ('end_month', ''),
    ],
    'workstation_month_claim': [
        ('workstation_id', 'PK'), ('month', 'PK'), ('rental_request_id', 'FK'),
    ],
    'workstation_occupancy_history': [
        ('id', 'PK'), ('workstation_id', 'FK'), ('occupant_mentor_group_id', 'FK'),
        ('occupant_user_id', 'FK'), ('occupied_at', ''), ('released_at', ''),
        ('duration_months', ''), ('workstation_area_snapshot', ''),
    ],
}

# Logical FK edges: (from_table, to_table)
EDGES = [
    ('core_user', 'core_mentor_group'),
    ('core_user', 'core_dept'),
    ('core_mentor_group', 'core_user'),          # lead_id -> core_user
    ('audit_log', 'core_user'),
    ('lab', 'core_user'),                        # manager_id
    ('lab', 'core_mentor_group'),
    ('workstation', 'lab'),
    ('workstation', 'core_mentor_group'),
    ('workstation', 'core_user'),
    ('workstation_rental_request', 'core_mentor_group'),
    ('workstation_rental_request', 'lab'),
    ('workstation_rental_request_item', 'workstation_rental_request'),
    ('workstation_rental_request_item', 'workstation'),
    ('workstation_month_claim', 'workstation'),
    ('workstation_month_claim', 'workstation_rental_request'),
    ('workstation_occupancy_history', 'workstation'),
    ('workstation_occupancy_history', 'core_mentor_group'),
    ('workstation_occupancy_history', 'core_user'),
]

# Three-column layout (x of left edge, in figure coordinates 0..16)
COLUMNS = {
    'core_user': 0.4,
    'core_mentor_group': 0.4,
    'core_role': 0.4,
    'audit_log': 0.4,
    'lab': 5.8,
    'workstation': 5.8,
    'workstation_rental_request': 10.6,
    'workstation_rental_request_item': 10.6,
    'workstation_month_claim': 10.6,
    'workstation_occupancy_history': 10.6,
}

# Row (y position of top edge) per table
ROWS = {
    'core_user': 8.6,
    'core_mentor_group': 6.6,
    'core_role': 5.2,
    'audit_log': 3.4,
    'lab': 8.6,
    'workstation': 6.0,
    'workstation_rental_request': 8.9,
    'workstation_rental_request_item': 6.6,
    'workstation_month_claim': 4.9,
    'workstation_occupancy_history': 3.4,
}

BOX_W = 4.6
ROW_H = 0.30
HEAD_H = 0.42


def draw():
    fig, ax = plt.subplots(figsize=(16, 10.2), dpi=150)
    ax.set_xlim(0, 16)
    ax.set_ylim(0, 10.2)
    ax.axis('off')

    # Zone headers
    zones = [
        (0.4, 'Users & Organization'),
        (5.8, 'Resources'),
        (10.6, 'Requests & Occupancy'),
    ]
    for zx, title in zones:
        ax.text(zx + BOX_W / 2, 9.85, title, ha='center', va='center',
                fontsize=13, fontweight='bold', color='#2c3e50')

    anchors = {}   # table -> (x_center, y_center)
    for tbl, cols in TABLES.items():
        x = COLUMNS[tbl]
        top = ROWS[tbl]
        h = HEAD_H + len(cols) * ROW_H
        box = FancyBboxPatch((x, top - h), BOX_W, h,
                             boxstyle='round,pad=0.05,rounding_size=0.08',
                             linewidth=1.1, edgecolor='#34495e', facecolor='#ecf0f1')
        ax.add_patch(box)
        ax.text(x + BOX_W / 2, top - HEAD_H / 2 - 0.02, tbl,
                ha='center', va='center', fontsize=10, fontweight='bold',
                family='monospace')
        ax.plot([x + 0.1, x + BOX_W - 0.1], [top - HEAD_H, top - HEAD_H],
                color='#bdc3c7', lw=0.8)
        for i, (col, key) in enumerate(cols):
            y = top - HEAD_H - ROW_H / 2 - i * ROW_H
            txt = f'{col}'
            if key == 'PK':
                txt += '  PK'
                colkw = dict(color='#c0392b', fontweight='bold')
            elif key == 'FK':
                txt += '  FK'
                colkw = dict(color='#2980b9')
            else:
                colkw = dict(color='#2c3e50')
            ax.text(x + 0.25, y, txt, ha='left', va='center',
                    fontsize=8, family='monospace', **colkw)
        anchors[tbl] = (x + BOX_W / 2, top - h / 2)

    # Edges (skip core_dept, which is not drawn)
    drawn = set()
    for a, b in EDGES:
        if a not in anchors or b not in anchors:
            continue
        if (a, b) in drawn:
            continue
        drawn.add((a, b))
        (x1, y1), (x2, y2) = anchors[a], anchors[b]
        arrow = FancyArrowPatch((x1, y1), (x2, y2),
                                arrowstyle='-|>', mutation_scale=10,
                                color='#7f8c8d', lw=0.7, alpha=0.8,
                                connectionstyle='arc3,rad=0.06')
        ax.add_patch(arrow)

    ax.text(8, 0.25,
            'Figure 4. Core database schema and occupancy accounting  '
            '(generated from sql/schema.sql)',
            ha='center', va='center', fontsize=11, style='italic', color='#2c3e50')
    fig.tight_layout(pad=0.4)
    return fig


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out-dir', default=os.path.join(HERE, '..', '..', 'docs', 'images'))
    args = ap.parse_args()
    os.makedirs(args.out_dir, exist_ok=True)
    fig = draw()
    out = os.path.join(args.out_dir, 'figure4-schema.png')
    fig.savefig(out)
    plt.close(fig)
    print('wrote', out)


if __name__ == '__main__':
    main()
