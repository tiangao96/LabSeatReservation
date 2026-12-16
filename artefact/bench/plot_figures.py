#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate the three data figures of the manuscript from the raw eval JSON.

Reads the checked-in raw results under artefact/eval/ and re-draws:

  Figure 8  ->  Duplicate assignment rate for concurrent approvals.
                Source: out_race_base.json (guard disabled) vs
                        out_race_guard.json (guard enabled).
  Figure 9  ->  P95 latency of four endpoints at 1/4/8/16 clients.
                Source: out_latency5.json (Table 6).
  Figure 10 ->  Median latency of the workstation room query at three
                database sizes (190 / 1,900 / 9,500 workstations).
                Source: scale5_s1.json, scale5_s10.json, scale5_s50.json.

Usage:
    python3 plot_figures.py --out-dir ./docs/images

Requires: Python 3.8+, matplotlib, numpy. Standard library only otherwise.
"""
import argparse
import json
import os
from collections import defaultdict

import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

HERE = os.path.dirname(os.path.abspath(__file__))
EVAL = os.path.normpath(os.path.join(HERE, '..', 'eval'))


def load(name):
    with open(os.path.join(EVAL, name), encoding='utf-8') as f:
        return json.load(f)


# ---------------------------------------------------------------------------
# Figure 8 — duplicate assignment rate (guard on vs off)
# ---------------------------------------------------------------------------
def figure8(out_dir):
    base = load('out_race_base.json')
    guard = load('out_race_guard.json')

    # Count approve vs create rounds and their violations.
    def split(j):
        approve = create = 0
        va = vc = 0
        for r in j['rounds']:
            if 'approve_codes' in r:
                approve += 1
                va += int(r.get('violation'))
            else:
                create += 1
                vc += int(r.get('violation'))
        return approve, va, create, vc

    ba, bva, bc, bvc = split(base)
    ga, gva, gc, gvc = split(guard)

    labels = ['Concurrent\napproval', 'Concurrent\ncreate (auto-approve)']
    off = [100.0 * bva / ba, 100.0 * bvc / bc]   # guard disabled
    on = [100.0 * gva / ga, 100.0 * gvc / gc]    # guard enabled

    x = np.arange(len(labels))
    w = 0.36
    fig, ax = plt.subplots(figsize=(6.4, 4.0), dpi=150)
    ax.bar(x - w / 2, off, w, label='Guard disabled (baseline)', color='#c0392b')
    ax.bar(x + w / 2, on, w, label='Guard enabled', color='#27ae60')
    ax.set_xticks(x)
    ax.set_xticklabels(labels)
    ax.set_ylabel('Duplicate assignment rate (%)')
    ax.set_ylim(0, 100)
    for xi, v in zip(x - w / 2, off):
        ax.text(xi, v + 2, f'{v:.0f}%', ha='center', fontsize=9)
    for xi, v in zip(x + w / 2, on):
        ax.text(xi, v + 2, f'{v:.0f}%', ha='center', fontsize=9)
    ax.legend()
    ax.set_title('Figure 8. Duplicate assignment rate for concurrent approvals')
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, 'figure8-duplicate-rate.png'))
    plt.close(fig)
    print(f'wrote figure8-duplicate-rate.png (off={off}, on={on})')


# ---------------------------------------------------------------------------
# Figure 9 — P95 latency of four endpoints vs concurrency
# ---------------------------------------------------------------------------
def figure9(out_dir):
    lat = load('out_latency5.json')
    endpoints = lat['endpoints']
    # Short display names matching the manuscript (Table 6).
    short = {
        'GET /api/labs': 'GET /api/labs',
        'GET /api/workstations (200 rows)': 'GET /api/workstations\n(one room, 38 rows)',
        'GET /api/workstation-rental-requests': 'GET /api/workstation-\nrental-requests',
        'GET student usage (group)': 'GET per-group usage',
    }
    cons = [1, 4, 8, 16]
    by_ep = defaultdict(dict)
    for c in lat['cells']:
        by_ep[c['endpoint']][c['conc']] = c['p95']['median']

    fig, ax = plt.subplots(figsize=(7.0, 4.6), dpi=150)
    colors = ['#1f77b4', '#ff7f0e', '#2ca02c', '#d62728']
    for i, ep in enumerate(endpoints):
        ys = [by_ep[ep][k] for k in cons]
        ax.plot(cons, ys, marker='o', label=short[ep], color=colors[i % 4])
    ax.set_xlabel('Concurrent clients')
    ax.set_ylabel('P95 latency (ms)')
    ax.set_xticks(cons)
    ax.set_yscale('log')
    ax.grid(True, which='both', alpha=0.3)
    ax.legend(fontsize=8)
    ax.set_title('Figure 9. P95 latency of four endpoints at varying concurrency')
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, 'figure9-p95-latency.png'))
    plt.close(fig)
    print('wrote figure9-p95-latency.png')


# ---------------------------------------------------------------------------
# Figure 10 — median latency of the workstation room query at 3 DB sizes
# ---------------------------------------------------------------------------
def figure10(out_dir):
    sizes = ['190', '1,900', '9,500']
    files = ['scale5_s1.json', 'scale5_s10.json', 'scale5_s50.json']
    medians = []
    for f in files:
        j = load(f)
        ws = [c for c in j['cells'] if c['endpoint'] == 'ws100' and c['conc'] == 1]
        medians.append(ws[0]['p50']['median'] if ws else float('nan'))

    fig, ax = plt.subplots(figsize=(6.4, 4.0), dpi=150)
    bars = ax.bar(sizes, medians, width=0.5, color='#34495e')
    ax.set_xlabel('Database size (workstations)')
    ax.set_ylabel('Median latency (ms)')
    ax.set_ylim(0, max(medians) * 1.3)
    for b, v in zip(bars, medians):
        ax.text(b.get_x() + b.get_width() / 2, v + 0.5, f'{v:.1f}',
                ha='center', fontsize=9)
    ax.set_title('Figure 10. Median latency of the 38-workstation room query\n'
                 'at three database sizes')
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, 'figure10-scale-latency.png'))
    plt.close(fig)
    print(f'wrote figure10-scale-latency.png ({medians})')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out-dir', default=os.path.join(HERE, '..', '..', 'docs', 'images'))
    args = ap.parse_args()
    os.makedirs(args.out_dir, exist_ok=True)
    figure8(args.out_dir)
    figure9(args.out_dir)
    figure10(args.out_dir)


if __name__ == '__main__':
    main()
