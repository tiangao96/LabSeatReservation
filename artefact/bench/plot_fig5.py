#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Generate Figure 5 (monthly occupancy accounting example for Mentor Group A).

Reproduces the worked example in artefact/eval/fig5_mentor_group_a_example.sql:

  Case 1 (WS-01): one hold 28 Mar -> 3 Apr crosses a month boundary
                  -> billed March AND April (2 seat-months).
  Case 2 (WS-02): two fragments in July (5-19, 20-31)
                  -> merged, billed July once (1 seat-month).

  Result: S_A(T) = 3 seat-months; with a_j = 135.0 / 38 = 3.55 m2,
          area-months = 3 * 3.55 = 10.65 m2-month.

Usage:
    python3 plot_fig5.py --out-dir ./docs/images
"""
import argparse
import os

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.dates as mdates
from datetime import datetime, timedelta


def _d(s):
    return datetime.strptime(s, '%Y-%m-%d')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out-dir', default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                      '..', '..', 'docs', 'images'))
    args = ap.parse_args()
    os.makedirs(args.out_dir, exist_ok=True)

    fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(9.5, 5.2), dpi=150,
                                   gridspec_kw={'height_ratios': [2, 1]})

    # --- Top: timeline of the two cases ---
    ax1.set_title('Mentor Group A — occupancy fragments', fontsize=11, fontweight='bold')

    # Case 1: WS-01 crosses March -> April
    c1 = (_d('2026-03-28'), _d('2026-04-03'))
    # Case 2: WS-02 two fragments in July
    c2a = (_d('2026-07-05'), _d('2026-07-19'))
    c2b = (_d('2026-07-20'), _d('2026-07-31'))

    ax1.broken_barh([(mdates.date2num(c1[0]), (c1[1] - c1[0]).days)],
                    (2.0, 0.8), facecolors='#2980b9', label='WS-01 (one hold)')
    ax1.broken_barh([(mdates.date2num(c2a[0]), (c2a[1] - c2a[0]).days)],
                    (0.4, 0.8), facecolors='#e67e22', label='WS-02 (fragment 1)')
    ax1.broken_barh([(mdates.date2num(c2b[0]), (c2b[1] - c2b[0]).days)],
                    (0.4, 0.8), facecolors='#e67e22', label='WS-02 (fragment 2)')

    # month boundaries (1 Mar, 1 Apr, 1 May, 1 Jul, 1 Aug)
    for m in ['2026-03-01', '2026-04-01', '2026-05-01', '2026-07-01', '2026-08-01']:
        x = mdates.date2num(_d(m))
        ax1.axvline(x, color='#bdc3c7', lw=0.7, ls='--')

    ax1.set_yticks([0.8, 2.4])
    ax1.set_yticklabels(['WS-02', 'WS-01'])
    ax1.set_xlim(mdates.date2num(_d('2026-02-20')), mdates.date2num(_d('2026-08-10')))
    ax1.xaxis.set_major_locator(mdates.MonthLocator())
    ax1.xaxis.set_major_formatter(mdates.DateFormatter('%b %Y'))
    ax1.grid(axis='x', alpha=0.25)

    # annotation of the billing outcome
    ax1.annotate('Mar billed + Apr billed\n= 2 seat-months', xy=(mdates.date2num(_d('2026-04-01')), 2.4),
                 xytext=(mdates.date2num(_d('2026-04-20')), 3.4), fontsize=9,
                 arrowprops=dict(arrowstyle='->', lw=0.8))
    ax1.annotate('fragments merged\nJul billed = 1 seat-month', xy=(mdates.date2num(_d('2026-07-15')), 1.2),
                 xytext=(mdates.date2num(_d('2026-03-01')), 1.4), fontsize=9,
                 arrowprops=dict(arrowstyle='->', lw=0.8))
    ax1.set_ylim(0, 4.0)

    # --- Bottom: billing summary table ---
    ax2.axis('off')
    ax2.set_title('Billing result for Mentor Group A', fontsize=11, fontweight='bold', loc='left')
    rows = [
        ('WS-01', 'Mar 2026, Apr 2026', '2'),
        ('WS-02', 'Jul 2026 (merged)', '1'),
        ('S_A(T)', 'total seat-months', '3'),
        ('area-months', '3 x 3.55 m2', '10.65 m2-month'),
    ]
    cell = [['Workstation', 'Billed months', 'Seat-months']]
    cell += rows
    tbl = ax2.table(cellText=cell, cellLoc='center', loc='center',
                    colWidths=[0.22, 0.34, 0.22])
    tbl.auto_set_font_size(False)
    tbl.set_fontsize(9)
    tbl.scale(1, 1.6)

    fig.suptitle('Figure 5. Monthly occupancy accounting example for Mentor Group A',
                 fontsize=11, y=0.99)
    fig.tight_layout(rect=[0, 0, 1, 0.96])
    out = os.path.join(args.out_dir, 'figure5-accounting-example.png')
    fig.savefig(out)
    plt.close(fig)
    print('wrote', out)


if __name__ == '__main__':
    main()
