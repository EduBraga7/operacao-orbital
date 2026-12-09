import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from common import *

def tank():
    root = empty("selftest_tank")
    hull = box("Hull", (2.6, 4.2, 1.0), (0, 0, 0.9), material=team_paint(), bev=0.12, parent=root, taper=0.85)
    for sx in (-1, 1):
        box("Track", (0.7, 4.6, 0.9), (sx * 1.45, 0, 0.5), material=pal("cet", "rubber"), bev=0.15, parent=root)
    tur = empty("Turret", (0, 0.3, 1.45), parent=root)
    box("TurretBody", (1.6, 1.9, 0.7), (0, 0, 0.3), material=pal("cet", "hull"), bev=0.1, parent=tur, taper=0.8)
    cyl("Barrel", 0.14, 2.6, (0, -1.9, 0.35), rot=(90, 0, 0), material=pal("cet", "metal"), parent=tur)
    box("Glow", (1.0, 0.08, 0.12), (0, -0.96, 0.45), material=team_glow(), bev=0.01, parent=tur)
    box("T2_Armor", (2.8, 1.2, 0.3), (0, 1.2, 1.5), material=pal("cet", "accent"), parent=root)
    return root

build("selftest_tank", "props", tank)
