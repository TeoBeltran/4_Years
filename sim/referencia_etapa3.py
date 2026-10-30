"""Genera 4-years/tests/referencia_etapa3.json: 48 turnos sin jugar cartas, solo con las formulas
(sin eventos, crisis, Congreso, elecciones ni derrotas). El test de Godot tiene que dar lo mismo."""
import json, os
from motor import Juego

j = Juego(seed=0, sistemas=set())
serie = []
for _ in range(48):
    j.inicio_turno(); j.fin_de_turno()
    serie.append({"turno": j.turno - 1, "stats": dict(j.s), "capital_politico": j.cp})
destino = os.path.join(os.path.dirname(__file__), "..", "4-years", "tests", "referencia_etapa3.json")
os.makedirs(os.path.dirname(destino), exist_ok=True)
json.dump({"_doc": "Generado por sim/referencia_etapa3.py. No editar a mano.", "turnos": serie}, open(destino, "w"), indent=1)
print("ok", destino)
for t in (1, 12, 24, 48):
    print(t, {k: round(v, 2) for k, v in serie[t - 1]["stats"].items()}, "CP", serie[t - 1]["capital_politico"])
