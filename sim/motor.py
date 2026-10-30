"""Motor de reglas de PRESIDENTE / DIPUTADOS (prototipo Etapa 1).

Lee los mismos JSON que usa Godot (4-years/data). Toda la logica que este
archivo implementa se porta despues al GameState de Godot (Etapa 3+).
"""
import json, random, copy, itertools, os

DATA = os.path.join(os.path.dirname(__file__), "..", "4-years", "data")


def cargar(nombre):
    with open(os.path.join(DATA, nombre), encoding="utf-8") as f:
        return json.load(f)


STATS = cargar("stats.json")["stats"]
CARTAS = {c["id"]: c for c in cargar("cards.json")["cartas"]}
BLOQUES = cargar("blocks.json")["bloques"]
R = cargar("rules.json")

SERVICIOS = ("educacion", "salud", "seguridad")


def clamp(x, a, b):
    return max(a, min(b, x))


class Juego:
    TODOS = {"eventos", "crisis", "congreso", "elecciones", "derrotas"}

    def __init__(self, seed=0, perfil=None, promesas=None, sistemas=None):
        """sistemas: subconjunto de TODOS a activar (None = todos). Con set() queda solo la Etapa 3: formulas."""
        self.sistemas = self.TODOS if sistemas is None else set(sistemas)
        self.rng = random.Random(seed)
        self.turno = 1
        self.s = {k: float(v["inicial"]) for k, v in STATS.items()}
        self.bloques = copy.deepcopy(BLOQUES)
        for b in self.bloques:
            b["coalicion_hasta"] = 0
            b["coalicion_sin_cumplir"] = 0
        self.cp = R["capital_politico"]["inicial"]
        self.leyes = {}            # id -> {"dnu": bool, "turno": int}
        self.cola = []             # efectos programados
        self.enfriamiento = {}     # id -> turno en que vuelve a estar disponible
        self.emision = [0.0] * R["inflacion"]["ventana_emision"]
        self.emision_turno = 0.0
        self.hiper = False; self.hiper_ok = 0
        self.default = False; self.default_ok = 0
        self.escandalo_turno = -99
        self.pop_baja_turnos = 0
        self.derrota = None
        self.usados_dnu = 0
        self.cartas_jugadas = []
        self.presion = 0.0
        self.resultado_eleccion = None
        self.perfil = perfil
        self.promesas = promesas or []
        self.luna = R["popularidad"]["luna_de_miel_inicial"]
        self.log = []
        self._aplicar_perfil()

    # ------------------------------------------------------------ perfil
    def _aplicar_perfil(self):
        p = self.perfil
        if p == "negociador":
            for b in self.bloques: b["relacion"] += 5
        elif p == "economista":
            self.s["inflacion"] -= 1
        elif p == "carismatico":
            self.s["popularidad"] += 8; self.luna /= 2
        elif p == "reformista":
            for b in self.bloques:
                if b["ideologia"] < -30: b["relacion"] -= 8

    # ------------------------------------------------------------ util
    def estado_bloque(self, b):
        if b.get("coalicion_hasta", 0) >= self.turno: return "favor"
        c = R["congreso"]
        if b["relacion"] >= c["umbral_a_favor"]: return "favor"
        if b["relacion"] < c["umbral_en_contra"]: return "contra"
        return "neutral"

    def nivel(self, k):
        v, d = self.s[k], STATS[k]
        if d["mejor_alto"]:
            return "crisis" if v < d["crisis"] else "riesgo" if v < d["riesgo"] else "estable"
        return "crisis" if v >= d["crisis"] else "riesgo" if v >= d["riesgo"] else "estable"

    def n_crisis(self):
        n = sum(1 for k in STATS if STATS[k]["visible"] and self.nivel(k) == "crisis")
        return n + int(self.hiper) + int(self.default)

    def disponibles(self):
        out = []
        for cid, c in CARTAS.items():
            if cid in self.leyes: continue
            if self.enfriamiento.get(cid, 0) > self.turno: continue
            if self.default and any(e["stat"] == "reservas" and e["valor"] < 0 for e in c["efectos"]): continue
            out.append(cid)
        return out

    def mano(self):
        disp = self.disponibles()
        if not disp: return []
        # contextual: ayuda a la stat visible en peor estado
        orden = {"crisis": 0, "riesgo": 1, "estable": 2}
        peor = min((k for k in STATS if STATS[k]["visible"]), key=lambda k: orden[self.nivel(k)])
        signo = 1 if STATS[peor]["mejor_alto"] else -1
        ctx = [c for c in disp if any(e["stat"] == peor and e["valor"] * signo > 0 for e in CARTAS[c]["efectos"])]
        mano = []
        if ctx: mano.append(self.rng.choice(ctx))
        resto = [c for c in disp if c not in mano]
        self.rng.shuffle(resto)
        mano += resto[: 3 - len(mano)]
        return mano

    # ------------------------------------------------------------ congreso
    def afinidad(self, b, carta):
        return 1 - abs(b["ideologia"] - carta["ideologia"]) / R["congreso"]["afinidad_rango"]

    def p_neutral(self, b, carta):
        c = R["congreso"]
        p = (c["p_base"] + c["p_afinidad"] * self.afinidad(b, carta)
             + (self.s["popularidad"] - 50) / c["p_popularidad_div"]
             + (b["relacion"] - 50) / c["p_relacion_div"] + self.presion)
        if self.perfil == "reformista" and carta["mayoria"] != "simple": p += 0.10
        return clamp(p, c["p_min"], c["p_max"])

    def _votos_base(self, carta, camara):
        si = no = 0; neut = []
        for b in self.bloques:
            n = b[camara]
            if n == 0: continue
            e = self.estado_bloque(b)
            if e == "favor": si += n
            elif e == "contra": no += n
            else: neut.append((n, self.p_neutral(b, carta)))
        return si, no, neut

    def prob_camara(self, carta, camara):
        """Probabilidad EXACTA: enumera SI / NO / AUSENTE de cada bloque neutral (3^k combinaciones)."""
        total = R["congreso"]["dip_total"] if camara == "diputados" else R["congreso"]["sen_total"]
        a = R["congreso"]["prob_ausencia_neutral"]
        si0, no0, neut = self._votos_base(carta, camara)
        prob = 0.0
        for combo in itertools.product((0, 1, 2), repeat=len(neut)):
            pr = 1.0; si, no = si0, no0
            for (n, p), x in zip(neut, combo):
                if x == 0: pr *= p; si += n
                elif x == 1: pr *= (1 - p) * (1 - a); no += n
                else: pr *= (1 - p) * a
            if self._aprueba(carta["mayoria"], si, no, si + no, total, total // 2 + 1, camara):
                prob += pr
        return prob

    def _aprueba(self, mayoria, si, no, presentes, total, quorum, camara):
        if presentes < quorum: return False
        if mayoria == "simple": return si > no
        if mayoria == "absoluta":
            return si >= R["mayorias"]["absoluta"]["dip" if camara == "diputados" else "sen"]
        if mayoria == "especial":
            return si >= R["mayorias"]["especial"]["fraccion"] * presentes
        return False

    def prob_aprobacion(self, cid):
        c = CARTAS[cid]
        return self.prob_camara(c, "diputados") * self.prob_camara(c, "senadores")

    def votar(self, cid):
        """Resolucion real: cada bloque neutral tira su dado. Coincide con prob_aprobacion."""
        carta = CARTAS[cid]; a = R["congreso"]["prob_ausencia_neutral"]
        for camara in ("diputados", "senadores"):
            total = R["congreso"]["dip_total"] if camara == "diputados" else R["congreso"]["sen_total"]
            si, no, neut = self._votos_base(carta, camara)
            for n, p in neut:
                u = self.rng.random()
                if u < p: si += n
                elif u < p + (1 - p) * (1 - a): no += n
            if not self._aprueba(carta["mayoria"], si, no, si + no, total, total // 2 + 1, camara):
                return False
        return True

    # ------------------------------------------------------------ acciones
    def accion(self, tipo, bid):
        a = R["acciones"][tipo]
        b = next(x for x in self.bloques if x["id"] == bid)
        if tipo == "convencer":
            costo = a["capital"] + (1 if self.perfil == "economista" else 0)
            if self.cp < costo: return False
            self.cp -= costo
            fo = next(x for x in self.bloques if x.get("oficialista"))
            af = 1 - abs(b["ideologia"] - fo["ideologia"]) / R["congreso"]["afinidad_rango"]
            b["relacion"] += a["relacion"] if af >= a["afinidad_min"] else a["relacion_sin_afinidad"]
        elif tipo == "negociar":
            dinero = a["dinero"] - (1 if self.perfil == "negociador" else 0)
            if self.cp < a["capital"] or self.s["dinero"] < dinero: return False
            self.cp -= a["capital"]; self.s["dinero"] -= dinero
            b["relacion"] += a["relacion"] * (1 - b["lealtad"] * 0.5)
            self.s["corrupcion"] += a["corrupcion"]
        elif tipo == "presionar":
            costo = a["popularidad_si_debil"] if self.s["popularidad"] < a["umbral_debil"] else a["popularidad"]
            self.s["popularidad"] -= costo
            self.presion = a["bonus_prob"]
        elif tipo == "coalicion":
            if self.cp < a["capital"] or b["relacion"] < a["relacion_min"] or b.get("oficialista"): return False
            self.cp -= a["capital"]
            b["relacion"] = max(b["relacion"], a["relacion_fija"])
            b["coalicion_hasta"] = self.turno + a["duracion"]
            b["coalicion_sin_cumplir"] = 0
        b["relacion"] = clamp(b["relacion"], 0, 100)
        return True

    # ------------------------------------------------------------ cartas
    def jugar(self, cid, dnu=False):
        carta = CARTAS[cid]
        if dnu:
            if not carta["decretable"] or self.cp < R["capital_politico"]["dnu_costo"]: return None
            self.cp -= R["capital_politico"]["dnu_costo"]
            self.s["popularidad"] -= R["dnu"]["costo_popularidad"]
            self.usados_dnu += 1
            ok = True
        else:
            ok = self.votar(cid)
        self.presion = 0.0
        if not ok:
            self.cp += R["capital_politico"]["ley_rechazada"]
            self.log.append((self.turno, "rechazada", cid))
            return False
        if not dnu: self.cp += R["capital_politico"]["ley_aprobada"]
        self.cartas_jugadas.append(cid)
        self.s["dinero"] -= carta.get("costo_dinero", 0)
        if carta.get("queda_vigente", True):
            self.leyes[cid] = {"dnu": dnu, "turno": self.turno}
        else:
            self.enfriamiento[cid] = self.turno + carta.get("enfriamiento", 6)
        for e in carta["efectos"]:
            if e["demora"] == 0 and e["duracion"] == 0:
                self._aplicar(e["stat"], e["valor"])
            else:
                self.cola.append({"stat": e["stat"], "valor": e["valor"], "desde": self.turno + e["demora"],
                                  "hasta": None if e["duracion"] == -1 else self.turno + e["demora"] + max(e["duracion"], 1) - 1,
                                  "ley": cid if e["duracion"] == -1 else None})
        # reaccion de los bloques
        if not dnu:
            for b in self.bloques:
                b["relacion"] += R["congreso"]["cambio_por_ley"] * self.afinidad(b, carta) * (1 - b["lealtad"] * 0.5)
                if b.get("coalicion_hasta", 0) >= self.turno and self.afinidad(b, carta) >= 0:
                    b["coalicion_sin_cumplir"] = 0
        self.log.append((self.turno, "dnu" if dnu else "aprobada", cid))
        return True

    def _aplicar(self, k, v):
        if k == "emision":
            self.emision_turno += v; return
        if k in SERVICIOS and v > 0:
            v *= 1 - self.s["corrupcion"] / R["servicios"]["eficacia_corrupcion"]
        self.s[k] += v

    # ------------------------------------------------------------ turno
    def inicio_turno(self):
        self.estados_inicio = {b["id"]: self.estado_bloque(b) for b in self.bloques}

    def fin_de_turno(self):
        t = self.turno
        f, inf, pop = R["fiscal"], R["inflacion"], R["popularidad"]
        # 1. efectos programados
        nueva = []
        for e in self.cola:
            if e["ley"] and e["ley"] not in self.leyes: continue
            if e["desde"] <= t:
                self._aplicar(e["stat"], e["valor"])
            if e["hasta"] is None or e["hasta"] > t: nueva.append(e)
        self.cola = nueva
        # 2. eventos aleatorios
        for ev in (R["eventos_sim"] if "eventos" in self.sistemas else []):
            cond = ev.get("condicion")
            if cond:
                v = self.s[cond["stat"]]
                if not (v < cond["valor"] if cond["op"] == "<" else v >= cond["valor"]): continue
            if self.rng.random() < ev["prob"]:
                self.log.append((t, "evento", ev["id"]))
                for k, v in ev["efectos"].items(): self.s[k] += v
        if "eventos" in self.sistemas and self.rng.random() < self.s["corrupcion"] / R["corrupcion"]["prob_escandalo_divisor"]:
            self.escandalo_turno = t
            self.s["popularidad"] -= 6; self.cp -= 2
            for b in self.bloques: b["relacion"] -= 6
        # 3. fiscal y emision
        recaud = f["recaudacion_base"] * (1 - (self.s["desempleo"] - 7.5) * f["recaudacion_por_desempleo"])
        recaud *= 1 - self.s["inflacion"] / 100 * f["erosion_inflacion"]
        if self.default: recaud *= R["crisis"]["default"]["recaudacion_mult"]
        self.s["dinero"] += recaud - f["gasto_base"]
        emit = self.emision_turno; self.emision_turno = 0.0
        if self.s["dinero"] < 0:
            emit += -self.s["dinero"]; self.s["dinero"] = 0
        self.emision = self.emision[1:] + [emit]
        # 4. inflacion
        meta = (inf["piso"] + inf["coef_emision"] * sum(self.emision) / len(self.emision)
                + inf["espiral"] * max(0, self.s["inflacion"] - inf["umbral_espiral"]))
        if self.default: meta += inf["extra_default"]
        inercia = inf["inercia"] * (1.3 if self.perfil == "economista" else 1)
        self.s["inflacion"] += (meta - self.s["inflacion"]) * inercia
        # 5. desempleo, pobreza
        d = R["desempleo"]
        obj_d = d["base"] + d["peso_inflacion"] * max(0, self.s["inflacion"] - d["umbral_inflacion"])
        self.s["desempleo"] += (obj_d - self.s["desempleo"]) * d["velocidad"]
        p = R["pobreza"]
        obj_p = (p["base"] + p["peso_desempleo"] * (self.s["desempleo"] - p["ref_desempleo"])
                 + p["peso_inflacion"] * (self.s["inflacion"] - p["ref_inflacion"]))
        self.s["pobreza"] += (obj_p - self.s["pobreza"]) * p["velocidad"]
        # 6. servicios, reservas, corrupcion
        for k in SERVICIOS: self.s[k] -= R["servicios"]["decaimiento"]
        self.s["reservas"] -= R["reservas"]["drenaje_por_turno"]
        venc = R["reservas"]["vencimientos"].get(str(t))
        if venc: self.s["reservas"] -= venc
        self.s["corrupcion"] -= R["corrupcion"]["decaimiento"]
        # 7. popularidad
        serv = sum(self.s[k] for k in SERVICIOS) / 3
        obj = (pop["base"] - pop["peso_inflacion"] * (self.s["inflacion"] - pop["ref_inflacion"])
               - pop["peso_desempleo"] * (self.s["desempleo"] - pop["ref_desempleo"])
               - pop["peso_pobreza"] * (self.s["pobreza"] - pop["ref_pobreza"])
               + pop["peso_servicios"] * (serv - pop["ref_servicios"]) + self.luna)
        self.luna = max(0, self.luna - pop["luna_de_miel_decae"])
        self.s["popularidad"] += (obj - self.s["popularidad"]) * pop["velocidad"]
        # 8. crisis
        h = R["crisis"]["hiperinflacion"]
        if "crisis" in self.sistemas and not self.hiper and self.s["inflacion"] >= h["entra"]: self.hiper = True; self.hiper_ok = 0
        if self.hiper:
            self.s["popularidad"] += h["popularidad_por_turno"]; self.s["pobreza"] += h["pobreza_por_turno"]
            self.hiper_ok = self.hiper_ok + 1 if self.s["inflacion"] < h["sale"] else 0
            if self.hiper_ok >= h["turnos_para_salir"]: self.hiper = False
        df = R["crisis"]["default"]
        if "crisis" in self.sistemas and not self.default and self.s["reservas"] <= df["entra_reservas"]:
            self.default = True; self.default_ok = 0; self.s["popularidad"] += df["popularidad_al_entrar"]
        if self.default:
            self.default_ok = self.default_ok + 1 if self.s["reservas"] >= df["sale_reservas"] else 0
            if self.default_ok >= df["turnos_para_salir"]: self.default = False
        # 9. bloques: deriva, coaliciones, DNU
        c = R["congreso"]
        for b in (self.bloques if "congreso" in self.sistemas else []):
            antes = getattr(self, "estados_inicio", {}).get(b["id"], self.estado_bloque(b))
            b["relacion"] += (b["relacion_base"] - b["relacion"]) * c["deriva_base"]
            b["relacion"] += (self.s["popularidad"] - 50) * c["deriva_popularidad"]
            if b.get("coalicion_hasta", 0) >= t:
                b["coalicion_sin_cumplir"] += 1
                if b["coalicion_sin_cumplir"] > R["acciones"]["coalicion"]["turnos_sin_cumplir"]:
                    b["coalicion_hasta"] = 0; b["relacion"] = R["acciones"]["coalicion"]["relacion_al_romper"]
            b["relacion"] = clamp(b["relacion"], 0, 100)
            despues = self.estado_bloque(b)
            if {antes, despues} == {"favor", "contra"}:   # nunca salta dos estados
                b["relacion"] = c["umbral_en_contra"] if despues == "contra" else c["umbral_a_favor"] - 0.01
        if "congreso" in self.sistemas: self._revisar_dnu()
        # 10. limites
        for k, d in STATS.items(): self.s[k] = clamp(self.s[k], d["min"], d["max"])
        # 11. capital politico
        regen = R["capital_politico"]["regen_base"] + int(self.s["popularidad"] // R["capital_politico"]["regen_por_popularidad"])
        if self.perfil == "negociador": regen -= 1
        self.cp = clamp(self.cp + regen, 0, R["capital_politico"]["maximo"])
        # 12. elecciones
        if "elecciones" in self.sistemas and t == R["mandato"]["elecciones_turno"]: self.resultado_eleccion = self._elecciones()
        if t == R["mandato"]["asuncion_congreso_turno"] and self.resultado_eleccion:
            for b in self.bloques:
                b["diputados"], b["senadores"] = self.resultado_eleccion[b["id"]]
        # 13. derrotas
        if "derrotas" in self.sistemas: self._derrotas()
        self.turno += 1

    def _revisar_dnu(self):
        dip = R["mayorias"]["absoluta"]["dip"]; sen = R["mayorias"]["absoluta"]["sen"]
        contra_d = sum(b["diputados"] for b in self.bloques if self.estado_bloque(b) == "contra")
        contra_s = sum(b["senadores"] for b in self.bloques if self.estado_bloque(b) == "contra")
        if contra_d >= dip and contra_s >= sen:
            for cid, l in list(self.leyes.items()):
                if l["dnu"] and self.rng.random() < R["dnu"]["prob_rechazo"]:
                    del self.leyes[cid]; self.cp -= 3
                    self.log.append((self.turno, "dnu_caido", cid))

    def _elecciones(self):
        e = R["elecciones"]; res = {}
        factor = e["factor_base"] + self.s["popularidad"] / 100
        for camara, frac in (("diputados", e["fraccion_dip"]), ("senadores", e["fraccion_sen"])):
            total = sum(b[camara] for b in self.bloques)
            ren = {b["id"]: b[camara] * frac for b in self.bloques}
            fijo = {b["id"]: b[camara] - ren[b["id"]] for b in self.bloques}
            total_ren = sum(ren.values())
            fo = next(b["id"] for b in self.bloques if b.get("oficialista"))
            nuevo_fo = min(total_ren, ren[fo] * factor)
            otros = total_ren - ren[fo]
            nuevos = {bid: (nuevo_fo if bid == fo else ren[bid] / otros * (total_ren - nuevo_fo) if otros else 0) for bid in ren}
            asign = {bid: fijo[bid] + nuevos[bid] for bid in ren}
            # redondeo de mayores restos para conservar el total
            ent = {bid: int(v) for bid, v in asign.items()}
            faltan = total - sum(ent.values())
            for bid in sorted(asign, key=lambda x: asign[x] - ent[x], reverse=True)[:faltan]: ent[bid] += 1
            for bid, v in ent.items(): res.setdefault(bid, [0, 0])[0 if camara == "diputados" else 1] = v
        return res

    def _derrotas(self):
        sa = R["derrotas"]["salida_anticipada"]
        self.pop_baja_turnos = self.pop_baja_turnos + 1 if self.s["popularidad"] <= sa["popularidad_max"] else 0
        if self.pop_baja_turnos >= sa["turnos"] and self.n_crisis() >= sa["crisis_min"]:
            self.derrota = "salida_anticipada"; return
        jp = R["derrotas"]["juicio_politico"]
        detonante = (self.turno - self.escandalo_turno <= 3) or self.hiper or self.default
        if detonante:
            cd = sum(b["diputados"] for b in self.bloques if self.estado_bloque(b) == "contra")
            cs = sum(b["senadores"] for b in self.bloques if self.estado_bloque(b) == "contra")
            if cd >= jp["fraccion"] * R["congreso"]["dip_total"] and cs >= jp["fraccion"] * R["congreso"]["sen_total"]:
                self.derrota = "juicio_politico"

    # ------------------------------------------------------------ final
    def nota(self):
        p = R["puntuacion"]; total = 0
        for k, w in p["pesos"].items():
            x = (self.s[k] - w["peor"]) / (w["mejor"] - w["peor"])
            total += w["peso"] * clamp(x, 0, 1)
        n = 10 * total
        for pid in self.promesas: n += p["promesa_cumplida"] if self.promesa_ok(pid) else p["promesa_incumplida"]
        return clamp(n, 0, 10)

    def promesa_ok(self, pid):
        pr = next(x for x in R["promesas"] if x["id"] == pid)
        if pr.get("especial") == "sin_dnu": return self.usados_dnu == 0
        if pr.get("especial") == "sin_cartas": return not any(c in self.cartas_jugadas for c in pr["cartas"])
        v = self.s[pr["stat"]]
        return v < pr["valor"] if pr["op"] == "<" else v >= pr["valor"]

    def terminado(self):
        return self.derrota is not None or self.turno > R["mandato"]["turnos"]
