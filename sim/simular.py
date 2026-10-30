"""Simula N mandatos por estrategia y resume resultados. Uso: python simular.py [N]"""
import sys, random, copy, statistics, collections, json
from motor import Juego, CARTAS, R, STATS

BUEN_GOBIERNO = 6.0


def puntaje_estado(j):
    """Heuristica para la estrategia 'inteligente': nota provisoria con penalizacion por riesgo."""
    p = j.promesas; j.promesas = []
    n = j.nota(); j.promesas = p
    n -= 1.0 * j.n_crisis()
    n -= max(0, 10 - j.s["reservas"]) * 0.25
    n -= max(0, 32 - j.s["popularidad"]) * 0.15
    n -= max(0, j.s["inflacion"] - 4) * 0.2
    if j.derrota: n -= 20
    return n


def asegurar_votos(j, cid, objetivo=0.6):
    """Usa acciones para subir la probabilidad: convencer/negociar al neutral con mas bancas."""
    for _ in range(R["mandato"]["acciones_por_turno"]):
        if j.prob_aprobacion(cid) >= objetivo: return
        neutrales = [b for b in j.bloques if j.estado_bloque(b) == "neutral" and not b.get("oficialista")]
        if not neutrales: return
        b = max(neutrales, key=lambda x: x["diputados"] + 3 * x["senadores"])
        if not j.accion("convencer", b["id"]):
            if not j.accion("negociar", b["id"]):
                if j.s["popularidad"] > 45: j.accion("presionar", b["id"])
                return


def elegir(j, mano, criterio):
    if not mano: return None
    if criterio == "aleatoria": return j.rng.choice(mano)
    if criterio == "mas_barata": return min(mano, key=lambda c: (CARTAS[c].get("costo_dinero", 0), -j.prob_aprobacion(c)))
    if criterio == "social":
        m = [c for c in mano if CARTAS[c]["ideologia"] <= 0]
        return min(m, key=lambda c: CARTAS[c]["ideologia"]) if m else None
    if criterio == "liberal":
        m = [c for c in mano if CARTAS[c]["ideologia"] >= 0]
        return max(m, key=lambda c: CARTAS[c]["ideologia"]) if m else None
    if criterio == "popular":
        return max(mano, key=lambda c: sum(e["valor"] for e in CARTAS[c]["efectos"] if e["stat"] == "popularidad" and e["demora"] == 0))
    raise ValueError(criterio)


def turno_estrategia(j, nombre):
    mano = j.mano()
    if nombre == "pasar": return
    if nombre == "inteligente": return turno_inteligente(j, mano)
    criterio = {"aleatoria": "aleatoria", "mas_barata": "mas_barata", "social": "social", "liberal": "liberal",
                "popular": "popular", "dnu_siempre": "aleatoria"}[nombre]
    cid = elegir(j, mano, criterio)
    if cid is None: return
    if nombre == "dnu_siempre" and CARTAS[cid]["decretable"] and j.cp >= R["capital_politico"]["dnu_costo"]:
        j.jugar(cid, dnu=True); return
    if nombre in ("social", "liberal", "mas_barata"): asegurar_votos(j, cid)
    j.jugar(cid)


def turno_inteligente(j, mano, horizonte=8, muestras=2):
    """Prueba cada opcion (pasar, cada carta por Congreso o DNU) mirando 'horizonte' turnos y elige la mejor."""
    opciones = [(None, False)] + [(c, False) for c in mano] + [(c, True) for c in mano if CARTAS[c]["decretable"]]
    mejor, mejor_v = (None, False), -1e9
    for cid, dnu in opciones:
        v = 0
        for m in range(muestras):
            k = copy.deepcopy(j); k.rng = random.Random(j.rng.random())
            if cid:
                if not dnu: asegurar_votos(k, cid)
                if k.jugar(cid, dnu=dnu) is None: v = -1e9; break
            for _ in range(horizonte):
                k.fin_de_turno()
                if k.terminado(): break
                k.inicio_turno()
            v += puntaje_estado(k)
        if v > mejor_v: mejor_v, mejor = v, (cid, dnu)
    cid, dnu = mejor
    if cid:
        if not dnu: asegurar_votos(j, cid)
        j.jugar(cid, dnu=dnu)


def mandato(estrategia, seed, perfil=None):
    rng = random.Random(seed * 7919)
    promesas = rng.sample([p["id"] for p in R["promesas"]], 3)
    j = Juego(seed=seed, perfil=perfil, promesas=promesas)
    serie = []
    while not j.terminado():
        j.inicio_turno()
        turno_estrategia(j, estrategia)
        j.fin_de_turno()
        serie.append(dict(j.s))
    return j, serie


def resumen(estrategia, n, perfil=None):
    notas, derrotas, finales, aprob, rech = [], collections.Counter(), [], collections.Counter(), collections.Counter()
    hiper = default = 0; duracion = []; popmin = []; crisis_pop = 0
    for seed in range(n):
        j, serie = mandato(estrategia, seed, perfil)
        duracion.append(j.turno - 1)
        if j.derrota: derrotas[j.derrota] += 1
        else: notas.append(j.nota()); finales.append(dict(j.s))
        for t, tipo, cid in j.log:
            if tipo in ("aprobada", "dnu"): aprob[cid] += 1
            elif tipo == "rechazada": rech[cid] += 1
        popmin.append(min(x["popularidad"] for x in serie)); crisis_pop += any(x["popularidad"] < 25 for x in serie)
        hiper += any(s["inflacion"] >= 15 for s in serie); default += any(s["reservas"] <= 0 for s in serie)
    total_der = sum(derrotas.values())
    out = {
        "estrategia": estrategia + (f"/{perfil}" if perfil else ""),
        "derrota_%": round(100 * total_der / n, 1),
        "derrotas": dict(derrotas),
        "buen_gobierno_%": round(100 * sum(1 for x in notas if x >= BUEN_GOBIERNO) / n, 1),
        "nota_media": round(statistics.mean(notas), 2) if notas else None,
        "nota_max": round(max(notas), 2) if notas else None,
        "hiper_%": round(100 * hiper / n, 1), "default_%": round(100 * default / n, 1),
        "duracion_media": round(statistics.mean(duracion), 1),
        "pop_min_media": round(statistics.mean(popmin), 1), "pop_crisis_%": round(100 * crisis_pop / n, 1),
    }
    if finales:
        out["final_medio"] = {k: round(statistics.mean(f[k] for f in finales), 1) for k in STATS}
    out["aprobadas"] = dict(aprob); out["rechazadas"] = dict(rech)
    return out


if __name__ == "__main__":
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    estrategias = sys.argv[2].split(",") if len(sys.argv) > 2 else ["pasar", "aleatoria", "mas_barata", "social", "liberal", "popular", "dnu_siempre", "inteligente"]
    res = []
    for e in estrategias:
        r = resumen(e, n if e != "inteligente" else max(30, n // 10))
        res.append(r)
        print(f"{r['estrategia']:<14} derrota {r['derrota_%']:>5}%  buen gob {r['buen_gobierno_%']:>5}%  nota {r['nota_media']}  max {r['nota_max']}  hiper {r['hiper_%']}%  default {r['default_%']}%  popmin {r['pop_min_media']} popcrisis {r['pop_crisis_%']}%  {r['derrotas']}")
        if "final_medio" in r: print("   final:", r["final_medio"])
    json.dump(res, open("resultados.json", "w"), indent=1, ensure_ascii=False)
